(* Group algebras `R[G]` (`H93`) over arbitrary rings `'r RingCtx.ring_ctx` and
   generic groups `'g RingCtx.group_ctx` in dense vector or sparse term form.

   Implements: GROUP_ALG *)

structure GroupAlg :> GROUP_ALG =
struct
  structure RC = RingCtx
  structure E = MathError

  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  datatype rep_mode =
      VectorRep
    | SparseRep

  datatype 'g bst =
      BLeaf
    | BNode of 'g * int * 'g bst * 'g bst

  type 'g dense_info = {
    elements : 'g vector,
    idIdx : int,
    lookupTree : 'g bst,
    invIdx : int vector,
    mulTabOpt : int vector vector option
  }

  type ('r, 'g) t = {
    ring : 'r RC.ring_ctx,
    group : 'g RC.group_ctx,
    denseOpt : 'g dense_info option
  }

  datatype ('r, 'g) elt =
      DenseElt of 'r vector
    | SparseElt of ('g * 'r) list  (* strictly ascending by #compare group, nonzero coeffs *)

  type 'g conj_class = {
    rep : 'g,
    elements : 'g vector,
    size : int
  }

  type ('k, 'g) central_idempotent = {
    idempotent : ('k, 'g) elt,
    degree : int,
    classCoeffs : 'k vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Balanced BST & sorting helpers over generic group_ctx ---- *)

  fun bstFind (cmp : 'g * 'g -> order, tree : 'g bst, key : 'g) : int option =
    case tree of
      BLeaf => NONE
    | BNode (k, v, l, r) =>
        (case cmp (key, k) of
           EQUAL => SOME v
         | LESS => bstFind (cmp, l, key)
         | GREATER => bstFind (cmp, r, key))

  fun bstInsert (cmp : 'g * 'g -> order, tree : 'g bst, key : 'g, v : int) : 'g bst =
    case tree of
      BLeaf => BNode (key, v, BLeaf, BLeaf)
    | BNode (k, kv, l, r) =>
        (case cmp (key, k) of
           EQUAL => BNode (k, v, l, r)
         | LESS => BNode (k, kv, bstInsert (cmp, l, key, v), r)
         | GREATER => BNode (k, kv, l, bstInsert (cmp, r, key, v)))

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (x, y) <> GREATER then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val half = List.length ls div 2
              fun split (0, acc, rest) = (List.rev acc, rest)
                | split (n, acc, h :: t) = split (n - 1, h :: acc, t)
                | split (_, acc, []) = (List.rev acc, [])
              val (a, b) = split (half, [], ls)
            in
              merge (msort a, msort b)
            end
    in
      msort xs
    end

  fun buildBalanced (sorted : ('g * int) vector, lo : int, hi : int) : 'g bst =
    if lo >= hi then BLeaf
    else
      let
        val mid = lo + (hi - lo) div 2
        val (k, v) = Vector.sub (sorted, mid)
      in
        BNode (k, v, buildBalanced (sorted, lo, mid), buildBalanced (sorted, mid + 1, hi))
      end

  fun isqrtInt (n : int) : int =
    if n <= 0 then 0
    else
      let
        fun go k = if k * k > n then k - 1 else go (k + 1)
      in
        go 1
      end

  (* ---- Dense indexing helpers ---- *)

  fun requireDense (oper : string, ga : ('r, 'g) t) : 'g dense_info =
    case #denseOpt ga of
      SOME info => info
    | NONE => E.raiseError (E.Domain, oper, "operation requires a finite VectorRep group algebra")

  fun indexOf (oper : string, ga : ('r, 'g) t, info : 'g dense_info, g : 'g) : int =
    case bstFind (#compare (#group ga), #lookupTree info, g) of
      SOME idx => idx
    | NONE => E.raiseError (E.Domain, oper, "group element not present in finite group algebra")

  fun mulIndices (oper : string, ga : ('r, 'g) t, info : 'g dense_info, i : int, j : int) : int =
    case #mulTabOpt info of
      SOME tab => Vector.sub (Vector.sub (tab, i), j)
    | NONE =>
        let
          val elts = #elements info
          val prod = #mul (#group ga) (Vector.sub (elts, i), Vector.sub (elts, j))
        in
          indexOf (oper, ga, info, prod)
        end

  fun normalizeSparse (rCtx : 'r RC.ring_ctx, gCtx : 'g RC.group_ctx,
                       terms : ('g * 'r) list) : ('g * 'r) list =
    let
      val cmpG = #compare gCtx
      val addR = #add rCtx
      val isZR = #isZero rCtx
      val sorted = sortBy (fn ((g1, _), (g2, _)) => cmpG (g1, g2)) terms
      fun merge ([], acc) = List.rev acc
        | merge ((g, c) :: rest, acc) =
            let
              fun gather (s, (g', c') :: t) =
                    if cmpG (g, g') = EQUAL then gather (addR (s, c'), t)
                    else (s, (g', c') :: t)
                | gather (s, []) = (s, [])
              val (tot, rem) = gather (c, rest)
            in
              if isZR tot then merge (rem, acc)
              else merge (rem, (g, tot) :: acc)
            end
    in
      merge (sorted, [])
    end

  fun extractDenseVec (oper : string, ga : ('r, 'g) t, info : 'g dense_info, x : ('r, 'g) elt) : 'r vector =
    let val n = Vector.length (#elements info) in
      case x of
        DenseElt v =>
          if Vector.length v <> n then
            E.raiseError (E.DimensionMismatch, oper,
              "dense group algebra vector length mismatch")
          else v
      | SparseElt terms =>
          let
            val rCtx = #ring ga
            val arr = Array.array (n, #zero rCtx)
            val () =
              List.app (fn (g, c) =>
                let val idx = indexOf (oper, ga, info, g) in
                  Array.update (arr, idx, #add rCtx (Array.sub (arr, idx), c))
                end) terms
          in
            Array.vector arr
          end
    end

  fun extractSparseTerms (ga : ('r, 'g) t, x : ('r, 'g) elt) : ('g * 'r) list =
    case x of
      SparseElt ts => ts
    | DenseElt v =>
        (case #denseOpt ga of
           NONE => E.raiseError (E.Domain, "GroupAlg", "dense element used in sparse group algebra")
         | SOME info =>
             let
               val isZR = #isZero (#ring ga)
               val elts = #elements info
               val n = Vector.length elts
               fun collect (i, acc) =
                 if i >= n then acc
                 else
                   let val ci = Vector.sub (v, i) in
                     if isZR ci then collect (i + 1, acc)
                     else collect (i + 1, (Vector.sub (elts, i), ci) :: acc)
                   end
             in
               normalizeSparse (#ring ga, #group ga, collect (0, []))
             end)

  (* ---- Construction and inspection ---- *)

  fun vectorGroupAlgebra (bdg : budget)
      (rCtx : 'r RC.ring_ctx, gCtx : 'g RC.group_ctx, elements : 'g vector) : ('r, 'g) t =
    let
      val n = Vector.length elements
      val () =
        if n <= 0 then
          E.raiseError (E.Domain, "GroupAlg.vectorGroupAlgebra", "group elements cannot be empty")
        else ()
      val () = NcalgBudget.checkGroupOrder (bdg, "GroupAlg.vectorGroupAlgebra", n)
      val cmpG = #compare gCtx
      val indexed = List.tabulate (n, fn i => (Vector.sub (elements, i), i))
      val sortedList = sortBy (fn ((g1, _), (g2, _)) => cmpG (g1, g2)) indexed
      fun checkNoDups [] = ()
        | checkNoDups [_] = ()
        | checkNoDups ((g1, _) :: (rest as ((g2, _) :: _))) =
            if cmpG (g1, g2) = EQUAL then
              E.raiseError (E.Domain, "GroupAlg.vectorGroupAlgebra",
                "duplicate group element in element vector")
            else checkNoDups rest
      val () = checkNoDups sortedList
      val sortedVec = Vector.fromList sortedList
      val tree = buildBalanced (sortedVec, 0, n)
      val idIdx =
        case bstFind (cmpG, tree, #identity gCtx) of
          SOME i => i
        | NONE => E.raiseError (E.Domain, "GroupAlg.vectorGroupAlgebra",
                    "group identity missing from element vector")
      val invIdx = Vector.tabulate (n, fn i =>
        case bstFind (cmpG, tree, #inv gCtx (Vector.sub (elements, i))) of
          SOME j => j
        | NONE => E.raiseError (E.Domain, "GroupAlg.vectorGroupAlgebra",
                    "element vector is not closed under group inversion"))
      val mulTabOpt =
        if n <= 64 then
          SOME (Vector.tabulate (n, fn i =>
            let val gi = Vector.sub (elements, i) in
              Vector.tabulate (n, fn j =>
                case bstFind (cmpG, tree, #mul gCtx (gi, Vector.sub (elements, j))) of
                  SOME k => k
                | NONE => E.raiseError (E.Domain, "GroupAlg.vectorGroupAlgebra",
                            "element vector is not closed under group multiplication"))
            end))
        else NONE
    in
      {
        ring = rCtx,
        group = gCtx,
        denseOpt = SOME {
          elements = elements,
          idIdx = idIdx,
          lookupTree = tree,
          invIdx = invIdx,
          mulTabOpt = mulTabOpt
        }
      }
    end

  fun fromGroupGenerators (bdg : budget)
      (rCtx : 'r RC.ring_ctx, gCtx : 'g RC.group_ctx, gens : 'g list)
      : (('r, 'g) t, 'g list) E.decision =
    let
      val maxOrd = #maxGroupOrder bdg
      val cmpG = #compare gCtx
      val mulG = #mul gCtx
      val invG = #inv gCtx
      val idG = #identity gCtx
    in
      if maxOrd < 1 then
        E.Undetermined {reason = "group order budget < 1", partial = []}
      else
        let
          val allSteps = gens @ List.map invG gens
          fun seed ([], cnt, acc, tree) = (cnt, acc, tree, false)
            | seed (g :: gs, cnt, acc, tree) =
                (case bstFind (cmpG, tree, g) of
                   SOME _ => seed (gs, cnt, acc, tree)
                 | NONE =>
                     if cnt >= maxOrd then (cnt, acc, tree, true)
                     else seed (gs, cnt + 1, g :: acc, bstInsert (cmpG, tree, g, cnt)))
          val (cnt0, acc0, tree0, hit0) = seed (idG :: allSteps, 0, [], BLeaf)
        in
          if hit0 then
            E.Undetermined {
              reason = "group closure exceeded maxGroupOrder (" ^ Int.toString maxOrd ^ ")",
              partial = List.rev acc0
            }
          else
            let
              val initList = List.rev acc0
              val stepList =
                case initList of
                  _ :: rest => rest
                | [] => []
              fun bfs ([], [], _, acc, _) = E.Decided (List.rev acc)
                | bfs ([], qb, cnt, acc, tree) = bfs (List.rev qb, [], cnt, acc, tree)
                | bfs (cur :: qf, qb, cnt, acc, tree) =
                    let
                      fun mulEach ([], qb1, c1, a1, t1) = (qb1, c1, a1, t1, false)
                        | mulEach (s :: ss, qb1, c1, a1, t1) =
                            let val p = mulG (cur, s) in
                              case bstFind (cmpG, t1, p) of
                                SOME _ => mulEach (ss, qb1, c1, a1, t1)
                              | NONE =>
                                  if c1 >= maxOrd then (qb1, c1, a1, t1, true)
                                  else mulEach (ss, p :: qb1, c1 + 1, p :: a1, bstInsert (cmpG, t1, p, c1))
                            end
                      val (qb', cnt', acc', tree', hit) = mulEach (stepList, qb, cnt, acc, tree)
                    in
                      if hit then
                        E.Undetermined {
                          reason = "group closure exceeded maxGroupOrder (" ^ Int.toString maxOrd ^ ")",
                          partial = List.rev acc'
                        }
                      else
                        bfs (qf, qb', cnt', acc', tree')
                    end
            in
              case bfs (initList, [], cnt0, acc0, tree0) of
                E.Undetermined u => E.Undetermined u
              | E.Decided elts =>
                  E.Decided (vectorGroupAlgebra bdg (rCtx, gCtx, Vector.fromList elts))
            end
        end
    end

  fun sparseGroupAlgebra (rCtx : 'r RC.ring_ctx, gCtx : 'g RC.group_ctx) : ('r, 'g) t =
    {ring = rCtx, group = gCtx, denseOpt = NONE}

  fun permGroupAlgebra (bdg : budget) (rCtx : 'r RC.ring_ctx, gens : Perm.t list) : ('r, Perm.t) t =
    case gens of
      [] => E.raiseError (E.Domain, "GroupAlg.permGroupAlgebra", "generator list cannot be empty")
    | g0 :: rest =>
        let
          val deg = Perm.degree g0
          val () =
            List.app (fn g =>
              if Perm.degree g <> deg then
                E.raiseError (E.DimensionMismatch, "GroupAlg.permGroupAlgebra",
                  "permutation degrees differ")
              else ()) rest
          val gCtx = Perm.groupCtx deg
        in
          case fromGroupGenerators bdg (rCtx, gCtx, gens) of
            E.Decided ga => ga
          | E.Undetermined {reason, ...} =>
              E.raiseError (E.Budget, "GroupAlg.permGroupAlgebra", reason)
        end

  fun ringCtx (ga : ('r, 'g) t) : 'r RC.ring_ctx = #ring ga
  fun groupCtx (ga : ('r, 'g) t) : 'g RC.group_ctx = #group ga

  fun repMode (ga : ('r, 'g) t) : rep_mode =
    case #denseOpt ga of
      SOME _ => VectorRep
    | NONE => SparseRep

  fun groupOrderOpt (ga : ('r, 'g) t) : IntInf.int option =
    case #denseOpt ga of
      SOME info => SOME (IntInf.fromInt (Vector.length (#elements info)))
    | NONE => #orderOpt (#group ga)

  fun groupElementsOpt (ga : ('r, 'g) t) : 'g vector option =
    Option.map #elements (#denseOpt ga)

  (* ---- Element construction and arithmetic ---- *)

  fun zero (ga : ('r, 'g) t) : ('r, 'g) elt =
    case #denseOpt ga of
      SOME info => DenseElt (Vector.tabulate (Vector.length (#elements info), fn _ => #zero (#ring ga)))
    | NONE => SparseElt []

  fun fromScalar (ga : ('r, 'g) t, c : 'r) : ('r, 'g) elt =
    let val rCtx = #ring ga in
      case #denseOpt ga of
        SOME info =>
          let
            val n = Vector.length (#elements info)
            val idIdx = #idIdx info
            val z = #zero rCtx
          in
            DenseElt (Vector.tabulate (n, fn i => if i = idIdx then c else z))
          end
      | NONE =>
          if #isZero rCtx c then SparseElt []
          else SparseElt [(#identity (#group ga), c)]
    end

  fun one (ga : ('r, 'g) t) : ('r, 'g) elt =
    fromScalar (ga, #one (#ring ga))

  fun fromGroupElt (ga : ('r, 'g) t, g : 'g) : ('r, 'g) elt =
    let val rCtx = #ring ga in
      case #denseOpt ga of
        SOME info =>
          let
            val idx = indexOf ("GroupAlg.fromGroupElt", ga, info, g)
            val n = Vector.length (#elements info)
            val z = #zero rCtx
            val o1 = #one rCtx
          in
            DenseElt (Vector.tabulate (n, fn i => if i = idx then o1 else z))
          end
      | NONE =>
          if #isZero rCtx (#one rCtx) then SparseElt []
          else SparseElt [(g, #one rCtx)]
    end

  fun fromTerms (ga : ('r, 'g) t, terms : ('g * 'r) list) : ('r, 'g) elt =
    let val rCtx = #ring ga in
      case #denseOpt ga of
        SOME info =>
          let
            val n = Vector.length (#elements info)
            val arr = Array.array (n, #zero rCtx)
            val () =
              List.app (fn (g, c) =>
                let val idx = indexOf ("GroupAlg.fromTerms", ga, info, g) in
                  Array.update (arr, idx, #add rCtx (Array.sub (arr, idx), c))
                end) terms
          in
            DenseElt (Array.vector arr)
          end
      | NONE =>
          SparseElt (normalizeSparse (rCtx, #group ga, terms))
    end

  fun toTerms (ga : ('r, 'g) t, x : ('r, 'g) elt) : ('g * 'r) list =
    extractSparseTerms (ga, x)

  fun fromVector (ga : ('r, 'g) t, coords : 'r vector) : ('r, 'g) elt =
    let
      val info = requireDense ("GroupAlg.fromVector", ga)
      val n = Vector.length (#elements info)
    in
      if Vector.length coords <> n then
        E.raiseError (E.DimensionMismatch, "GroupAlg.fromVector",
          "coordinate vector length mismatch")
      else
        DenseElt coords
    end

  fun toVectorOpt (ga : ('r, 'g) t, x : ('r, 'g) elt) : 'r vector option =
    case #denseOpt ga of
      NONE => NONE
    | SOME info => SOME (extractDenseVec ("GroupAlg.toVectorOpt", ga, info, x))

  fun coeff (ga : ('r, 'g) t, x : ('r, 'g) elt, g : 'g) : 'r =
    let
      val rCtx = #ring ga
      val gCtx = #group ga
    in
      case #denseOpt ga of
        SOME info =>
          let val v = extractDenseVec ("GroupAlg.coeff", ga, info, x) in
            case bstFind (#compare gCtx, #lookupTree info, g) of
              SOME idx => Vector.sub (v, idx)
            | NONE => #zero rCtx
          end
      | NONE =>
          let
            val cmpG = #compare gCtx
            fun find [] = #zero rCtx
              | find ((gk, ck) :: rest) =
                  case cmpG (g, gk) of
                    EQUAL => ck
                  | LESS => #zero rCtx
                  | GREATER => find rest
          in
            find (extractSparseTerms (ga, x))
          end
    end

  fun support (ga : ('r, 'g) t, x : ('r, 'g) elt) : 'g list =
    List.map #1 (toTerms (ga, x))

  fun isZero (ga : ('r, 'g) t, x : ('r, 'g) elt) : bool =
    let val isZR = #isZero (#ring ga) in
      case #denseOpt ga of
        SOME info => Vector.all isZR (extractDenseVec ("GroupAlg.isZero", ga, info, x))
      | NONE => List.null (extractSparseTerms (ga, x))
    end

  fun equal (ga : ('r, 'g) t, x : ('r, 'g) elt, y : ('r, 'g) elt) : bool =
    let
      val eqR = #equal (#ring ga)
      val cmpG = #compare (#group ga)
    in
      case #denseOpt ga of
        SOME info =>
          let
            val vx = extractDenseVec ("GroupAlg.equal", ga, info, x)
            val vy = extractDenseVec ("GroupAlg.equal", ga, info, y)
            val n = Vector.length vx
            fun go i =
              if i >= n then true
              else if eqR (Vector.sub (vx, i), Vector.sub (vy, i)) then go (i + 1)
              else false
          in
            go 0
          end
      | NONE =>
          let
            fun eqTerms ([], []) = true
              | eqTerms ((g1, c1) :: xs, (g2, c2) :: ys) =
                  cmpG (g1, g2) = EQUAL andalso eqR (c1, c2) andalso eqTerms (xs, ys)
              | eqTerms _ = false
          in
            eqTerms (extractSparseTerms (ga, x), extractSparseTerms (ga, y))
          end
    end

  fun add (ga : ('r, 'g) t, x : ('r, 'g) elt, y : ('r, 'g) elt) : ('r, 'g) elt =
    let val rCtx = #ring ga in
      case #denseOpt ga of
        SOME info =>
          let
            val vx = extractDenseVec ("GroupAlg.add", ga, info, x)
            val vy = extractDenseVec ("GroupAlg.add", ga, info, y)
          in
            DenseElt (Vector.tabulate (Vector.length vx, fn i =>
              #add rCtx (Vector.sub (vx, i), Vector.sub (vy, i))))
          end
      | NONE =>
          let
            val cmpG = #compare (#group ga)
            val addR = #add rCtx
            val isZR = #isZero rCtx
            fun merge ([], ys, acc) = List.revAppend (acc, ys)
              | merge (xs, [], acc) = List.revAppend (acc, xs)
              | merge ((g1, c1) :: xs, (g2, c2) :: ys, acc) =
                  case cmpG (g1, g2) of
                    LESS => merge (xs, (g2, c2) :: ys, (g1, c1) :: acc)
                  | GREATER => merge ((g1, c1) :: xs, ys, (g2, c2) :: acc)
                  | EQUAL =>
                      let val s = addR (c1, c2) in
                        if isZR s then merge (xs, ys, acc)
                        else merge (xs, ys, (g1, s) :: acc)
                      end
          in
            SparseElt (merge (extractSparseTerms (ga, x), extractSparseTerms (ga, y), []))
          end
    end

  fun neg (ga : ('r, 'g) t, x : ('r, 'g) elt) : ('r, 'g) elt =
    let val negR = #neg (#ring ga) in
      case #denseOpt ga of
        SOME info =>
          DenseElt (Vector.map negR (extractDenseVec ("GroupAlg.neg", ga, info, x)))
      | NONE =>
          SparseElt (List.map (fn (g, c) => (g, negR c)) (extractSparseTerms (ga, x)))
    end

  fun sub (ga : ('r, 'g) t, x : ('r, 'g) elt, y : ('r, 'g) elt) : ('r, 'g) elt =
    let val rCtx = #ring ga in
      case #denseOpt ga of
        SOME info =>
          let
            val vx = extractDenseVec ("GroupAlg.sub", ga, info, x)
            val vy = extractDenseVec ("GroupAlg.sub", ga, info, y)
          in
            DenseElt (Vector.tabulate (Vector.length vx, fn i =>
              #sub rCtx (Vector.sub (vx, i), Vector.sub (vy, i))))
          end
      | NONE => add (ga, x, neg (ga, y))
    end

  fun scale (ga : ('r, 'g) t, c : 'r, x : ('r, 'g) elt) : ('r, 'g) elt =
    let
      val rCtx = #ring ga
      val mulR = #mul rCtx
      val isZR = #isZero rCtx
    in
      case #denseOpt ga of
        SOME info =>
          DenseElt (Vector.map (fn xi => mulR (c, xi))
            (extractDenseVec ("GroupAlg.scale", ga, info, x)))
      | NONE =>
          if isZR c then SparseElt []
          else
            SparseElt (List.mapPartial (fn (g, a) =>
              let val p = mulR (c, a) in if isZR p then NONE else SOME (g, p) end)
              (extractSparseTerms (ga, x)))
    end

  fun mul (ga : ('r, 'g) t, x : ('r, 'g) elt, y : ('r, 'g) elt) : ('r, 'g) elt =
    let
      val rCtx = #ring ga
      val addR = #add rCtx
      val mulR = #mul rCtx
      val isZR = #isZero rCtx
    in
      case #denseOpt ga of
        SOME info =>
          let
            val vx = extractDenseVec ("GroupAlg.mul", ga, info, x)
            val vy = extractDenseVec ("GroupAlg.mul", ga, info, y)
            val n = Vector.length vx
            val out = Array.array (n, #zero rCtx)
            fun loopI i =
              if i >= n then ()
              else
                let val xi = Vector.sub (vx, i) in
                  if isZR xi then loopI (i + 1)
                  else
                    let
                      fun loopJ j =
                        if j >= n then ()
                        else
                          let val yj = Vector.sub (vy, j) in
                            if isZR yj then loopJ (j + 1)
                            else
                              let
                                val k = mulIndices ("GroupAlg.mul", ga, info, i, j)
                                val p = mulR (xi, yj)
                              in
                                if not (isZR p) then
                                  Array.update (out, k, addR (Array.sub (out, k), p))
                                else ();
                                loopJ (j + 1)
                              end
                          end
                    in
                      loopJ 0;
                      loopI (i + 1)
                    end
                end
            val () = loopI 0
          in
            DenseElt (Array.vector out)
          end
      | NONE =>
          let
            val mulG = #mul (#group ga)
            val tx = extractSparseTerms (ga, x)
            val ty = extractSparseTerms (ga, y)
            val raw =
              List.foldl (fn ((g1, c1), acc) =>
                List.foldl (fn ((g2, c2), a) =>
                  let val p = mulR (c1, c2) in
                    if isZR p then a else (mulG (g1, g2), p) :: a
                  end) acc ty) [] tx
          in
            SparseElt (normalizeSparse (rCtx, #group ga, raw))
          end
    end

  fun pow (ga : ('r, 'g) t, x : ('r, 'g) elt, n : IntInf.int) : ('r, 'g) elt =
    if IntInf.< (n, zeroI) then
      E.raiseError (E.Domain, "GroupAlg.pow", "exponent must be >= 0")
    else if n = zeroI then one ga
    else
      let
        fun go (base, exp, acc) =
          if exp = zeroI then acc
          else
            let
              val acc' = if IntInf.andb (exp, oneI) <> zeroI then mul (ga, acc, base) else acc
              val nextE = IntInf.~>> (exp, 0w1)
            in
              if nextE = zeroI then acc'
              else go (mul (ga, base, base), nextE, acc')
            end
      in
        go (x, n, one ga)
      end

  fun involution (ga : ('r, 'g) t, x : ('r, 'g) elt) : ('r, 'g) elt =
    case #denseOpt ga of
      SOME info =>
        let
          val vx = extractDenseVec ("GroupAlg.involution", ga, info, x)
          val invIdx = #invIdx info
          val n = Vector.length vx
        in
          DenseElt (Vector.tabulate (n, fn i => Vector.sub (vx, Vector.sub (invIdx, i))))
        end
    | NONE =>
        let
          val invG = #inv (#group ga)
          val ts = List.map (fn (g, c) => (invG g, c)) (extractSparseTerms (ga, x))
        in
          SparseElt (normalizeSparse (#ring ga, #group ga, ts))
        end

  fun augmentation (ga : ('r, 'g) t, x : ('r, 'g) elt) : 'r =
    let
      val rCtx = #ring ga
      val addR = #add rCtx
    in
      case #denseOpt ga of
        SOME info =>
          Vector.foldl (fn (c, acc) => addR (acc, c)) (#zero rCtx)
            (extractDenseVec ("GroupAlg.augmentation", ga, info, x))
      | NONE =>
          List.foldl (fn ((_, c), acc) => addR (acc, c)) (#zero rCtx)
            (extractSparseTerms (ga, x))
    end

  fun trace (ga : ('r, 'g) t, x : ('r, 'g) elt) : 'r =
    coeff (ga, x, #identity (#group ga))

  fun toString (ga : ('r, 'g) t, x : ('r, 'g) elt) : string =
    let
      val rCtx = #ring ga
      val gCtx = #group ga
      val eqR = #equal rCtx
      val o1 = #one rCtx
      val strR = #toString rCtx
      val strG = #toString gCtx
      val ts = toTerms (ga, x)
    in
      case ts of
        [] => "0"
      | _ =>
          String.concatWith " + " (List.map (fn (g, c) =>
            if eqR (c, o1) then strG g
            else "(" ^ strR c ^ ")*" ^ strG g) ts)
    end

  (* ---- Augmentation ideal, regular representation, conjugacy classes, class matrices ---- *)

  fun augmentationIdealBasis (ga : ('r, 'g) t) : ('r, 'g) elt list =
    let
      val info = requireDense ("GroupAlg.augmentationIdealBasis", ga)
      val elts = #elements info
      val n = Vector.length elts
      val idIdx = #idIdx info
      val u = one ga
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else if i = idIdx then collect (i + 1, acc)
        else collect (i + 1, sub (ga, fromGroupElt (ga, Vector.sub (elts, i)), u) :: acc)
    in
      collect (0, [])
    end

  fun rightMulMatrix (ga : ('r, 'g) t, x : ('r, 'g) elt) : 'r MatCtx.mat =
    let
      val info = requireDense ("GroupAlg.rightMulMatrix", ga)
      val vx = extractDenseVec ("GroupAlg.rightMulMatrix", ga, info, x)
      val n = Vector.length vx
      val invIdx = #invIdx info
    in
      (* Row i is g_i * x: entry k is coeff of g_i^-1 * g_k in x *)
      Vector.tabulate (n, fn i =>
        let val iInv = Vector.sub (invIdx, i) in
          Vector.tabulate (n, fn k =>
            Vector.sub (vx, mulIndices ("GroupAlg.rightMulMatrix", ga, info, iInv, k)))
        end)
    end

  fun toMulTables (ga : ('r, 'g) t) : 'r MatCtx.mat vector =
    let
      val info = requireDense ("GroupAlg.toMulTables", ga)
      val elts = #elements info
      val n = Vector.length elts
    in
      Vector.tabulate (n, fn j => rightMulMatrix (ga, fromGroupElt (ga, Vector.sub (elts, j))))
    end

  fun computeClassPartition (oper : string, ga : ('r, 'g) t)
        : 'g conj_class vector * int vector =
    let
      val info = requireDense (oper, ga)
      val elts = #elements info
      val invIdx = #invIdx info
      val n = Vector.length elts
      val idIdx = #idIdx info
      val cmpG = #compare (#group ga)
      val classOf = Array.array (n, ~1)
      fun buildClass (seedIdx : int, cIdx : int) : 'g conj_class =
        let
          fun addConj (hIdx, acc) =
            if hIdx >= n then acc
            else
              let
                val hInv = Vector.sub (invIdx, hIdx)
                val tmp = mulIndices (oper, ga, info, hInv, seedIdx)
                val conj = mulIndices (oper, ga, info, tmp, hIdx)
              in
                if Array.sub (classOf, conj) >= 0 then addConj (hIdx + 1, acc)
                else
                  (Array.update (classOf, conj, cIdx);
                   addConj (hIdx + 1, Vector.sub (elts, conj) :: acc))
              end
          val members = sortBy cmpG (addConj (0, []))
          val vec = Vector.fromList members
        in
          {rep = Vector.sub (vec, 0), elements = vec, size = Vector.length vec}
        end
      (* Place identity class first (index 0) *)
      val c0 = buildClass (idIdx, 0)
      fun collect (i, cIdx, acc) =
        if i >= n then List.rev acc
        else if Array.sub (classOf, i) >= 0 then collect (i + 1, cIdx, acc)
        else collect (i + 1, cIdx + 1, buildClass (i, cIdx) :: acc)
      val allClasses = Vector.fromList (collect (0, 1, [c0]))
    in
      (allClasses, Array.vector classOf)
    end

  fun conjugacyClasses (ga : ('r, 'g) t) : 'g conj_class vector =
    #1 (computeClassPartition ("GroupAlg.conjugacyClasses", ga))

  fun classSums (ga : ('r, 'g) t) : ('r, 'g) elt vector =
    let
      val info = requireDense ("GroupAlg.classSums", ga)
      val classes = conjugacyClasses ga
      val rCtx = #ring ga
      val n = Vector.length (#elements info)
      val z = #zero rCtx
      val o1 = #one rCtx
    in
      Vector.map (fn cls =>
        let
          val arr = Array.array (n, z)
          val () =
            Vector.app (fn g =>
              let val idx = indexOf ("GroupAlg.classSums", ga, info, g) in
                Array.update (arr, idx, o1)
              end) (#elements cls)
        in
          DenseElt (Array.vector arr)
        end) classes
    end

  fun classMultiplicationMatrix (ga : ('r, 'g) t, i : int) : IntInf.int MatCtx.mat =
    let
      val info = requireDense ("GroupAlg.classMultiplicationMatrix", ga)
      val (classes, classOf) = computeClassPartition ("GroupAlg.classMultiplicationMatrix", ga)
      val numClasses = Vector.length classes
      val () =
        if i < 0 orelse i >= numClasses then
          E.raiseError (E.Domain, "GroupAlg.classMultiplicationMatrix",
            "conjugacy class index out of range")
        else ()
      val invIdx = #invIdx info
      val ci = Vector.sub (classes, i)
      val ciIndices = Vector.map (fn g => indexOf ("GroupAlg.classMultiplicationMatrix", ga, info, g))
                        (#elements ci)
      val repIndices = Vector.tabulate (numClasses, fn k =>
        indexOf ("GroupAlg.classMultiplicationMatrix", ga, info, #rep (Vector.sub (classes, k))))
      val mat = Array.tabulate (numClasses, fn _ => Array.array (numClasses, zeroI))
      (* (M_i)_{j, k} = #{a in C_i : a^-1 * rep(C_k) in C_j} *)
      fun fillK k =
        if k >= numClasses then ()
        else
          let
            val zkIdx = Vector.sub (repIndices, k)
            fun loopA idx =
              if idx >= Vector.length ciIndices then ()
              else
                let
                  val aIdx = Vector.sub (ciIndices, idx)
                  val aInvIdx = Vector.sub (invIdx, aIdx)
                  val bIdx = mulIndices ("GroupAlg.classMultiplicationMatrix", ga, info, aInvIdx, zkIdx)
                  val j = Vector.sub (classOf, bIdx)
                  val rowJ = Array.sub (mat, j)
                in
                  Array.update (rowJ, k, IntInf.+ (Array.sub (rowJ, k), oneI));
                  loopA (idx + 1)
                end
            val () = loopA 0
          in
            fillK (k + 1)
          end
      val () = fillK 0
    in
      Vector.tabulate (numClasses, fn j => Array.vector (Array.sub (mat, j)))
    end

  (* ---- Semisimplicity and central primitive character idempotents ---- *)

  fun isSemisimple (fCtx : 'k RC.field_ctx) (ga : ('k, 'g) t) : bool =
    case groupOrderOpt ga of
      NONE => E.raiseError (E.Domain, "GroupAlg.isSemisimple", "group must be finite")
    | SOME ord =>
        let val p = #characteristic (#ring fCtx) in
          p = zeroI orelse IntInf.rem (ord, p) <> zeroI
        end

  fun centralPrimitiveIdempotents (bdg : budget) (fCtx : 'k RC.field_ctx)
      (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      (ga : ('k, 'g) t) : ('k, 'g) central_idempotent list =
    let
      val info = requireDense ("GroupAlg.centralPrimitiveIdempotents", ga)
      val () =
        if not (isSemisimple fCtx ga) then
          E.raiseError (E.Domain, "GroupAlg.centralPrimitiveIdempotents",
            "group algebra is not semisimple over the given field")
        else ()
      val (classes, classOf) = computeClassPartition ("GroupAlg.centralPrimitiveIdempotents", ga)
      val c = Vector.length classes
      val rCtx = #ring fCtx
      val fromIntK = #fromInt rCtx
      val invIdx = #invIdx info
      val repIndices = Vector.tabulate (c, fn k =>
        indexOf ("GroupAlg.centralPrimitiveIdempotents", ga, info, #rep (Vector.sub (classes, k))))
      (* Build the c-dimensional center algebra Z(K[G]) from exact class multiplication matrices *)
      val zProducts = Vector.tabulate (c, fn i =>
        let
          val ci = Vector.sub (classes, i)
          val ciIndices = Vector.map (fn g =>
            indexOf ("GroupAlg.centralPrimitiveIdempotents", ga, info, g)) (#elements ci)
          val counts = Array.tabulate (c, fn _ => Array.array (c, zeroI))
          fun fillK k =
            if k >= c then ()
            else
              let
                val zkIdx = Vector.sub (repIndices, k)
                fun loopA idx =
                  if idx >= Vector.length ciIndices then ()
                  else
                    let
                      val aInvIdx = Vector.sub (invIdx, Vector.sub (ciIndices, idx))
                      val bIdx = mulIndices ("GroupAlg.centralPrimitiveIdempotents", ga, info, aInvIdx, zkIdx)
                      val j = Vector.sub (classOf, bIdx)
                      val rowJ = Array.sub (counts, j)
                    in
                      Array.update (rowJ, k, IntInf.+ (Array.sub (rowJ, k), oneI));
                      loopA (idx + 1)
                    end
                val () = loopA 0
              in
                fillK (k + 1)
              end
          val () = fillK 0
        in
          Vector.tabulate (c, fn j =>
            let val rowJ = Array.sub (counts, j) in
              Vector.tabulate (c, fn k => fromIntK (Array.sub (rowJ, k)))
            end)
        end)
      val zAlg = AssocAlgExt.fromBasisProducts bdg (fCtx, zProducts)
      val zIdemps = AssocAlgExt.centralPrimitiveIdempotents bdg factorPoly zAlg
      val n = Vector.length (#elements info)
      fun liftClassVec (v : 'k vector) : ('k, 'g) elt =
        DenseElt (Vector.tabulate (n, fn gIdx => Vector.sub (v, Vector.sub (classOf, gIdx))))
      fun mkEntry (v : 'k vector) : ('k, 'g) central_idempotent =
        let
          val idemElt = liftClassVec v
          (* Center field degree f = rank(R_v in Z(K[G])) *)
          val fDim = MatCtx.rank fCtx (AssocAlgExt.rightMulMatrix (zAlg, v))
          (* Block dimension = rank(R_{idemElt} in K[G]) *)
          val blockDim = MatCtx.rank fCtx (rightMulMatrix (ga, idemElt))
          val deg = if fDim <= 0 then 0 else isqrtInt (blockDim div fDim)
        in
          {
            idempotent = idemElt,
            degree = deg,
            classCoeffs = v
          }
        end
    in
      List.map mkEntry zIdemps
    end

  fun centralIdempotentFromChar (fCtx : 'k RC.field_ctx)
      (ga : ('k, 'g) t, deg : int, charFn : 'g -> 'k) : ('k, 'g) elt =
    let
      val info = requireDense ("GroupAlg.centralIdempotentFromChar", ga)
      val () =
        if deg < 1 then
          E.raiseError (E.Domain, "GroupAlg.centralIdempotentFromChar",
            "character degree must be >= 1")
        else ()
      val elts = #elements info
      val n = Vector.length elts
      val rCtx = #ring fCtx
      val nK = #fromInt rCtx (IntInf.fromInt n)
      val () =
        if #isZero rCtx nK then
          E.raiseError (E.DivByZero, "GroupAlg.centralIdempotentFromChar",
            "group order vanishes in base field")
        else ()
      val factor = #divF fCtx (#fromInt rCtx (IntInf.fromInt deg), nK)
      val invIdx = #invIdx info
      val mulK = #mul rCtx
    in
      DenseElt (Vector.tabulate (n, fn i =>
        let val gInv = Vector.sub (elts, Vector.sub (invIdx, i)) in
          mulK (factor, charFn gInv)
        end))
    end

  fun algebraCtx (ga : ('r, 'g) t) : ('r, ('r, 'g) elt) RC.algebra_ctx =
    let
      val rCtx = #ring ga
      val gCtx = #group ga
      val cmpR = #compare rCtx
      val cmpG = #compare gCtx
      val dimOpt =
        case #denseOpt ga of
          SOME info => SOME (Vector.length (#elements info))
        | NONE => NONE
      val modCtx : ('r, ('r, 'g) elt) RC.module_ctx = {
        name = #name rCtx ^ "[" ^ #name gCtx ^ "]",
        ring = rCtx,
        zero = zero ga,
        isZero = fn x => isZero (ga, x),
        equal = fn (x, y) => equal (ga, x, y),
        compare = fn (x, y) =>
          let
            fun cmpTerms ([], []) = EQUAL
              | cmpTerms ([], _ :: _) = LESS
              | cmpTerms (_ :: _, []) = GREATER
              | cmpTerms ((g1, c1) :: xs, (g2, c2) :: ys) =
                  case cmpG (g1, g2) of
                    EQUAL =>
                      (case cmpR (c1, c2) of
                         EQUAL => cmpTerms (xs, ys)
                       | ord => ord)
                  | ord => ord
          in
            cmpTerms (toTerms (ga, x), toTerms (ga, y))
          end,
        toString = fn x => toString (ga, x),
        add = fn (x, y) => add (ga, x, y),
        sub = fn (x, y) => sub (ga, x, y),
        neg = fn x => neg (ga, x),
        scale = fn (c, x) => scale (ga, c, x),
        isFree = true,
        rankOpt = dimOpt
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = SOME (one ga),
        mul = fn (x, y) => mul (ga, x, y),
        isAssociative = true,
        isCommutative = #isAbelian gCtx,
        dimOpt = dimOpt
      }
    end
end
