(* Basic algebras (`H94`): Carlson path-tree basic algebras from quivers with
   admissible relations, projective action matrices, or finite `p`-group
   algebras `F_q[P]`; simple/projective/injective/radical/socle/top/syzygy
   modules and `SparseExactCore` `Hom_A`; minimal projective resolutions,
   `ChainComplex` export, `Ext`, `Tor`, graded Yoneda cohomology rings, and
   Kadeishvili/Merkulov homological perturbation `A_infinity` maps `m_k`
   satisfying Keller's exact Stasheff identities.

   Implements: BASIC_ALG *)
structure BasicAlg :> BASIC_ALG =
struct
  structure E = MathError
  structure RC = RingCtx
  structure IMap = IntMap

  (* ---- Public types ---- *)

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

  type arrow = {
    id : int,
    source : int,
    target : int,
    name : string
  }

  type quiver = {
    numVertices : int,
    arrows : arrow vector
  }

  type path = {
    startVertex : int,
    endVertex : int,
    arrows : int list
  }

  type 'k path_comb = (path * 'k) list

  type 'k mod_rep = {
    dim : int,
    vertexDims : int vector,
    idempotentMats : 'k MatCtx.mat vector,
    arrowMats : 'k MatCtx.mat vector
  }

  type 'k proj_resolution = {
    maxDegree : int,
    projMultiplicities : int vector vector,
    differentials : 'k MatCtx.mat vector,
    ranks : int vector,
    isMinimal : bool
  }

  type 'k ext_space = {
    degree : int,
    dim : int,
    cocycleBasis : 'k MatCtx.mat list,
    coboundaryDim : int
  }

  type 'k tor_space = {
    degree : int,
    dim : int,
    basis : 'k vector list
  }

  type 'k cohom_gen = {
    degree : int,
    name : string,
    cocycle : 'k MatCtx.mat
  }

  type 'k cohom_ring = {
    maxDegree : int,
    poincareSeries : int vector,
    generators : 'k cohom_gen list,
    cupProduct : (int * 'k vector) * (int * 'k vector) -> 'k vector,
    relations : (int * string) list
  }

  type 'k a_infinity_map = {
    arity : int,
    maxTotalDeg : int,
    eval : (int * 'k vector) list -> 'k vector
  }

  (* Internal Carlson projective block representation. *)
  type 'k proj_block = {
    vertex : int,
    dim : int,
    genVec : 'k vector,                    (* Top cyclic generator in `P_v * e_v` *)
    idempotentMats : 'k MatCtx.mat vector, (* Length `r` *)
    arrowMats : 'k MatCtx.mat vector,      (* Length `m` *)
    pathExprs : (int list * 'k) list vector (* Basis element `l` expressed as linear comb of paths from `vertex` *)
  }

  type 'k t = {
    ctx : 'k RC.field_ctx,
    quiver : quiver,
    projectives : 'k proj_block vector,
    dim : int,
    offsets : int vector,
    mulTables : 'k MatCtx.mat vector
  }

  (* ---- Linear algebra helpers ---- *)

  fun vecZero (ctx : 'k RC.field_ctx, d : int) : 'k vector =
    Vector.tabulate (d, fn _ => #zero (#ring ctx))

  fun vecBasis (ctx : 'k RC.field_ctx, d : int, i : int) : 'k vector =
    let val r = #ring ctx
    in Vector.tabulate (d, fn k => if k = i then #one r else #zero r) end

  fun vecAdd (ctx : 'k RC.field_ctx, a : 'k vector, b : 'k vector) : 'k vector =
    let val addK = #add (#ring ctx)
    in Vector.tabulate (Vector.length a, fn i => addK (Vector.sub (a, i), Vector.sub (b, i))) end

  fun vecSub (ctx : 'k RC.field_ctx, a : 'k vector, b : 'k vector) : 'k vector =
    let val subK = #sub (#ring ctx)
    in Vector.tabulate (Vector.length a, fn i => subK (Vector.sub (a, i), Vector.sub (b, i))) end

  fun vecNeg (ctx : 'k RC.field_ctx, a : 'k vector) : 'k vector =
    Vector.map (#neg (#ring ctx)) a

  fun vecScale (ctx : 'k RC.field_ctx, c : 'k, a : 'k vector) : 'k vector =
    let val mulK = #mul (#ring ctx)
    in Vector.map (fn x => mulK (c, x)) a end

  fun vecEqual (ctx : 'k RC.field_ctx, a : 'k vector, b : 'k vector) : bool =
    let
      val eqK = #equal (#ring ctx)
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else eqK (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun vecIsZero (ctx : 'k RC.field_ctx, a : 'k vector) : bool =
    Vector.all (#isZero (#ring ctx)) a

  fun matZero (ctx : 'k RC.field_ctx, rows : int, cols : int) : 'k MatCtx.mat =
    let val z = #zero (#ring ctx)
    in Vector.tabulate (rows, fn _ => Vector.tabulate (cols, fn _ => z)) end

  fun matId (ctx : 'k RC.field_ctx, n : int) : 'k MatCtx.mat =
    let val r = #ring ctx
    in Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then #one r else #zero r)) end

  fun matScale (ctx : 'k RC.field_ctx, c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val mulK = #mul (#ring ctx)
    in Vector.map (fn row => Vector.map (fn x => mulK (c, x)) row) m end

  fun matEqual (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        if i >= Vector.length a then true
        else vecEqual (ctx, Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun matMulSafe (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat, colsB : int) : 'k MatCtx.mat =
    let
      val rowsA = Vector.length a
      val rowsB = Vector.length b
    in
      if rowsA = 0 orelse colsB = 0 then matZero (ctx, rowsA, colsB)
      else if rowsB = 0 then matZero (ctx, rowsA, colsB)
      else MatCtx.mul (#ring ctx) (a, b)
    end

  fun matDirectSumSafe (ctx : 'k RC.field_ctx, mats : ('k MatCtx.mat * int) list) : 'k MatCtx.mat =
    let
      val nonEmpty = List.filter (fn (_, d) => d > 0) mats
    in
      case nonEmpty of
        [] => matZero (ctx, 0, 0)
      | _ => MatCtx.directSum (#ring ctx) (List.map #1 nonEmpty)
    end

  fun vecMatMul (ctx : 'k RC.field_ctx, v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val r = #ring ctx
      val addK = #add r
      val mulK = #mul r
      val zeroK = #zero r
      val rows = Vector.length m
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (cols, fn j =>
        let
          fun dot (i, acc) =
            if i >= rows then acc
            else dot (i + 1, addK (acc, mulK (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          dot (0, zeroK)
        end)
    end

  fun flattenMat (m : 'k MatCtx.mat, rows : int, cols : int) : 'k vector =
    Vector.tabulate (rows * cols, fn idx => Vector.sub (Vector.sub (m, idx div cols), idx mod cols))

  fun unflattenMat (rows : int, cols : int, v : 'k vector) : 'k MatCtx.mat =
    Vector.tabulate (rows, fn i => Vector.tabulate (cols, fn j => Vector.sub (v, i * cols + j)))

  fun vstackMats (ctx : 'k RC.field_ctx, mats : 'k MatCtx.mat list, cols : int) : 'k MatCtx.mat =
    let
      val rows = List.concat (List.map (fn m => Vector.foldr op:: [] m) mats)
    in
      if List.null rows then matZero (ctx, 0, cols)
      else Vector.fromList rows
    end

  fun hstackMats (ctx : 'k RC.field_ctx, mats : ('k MatCtx.mat * int) list, rows : int) : 'k MatCtx.mat =
    let
      val totalCols = List.foldl (fn ((_, c), acc) => acc + c) 0 mats
    in
      if rows = 0 orelse totalCols = 0 then matZero (ctx, rows, totalCols)
      else
        Vector.tabulate (rows, fn i =>
          Vector.fromList (List.concat (List.map (fn (m, c) =>
            if c = 0 then []
            else Vector.foldr op:: [] (Vector.sub (m, i))) mats)))
    end

  fun kerSafe (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat, rows : int, cols : int) : 'k MatCtx.mat =
    if rows = 0 then matZero (ctx, 0, 0)
    else if cols = 0 then matId (ctx, rows)
    else MatCtx.ker ctx m

  fun imageSafe (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat, rows : int, cols : int) : 'k MatCtx.mat =
    if rows = 0 orelse cols = 0 then matZero (ctx, 0, cols)
    else MatCtx.image ctx m

  (* ---- Path-algebra Bergman Groebner basis for `KQ / <rels>` ---- *)

  fun cmpArrowList (xs : int list, ys : int list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | (x :: xt, y :: yt) =>
        (case Int.compare (x, y) of
           EQUAL => cmpArrowList (xt, yt)
         | c => c)

  fun cmpPathDegLex (p1 : path, p2 : path) : order =
    case Int.compare (List.length (#arrows p1), List.length (#arrows p2)) of
      EQUAL =>
        (case Int.compare (#startVertex p1, #startVertex p2) of
           EQUAL => cmpArrowList (#arrows p1, #arrows p2)
         | c => c)
    | c => c

  fun cmpPathDesc (p1 : path, p2 : path) : order =
    case cmpPathDegLex (p1, p2) of
      LESS => GREATER
    | GREATER => LESS
    | EQUAL => EQUAL

  fun pathEqual (p1 : path, p2 : path) : bool =
    #startVertex p1 = #startVertex p2
    andalso #endVertex p1 = #endVertex p2
    andalso cmpArrowList (#arrows p1, #arrows p2) = EQUAL

  structure PathKey =
  struct
    type ord_key = int * int list (* (startVertex, arrows) *)
    fun compare ((s1, a1), (s2, a2)) =
      case Int.compare (s1, s2) of
        EQUAL => cmpArrowList (a1, a2)
      | c => c
  end
  structure PMap = OrdMapFn (PathKey)

  fun validateQuiver (oper : string, q : quiver) : unit =
    let
      val r = #numVertices q
      val arrows = #arrows q
      val m = Vector.length arrows
    in
      if r < 1 then
        E.raiseError (E.Domain, oper, "quiver must have at least 1 vertex")
      else
        Vector.appi (fn (idx, a) =>
          if #id a <> idx then
            E.raiseError (E.Domain, oper, "arrow id must match its 0-based index")
          else if #source a < 0 orelse #source a >= r orelse #target a < 0 orelse #target a >= r then
            E.raiseError (E.Domain, oper, "arrow endpoint vertex out of range")
          else ()) arrows
    end

  fun validatePath (oper : string, q : quiver, p : path) : unit =
    let
      val r = #numVertices q
      val arrows = #arrows q
      val m = Vector.length arrows
      val sv = #startVertex p
      val ev = #endVertex p
      val () =
        if sv < 0 orelse sv >= r orelse ev < 0 orelse ev >= r then
          E.raiseError (E.Domain, oper, "path endpoint vertex out of range")
        else ()
      fun walk (cur, []) =
            if cur = ev then ()
            else E.raiseError (E.Domain, oper, "path endVertex does not match arrow targets")
        | walk (cur, aid :: rest) =
            if aid < 0 orelse aid >= m then
              E.raiseError (E.Domain, oper, "arrow index out of range in path")
            else
              let val a = Vector.sub (arrows, aid)
              in
                if #source a <> cur then
                  E.raiseError (E.Domain, oper, "non-composable arrows in path")
                else walk (#target a, rest)
              end
    in
      walk (sv, #arrows p)
    end

  fun canonicalPathComb (ctx : 'k RC.field_ctx, comb : 'k path_comb) : 'k path_comb =
    let
      val r = #ring ctx
      val addK = #add r
      val isZeroK = #isZero r
      val nz = List.filter (fn (_, c) => not (isZeroK c)) comb
      val sorted = ListSort.sort (fn ((p1, _), (p2, _)) => cmpPathDesc (p1, p2)) nz
      fun combine ([], acc) = List.rev acc
        | combine ((p, c) :: rest, []) = combine (rest, [(p, c)])
        | combine ((p, c) :: rest, (pp, pc) :: acc) =
            if pathEqual (p, pp) then
              let val s = addK (pc, c)
              in
                if isZeroK s then combine (rest, acc)
                else combine (rest, (pp, s) :: acc)
              end
            else combine (rest, (p, c) :: (pp, pc) :: acc)
    in
      combine (sorted, [])
    end

  fun scalePathComb (ctx : 'k RC.field_ctx, c : 'k, p : 'k path_comb) : 'k path_comb =
    let
      val r = #ring ctx
      val mulK = #mul r
      val isZeroK = #isZero r
    in
      if isZeroK c then []
      else List.mapPartial (fn (pt, a) =>
        let val v = mulK (c, a)
        in if isZeroK v then NONE else SOME (pt, v) end) p
    end

  fun monicPathComb (ctx : 'k RC.field_ctx, p : 'k path_comb) : 'k path_comb =
    case p of
      [] => []
    | (_, lc) :: _ => scalePathComb (ctx, #inv ctx lc, p)

  fun addPathComb (ctx : 'k RC.field_ctx, p : 'k path_comb, q : 'k path_comb) : 'k path_comb =
    let
      val r = #ring ctx
      val addK = #add r
      val isZeroK = #isZero r
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (xs as (p1, c1) :: t1, ys as (p2, c2) :: t2, acc) =
            case cmpPathDesc (p1, p2) of
              LESS => merge (t1, ys, (p1, c1) :: acc)
            | GREATER => merge (xs, t2, (p2, c2) :: acc)
            | EQUAL =>
                let val s = addK (c1, c2)
                in
                  if isZeroK s then merge (t1, t2, acc)
                  else merge (t1, t2, (p1, s) :: acc)
                end
    in
      merge (p, q, [])
    end

  fun subPathComb (ctx : 'k RC.field_ctx, p : 'k path_comb, q : 'k path_comb) : 'k path_comb =
    let val negK = #neg (#ring ctx)
    in addPathComb (ctx, p, List.map (fn (pt, c) => (pt, negK c)) q) end

  fun wrapPathComb (ctx : 'k RC.field_ctx, q : quiver, leftArrows : int list,
                    coeff : 'k, rightArrows : int list, comb : 'k path_comb) : 'k path_comb =
    let
      val r = #ring ctx
      val mulK = #mul r
      val isZeroK = #isZero r
      val arrowsVec = #arrows q
      val leftStartOpt =
        case leftArrows of
          [] => NONE
        | a :: _ => SOME (#source (Vector.sub (arrowsVec, a)))
      fun lastTarget ([], fallback) = fallback
        | lastTarget ([a], _) = #target (Vector.sub (arrowsVec, a))
        | lastTarget (_ :: rest, fb) = lastTarget (rest, fb)
    in
      if isZeroK coeff then []
      else
        List.mapPartial (fn (pt, c) =>
          let val v = mulK (coeff, c)
          in
            if isZeroK v then NONE
            else
              let
                val sv = Option.getOpt (leftStartOpt, #startVertex pt)
                val ev = lastTarget (rightArrows, #endVertex pt)
              in
                SOME ({startVertex = sv, endVertex = ev,
                       arrows = leftArrows @ #arrows pt @ rightArrows}, v)
              end
          end) comb
    end

  fun listMatchAt (xs : int vector, pat : int vector, pos : int) : bool =
    let
      val lp = Vector.length pat
      fun loop i =
        if i >= lp then true
        else Vector.sub (xs, pos + i) = Vector.sub (pat, i) andalso loop (i + 1)
    in
      pos >= 0 andalso pos + lp <= Vector.length xs andalso loop 0
    end

  fun findPathSub (w : path, pat : path) : (int list * int list) option =
    let
      val wa = Vector.fromList (#arrows w)
      val pa = Vector.fromList (#arrows pat)
      val lw = Vector.length wa
      val lp = Vector.length pa
      val limit = lw - lp
      fun loop pos =
        if pos > limit then NONE
        else if listMatchAt (wa, pa, pos) then
          SOME (List.tabulate (pos, fn i => Vector.sub (wa, i)),
                List.tabulate (lw - pos - lp, fn i => Vector.sub (wa, pos + lp + i)))
        else loop (pos + 1)
    in
      if lp = 0 then
        if #startVertex w = #startVertex pat andalso lw = 0 then SOME ([], []) else NONE
      else if lp > lw then NONE
      else loop 0
    end

  fun normalFormPath (ctx : 'k RC.field_ctx, q : quiver,
                      reducers : (path * 'k path_comb) list, p : 'k path_comb) : 'k path_comb =
    let
      val negK = #neg (#ring ctx)
      fun findRed (w, []) = NONE
        | findRed (w, (lm, g) :: rest) =
            (case findPathSub (w, lm) of
               SOME (l, r) => SOME (l, r, g)
             | NONE => findRed (w, rest))
      fun loop (cur, remRev) =
        case cur of
          [] => List.rev remRev
        | (w, c) :: tail =>
            (case findRed (w, reducers) of
               NONE => loop (tail, (w, c) :: remRev)
             | SOME (l, r, g) =>
                 let
                   val gTail = case g of [] => [] | _ :: gt => gt
                   val subP = wrapPathComb (ctx, q, l, negK c, r, gTail)
                 in
                   loop (addPathComb (ctx, tail, subP), remRev)
                 end)
    in
      loop (p, [])
    end

  fun pathGbComplete (bdg : budget, ctx : 'k RC.field_ctx, q : quiver, rels : 'k path_comb list)
      : 'k path_comb list =
    let
      val oneK = #one (#ring ctx)
      val maxDeg = #maxGbDegree bdg
      val maxPolys = #maxGbPolys bdg
      val maxOv = #maxGbOverlaps bdg
      val initPolys = List.mapPartial (fn p =>
        let val cp = canonicalPathComb (ctx, p)
        in if List.null cp then NONE else SOME (monicPathComb (ctx, cp)) end) rels

      fun pathPairs (id1 : int, u1 : path, id2 : int, u2 : path) =
        let
          val v1 = Vector.fromList (#arrows u1)
          val v2 = Vector.fromList (#arrows u2)
          val l1 = Vector.length v1
          val l2 = Vector.length v2
          val maxK = Int.min (l1, l2) - 1
          fun overlaps (k, acc) =
            if k > maxK then acc
            else
              let
                fun eqLoop i =
                  if i >= k then true
                  else Vector.sub (v1, l1 - k + i) = Vector.sub (v2, i) andalso eqLoop (i + 1)
              in
                if eqLoop 0 then
                  overlaps (k + 1, (l1 + l2 - k, id1, id2, 0, k) :: acc)
                else overlaps (k + 1, acc)
              end
          fun incs (pos, acc) =
            if pos > l1 - l2 then acc
            else if id1 = id2 andalso pos = 0 andalso l1 = l2 then incs (pos + 1, acc)
            else if listMatchAt (v1, v2, pos) then incs (pos + 1, (l1, id1, id2, 1, pos) :: acc)
            else incs (pos + 1, acc)
        in
          overlaps (1, []) @ (if l2 > 0 andalso l2 <= l1 then incs (0, []) else [])
        end

      fun buildPathSPoly (f1 : 'k path_comb, f2 : 'k path_comb, kind : int, k : int) : 'k path_comb =
        case (f1, f2) of
          ((u1, _) :: _, (u2, _) :: _) =>
            let
              val a1 = #arrows u1
              val a2 = #arrows u2
              val l1 = List.length a1
              val l2 = List.length a2
            in
              if kind = 0 then
                let
                  val a = List.take (a1, l1 - k)
                  val c = List.drop (a2, k)
                in
                  subPathComb (ctx,
                    wrapPathComb (ctx, q, [], oneK, c, f1),
                    wrapPathComb (ctx, q, a, oneK, [], f2))
                end
              else
                let
                  val a = List.take (a1, k)
                  val c = List.drop (a1, k + l2)
                in
                  subPathComb (ctx, f1, wrapPathComb (ctx, q, a, oneK, c, f2))
                end
            end
        | _ => []

      fun cmpPr ((d1, i1, j1, k1, o1), (d2, i2, j2, k2, o2)) =
        case Int.compare (d1, d2) of
          EQUAL =>
            (case Int.compare (k1, k2) of
               EQUAL =>
                 (case Int.compare (i1, i2) of
                    EQUAL =>
                      (case Int.compare (j1, j2) of
                         EQUAL => Int.compare (o1, o2)
                       | c => c)
                  | c => c)
             | c => c)
        | c => c

      fun addPoly (h : 'k path_comb, nextId : int, active : (path * 'k path_comb) IMap.map,
                   pairs : (int * int * int * int * int) list, pending : 'k path_comb list) =
        let
          val mh = monicPathComb (ctx, h)
          val uNew = #1 (List.hd mh)
          val degH = List.length (#arrows uNew)
          val () =
            if degH > maxDeg then
              E.raiseError (E.Budget, "BasicAlg.fromQuiverRelations",
                "path Groebner basis degree exceeded maxGbDegree (" ^ Int.toString maxDeg ^ ")")
            else ()
          val (kept, dropped) =
            IMap.foldli (fn (id, (uOld, gOld), (mAcc, dAcc)) =>
              case findPathSub (uOld, uNew) of
                SOME _ => (mAcc, gOld :: dAcc)
              | NONE => (IMap.insert (mAcc, id, (uOld, gOld)), dAcc)) (IMap.empty, []) active
          val active' = IMap.insert (kept, nextId, (uNew, mh))
          val () =
            if IMap.size active' > maxPolys then
              E.raiseError (E.Budget, "BasicAlg.fromQuiverRelations",
                "path Groebner basis size exceeded maxGbPolys")
            else ()
          val newPs =
            IMap.foldli (fn (oldId, (uOld, _), acc) =>
              if oldId = nextId then pathPairs (nextId, uNew, nextId, uNew) @ acc
              else pathPairs (nextId, uNew, oldId, uOld) @ pathPairs (oldId, uOld, nextId, uNew) @ acc)
              [] active'
          val pairs' = ListSort.merge cmpPr (pairs, ListSort.sort cmpPr newPs)
        in
          (nextId + 1, active', pairs', dropped @ pending)
        end

      fun loop (nextId, active, pairs, pending, ovCount) =
        case pending of
          p :: restP =>
            let val r = normalFormPath (ctx, q, IMap.values active, p)
            in
              if List.null r then loop (nextId, active, pairs, restP, ovCount)
              else
                let val (nid, act', prs', pend') = addPoly (r, nextId, active, pairs, restP)
                in loop (nid, act', prs', pend', ovCount) end
            end
        | [] =>
            (case pairs of
               [] =>
                 (* Tail-reduce active basis *)
                 let
                   val all = IMap.values active
                   fun redAll ([], acc) = List.rev acc
                     | redAll ((lm, g) :: rest, acc) =
                         let
                           val others = List.revAppend (acc, rest)
                           val r = normalFormPath (ctx, q, others, g)
                         in
                           if List.null r then redAll (rest, acc)
                           else
                             let val mr = monicPathComb (ctx, r)
                             in redAll (rest, (#1 (List.hd mr), mr) :: acc) end
                         end
                 in
                   List.map #2 (redAll (all, []))
                 end
             | (deg, id1, id2, kind, k) :: restPairs =>
                 (case (IMap.find (active, id1), IMap.find (active, id2)) of
                    (SOME (_, f1), SOME (_, f2)) =>
                      if deg > maxDeg then
                        E.raiseError (E.Budget, "BasicAlg.fromQuiverRelations",
                          "path overlap degree exceeded maxGbDegree")
                      else if ovCount >= maxOv then
                        E.raiseError (E.Budget, "BasicAlg.fromQuiverRelations",
                          "path overlaps exceeded maxGbOverlaps")
                      else
                        let
                          val s = buildPathSPoly (f1, f2, kind, k)
                          val r = normalFormPath (ctx, q, IMap.values active, s)
                        in
                          if List.null r then
                            loop (nextId, active, restPairs, [], ovCount + 1)
                          else
                            let val (nid, act', prs', pend') = addPoly (r, nextId, active, restPairs, [])
                            in loop (nid, act', prs', pend', ovCount + 1) end
                        end
                  | _ => loop (nextId, active, restPairs, [], ovCount)))
    in
      loop (0, IMap.empty, [], initPolys, 0)
    end

  (* ---- Shared builder for `mulTables` from `proj_block` path expressions ---- *)

  fun evalPathOnProj (ctx : 'k RC.field_ctx, blk : 'k proj_block,
                      startV : int, arrows : int list) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val d = #dim blk
      val eMat = Vector.sub (#idempotentMats blk, startV)
      val aMats = #arrowMats blk
    in
      List.foldl (fn (aid, acc) =>
        matMulSafe (ctx, acc, Vector.sub (aMats, aid), d)) eMat arrows
    end

  fun buildMulTablesFromProjs (ctx : 'k RC.field_ctx, projs : 'k proj_block vector)
      : 'k MatCtx.mat vector =
    let
      val r = #ring ctx
      val numP = Vector.length projs
      val allBasisSpec =
        let
          fun loopP (s, acc) =
            if s >= numP then List.rev acc
            else
              let
                val blk = Vector.sub (projs, s)
                val exprs = #pathExprs blk
                val dS = #dim blk
                fun loopL (l, a2) =
                  if l >= dS then a2
                  else loopL (l + 1, (s, Vector.sub (exprs, l)) :: a2)
              in
                loopP (s + 1, loopL (0, acc))
              end
        in
          Vector.fromList (loopP (0, []))
        end
    in
      Vector.map (fn (startV, expr) =>
        let
          val blocks =
            List.tabulate (numP, fn i =>
              let
                val blk = Vector.sub (projs, i)
                val dI = #dim blk
                val matI =
                  List.foldl (fn ((arrows, coeff), acc) =>
                    MatCtx.add r (acc, matScale (ctx, coeff, evalPathOnProj (ctx, blk, startV, arrows))))
                    (matZero (ctx, dI, dI)) expr
              in
                (matI, dI)
              end)
        in
          matDirectSumSafe (ctx, blocks)
        end) allBasisSpec
    end

  fun computeOffsets (projs : 'k proj_block vector) : int vector * int =
    let
      val numP = Vector.length projs
      fun go (i, cur, revAcc) =
        if i >= numP then (Vector.fromList (List.rev revAcc), cur)
        else go (i + 1, cur + #dim (Vector.sub (projs, i)), cur :: revAcc)
    in
      go (0, 0, [])
    end

  (* ---- Constructors ---- *)

  fun fromQuiverRelations (bdg : budget)
      (ctx : 'k RC.field_ctx, q : quiver, rels : 'k path_comb list) : 'k t =
    let
      val () = validateQuiver ("BasicAlg.fromQuiverRelations", q)
      val r = #numVertices q
      val arrows = #arrows q
      val m = Vector.length arrows
      val ring = #ring ctx
      val oneK = #one ring
      val zeroK = #zero ring
      (* Validate relations and admissibility (every nonzero term has path length >= 2) *)
      val cleanRels =
        List.mapPartial (fn comb =>
          let
            val () = List.app (fn (pt, _) => validatePath ("BasicAlg.fromQuiverRelations", q, pt)) comb
            val () =
              case comb of
                [] => ()
              | (p0, _) :: rest =>
                  List.app (fn (pt, _) =>
                    if #startVertex pt <> #startVertex p0 orelse #endVertex pt <> #endVertex p0 then
                      E.raiseError (E.Domain, "BasicAlg.fromQuiverRelations",
                        "terms in a quiver relation must share startVertex and endVertex")
                    else ()) rest
            val canon = canonicalPathComb (ctx, comb)
            val () =
              List.app (fn (pt, _) =>
                if List.length (#arrows pt) < 2 then
                  E.raiseError (E.Domain, "BasicAlg.fromQuiverRelations",
                    "non-admissible relation: path length must be >= 2")
                else ()) canon
          in
            if List.null canon then NONE else SOME canon
          end) rels
      val gb = pathGbComplete (bdg, ctx, q, cleanRels)
      val reducers = List.map (fn g => (#1 (List.hd g), g)) gb
      val forbid = List.map (fn (lm, _) => Vector.fromList (#arrows lm)) reducers

      fun endsWithForbid (arrs : int list) : bool =
        let
          val va = Vector.fromList arrs
          val lw = Vector.length va
        in
          List.exists (fn f =>
            let val lf = Vector.length f
            in lf <= lw andalso listMatchAt (va, f, lw - lf) end) forbid
        end

      (* Prefix DFA over states `(currentVertex, properPrefixArrows)` for finiteness check *)
      val prefSet =
        List.foldl (fn (f, acc) =>
          let
            val lf = Vector.length f
            fun addP (len, mp) =
              if len >= lf then mp
              else
                let
                  val subA = List.tabulate (len, fn i => Vector.sub (f, i))
                  val lastV = #target (Vector.sub (arrows, Vector.sub (f, len - 1)))
                in
                  addP (len + 1, PMap.insert (mp, (lastV, subA), ()))
                end
          in
            addP (1, acc)
          end)
          (List.foldl (fn (v, mp) => PMap.insert (mp, (v, []), ())) PMap.empty (List.tabulate (r, fn v => v)))
          forbid

      fun longestPrefState (endV : int, arrs : int list) : int * int list =
        let
          fun go xs =
            if PMap.member (prefSet, (endV, xs)) then (endV, xs)
            else
              case xs of
                [] => (endV, [])
              | _ :: tail => go tail
        in
          go arrs
        end

      val outArrows =
        Vector.tabulate (r, fn v =>
          Vector.foldri (fn (aid, a, acc) => if #source a = v then aid :: acc else acc) [] arrows)

      (* BFS reachable DFA states from all `(v, [])` and check DAG via Kahn *)
      val (numDfaStates, dfaEdges) =
        let
          val initStates = List.tabulate (r, fn v => (v, []))
          val initMap = List.foldl (fn (st as (v, _), mp) => PMap.insert (mp, st, v)) PMap.empty initStates
          fun bfs ([], sMap, edgesRev) = (PMap.size sMap, Vector.fromList (List.rev edgesRev))
            | bfs ((curV, pref) :: rest, sMap, edgesRev) =
                let
                  val outs = Vector.sub (outArrows, curV)
                  val (qAdd, sMap', nexts) =
                    List.foldl (fn (aid, (qa, sm, nx)) =>
                      let
                        val a = Vector.sub (arrows, aid)
                        val ext = pref @ [aid]
                      in
                        if endsWithForbid ext then (qa, sm, nx)
                        else
                          let val tgt = longestPrefState (#target a, ext)
                          in
                            case PMap.find (sm, tgt) of
                              SOME tid => (qa, sm, tid :: nx)
                            | NONE =>
                                let val tid = PMap.size sm
                                in (qa @ [tgt], PMap.insert (sm, tgt, tid), tid :: nx) end
                          end
                      end) ([], sMap, []) outs
                in
                  bfs (rest @ qAdd, sMap', nexts :: edgesRev)
                end
        in
          bfs (initStates, initMap, [])
        end

      val isFinite =
        let
          val indeg0 =
            Vector.foldl (fn (nx, mp) =>
              List.foldl (fn (t, m2) =>
                IMap.insert (m2, t, Option.getOpt (IMap.find (m2, t), 0) + 1)) mp nx) IMap.empty dfaEdges
          fun getIn (mp, s) = Option.getOpt (IMap.find (mp, s), 0)
          val zeros = List.filter (fn s => getIn (indeg0, s) = 0) (List.tabulate (numDfaStates, fn i => i))
          fun kahn ([], _, vis) = vis = numDfaStates
            | kahn (s :: rest, im, vis) =
                let
                  val (im', rest') =
                    List.foldl (fn (t, (m2, qAcc)) =>
                      let val d = getIn (m2, t) - 1
                      in (IMap.insert (m2, t, d), if d = 0 then t :: qAcc else qAcc) end)
                      (im, rest) (Vector.sub (dfaEdges, s))
                in
                  kahn (rest', im', vis + 1)
                end
        in
          kahn (zeros, indeg0, 0)
        end

      val () =
        if not isFinite then
          E.raiseError (E.Domain, "BasicAlg.fromQuiverRelations",
            "quiver algebra quotient is infinite-dimensional")
        else ()

      (* Enumerate normal paths starting at each vertex `v` *)
      val maxDim = #maxAlgDim bdg
      fun enumPathsFrom (v : int, runningTotal : int) : path vector * int =
        let
          val p0 : path = {startVertex = v, endVertex = v, arrows = []}
          fun bfs ([], accRev, cnt) =
                let val sorted = ListSort.sort cmpPathDegLex (List.rev accRev)
                in (Vector.fromList sorted, cnt) end
            | bfs (cur :: rest, accRev, cnt) =
                let
                  val outs = Vector.sub (outArrows, #endVertex cur)
                  val (qAdd, acc', cnt') =
                    List.foldl (fn (aid, (qa, ac, c)) =>
                      let
                        val a = Vector.sub (arrows, aid)
                        val ext = #arrows cur @ [aid]
                      in
                        if endsWithForbid ext then (qa, ac, c)
                        else if c >= maxDim then
                          E.raiseError (E.Budget, "BasicAlg.fromQuiverRelations",
                            "basic algebra dimension exceeds maxAlgDim (" ^ Int.toString maxDim ^ ")")
                        else
                          let val np = {startVertex = v, endVertex = #target a, arrows = ext}
                          in (qa @ [np], np :: ac, c + 1) end
                      end) ([], accRev, cnt) outs
                in
                  bfs (rest @ qAdd, acc', cnt')
                end
        in
          if runningTotal >= maxDim then
            E.raiseError (E.Budget, "BasicAlg.fromQuiverRelations", "basic algebra dimension exceeds maxAlgDim")
          else bfs ([p0], [p0], runningTotal + 1)
        end

      val (projPathsList, totalDim) =
        let
          fun loop (v, tot, revAcc) =
            if v >= r then (List.rev revAcc, tot)
            else
              let val (ps, tot') = enumPathsFrom (v, tot)
              in loop (v + 1, tot', ps :: revAcc) end
        in
          loop (0, 0, [])
        end
      val projPathsVec = Vector.fromList projPathsList

      val projectives =
        Vector.tabulate (r, fn v =>
          let
            val ps = Vector.sub (projPathsVec, v)
            val dV = Vector.length ps
            val idxMap =
              Vector.foldli (fn (i, pt, mp) =>
                PMap.insert (mp, (#startVertex pt, #arrows pt), i)) PMap.empty ps
            val idemMats =
              Vector.tabulate (r, fn j =>
                Vector.tabulate (dV, fn i =>
                  let val ok = #endVertex (Vector.sub (ps, i)) = j
                  in Vector.tabulate (dV, fn k => if ok andalso i = k then oneK else zeroK) end))
            val arrowMats =
              Vector.tabulate (m, fn aid =>
                let val a = Vector.sub (arrows, aid)
                in
                  Vector.tabulate (dV, fn i =>
                    let val pt = Vector.sub (ps, i)
                    in
                      if #endVertex pt <> #source a then vecZero (ctx, dV)
                      else
                        let
                          val ext : path = {
                            startVertex = #startVertex pt,
                            endVertex = #target a,
                            arrows = #arrows pt @ [aid]
                          }
                          val nf = normalFormPath (ctx, q, reducers, [(ext, oneK)])
                          val cMap =
                            List.foldl (fn ((rp, c), mp) =>
                              case PMap.find (idxMap, (#startVertex rp, #arrows rp)) of
                                SOME idx => IMap.insert (mp, idx, c)
                              | NONE => mp) IMap.empty nf
                        in
                          Vector.tabulate (dV, fn k => Option.getOpt (IMap.find (cMap, k), zeroK))
                        end
                    end)
                end)
            val pathExprs = Vector.map (fn pt => [(#arrows pt, oneK)]) ps
          in
            {
              vertex = v,
              dim = dV,
              genVec = vecBasis (ctx, dV, 0),
              idempotentMats = idemMats,
              arrowMats = arrowMats,
              pathExprs = pathExprs
            }
          end)

      val (offsets, _) = computeOffsets projectives
      val mulTables = buildMulTablesFromProjs (ctx, projectives)
    in
      {
        ctx = ctx,
        quiver = q,
        projectives = projectives,
        dim = totalDim,
        offsets = offsets,
        mulTables = mulTables
      }
    end

  (* Spin a cyclic projective module `P_v` from generator `genVec` to express every basis vector
     as a linear combination of paths starting at `v`. *)
  fun spinPathExprs (ctx : 'k RC.field_ctx, d : int, genVec : 'k vector,
                     arrowMats : 'k MatCtx.mat vector) : (int list * 'k) list vector =
    let
      val r = #ring ctx
      val m = Vector.length arrowMats
      val oneK = #one r
      val zeroK = #zero r
      val mulK = #mul r
      val addK = #add r
      val negK = #neg r
      val isZeroK = #isZero r
      val invK = #inv ctx
      (* Maintain echelon basis of vectors in K^d paired with their path expressions *)
      fun combineExpr (e1 : (int list * 'k) list, scale2 : 'k, e2 : (int list * 'k) list) =
        let
          val mp1 =
            List.foldl (fn ((arrs, c), mp) =>
              PMap.insert (mp, (0, arrs), c)) PMap.empty e1
          val mp2 =
            List.foldl (fn ((arrs, c), mp) =>
              let
                val sc = mulK (scale2, c)
                val prev = Option.getOpt (PMap.find (mp, (0, arrs)), zeroK)
                val s = addK (prev, sc)
              in
                if isZeroK s then PMap.remove (mp, (0, arrs))
                else PMap.insert (mp, (0, arrs), s)
              end) mp1 e2
        in
          List.map (fn ((_, arrs), c) => (arrs, c)) (PMap.toList mp2)
        end
      fun firstNz (v : 'k vector) : int option =
        let
          fun go i =
            if i >= d then NONE
            else if isZeroK (Vector.sub (v, i)) then go (i + 1)
            else SOME i
        in
          go 0
        end
      (* Insert `(v, expr)` maintaining strict RREF invariant (zero at every existing pivot column) *)
      fun insertPivot (pivs : ('k vector * (int list * 'k) list) IMap.map,
                       v : 'k vector, expr : (int list * 'k) list)
          : ('k vector * (int list * 'k) list) IMap.map * bool =
        let
          val (redV, redE) =
            IMap.foldli (fn (pCol, (pv, pe), (cv, ce)) =>
              let val c = Vector.sub (cv, pCol)
              in
                if isZeroK c then (cv, ce)
                else
                  let val f = negK c
                  in (vecAdd (ctx, cv, vecScale (ctx, f, pv)),
                      combineExpr (ce, f, pe)) end
              end) (v, expr) pivs
        in
          case firstNz redV of
            NONE => (pivs, false)
          | SOME p =>
              let
                val invLead = invK (Vector.sub (redV, p))
                val normV = vecScale (ctx, invLead, redV)
                val normE = List.map (fn (arrs, c) => (arrs, mulK (invLead, c))) redE
                val pivsBack =
                  IMap.map (fn (ov, oe) =>
                    let val ovp = Vector.sub (ov, p)
                    in
                      if isZeroK ovp then (ov, oe)
                      else
                        let val f = negK ovp
                        in (vecAdd (ctx, ov, vecScale (ctx, f, normV)),
                            combineExpr (oe, f, normE)) end
                    end) pivs
              in
                (IMap.insert (pivsBack, p, (normV, normE)), true)
              end
        end
      val (pivs0, _) = insertPivot (IMap.empty, genVec, [([], oneK)])
      fun bfs ([], pivs) = pivs
        | bfs ((v, pathArrs) :: queue, pivs) =
            if IMap.size pivs >= d then pivs
            else
              let
                fun tryArrows (aid, qAcc, pAcc) =
                  if aid >= m then (qAcc, pAcc)
                  else
                    let
                      val nv = vecMatMul (ctx, v, Vector.sub (arrowMats, aid))
                    in
                      if vecIsZero (ctx, nv) then tryArrows (aid + 1, qAcc, pAcc)
                      else
                        let
                          val nPath = pathArrs @ [aid]
                          val (pAcc', added) = insertPivot (pAcc, nv, [(nPath, oneK)])
                        in
                          if added then tryArrows (aid + 1, (nv, nPath) :: qAcc, pAcc')
                          else tryArrows (aid + 1, qAcc, pAcc')
                        end
                    end
                val (addedQ, pivs') = tryArrows (0, [], pivs)
              in
                bfs (queue @ List.rev addedQ, pivs')
              end
      val finalPivs = bfs ([(genVec, [])], pivs0)
      val () =
        if IMap.size finalPivs <> d then
          E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions",
            "projective block is not cyclic under arrow actions")
        else ()
    in
      Vector.tabulate (d, fn i => #2 (IMap.lookup (finalPivs, i)))
    end

  fun fromProjectiveActions (ctx : 'k RC.field_ctx, numProj : int,
                             actionMats : 'k MatCtx.mat vector vector) : 'k t =
    let
      val r = #ring ctx
      val () =
        if numProj < 1 orelse Vector.length actionMats <> numProj then
          E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions", "invalid numProj or actionMats length")
        else ()
      val numGens = Vector.length (Vector.sub (actionMats, 0))
      val () =
        if numGens < numProj then
          E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions",
            "each projective must carry at least numProj idempotent matrices")
        else ()
      val m = numGens - numProj
      (* Validate dimensions and orthogonal idempotent conditions *)
      val projDims =
        Vector.tabulate (numProj, fn i =>
          let
            val mats = Vector.sub (actionMats, i)
            val () =
              if Vector.length mats <> numGens then
                E.raiseError (E.DimensionMismatch, "BasicAlg.fromProjectiveActions",
                  "all projectives must have the same number of generator matrices")
              else ()
            val dI = Vector.length (Vector.sub (mats, 0))
            val () =
              if dI < 1 then
                E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions", "projective dimension must be >= 1")
              else
                Vector.app (fn mat =>
                  if Vector.length mat <> dI orelse
                     not (Vector.all (fn row => Vector.length row = dI) mat) then
                    E.raiseError (E.DimensionMismatch, "BasicAlg.fromProjectiveActions",
                      "non-square or mismatched matrix in projective block")
                  else ()) mats
            (* Check idempotents sum to I and are mutually orthogonal *)
            val sumIdem =
              let
                fun go (j, acc) =
                  if j >= numProj then acc
                  else go (j + 1, MatCtx.add r (acc, Vector.sub (mats, j)))
              in
                go (0, matZero (ctx, dI, dI))
              end
            val () =
              if not (matEqual (ctx, sumIdem, matId (ctx, dI))) then
                E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions", "idempotent matrices do not sum to identity")
              else ()
            val () =
              let
                fun chkA a =
                  if a >= numProj then ()
                  else
                    let
                      val ea = Vector.sub (mats, a)
                      fun chkB b =
                        if b >= numProj then ()
                        else
                          let
                            val eb = Vector.sub (mats, b)
                            val prod = MatCtx.mul r (ea, eb)
                            val expect = if a = b then ea else matZero (ctx, dI, dI)
                          in
                            if matEqual (ctx, prod, expect) then chkB (b + 1)
                            else E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions",
                              "idempotent matrices are not orthogonal idempotents")
                          end
                    in
                      chkB 0; chkA (a + 1)
                    end
              in
                chkA 0
              end
          in
            dI
          end)
      (* Determine source and target vertices of each arrow generator `k = 0..m-1` *)
      val arrowInfos =
        Vector.tabulate (m, fn k =>
          let
            val gIdx = numProj + k
            fun findSrcTgt (s, t) =
              if s >= numProj then (0, 0)
              else if t >= numProj then findSrcTgt (s + 1, 0)
              else
                let
                  val matchesAll =
                    let
                      fun chkP p =
                        if p >= numProj then true
                        else
                          let
                            val mats = Vector.sub (actionMats, p)
                            val es = Vector.sub (mats, s)
                            val et = Vector.sub (mats, t)
                            val ak = Vector.sub (mats, gIdx)
                          in
                            matEqual (ctx, MatCtx.mul r (MatCtx.mul r (es, ak), et), ak)
                            andalso chkP (p + 1)
                          end
                    in
                      chkP 0
                    end
                  val someNonZero =
                    let
                      fun chkP p =
                        if p >= numProj then false
                        else
                          let
                            val mats = Vector.sub (actionMats, p)
                            val ak = Vector.sub (mats, gIdx)
                            val dP = Vector.sub (projDims, p)
                          in
                            not (matEqual (ctx, ak, matZero (ctx, dP, dP))) orelse chkP (p + 1)
                          end
                    in
                      chkP 0
                    end
                in
                  if matchesAll andalso someNonZero then (s, t)
                  else findSrcTgt (s, t + 1)
                end
            val (s, t) = findSrcTgt (0, 0)
          in
            {id = k, source = s, target = t, name = "a" ^ Int.toString k}
          end)
      val q : quiver = {numVertices = numProj, arrows = arrowInfos}
      val projectives =
        Vector.tabulate (numProj, fn i =>
          let
            val dI = Vector.sub (projDims, i)
            val mats = Vector.sub (actionMats, i)
            val idems = Vector.tabulate (numProj, fn j => Vector.sub (mats, j))
            val arrows = Vector.tabulate (m, fn k => Vector.sub (mats, numProj + k))
            (* Find top generator of P_i in `im(e_i) \ rad(P_i)` (preferring basis vector 0 if valid) *)
            val radMat = vstackMats (ctx, Vector.foldr op:: [] arrows, dI)
            val radVs = VecSpace.fromGenerators (ctx, dI, Vector.foldr op:: [] (imageSafe (ctx, radMat, Vector.length radMat, dI)))
            val eiMat = Vector.sub (idems, i)
            val e0 = vecBasis (ctx, dI, 0)
            val genVec =
              if vecEqual (ctx, vecMatMul (ctx, e0, eiMat), e0) andalso not (VecSpace.member (radVs, e0)) then e0
              else
                let
                  val eiRows = Vector.foldr op:: [] (imageSafe (ctx, eiMat, dI, dI))
                in
                  case List.find (fn v => not (VecSpace.member (radVs, v))) eiRows of
                    SOME v => v
                  | NONE => E.raiseError (E.Domain, "BasicAlg.fromProjectiveActions",
                              "projective block has no generator outside radical")
                end
            val pathExprs = spinPathExprs (ctx, dI, genVec, arrows)
          in
            {
              vertex = i,
              dim = dI,
              genVec = genVec,
              idempotentMats = idems,
              arrowMats = arrows,
              pathExprs = pathExprs
            }
          end)
      val (offsets, totalDim) = computeOffsets projectives
      val mulTables = buildMulTablesFromProjs (ctx, projectives)
    in
      {
        ctx = ctx,
        quiver = q,
        projectives = projectives,
        dim = totalDim,
        offsets = offsets,
        mulTables = mulTables
      }
    end

  fun isPowerOfPrime (n : int, p : IntInf.int) : bool =
    let
      val zeroI = IntInf.fromInt 0
      val oneI = IntInf.fromInt 1
      fun go x =
        if x = oneI then true
        else if IntInf.rem (x, p) <> zeroI then false
        else go (IntInf.quot (x, p))
    in
      n >= 1 andalso go (IntInf.fromInt n)
    end

  fun fromPGroupAlgebra (bdg : budget)
      (ffCtx : 'k RC.finite_field_ctx, gCtx : 'g RC.group_ctx, gens : 'g list) : 'k t =
    let
      val ctx = #field ffCtx
      val r = #ring ctx
      val oneK = #one r
      val zeroK = #zero r
      val negOneK = #neg r oneK
      val addK = #add r
      val p = #prime ffCtx
      val maxOrd = Int.min (#maxGroupOrder bdg, #maxAlgDim bdg)
      val eqG = #equal gCtx
      val mulG = #mul gCtx
      val invG = #inv gCtx
      val idG = #identity gCtx
      val allGens = gens @ List.map invG gens
      (* BFS enumerate subgroup P = <gens> with idG at index 0 *)
      fun memG (x, xs) = List.exists (fn y => eqG (x, y)) xs
      fun bfs ([], elemsRev, cnt) = List.rev elemsRev
        | bfs (cur :: queue, elemsRev, cnt) =
            let
              fun step ([], qAcc, eAcc, c) = (qAcc, eAcc, c)
                | step (g :: gs, qAcc, eAcc, c) =
                    let val ng = mulG (cur, g)
                    in
                      if memG (ng, eAcc) then step (gs, qAcc, eAcc, c)
                      else if c >= maxOrd then
                        E.raiseError (E.Budget, "BasicAlg.fromPGroupAlgebra",
                          "p-group order exceeds budget (" ^ Int.toString maxOrd ^ ")")
                      else step (gs, ng :: qAcc, ng :: eAcc, c + 1)
                    end
              val (qAdd, elems', cnt') = step (allGens, [], elemsRev, cnt)
            in
              bfs (queue @ List.rev qAdd, elems', cnt')
            end
      val elems = Vector.fromList (bfs ([idG], [idG], 1))
      val n = Vector.length elems
      val () =
        if not (isPowerOfPrime (n, p)) then
          E.raiseError (E.Domain, "BasicAlg.fromPGroupAlgebra",
            "group of order " ^ Int.toString n ^ " is not a " ^ IntInf.toString p ^ "-group")
        else ()
      fun idxOf (g : 'g) : int =
        let
          fun go i = if eqG (Vector.sub (elems, i), g) then i else go (i + 1)
        in
          go 0
        end
      (* Radical-aligned basis: b_0 = 1, b_i = g_i - 1 for i = 1..n-1.
         b_0 * b_j = b_j; b_i * b_0 = b_i;
         b_i * b_j = (g_i*g_j - 1) - (g_i - 1) - (g_j - 1). *)
      val mulTables =
        Vector.tabulate (n, fn j =>
          if j = 0 then matId (ctx, n)
          else
            let val gj = Vector.sub (elems, j)
            in
              Vector.tabulate (n, fn i =>
                if i = 0 then vecBasis (ctx, n, j)
                else
                  let
                    val gi = Vector.sub (elems, i)
                    val k = idxOf (mulG (gi, gj))
                    val mp0 = if k = 0 then IMap.empty else IMap.singleton (k, oneK)
                    fun addM (mp, idx, c) =
                      let val prev = Option.getOpt (IMap.find (mp, idx), zeroK)
                      in IMap.insert (mp, idx, addK (prev, c)) end
                    val mp1 = addM (addM (mp0, i, negOneK), j, negOneK)
                  in
                    Vector.tabulate (n, fn t => Option.getOpt (IMap.find (mp1, t), zeroK))
                  end)
            end)
      (* Compute J^2 = span {b_i * b_j : 1 <= i, j < n} *)
      val j2Prods =
        let
          fun loopI (i, acc) =
            if i >= n then acc
            else
              let
                fun loopJ (j, a2) =
                  if j >= n then a2
                  else loopJ (j + 1, Vector.sub (Vector.sub (mulTables, j), i) :: a2)
              in
                loopI (i + 1, loopJ (1, acc))
              end
        in
          loopI (1, [])
        end
      val j2Vs = VecSpace.fromGenerators (ctx, n, j2Prods)
      (* Select minimal arrow generators forming a basis of J / J^2, preferring `gens` *)
      val prefIndices =
        let
          val gIdxs = List.mapPartial (fn g =>
            let val idx = idxOf g in if idx = 0 then NONE else SOME idx end) gens
          val restIdxs = List.tabulate (n - 1, fn i => i + 1)
        in
          gIdxs @ restIdxs
        end
      val arrowIndices =
        let
          fun pick ([], _, accRev) = List.rev accRev
            | pick (idx :: rest, curVs, accRev) =
                let val b = vecBasis (ctx, n, idx)
                in
                  if VecSpace.member (curVs, b) then pick (rest, curVs, accRev)
                  else
                    let val nextVs = VecSpace.sum (curVs, VecSpace.fromGenerators (ctx, n, [b]))
                    in pick (rest, nextVs, idx :: accRev) end
                end
        in
          Vector.fromList (pick (prefIndices, j2Vs, []))
        end
      val m = Vector.length arrowIndices
      val arrowMats = Vector.map (fn idx => Vector.sub (mulTables, idx)) arrowIndices
      val q : quiver = {
        numVertices = 1,
        arrows = Vector.tabulate (m, fn k =>
          {id = k, source = 0, target = 0, name = "a" ^ Int.toString k})
      }
      val genVec = vecBasis (ctx, n, 0)
      val pathExprs = spinPathExprs (ctx, n, genVec, arrowMats)
      val proj0 : 'k proj_block = {
        vertex = 0,
        dim = n,
        genVec = genVec,
        idempotentMats = Vector.fromList [matId (ctx, n)],
        arrowMats = arrowMats,
        pathExprs = pathExprs
      }
    in
      {
        ctx = ctx,
        quiver = q,
        projectives = Vector.fromList [proj0],
        dim = n,
        offsets = Vector.fromList [0],
        mulTables = mulTables
      }
    end

  (* ---- Inspection, Cartan matrix, Loewy length, and opposite algebra ---- *)

  fun field (alg : 'k t) : 'k RC.field_ctx = #ctx alg
  fun quiverOf (alg : 'k t) : quiver = #quiver alg
  fun numProjectives (alg : 'k t) : int = Vector.length (#projectives alg)
  fun dim (alg : 'k t) : int = #dim alg
  fun projectiveDims (alg : 'k t) : int vector = Vector.map #dim (#projectives alg)

  fun cartanMatrix (alg : 'k t) : IntMat.t =
    let
      val r = numProjectives alg
      val ctx = #ctx alg
      val projs = #projectives alg
    in
      IntMat.tabulate (r, r, fn (i, j) =>
        let
          val blk = Vector.sub (projs, i)
          val ej = Vector.sub (#idempotentMats blk, j)
        in
          IntInf.fromInt (MatCtx.rank ctx ej)
        end)
    end

  fun toMulTables (alg : 'k t) : 'k MatCtx.mat vector = #mulTables alg

  fun blockArrowMat (alg : 'k t, aid : int) : 'k MatCtx.mat =
    let
      val ctx = #ctx alg
      val projs = #projectives alg
      val blocks = Vector.foldr (fn (blk, acc) => (Vector.sub (#arrowMats blk, aid), #dim blk) :: acc) [] projs
    in
      matDirectSumSafe (ctx, blocks)
    end

  fun loewyLength (alg : 'k t) : int =
    let
      val ctx = #ctx alg
      val d = #dim alg
      val m = Vector.length (#arrows (#quiver alg))
      val fullArrows = Vector.tabulate (m, fn aid => blockArrowMat (alg, aid))
      fun step (curBasis : 'k MatCtx.mat, k : int) : int =
        let
          val rows = Vector.length curBasis
        in
          if rows = 0 then k
          else if m = 0 then k + 1
          else
            let
              val nextMats =
                List.tabulate (m, fn aid =>
                  matMulSafe (ctx, curBasis, Vector.sub (fullArrows, aid), d))
              val stacked = vstackMats (ctx, nextMats, d)
              val nextBasis = imageSafe (ctx, stacked, Vector.length stacked, d)
            in
              step (nextBasis, k + 1)
            end
        end
    in
      if d = 0 then 0
      else step (matId (ctx, d), 0)
    end

  fun leftMulMatOf (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector, x : 'k vector) : 'k MatCtx.mat =
    let
      val d = Vector.length tables
      val r = #ring ctx
      val addK = #add r
      val mulK = #mul r
      val zeroK = #zero r
      val isZeroK = #isZero r
      val nzX = Vector.foldli (fn (i, c, acc) => if isZeroK c then acc else (i, c) :: acc) [] x
    in
      (* Row `j` of `L_x` is `x * e_j = sum_i x_i * (e_i * e_j) = sum_i x_i * row_i(R_j)` *)
      Vector.tabulate (d, fn j =>
        let val rj = Vector.sub (tables, j)
        in
          Vector.tabulate (d, fn k =>
            List.foldl (fn ((i, xi), acc) =>
              addK (acc, mulK (xi, Vector.sub (Vector.sub (rj, i), k)))) zeroK nzX)
        end)
    end

  fun opposite (alg : 'k t) : 'k t =
    let
      val ctx = #ctx alg
      val ring = #ring ctx
      val q = #quiver alg
      val r = #numVertices q
      val arrows = #arrows q
      val m = Vector.length arrows
      val d = #dim alg
      val tables = #mulTables alg
      val projs = #projectives alg
      val offsets = #offsets alg

      (* Locate the full-algebra coordinate vector of each primitive idempotent e_i and each arrow a_k *)
      val idemVecs =
        Vector.tabulate (r, fn i =>
          let
            val blk = Vector.sub (projs, i)
            val off = Vector.sub (offsets, i)
            val gv = #genVec blk
          in
            Vector.tabulate (d, fn idx =>
              if idx >= off andalso idx < off + #dim blk then Vector.sub (gv, idx - off)
              else #zero ring)
          end)
      val arrowVecs =
        Vector.tabulate (m, fn aid =>
          let
            val s = #source (Vector.sub (arrows, aid))
            val blk = Vector.sub (projs, s)
            val off = Vector.sub (offsets, s)
            val img = vecMatMul (ctx, #genVec blk, Vector.sub (#arrowMats blk, aid))
          in
            Vector.tabulate (d, fn idx =>
              if idx >= off andalso idx < off + #dim blk then Vector.sub (img, idx - off)
              else #zero ring)
          end)
      (* Left-multiplication matrices in A = right-multiplication matrices in A^op *)
      val lIdems = Vector.map (fn v => leftMulMatOf (ctx, tables, v)) idemVecs
      val lArrows = Vector.map (fn v => leftMulMatOf (ctx, tables, v)) arrowVecs

      (* Reversed quiver Q^op *)
      val qOp : quiver = {
        numVertices = r,
        arrows = Vector.map (fn a =>
          {id = #id a, source = #target a, target = #source a, name = #name a ^ "_op"}) arrows
      }

      (* Projective P_j^op = A * e_j = im(R_{e_j}) *)
      fun restrictMat (vs : 'k VecSpace.t, mat : 'k MatCtx.mat) : 'k MatCtx.mat =
        let
          val b = VecSpace.basis vs
          val k = Vector.length b
        in
          Vector.tabulate (k, fn row => VecSpace.coordinates (vs, vecMatMul (ctx, Vector.sub (b, row), mat)))
        end

      val opProjs =
        Vector.tabulate (r, fn j =>
          let
            val ejVec = Vector.sub (idemVecs, j)
            (* Right-mul matrix of e_j in A *)
            val rEj =
              let
                val isZeroK = #isZero ring
                fun go (k, acc) =
                  if k >= d then acc
                  else
                    let val c = Vector.sub (ejVec, k)
                    in
                      if isZeroK c then go (k + 1, acc)
                      else go (k + 1, MatCtx.add ring (acc, matScale (ctx, c, Vector.sub (tables, k))))
                    end
              in
                go (0, matZero (ctx, d, d))
              end
            val imgMat = imageSafe (ctx, rEj, d, d)
            val imgVs = VecSpace.fromGenerators (ctx, d, Vector.foldr op:: [] imgMat)
            (* Put ejVec FIRST as basis vector 0 of P_j^op *)
            val restRows =
              let
                val vs0 = VecSpace.fromGenerators (ctx, d, [ejVec])
                val comp = VecSpace.complement (imgVs, vs0)
              in
                ejVec :: Vector.foldr op:: [] (VecSpace.basis comp)
              end
            val pjVs = VecSpace.withBasis (ctx, d, restRows)
            val dJ = VecSpace.dimension pjVs
            val opIdems = Vector.map (fn lm => restrictMat (pjVs, lm)) lIdems
            val opArrows = Vector.map (fn lm => restrictMat (pjVs, lm)) lArrows
            val gv = vecBasis (ctx, dJ, 0)
            val pExprs = spinPathExprs (ctx, dJ, gv, opArrows)
          in
            {
              vertex = j,
              dim = dJ,
              genVec = gv,
              idempotentMats = opIdems,
              arrowMats = opArrows,
              pathExprs = pExprs
            }
          end)
      val (opOffsets, opDim) = computeOffsets opProjs
      val opTables = buildMulTablesFromProjs (ctx, opProjs)
    in
      {
        ctx = ctx,
        quiver = qOp,
        projectives = opProjs,
        dim = opDim,
        offsets = opOffsets,
        mulTables = opTables
      }
    end

  (* ---- Modules: simple, projective, injective, radical, socle, top, cover, syzygy, Hom ---- *)

  fun makeModRep (ctx : 'k RC.field_ctx, d : int,
                  idems : 'k MatCtx.mat vector, arrows : 'k MatCtx.mat vector) : 'k mod_rep =
    let
      val vDims = Vector.map (fn e => if d = 0 then 0 else MatCtx.rank ctx e) idems
    in
      {dim = d, vertexDims = vDims, idempotentMats = idems, arrowMats = arrows}
    end

  fun zeroModule (alg : 'k t) : 'k mod_rep =
    let
      val ctx = #ctx alg
      val r = numProjectives alg
      val m = Vector.length (#arrows (#quiver alg))
      val zm = matZero (ctx, 0, 0)
    in
      {
        dim = 0,
        vertexDims = Vector.tabulate (r, fn _ => 0),
        idempotentMats = Vector.tabulate (r, fn _ => zm),
        arrowMats = Vector.tabulate (m, fn _ => zm)
      }
    end

  fun simpleModule (alg : 'k t, i : int) : 'k mod_rep =
    let
      val r = numProjectives alg
      val m = Vector.length (#arrows (#quiver alg))
      val ctx = #ctx alg
      val () =
        if i < 0 orelse i >= r then
          E.raiseError (E.Domain, "BasicAlg.simpleModule", "vertex index out of range")
        else ()
      val m1 = matId (ctx, 1)
      val m0 = matZero (ctx, 1, 1)
    in
      {
        dim = 1,
        vertexDims = Vector.tabulate (r, fn j => if j = i then 1 else 0),
        idempotentMats = Vector.tabulate (r, fn j => if j = i then m1 else m0),
        arrowMats = Vector.tabulate (m, fn _ => m0)
      }
    end

  fun projectiveModule (alg : 'k t, i : int) : 'k mod_rep =
    let
      val r = numProjectives alg
      val () =
        if i < 0 orelse i >= r then
          E.raiseError (E.Domain, "BasicAlg.projectiveModule", "vertex index out of range")
        else ()
      val blk = Vector.sub (#projectives alg, i)
    in
      makeModRep (#ctx alg, #dim blk, #idempotentMats blk, #arrowMats blk)
    end

  fun injectiveModule (alg : 'k t, i : int) : 'k mod_rep =
    let
      val r = numProjectives alg
      val () =
        if i < 0 orelse i >= r then
          E.raiseError (E.Domain, "BasicAlg.injectiveModule", "vertex index out of range")
        else ()
      val opAlg = opposite alg
      val blk = Vector.sub (#projectives opAlg, i)
      val idems = Vector.map MatCtx.transpose (#idempotentMats blk)
      val arrows = Vector.map MatCtx.transpose (#arrowMats blk)
    in
      makeModRep (#ctx alg, #dim blk, idems, arrows)
    end

  fun moduleDirectSum (alg : 'k t, mods : 'k mod_rep list) : 'k mod_rep =
    case mods of
      [] => zeroModule alg
    | [m] => m
    | _ =>
        let
          val ctx = #ctx alg
          val r = numProjectives alg
          val numA = Vector.length (#arrows (#quiver alg))
          val totDim = List.foldl (fn (m, acc) => acc + #dim m) 0 mods
          val vDims =
            Vector.tabulate (r, fn i =>
              List.foldl (fn (m, acc) => acc + Vector.sub (#vertexDims m, i)) 0 mods)
          val idems =
            Vector.tabulate (r, fn i =>
              matDirectSumSafe (ctx, List.map (fn m => (Vector.sub (#idempotentMats m, i), #dim m)) mods))
          val arrows =
            Vector.tabulate (numA, fn a =>
              matDirectSumSafe (ctx, List.map (fn m => (Vector.sub (#arrowMats m, a), #dim m)) mods))
        in
          {dim = totDim, vertexDims = vDims, idempotentMats = idems, arrowMats = arrows}
        end

  fun regularModule (alg : 'k t) : 'k mod_rep =
    moduleDirectSum (alg, List.tabulate (numProjectives alg, fn i => projectiveModule (alg, i)))

  fun restrictModToBasis (alg : 'k t, m : 'k mod_rep, basisMat : 'k MatCtx.mat) : 'k mod_rep =
    let
      val ctx = #ctx alg
      val subDim = Vector.length basisMat
    in
      if subDim = 0 then zeroModule alg
      else
        let
          val d = #dim m
          val vs = VecSpace.withBasis (ctx, d, Vector.foldr op:: [] basisMat)
          fun restrict (mat : 'k MatCtx.mat) : 'k MatCtx.mat =
            Vector.tabulate (subDim, fn i =>
              VecSpace.coordinates (vs, vecMatMul (ctx, Vector.sub (basisMat, i), mat)))
        in
          makeModRep (ctx, subDim,
            Vector.map restrict (#idempotentMats m),
            Vector.map restrict (#arrowMats m))
        end
    end

  fun radicalOfModule (alg : 'k t, m : 'k mod_rep) : {sub : 'k mod_rep, basis : 'k MatCtx.mat} =
    let
      val ctx = #ctx alg
      val d = #dim m
      val stacked = vstackMats (ctx, Vector.foldr op:: [] (#arrowMats m), d)
      val basis = imageSafe (ctx, stacked, Vector.length stacked, d)
    in
      {sub = restrictModToBasis (alg, m, basis), basis = basis}
    end

  fun socleOfModule (alg : 'k t, m : 'k mod_rep) : {sub : 'k mod_rep, basis : 'k MatCtx.mat} =
    let
      val ctx = #ctx alg
      val d = #dim m
      val numA = Vector.length (#arrowMats m)
      val basis =
        if d = 0 then matZero (ctx, 0, 0)
        else if numA = 0 then matId (ctx, d)
        else
          let
            val hMat = hstackMats (ctx, List.tabulate (numA, fn a => (Vector.sub (#arrowMats m, a), d)), d)
          in
            kerSafe (ctx, hMat, d, numA * d)
          end
    in
      {sub = restrictModToBasis (alg, m, basis), basis = basis}
    end

  fun topOfModule (alg : 'k t, m : 'k mod_rep) : {quot : 'k mod_rep, projection : 'k MatCtx.mat} =
    let
      val ctx = #ctx alg
      val d = #dim m
      val {basis = radB, ...} = radicalOfModule (alg, m)
      val full = VecSpace.fullSpace (ctx, d)
      val radVs = VecSpace.fromGenerators (ctx, d, Vector.foldr op:: [] radB)
      val qInfo = VecSpace.quotient (full, radVs)
      val qDim = VecSpace.dimension (#quot qInfo)
      val projFn = fn v => MathMap.applyHom (#projection qInfo, v)
      val liftFn = #lift qInfo
      val projMat = Vector.tabulate (d, fn i => projFn (vecBasis (ctx, d, i)))
      val liftMat = Vector.tabulate (qDim, fn i => liftFn (vecBasis (ctx, qDim, i)))
      fun induce (mat : 'k MatCtx.mat) : 'k MatCtx.mat =
        matMulSafe (ctx, matMulSafe (ctx, liftMat, mat, d), projMat, qDim)
      val quotMod =
        if qDim = 0 then zeroModule alg
        else makeModRep (ctx, qDim,
               Vector.map induce (#idempotentMats m),
               Vector.map induce (#arrowMats m))
    in
      {quot = quotMod, projection = projMat}
    end

  (* Construct the unique A-module homomorphism `P_v -> M` sending `genVec(P_v)` to `targetVec in M * e_v`
     by spinning pairs `(pVec, mVec)` via RREF on the left half. *)
  fun extendFromProjective (alg : 'k t, v : int, m : 'k mod_rep, targetVec : 'k vector) : 'k MatCtx.mat =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val blk = Vector.sub (#projectives alg, v)
      val dP = #dim blk
      val dM = #dim m
      val numA = Vector.length (#arrowMats blk)
      val isZeroK = #isZero r
      val negK = #neg r
      val invK = #inv ctx
      fun firstNz (u : 'k vector) : int option =
        let
          fun go i =
            if i >= dP then NONE
            else if isZeroK (Vector.sub (u, i)) then go (i + 1)
            else SOME i
        in
          go 0
        end
      fun insertPair (pivs : ('k vector * 'k vector) IMap.map, pv : 'k vector, mv : 'k vector)
          : ('k vector * 'k vector) IMap.map * bool =
        let
          val (redP, redM) =
            IMap.foldli (fn (pCol, (opv, omv), (cp, cm)) =>
              let val c = Vector.sub (cp, pCol)
              in
                if isZeroK c then (cp, cm)
                else
                  let val f = negK c
                  in (vecAdd (ctx, cp, vecScale (ctx, f, opv)),
                      vecAdd (ctx, cm, vecScale (ctx, f, omv))) end
              end) (pv, mv) pivs
        in
          case firstNz redP of
            NONE => (pivs, false)
          | SOME col =>
              let
                val invLead = invK (Vector.sub (redP, col))
                val np = vecScale (ctx, invLead, redP)
                val nm = vecScale (ctx, invLead, redM)
                val pivsBack =
                  IMap.map (fn (opv, omv) =>
                    let val c = Vector.sub (opv, col)
                    in
                      if isZeroK c then (opv, omv)
                      else
                        let val f = negK c
                        in (vecAdd (ctx, opv, vecScale (ctx, f, np)),
                            vecAdd (ctx, omv, vecScale (ctx, f, nm))) end
                    end) pivs
              in
                (IMap.insert (pivsBack, col, (np, nm)), true)
              end
        end
      val (pivs0, _) = insertPair (IMap.empty, #genVec blk, targetVec)
      fun bfs ([], pivs) = pivs
        | bfs ((pv, mv) :: rest, pivs) =
            if IMap.size pivs >= dP then pivs
            else
              let
                fun step (a, qAcc, pAcc) =
                  if a >= numA then (qAcc, pAcc)
                  else
                    let
                      val npv = vecMatMul (ctx, pv, Vector.sub (#arrowMats blk, a))
                      val nmv = vecMatMul (ctx, mv, Vector.sub (#arrowMats m, a))
                    in
                      if vecIsZero (ctx, npv) then step (a + 1, qAcc, pAcc)
                      else
                        let val (pAcc', added) = insertPair (pAcc, npv, nmv)
                        in
                          if added then step (a + 1, (npv, nmv) :: qAcc, pAcc')
                          else step (a + 1, qAcc, pAcc')
                        end
                    end
                val (qAdd, pivs') = step (0, [], pivs)
              in
                bfs (rest @ List.rev qAdd, pivs')
              end
      val finalPivs = bfs ([(#genVec blk, targetVec)], pivs0)
    in
      Vector.tabulate (dP, fn i => #2 (IMap.lookup (finalPivs, i)))
    end

  fun projectiveCover (alg : 'k t, m : 'k mod_rep)
      : {multiplicities : int vector, cover : 'k mod_rep, epimorphism : 'k MatCtx.mat} =
    let
      val ctx = #ctx alg
      val r = numProjectives alg
      val dM = #dim m
    in
      if dM = 0 then
        {
          multiplicities = Vector.tabulate (r, fn _ => 0),
          cover = zeroModule alg,
          epimorphism = matZero (ctx, 0, 0)
        }
      else
        let
          val {basis = radB, ...} = radicalOfModule (alg, m)
          val radVs = VecSpace.fromGenerators (ctx, dM, Vector.foldr op:: [] radB)
          (* For each vertex i, pick lifts in `M * e_i` forming a basis modulo `rad(M)` *)
          fun pickVertex (i, curVs, multsRev, summandsRev, epiBlocksRev) =
            if i >= r then
              (Vector.fromList (List.rev multsRev),
               moduleDirectSum (alg, List.rev summandsRev),
               vstackMats (ctx, List.rev epiBlocksRev, dM))
            else
              let
                val eiMat = Vector.sub (#idempotentMats m, i)
                val eiImg = imageSafe (ctx, eiMat, dM, dM)
                val eiRows = Vector.foldr op:: [] eiImg
                fun choose ([], vs, chosenRev) = (vs, List.rev chosenRev)
                  | choose (v :: rest, vs, chosenRev) =
                      if VecSpace.member (vs, v) then choose (rest, vs, chosenRev)
                      else
                        let val vs' = VecSpace.sum (vs, VecSpace.fromGenerators (ctx, dM, [v]))
                        in choose (rest, vs', v :: chosenRev) end
                val (curVs', lifts) = choose (eiRows, curVs, [])
                val ci = List.length lifts
                val piMod = projectiveModule (alg, i)
                val blocks = List.map (fn w => extendFromProjective (alg, i, m, w)) lifts
                val pCopies = List.tabulate (ci, fn _ => piMod)
              in
                pickVertex (i + 1, curVs', ci :: multsRev,
                            List.revAppend (pCopies, summandsRev),
                            List.revAppend (blocks, epiBlocksRev))
              end
          val (mults, cover, epi) = pickVertex (0, radVs, [], [], [])
        in
          {multiplicities = mults, cover = cover, epimorphism = epi}
        end
    end

  fun syzygy (alg : 'k t, m : 'k mod_rep) : {syzygyMod : 'k mod_rep, embedding : 'k MatCtx.mat} =
    let
      val ctx = #ctx alg
      val {cover, epimorphism, ...} = projectiveCover (alg, m)
      val kMat = kerSafe (ctx, epimorphism, #dim cover, #dim m)
    in
      {syzygyMod = restrictModToBasis (alg, cover, kMat), embedding = kMat}
    end

  fun homSpace (alg : 'k t, m : 'k mod_rep, n : 'k mod_rep) : 'k MatCtx.mat list =
    let
      val ctx = #ctx alg
      val ring = #ring ctx
      val isZeroK = #isZero ring
      val negK = #neg ring
      val dM = #dim m
      val dN = #dim n
    in
      if dM = 0 orelse dN = 0 then []
      else
        let
          val numVars = dM * dN
          val pairs =
            Vector.foldr op:: [] (Vector.tabulate (Vector.length (#idempotentMats m), fn i =>
              (Vector.sub (#idempotentMats m, i), Vector.sub (#idempotentMats n, i))))
            @ Vector.foldr op:: [] (Vector.tabulate (Vector.length (#arrowMats m), fn a =>
              (Vector.sub (#arrowMats m, a), Vector.sub (#arrowMats n, a))))
          val numGens = List.length pairs
          (* Equations `M_g * F - F * N_g = 0` for each generator pair `(M_g, N_g)` *)
          val triplets =
            let
              fun loopG (_, [], acc) = acc
                | loopG (g, (mg, ng) :: rest, acc) =
                    let
                      val baseEq = g * numVars
                      fun loopI (i, a1) =
                        if i >= dM then a1
                        else
                          let
                            fun loopJ (j, a2) =
                              if j >= dN then a2
                              else
                                let
                                  val eq = baseEq + i * dN + j
                                  fun addM (t, a3) =
                                    if t >= dM then a3
                                    else
                                      let val v = Vector.sub (Vector.sub (mg, i), t)
                                      in
                                        if isZeroK v then addM (t + 1, a3)
                                        else addM (t + 1, (eq, t * dN + j, v) :: a3)
                                      end
                                  fun addN (t, a3) =
                                    if t >= dN then a3
                                    else
                                      let val v = Vector.sub (Vector.sub (ng, t), j)
                                      in
                                        if isZeroK v then addN (t + 1, a3)
                                        else addN (t + 1, (eq, i * dN + t, negK v) :: a3)
                                      end
                                in
                                  loopJ (j + 1, addN (0, addM (0, a2)))
                                end
                          in
                            loopI (i + 1, loopJ (0, a1))
                          end
                    in
                      loopG (g + 1, rest, loopI (0, acc))
                    end
            in
              loopG (0, pairs, [])
            end
          val csr = SparseExactCore.fromTriplets ring {
            rows = numGens * numVars,
            cols = numVars,
            entries = triplets
          }
          val sols = SparseExactCore.rightNullspace SparseExactCore.defaultBudget ctx csr
        in
          List.map (fn v => unflattenMat (dM, dN, v)) sols
        end
    end

  (* ---- Projective resolutions, ChainComplex, Ext, Tor, Cohomology Ring, A-infinity ---- *)

  type 'k full_res = {
    maxDeg : int,
    mults : int vector vector,
    projs : 'k mod_rep vector,
    eps : 'k MatCtx.mat,              (* P_0 -> M *)
    diffs : 'k MatCtx.mat vector,    (* diffs[k-1] = d_k : P_k -> P_{k-1} *)
    ranks : int vector
  }

  fun buildFullResolution (alg : 'k t, m : 'k mod_rep, maxDeg : int) : 'k full_res =
    let
      val ctx = #ctx alg
      val r = numProjectives alg
      val {multiplicities = m0, cover = p0, epimorphism = eps0} = projectiveCover (alg, m)
      fun step (k, prevMod, prevMap, prevTargetDim, multsRev, projsRev, diffsRev, ranksRev) =
        if k > maxDeg then
          {
            maxDeg = maxDeg,
            mults = Vector.fromList (List.rev multsRev),
            projs = Vector.fromList (List.rev projsRev),
            eps = eps0,
            diffs = Vector.fromList (List.rev diffsRev),
            ranks = Vector.fromList (List.rev ranksRev)
          }
        else
          let
            val kMat = kerSafe (ctx, prevMap, #dim prevMod, prevTargetDim)
            val syzMod = restrictModToBasis (alg, prevMod, kMat)
          in
            if #dim syzMod = 0 then
              let
                val zMult = Vector.tabulate (r, fn _ => 0)
                val zMod = zeroModule alg
                val dK = matZero (ctx, 0, #dim prevMod)
              in
                step (k + 1, zMod, dK, #dim prevMod,
                      zMult :: multsRev, zMod :: projsRev, dK :: diffsRev, 0 :: ranksRev)
              end
            else
              let
                val {multiplicities = mk, cover = pk, epimorphism = epik} = projectiveCover (alg, syzMod)
                val dK = matMulSafe (ctx, epik, kMat, #dim prevMod)
              in
                step (k + 1, pk, dK, #dim prevMod,
                      mk :: multsRev, pk :: projsRev, dK :: diffsRev, #dim pk :: ranksRev)
              end
          end
    in
      step (1, p0, eps0, #dim m, [m0], [p0], [], [#dim p0])
    end

  fun projectiveResolution (bdg : budget) (alg : 'k t, m : 'k mod_rep, maxDeg : int) : 'k proj_resolution =
    if maxDeg < 0 then
      E.raiseError (E.Domain, "BasicAlg.projectiveResolution", "maxDeg must be non-negative")
    else if maxDeg > #maxResolutionDeg bdg then
      E.raiseError (E.Budget, "BasicAlg.projectiveResolution",
        "maxDeg " ^ Int.toString maxDeg ^ " exceeds maxResolutionDeg (" ^ Int.toString (#maxResolutionDeg bdg) ^ ")")
    else
      let val res = buildFullResolution (alg, m, maxDeg)
      in
        {
          maxDegree = maxDeg,
          projMultiplicities = #mults res,
          differentials = #diffs res,
          ranks = #ranks res,
          isMinimal = true
        }
      end

  fun resolutionToChainComplex (alg : 'k t, res : 'k proj_resolution) : 'k ChainComplex.field_complex =
    ChainComplex.fromFieldMats (#ctx alg) {
      low = 0,
      ranks = Vector.foldr op:: [] (#ranks res),
      diffs = Vector.foldr op:: [] (#differentials res)
    }

  (* Compute Ext^deg_A(M, N) from a precomputed `full_res` of M of degree >= deg + 1. *)
  fun extFromFullRes (alg : 'k t, res : 'k full_res, n : 'k mod_rep, deg : int)
      : {space : 'k ext_space, cocycleVs : 'k VecSpace.t, coboundaryVs : 'k VecSpace.t,
         quotInfo : {quot : 'k VecSpace.t, projection : ('k vector, 'k vector) MathMap.hom, lift : 'k vector -> 'k vector},
         dP : int, dN : int} =
    let
      val ctx = #ctx alg
      val dN = #dim n
      val pK = Vector.sub (#projs res, deg)
      val dPk = #dim pK
      val pNext = Vector.sub (#projs res, deg + 1)
      val dPnext = #dim pNext
      val dNext = Vector.sub (#diffs res, deg) (* d_{deg+1} : P_{deg+1} -> P_{deg} *)
      val homK = homSpace (alg, pK, n)
      val hDim = List.length homK
      val flatDim = dPk * dN
      (* Cocycles Z^deg = {f in Hom_A(P_deg, N) : d_{deg+1} * f = 0} *)
      val cocycleMats =
        if hDim = 0 orelse dN = 0 then []
        else if dPnext = 0 then homK
        else
          let
            val outCols = dPnext * dN
            val rows =
              Vector.fromList (List.map (fn f =>
                flattenMat (matMulSafe (ctx, dNext, f, dN), dPnext, dN)) homK)
            val ker = kerSafe (ctx, rows, hDim, outCols)
            val homVec = Vector.fromList homK
            val r = #ring ctx
          in
            Vector.foldr (fn (cs, acc) =>
              let
                val comb =
                  Vector.foldli (fn (i, c, mAcc) =>
                    if #isZero r c then mAcc
                    else MatCtx.add r (mAcc, matScale (ctx, c, Vector.sub (homVec, i))))
                    (matZero (ctx, dPk, dN)) cs
              in
                comb :: acc
              end) [] ker
          end
      val cocycleVs =
        VecSpace.fromGenerators (ctx, flatDim,
          List.map (fn f => flattenMat (f, dPk, dN)) cocycleMats)
      (* Coboundaries B^deg = {d_deg * g : g in Hom_A(P_{deg-1}, N)} *)
      val coboundaryGens =
        if deg = 0 orelse dPk = 0 orelse dN = 0 then []
        else
          let
            val pPrev = Vector.sub (#projs res, deg - 1)
            val dCur = Vector.sub (#diffs res, deg - 1) (* d_deg : P_deg -> P_{deg-1} *)
            val homPrev = homSpace (alg, pPrev, n)
          in
            List.map (fn g => flattenMat (matMulSafe (ctx, dCur, g, dN), dPk, dN)) homPrev
          end
      val coboundaryVs = VecSpace.fromGenerators (ctx, flatDim, coboundaryGens)
      val qInfo = VecSpace.quotient (cocycleVs, coboundaryVs)
      val extDim = VecSpace.dimension (#quot qInfo)
      val basisMats =
        List.tabulate (extDim, fn i =>
          unflattenMat (dPk, dN, #lift qInfo (vecBasis (ctx, extDim, i))))
    in
      {
        space = {
          degree = deg,
          dim = extDim,
          cocycleBasis = basisMats,
          coboundaryDim = VecSpace.dimension coboundaryVs
        },
        cocycleVs = cocycleVs,
        coboundaryVs = coboundaryVs,
        quotInfo = qInfo,
        dP = dPk,
        dN = dN
      }
    end

  fun ext (bdg : budget) (alg : 'k t, m : 'k mod_rep, n : 'k mod_rep, deg : int) : 'k ext_space =
    if deg < 0 then
      E.raiseError (E.Domain, "BasicAlg.ext", "Ext degree must be non-negative")
    else if deg > #maxResolutionDeg bdg then
      E.raiseError (E.Budget, "BasicAlg.ext", "Ext degree exceeds maxResolutionDeg")
    else
      let
        val res = buildFullResolution (alg, m, deg + 1)
      in
        #space (extFromFullRes (alg, res, n, deg))
      end

  (* Tor_deg^A(M, N): tensor minimal projective resolution `P_.` of right module `M`
     with left A-module `N` (represented as right `A^op`-module `n`).
     Uses `e_i A (x)_A N ~= e_i N` with `a_1 ... a_t` acting on `N` by `M_{a_t}^N * ... * M_{a_1}^N`. *)
  fun tor (bdg : budget) (alg : 'k t, m : 'k mod_rep, n : 'k mod_rep, deg : int) : 'k tor_space =
    if deg < 0 then
      E.raiseError (E.Domain, "BasicAlg.tor", "Tor degree must be non-negative")
    else if deg > #maxResolutionDeg bdg then
      E.raiseError (E.Budget, "BasicAlg.tor", "Tor degree exceeds maxResolutionDeg")
    else
      let
        val ctx = #ctx alg
        val ring = #ring ctx
        val r = numProjectives alg
        val dN = #dim n
        val res = buildFullResolution (alg, m, deg + 1)
        val projs = #projectives alg
        (* For each vertex i, extract subspace `e_i N = im(E_i^N)` with basis matrix `B_i` and `VecSpace` *)
        val vSpaces =
          Vector.tabulate (r, fn i =>
            let
              val eiN = Vector.sub (#idempotentMats n, i)
              val img = imageSafe (ctx, eiN, dN, dN)
              val vs = VecSpace.fromGenerators (ctx, dN, Vector.foldr op:: [] img)
            in
              vs
            end)
        val vDims = Vector.map VecSpace.dimension vSpaces

        (* For each basis element `l` of `P_j = e_j A` with `pathExprs[l] = sum c * [a_1..a_t]`,
           precompute its matrix acting on N: `sum c * M_{a_t}^N * ... * M_{a_1}^N * E_j^N`. *)
        fun pathLeftActionOnN (startV : int, arrows : int list) : 'k MatCtx.mat =
          let
            val init = Vector.sub (#idempotentMats n, startV)
            val nArrows = #arrowMats n
          in
            List.foldl (fn (aid, acc) => matMulSafe (ctx, Vector.sub (nArrows, aid), acc, dN)) init arrows
          end

        val projBasisActionOnN =
          Vector.tabulate (r, fn j =>
            let
              val blk = Vector.sub (projs, j)
              val exprs = #pathExprs blk
            in
              Vector.map (fn expr =>
                List.foldl (fn ((arrs, coeff), acc) =>
                  MatCtx.add ring (acc, matScale (ctx, coeff, pathLeftActionOnN (j, arrs))))
                  (matZero (ctx, dN, dN)) expr) exprs
            end)

        (* Summand decomposition of each `P_k` into `[(vertex, pStart, pLen, tStart, tLen)]` *)
        fun summandLayout (k : int) =
          let
            val multsK = Vector.sub (#mults res, k)
            fun loop (v, pOff, tOff, accRev) =
              if v >= r then (List.rev accRev, tOff)
              else
                let
                  val cnt = Vector.sub (multsK, v)
                  val dPv = #dim (Vector.sub (projs, v))
                  val dTv = Vector.sub (vDims, v)
                  fun copies (c, po, to, a2) =
                    if c <= 0 then (po, to, a2)
                    else copies (c - 1, po + dPv, to + dTv, (v, po, dPv, to, dTv) :: a2)
                  val (po', to', acc') = copies (cnt, pOff, tOff, accRev)
                in
                  loop (v + 1, po', to', acc')
                end
          in
            loop (0, 0, 0, [])
          end

        val layouts = Vector.tabulate (deg + 2, summandLayout)
        val tRanks = List.tabulate (deg + 2, fn k => #2 (Vector.sub (layouts, k)))

        (* Induced differential `partial_k = d_k (x) id_N : (P_k (x) N) -> (P_{k-1} (x) N)` *)
        val tDiffs =
          List.tabulate (deg + 1, fn idx =>
            let
              val k = idx + 1
              val dK = Vector.sub (#diffs res, idx) (* P_k -> P_{k-1} *)
              val (srcLay, srcDim) = Vector.sub (layouts, k)
              val (dstLay, dstDim) = Vector.sub (layouts, k - 1)
            in
              if srcDim = 0 orelse dstDim = 0 then matZero (ctx, srcDim, dstDim)
              else
                (* For each source summand `(v_s, pS, _, tS, tLenS)` and dst summand `(v_d, pD, dPd, tD, tLenD)`:
                   The image of generator `genVec(P_{v_s})` in dst summand is a vector `w` in `P_{v_d}`;
                   `w` acts on `e_{v_s} N -> e_{v_d} N` via `sum_l w_l * projBasisActionOnN[v_d][l]`. *)
                let
                  val blockMap =
                    List.foldl (fn ((vS, pS, dPs, tS, tLenS), mp1) =>
                      if tLenS = 0 then mp1
                      else
                        let
                          val gv = #genVec (Vector.sub (projs, vS))
                          val fullGv =
                            Vector.tabulate (#dim (Vector.sub (#projs res, k)), fn c =>
                              if c >= pS andalso c < pS + dPs then Vector.sub (gv, c - pS)
                              else #zero ring)
                          val imgFull = vecMatMul (ctx, fullGv, dK)
                          val vsSrc = Vector.sub (vSpaces, vS)
                          val bSrc = VecSpace.basis vsSrc
                        in
                          List.foldl (fn ((vD, pD, dPd, tD, tLenD), mp2) =>
                            if tLenD = 0 then mp2
                            else
                              let
                                val actsD = Vector.sub (projBasisActionOnN, vD)
                                val vsDst = Vector.sub (vSpaces, vD)
                                val actMat =
                                  let
                                    fun sumL (l, acc) =
                                      if l >= dPd then acc
                                      else
                                        let val wl = Vector.sub (imgFull, pD + l)
                                        in
                                          if #isZero ring wl then sumL (l + 1, acc)
                                          else sumL (l + 1, MatCtx.add ring (acc, matScale (ctx, wl, Vector.sub (actsD, l))))
                                        end
                                  in
                                    sumL (0, matZero (ctx, dN, dN))
                                  end
                                fun fillRows (ri, mp3) =
                                  if ri >= tLenS then mp3
                                  else
                                    let
                                      val outN = vecMatMul (ctx, Vector.sub (bSrc, ri), actMat)
                                      val coordsD = VecSpace.coordinates (vsDst, outN)
                                      val rowIdx = tS + ri
                                      val mp4 =
                                        Vector.foldli (fn (ci, valC, mAcc) =>
                                          if #isZero ring valC then mAcc
                                          else IMap.insert (mAcc, rowIdx * dstDim + tD + ci, valC)) mp3 coordsD
                                    in
                                      fillRows (ri + 1, mp4)
                                    end
                              in
                                fillRows (0, mp2)
                              end) mp1 dstLay
                        end) IMap.empty srcLay
                in
                  Vector.tabulate (srcDim, fn i =>
                    Vector.tabulate (dstDim, fn j =>
                      Option.getOpt (IMap.find (blockMap, i * dstDim + j), #zero ring)))
                end
            end)

        val cc = ChainComplex.fromFieldMats ctx {low = 0, ranks = tRanks, diffs = tDiffs}
        val {homology, ...} = ChainComplex.homologyField (cc, deg)
      in
        {
          degree = deg,
          dim = VecSpace.dimension homology,
          basis = Vector.foldr op:: [] (VecSpace.basis homology)
        }
      end

  (* Lift an A-module map `h : P_src -> targetMod` through an epimorphism `epi : P_dst -> targetMod`
     (where `targetMod` can be `M` or `im(d_k)` inside `P_{k-1}`), returning `lift : P_src -> P_dst`
     satisfying `lift * epi = h`. *)
  fun liftProjectiveMap (alg : 'k t, srcMults : int vector, dstMod : 'k mod_rep,
                         epi : 'k MatCtx.mat, h : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val ctx = #ctx alg
      val r = numProjectives alg
      val projs = #projectives alg
      val dDst = #dim dstMod
      val dTarget = if Vector.length epi = 0 then 0 else Vector.length (Vector.sub (epi, 0))
      val dSrc = Vector.length h
    in
      if dSrc = 0 orelse dDst = 0 then matZero (ctx, dSrc, dDst)
      else
        let
          fun loopV (v, pOff, blocksRev) =
            if v >= r then vstackMats (ctx, List.rev blocksRev, dDst)
            else
              let
                val cnt = Vector.sub (srcMults, v)
                val blk = Vector.sub (projs, v)
                val dPv = #dim blk
                val gv = #genVec blk
                (* Precompute basis of `P_dst * e_v` and its image under `epi` *)
                val evMat = Vector.sub (#idempotentMats dstMod, v)
                val evBasis = imageSafe (ctx, evMat, dDst, dDst)
                val evDim = Vector.length evBasis
                val evEpi = matMulSafe (ctx, evBasis, epi, dTarget)
                fun doCopies (c, off, bRev) =
                  if c <= 0 then (off, bRev)
                  else
                    let
                      val fullGv =
                        Vector.tabulate (dSrc, fn i =>
                          if i >= off andalso i < off + dPv then Vector.sub (gv, i - off)
                          else #zero (#ring ctx))
                      val targetVec = vecMatMul (ctx, fullGv, h)
                      val liftVec =
                        if vecIsZero (ctx, targetVec) orelse evDim = 0 then vecZero (ctx, dDst)
                        else
                          case MatCtx.inverseImage ctx (evEpi, Vector.fromList [targetVec]) of
                            SOME csMat => vecMatMul (ctx, Vector.sub (csMat, 0), evBasis)
                          | NONE =>
                              E.raiseError (E.Domain, "BasicAlg.liftProjectiveMap",
                                "cocycle lift failed (not in image of differential)")
                      val block = extendFromProjective (alg, v, dstMod, liftVec)
                    in
                      doCopies (c - 1, off + dPv, block :: bRev)
                    end
                val (pOff', blocksRev') = doCopies (cnt, pOff, blocksRev)
              in
                loopV (v + 1, pOff', blocksRev')
              end
        in
          loopV (0, 0, [])
        end
    end

  (* Lift a cocycle `f : P_p -> M` to a chain map `tilde_f_k : P_{p+k} -> P_k` (`k = 0..maxK`)
     satisfying `tilde_f_0 * eps = f` and `tilde_f_k * d_k = sign * d_{p+k} * tilde_f_{k-1}`. *)
  fun liftCocycleToChainMap (alg : 'k t, res : 'k full_res, p : int, f : 'k MatCtx.mat,
                             maxK : int, withDgSign : bool) : 'k MatCtx.mat vector =
    let
      val ctx = #ctx alg
      val signK =
        if withDgSign andalso p mod 2 = 1 then #neg (#ring ctx) (#one (#ring ctx))
        else #one (#ring ctx)
      val p0 = Vector.sub (#projs res, 0)
      val multsP = Vector.sub (#mults res, p)
      val f0 = liftProjectiveMap (alg, multsP, p0, #eps res, f)
      fun step (k, prevF, accRev) =
        if k > maxK then Vector.fromList (List.rev accRev)
        else
          let
            val dPk = Vector.sub (#diffs res, p + k - 1) (* d_{p+k} : P_{p+k} -> P_{p+k-1} *)
            val dk = Vector.sub (#diffs res, k - 1)      (* d_k : P_k -> P_{k-1} *)
            val pK = Vector.sub (#projs res, k)
            val dPrevTarget = #dim (Vector.sub (#projs res, k - 1))
            val rhs = matScale (ctx, signK, matMulSafe (ctx, dPk, prevF, dPrevTarget))
            val fk = liftProjectiveMap (alg, Vector.sub (#mults res, p + k), pK, dk, rhs)
          in
            step (k + 1, fk, fk :: accRev)
          end
    in
      step (1, f0, [f0])
    end

  fun cohomologyRing (bdg : budget) (alg : 'k t, m : 'k mod_rep, maxDeg : int) : 'k cohom_ring =
    if maxDeg < 0 then
      E.raiseError (E.Domain, "BasicAlg.cohomologyRing", "maxDeg must be non-negative")
    else if maxDeg > #maxResolutionDeg bdg then
      E.raiseError (E.Budget, "BasicAlg.cohomologyRing", "maxDeg exceeds maxResolutionDeg")
    else
      let
        val ctx = #ctx alg
        val res = buildFullResolution (alg, m, maxDeg + 1)
        val extData = Vector.tabulate (maxDeg + 1, fn deg => extFromFullRes (alg, res, m, deg))
        val poincare = Vector.map (fn d => #dim (#space d)) extData
        (* Precompute lifts of every Ext^p basis cocycle up to `maxDeg - p` *)
        val liftedBasis =
          Vector.tabulate (maxDeg + 1, fn p =>
            let val bs = #cocycleBasis (#space (Vector.sub (extData, p)))
            in
              Vector.fromList (List.map (fn f =>
                liftCocycleToChainMap (alg, res, p, f, maxDeg - p, false)) bs)
            end)
        val dM = #dim m
        (* Precompute bilinear cup product tables: `cupTable[p][q][i][j] in Ext^{p+q}` *)
        val cupTables =
          Vector.tabulate (maxDeg + 1, fn p =>
            let
              val liftsP = Vector.sub (liftedBasis, p)
              val dimP = Vector.length liftsP
            in
              Vector.tabulate (maxDeg - p + 1, fn q =>
                let
                  val basisQ = Vector.fromList (#cocycleBasis (#space (Vector.sub (extData, q))))
                  val dimQ = Vector.length basisQ
                  val targetExt = Vector.sub (extData, p + q)
                  val projTarget = #projection (#quotInfo targetExt)
                  val dPpq = #dP targetExt
                in
                  Vector.tabulate (dimP, fn i =>
                    let val liftedFiQ = Vector.sub (Vector.sub (liftsP, i), q) (* P_{p+q} -> P_q *)
                    in
                      Vector.tabulate (dimQ, fn j =>
                        let
                          val gj = Vector.sub (basisQ, j) (* P_q -> M *)
                          val prodMat = matMulSafe (ctx, liftedFiQ, gj, dM)
                        in
                          MathMap.applyHom (projTarget, flattenMat (prodMat, dPpq, dM))
                        end)
                    end)
                end)
            end)

        fun cupProduct ((p, u) : int * 'k vector, (q, v) : int * 'k vector) : 'k vector =
          if p < 0 orelse q < 0 orelse p > maxDeg orelse q > maxDeg then
            E.raiseError (E.Domain, "BasicAlg.cohomologyRing.cupProduct", "degree out of range")
          else if p + q > maxDeg then Vector.fromList []
          else
            let
              val dimP = Vector.sub (poincare, p)
              val dimQ = Vector.sub (poincare, q)
              val dimPQ = Vector.sub (poincare, p + q)
              val () =
                if Vector.length u <> dimP orelse Vector.length v <> dimQ then
                  E.raiseError (E.DimensionMismatch, "BasicAlg.cohomologyRing.cupProduct",
                    "cohomology vector dimension mismatch")
                else ()
              val tbl = Vector.sub (Vector.sub (cupTables, p), q)
              val isZeroK = #isZero (#ring ctx)
              val mulK = #mul (#ring ctx)
              fun loopI (i, acc) =
                if i >= dimP then acc
                else
                  let val ui = Vector.sub (u, i)
                  in
                    if isZeroK ui then loopI (i + 1, acc)
                    else
                      let
                        val rowI = Vector.sub (tbl, i)
                        fun loopJ (j, a2) =
                          if j >= dimQ then a2
                          else
                            let val vj = Vector.sub (v, j)
                            in
                              if isZeroK vj then loopJ (j + 1, a2)
                              else
                                loopJ (j + 1,
                                  vecAdd (ctx, a2, vecScale (ctx, mulK (ui, vj), Vector.sub (rowI, j))))
                            end
                      in
                        loopI (i + 1, loopJ (0, acc))
                      end
                  end
            in
              loopI (0, vecZero (ctx, dimPQ))
            end

        (* Extract minimal homogeneous ring generators (in degrees 1..maxDeg) and relations *)
        val (gensRev, relsRev) =
          let
            fun loopDeg (k, gRev, rRev, gIdx) =
              if k > maxDeg then (gRev, rRev)
              else
                let
                  val dimK = Vector.sub (poincare, k)
                  val basisK = Vector.fromList (#cocycleBasis (#space (Vector.sub (extData, k))))
                  (* Span of all decomposable products `Ext^p * Ext^q` with `p >= 1, q >= 1, p + q = k` *)
                  val decompVecs =
                    let
                      fun loopP (p, acc) =
                        if p >= k then acc
                        else
                          let
                            val q = k - p
                            val dp = Vector.sub (poincare, p)
                            val dq = Vector.sub (poincare, q)
                            val tbl = Vector.sub (Vector.sub (cupTables, p), q)
                            fun loopI (i, a1) =
                              if i >= dp then a1
                              else
                                let
                                  fun loopJ (j, a2) =
                                    if j >= dq then a2
                                    else loopJ (j + 1, Vector.sub (Vector.sub (tbl, i), j) :: a2)
                                in
                                  loopI (i + 1, loopJ (0, a1))
                                end
                          in
                            loopP (p + 1, loopI (0, acc))
                          end
                    in
                      loopP (1, [])
                    end
                  val decompVs = VecSpace.fromGenerators (ctx, dimK, decompVecs)
                  (* Add indecomposable basis vectors as new ring generators *)
                  fun addIndec (i, curVs, gR, idx) =
                    if i >= dimK then (gR, idx)
                    else
                      let val bi = vecBasis (ctx, dimK, i)
                      in
                        if VecSpace.member (curVs, bi) then addIndec (i + 1, curVs, gR, idx)
                        else
                          let
                            val g : 'k cohom_gen = {
                              degree = k,
                              name = "z_" ^ Int.toString k ^ "_" ^ Int.toString idx,
                              cocycle = Vector.sub (basisK, i)
                            }
                            val nextVs = VecSpace.sum (curVs, VecSpace.fromGenerators (ctx, dimK, [bi]))
                          in
                            addIndec (i + 1, nextVs, (g, bi) :: gR, idx + 1)
                          end
                      end
                  val (gRev', gIdx') = addIndec (0, decompVs, gRev, gIdx)
                  (* Check pairwise product relations of already-found generators summing to degree k *)
                  val gensSoFar = List.rev gRev
                  val pairProds =
                    List.foldl (fn ((g1, v1), acc) =>
                      List.foldl (fn ((g2, v2), a2) =>
                        if #degree g1 + #degree g2 = k then
                          ((#name g1 ^ "*" ^ #name g2), cupProduct ((#degree g1, v1), (#degree g2, v2))) :: a2
                        else a2) acc gensSoFar) [] gensSoFar
                  val rRev' =
                    if List.null pairProds orelse dimK = 0 then rRev
                    else
                      let
                        val matP = Vector.fromList (List.map #2 pairProds)
                        val kerP = kerSafe (ctx, matP, List.length pairProds, dimK)
                        val namesVec = Vector.fromList (List.map #1 pairProds)
                        val rCtx = #ring ctx
                        val toStrK = #toString rCtx
                        val isZeroK = #isZero rCtx
                      in
                        Vector.foldl (fn (relVec, rr) =>
                          let
                            val terms =
                              Vector.foldli (fn (idx, c, tAcc) =>
                                if isZeroK c then tAcc
                                else (toStrK c ^ "*" ^ Vector.sub (namesVec, idx)) :: tAcc) [] relVec
                            val relStr = String.concatWith " + " (List.rev terms) ^ " = 0"
                          in
                            (k, relStr) :: rr
                          end) rRev kerP
                      end
                in
                  loopDeg (k + 1, gRev', rRev', gIdx')
                end
          in
            loopDeg (1, [], [], 0)
          end
      in
        {
          maxDegree = maxDeg,
          poincareSeries = poincare,
          generators = List.map #1 (List.rev gensRev),
          cupProduct = cupProduct,
          relations = List.rev relsRev
        }
      end

  (* ---- Kadeishvili / Merkulov Homological Perturbation A_infinity structure ---- *)

  fun aInfinityMaps (bdg : budget) (alg : 'k t, m : 'k mod_rep, maxArity : int, maxTotalDeg : int)
      : 'k a_infinity_map list =
    if maxArity < 2 orelse maxTotalDeg < 0 then
      E.raiseError (E.Domain, "BasicAlg.aInfinityMaps", "require maxArity >= 2 and maxTotalDeg >= 0")
    else if maxTotalDeg > #maxResolutionDeg bdg then
      E.raiseError (E.Budget, "BasicAlg.aInfinityMaps", "maxTotalDeg exceeds maxResolutionDeg")
    else
      let
        val ctx = #ctx alg
        val ring = #ring ctx
        val oneK = #one ring
        val negOneK = #neg ring oneK
        val zeroK = #zero ring
        val isZeroK = #isZero ring
        val addK = #add ring
        val mulK = #mul ring

        (* Build resolution up to workDeg so every interior node of Merkulov trees up to maxArity is exact *)
        val workDeg = maxTotalDeg + Int.max (1, maxArity - 2)
        val res = buildFullResolution (alg, m, workDeg + 1)

        (* Precompute Hom_A(P_a, P_b) for 0 <= b <= a <= workDeg *)
        val homTable =
          Vector.tabulate (workDeg + 1, fn a =>
            let val pA = Vector.sub (#projs res, a)
            in
              Vector.tabulate (a + 1, fn b =>
                let
                  val pB = Vector.sub (#projs res, b)
                  val hs = homSpace (alg, pA, pB)
                  val dA = #dim pA
                  val dB = #dim pB
                  val flatVs = VecSpace.withBasis (ctx, dA * dB, List.map (fn f => flattenMat (f, dA, dB)) hs)
                in
                  {mats = Vector.fromList hs, dim = List.length hs, vs = flatVs, dA = dA, dB = dB}
                end)
            end)

        fun getHom (a, b) = Vector.sub (Vector.sub (homTable, a), b)

        (* Space E^p (p = 0 .. workDeg) consists of tuples `{f_k : P_{k+p} -> P_k}` for `k = 0 .. workDeg - p`. *)
        val slotOffsets =
          Vector.tabulate (workDeg + 1, fn p =>
            let
              val numSlots = workDeg - p + 1
              fun go (k, off, revAcc) =
                if k >= numSlots then (Vector.fromList (List.rev revAcc), off)
                else
                  let val h = getHom (k + p, k)
                  in go (k + 1, off + #dim h, off :: revAcc) end
            in
              go (0, 0, [])
            end)

        val eDims = Vector.map #2 slotOffsets

        fun unpackE (p : int, v : 'k vector) : 'k MatCtx.mat vector =
          let
            val (offs, _) = Vector.sub (slotOffsets, p)
            val numSlots = workDeg - p + 1
          in
            Vector.tabulate (numSlots, fn k =>
              let
                val h = getHom (k + p, k)
                val off = Vector.sub (offs, k)
                val hkDim = #dim h
              in
                if hkDim = 0 then matZero (ctx, #dA h, #dB h)
                else
                  let
                    val cs = Vector.tabulate (hkDim, fn i => Vector.sub (v, off + i))
                    val flat = VecSpace.fromCoordinates (#vs h, cs)
                  in
                    unflattenMat (#dA h, #dB h, flat)
                  end
              end)
          end

        fun packE (p : int, mats : 'k MatCtx.mat vector) : 'k vector =
          let
            val numSlots = workDeg - p + 1
            val parts =
              List.tabulate (numSlots, fn k =>
                let
                  val h = getHom (k + p, k)
                  val fk = Vector.sub (mats, k)
                in
                  if #dim h = 0 then []
                  else Vector.foldr op:: [] (VecSpace.coordinates (#vs h, flattenMat (fk, #dA h, #dB h)))
                end)
          in
            Vector.fromList (List.concat parts)
          end

        (* DG differential `del_p : E^p -> E^{p+1}`:
           `(del f)_j = d_{j+p+1} * f_j - (-1)^p * f_{j+1} * d_{j+1}`.
           Shifted differential `b_1 = - del_p`. *)
        val b1Mats =
          Vector.tabulate (workDeg, fn p =>
            let
              val dp = Vector.sub (eDims, p)
              val dp1 = Vector.sub (eDims, p + 1)
              val signP = if p mod 2 = 0 then oneK else negOneK
              val numOut = workDeg - (p + 1) + 1
            in
              if dp = 0 orelse dp1 = 0 then matZero (ctx, dp, dp1)
              else
                Vector.tabulate (dp, fn bIdx =>
                  let
                    val fMats = unpackE (p, vecBasis (ctx, dp, bIdx))
                    val outMats =
                      Vector.tabulate (numOut, fn j =>
                        let
                          val dHi = Vector.sub (#diffs res, j + p) (* d_{j+p+1} : P_{j+p+1} -> P_{j+p} *)
                          val dLo = Vector.sub (#diffs res, j)     (* d_{j+1} : P_{j+1} -> P_j *)
                          val dPj = #dim (Vector.sub (#projs res, j))
                          val t1 = matMulSafe (ctx, dHi, Vector.sub (fMats, j), dPj)
                          val t2 = matScale (ctx, signP, matMulSafe (ctx, Vector.sub (fMats, j + 1), dLo, dPj))
                          val delJ = MatCtx.subMat ring (t1, t2)
                        in
                          (* b_1 = - del *)
                          matScale (ctx, negOneK, delJ)
                        end)
                  in
                    packE (p + 1, outMats)
                  end)
            end)

        (* Align cohomology basis H^p <= Z^p(E) with Ext^p(M, M) for p <= maxTotalDeg *)
        val extSpaces = Vector.tabulate (maxTotalDeg + 1, fn p => extFromFullRes (alg, res, m, p))
        val hDims = Vector.tabulate (maxTotalDeg + 1, fn p => #dim (#space (Vector.sub (extSpaces, p))))

        (* Build SDR `(Z^p, B^p, H^p, C^p)` and maps `incl_p`, `proj_p`, `homotopy_p` for `p = 0 .. workDeg` *)
        val zSpaces =
          Vector.tabulate (workDeg + 1, fn p =>
            let val dp = Vector.sub (eDims, p)
            in
              if p = workDeg then VecSpace.fullSpace (ctx, dp)
              else
                let
                  val kMat = kerSafe (ctx, Vector.sub (b1Mats, p), dp, Vector.sub (eDims, p + 1))
                in
                  VecSpace.fromGenerators (ctx, dp, Vector.foldr op:: [] kMat)
                end
            end)

        val bSpaces =
          Vector.tabulate (workDeg + 1, fn p =>
            let val dp = Vector.sub (eDims, p)
            in
              if p = 0 then VecSpace.zeroSpace (ctx, dp)
              else
                let
                  val img = imageSafe (ctx, Vector.sub (b1Mats, p - 1), Vector.sub (eDims, p - 1), dp)
                in
                  VecSpace.fromGenerators (ctx, dp, Vector.foldr op:: [] img)
                end
            end)

        val hBasisVecs =
          Vector.tabulate (workDeg + 1, fn p =>
            if p <= maxTotalDeg then
              let
                val cocycles = #cocycleBasis (#space (Vector.sub (extSpaces, p)))
              in
                Vector.fromList (List.map (fn f =>
                  packE (p, liftCocycleToChainMap (alg, res, p, f, workDeg - p, true))) cocycles)
              end
            else
              let
                val comp = VecSpace.complement (Vector.sub (zSpaces, p), Vector.sub (bSpaces, p))
              in
                VecSpace.basis comp
              end)

        val cSpaces =
          Vector.tabulate (workDeg + 1, fn p =>
            let val full = VecSpace.fullSpace (ctx, Vector.sub (eDims, p))
            in VecSpace.complement (full, Vector.sub (zSpaces, p)) end)

        (* Direct-sum splitting `E^p = B^p (+) H^p (+) C^p` *)
        val sdrSplit =
          Vector.tabulate (workDeg + 1, fn p =>
            let
              val dp = Vector.sub (eDims, p)
              val bBasis = Vector.foldr op:: [] (VecSpace.basis (Vector.sub (bSpaces, p)))
              val hBasis = Vector.foldr op:: [] (Vector.sub (hBasisVecs, p))
              val cBasis = Vector.foldr op:: [] (VecSpace.basis (Vector.sub (cSpaces, p)))
              val nB = List.length bBasis
              val nH = List.length hBasis
              val nC = List.length cBasis
              val allBasis = bBasis @ hBasis @ cBasis
              val splitVs = VecSpace.withBasis (ctx, dp, allBasis)
            in
              {splitVs = splitVs, nB = nB, nH = nH, nC = nC,
               bBasis = Vector.fromList bBasis, hBasis = Vector.fromList hBasis,
               cBasis = Vector.fromList cBasis}
            end)

        (* Homotopy `h_p : E^p -> E^{p-1}` (`p >= 1`): maps `B^p` via `(b_1|_{C^{p-1}})^{-1}`, kills `H^p (+) C^p`. *)
        val homotopyMats =
          Vector.tabulate (workDeg + 1, fn p =>
            if p = 0 then matZero (ctx, Vector.sub (eDims, 0), 0)
            else
              let
                val dp = Vector.sub (eDims, p)
                val dpPrev = Vector.sub (eDims, p - 1)
                val prevC = #cBasis (Vector.sub (sdrSplit, p - 1))
                val nCprev = Vector.length prevC
                val curB = #bBasis (Vector.sub (sdrSplit, p))
                val nBcur = Vector.length curB
                val b1Prev = Vector.sub (b1Mats, p - 1)
              in
                if nBcur = 0 orelse nCprev = 0 then matZero (ctx, dp, dpPrev)
                else
                  let
                    (* Matrix of `b_1` restricted to `C^{p-1} -> B^p` *)
                    val bVsCur = VecSpace.withBasis (ctx, dp, Vector.foldr op:: [] curB)
                    val b1OnC =
                      Vector.tabulate (nCprev, fn i =>
                        VecSpace.coordinates (bVsCur, vecMatMul (ctx, Vector.sub (prevC, i), b1Prev)))
                    val invB1OnC = Option.valOf (MatCtx.invOpt ctx b1OnC)
                    (* Express `h_p` on all basis elements of `E^p` *)
                    val sp = Vector.sub (sdrSplit, p)
                    val cMatPrev = prevC
                    val bToPrev = matMulSafe (ctx, invB1OnC, cMatPrev, dpPrev)
                  in
                    Vector.tabulate (dp, fn i =>
                      let
                        val coords = VecSpace.coordinates (#splitVs sp, vecBasis (ctx, dp, i))
                        val bPart = Vector.tabulate (nBcur, fn j => Vector.sub (coords, j))
                      in
                        vecMatMul (ctx, bPart, bToPrev)
                      end)
                  end
              end)

        fun applyIncl (p : int, v : 'k vector) : 'k vector =
          let
            val hB = Vector.sub (hBasisVecs, p)
            val nH = Vector.length hB
            val dp = Vector.sub (eDims, p)
            fun go (i, acc) =
              if i >= nH then acc
              else
                let val vi = Vector.sub (v, i)
                in
                  if isZeroK vi then go (i + 1, acc)
                  else go (i + 1, vecAdd (ctx, acc, vecScale (ctx, vi, Vector.sub (hB, i))))
                end
          in
            go (0, vecZero (ctx, dp))
          end

        fun applyProj (p : int, x : 'k vector) : 'k vector =
          let
            val sp = Vector.sub (sdrSplit, p)
            val nH = #nH sp
          in
            if nH = 0 then Vector.fromList []
            else
              let
                val coords = VecSpace.coordinates (#splitVs sp, x)
                val nB = #nB sp
              in
                Vector.tabulate (nH, fn i => Vector.sub (coords, nB + i))
              end
          end

        fun applyNegHomotopy (p : int, x : 'k vector) : 'k vector =
          if p <= 0 then vecZero (ctx, 0)
          else vecNeg (ctx, vecMatMul (ctx, x, Vector.sub (homotopyMats, p)))

        (* Shifted DG product `b_2(s f, s g) = (-1)^p * s(f * g)` for `f in E^p`, `g in E^q`. *)
        fun applyB2 (p : int, fVec : 'k vector, q : int, gVec : 'k vector) : int * 'k vector =
          let
            val degOut = p + q
          in
            if degOut > workDeg then (degOut, Vector.fromList [])
            else
              let
                val fMats = unpackE (p, fVec)
                val gMats = unpackE (q, gVec)
                val numOut = workDeg - degOut + 1
                val signP = if p mod 2 = 0 then oneK else negOneK
                val prodMats =
                  Vector.tabulate (numOut, fn k =>
                    let
                      val fkq = Vector.sub (fMats, k + q) (* P_{k+p+q} -> P_{k+q} *)
                      val gk = Vector.sub (gMats, k)      (* P_{k+q} -> P_k *)
                      val dPk = #dim (Vector.sub (#projs res, k))
                    in
                      matScale (ctx, signP, matMulSafe (ctx, fkq, gk, dPk))
                    end)
              in
                (degOut, packE (degOut, prodMats))
              end
          end

        (* Merkulov recursive tree evaluation:
           `evalTree (xs, isTop)`:
           - `xs = [(d, v)]` -> `(d, i_d(v))`
           - `xs` of len >= 2 -> `lam = sum_{j=1}^{len-1} b_2(evalTree(left, false), evalTree(right, false))`
           - if `isTop` return `lam`; else return `(deg - 1, -h(lam))` *)
        fun evalTree (xs : (int * 'k vector) list, isTop : bool) : int * 'k vector =
          case xs of
            [] => (0, Vector.fromList [])
          | [(d, v)] => (d, applyIncl (d, v))
          | _ =>
              let
                val len = List.length xs
                val sumDeg = List.foldl (fn ((d, _), acc) => acc + d) 0 xs
                val lamDeg = sumDeg + 2 - len
              in
                if lamDeg < 0 orelse lamDeg > workDeg then (lamDeg, Vector.fromList [])
                else
                  let
                    val dLam = Vector.sub (eDims, lamDeg)
                    fun sumSplits (j, acc) =
                      if j >= len then acc
                      else
                        let
                          val left = List.take (xs, j)
                          val right = List.drop (xs, j)
                          val (dpL, vL) = evalTree (left, false)
                          val (dpR, vR) = evalTree (right, false)
                        in
                          if dpL < 0 orelse dpR < 0 orelse dpL > workDeg orelse dpR > workDeg
                             orelse Vector.length vL <> Vector.sub (eDims, dpL)
                             orelse Vector.length vR <> Vector.sub (eDims, dpR) then
                            sumSplits (j + 1, acc)
                          else
                            let val (_, prodV) = applyB2 (dpL, vL, dpR, vR)
                            in sumSplits (j + 1, vecAdd (ctx, acc, prodV)) end
                        end
                    val lamV = sumSplits (1, vecZero (ctx, dLam))
                  in
                    if isTop then (lamDeg, lamV)
                    else
                      if lamDeg - 1 < 0 then (lamDeg - 1, Vector.fromList [])
                      else (lamDeg - 1, applyNegHomotopy (lamDeg, lamV))
                  end
              end

        fun makeMap (arity : int) : 'k a_infinity_map =
          {
            arity = arity,
            maxTotalDeg = maxTotalDeg,
            eval = fn inputs =>
              let
                val () =
                  if List.length inputs <> arity then
                    E.raiseError (E.DimensionMismatch, "BasicAlg.aInfinityMaps.eval",
                      "expected " ^ Int.toString arity ^ " arguments")
                  else ()
                val sumDeg = List.foldl (fn ((d, _), acc) => acc + d) 0 inputs
                val outDeg = sumDeg + 2 - arity
                val validInputs =
                  List.all (fn (d, v) =>
                    d >= 0 andalso d <= maxTotalDeg andalso Vector.length v = Vector.sub (hDims, d)) inputs
              in
                if outDeg < 0 orelse outDeg > maxTotalDeg then
                  vecZero (ctx, 0)
                else if not validInputs then
                  vecZero (ctx, Vector.sub (hDims, outDeg))
                else
                  let
                    val (_, lamV) = evalTree (inputs, true)
                    val projV = applyProj (outDeg, lamV)
                    (* Inverse decalage sign: `(-1)^{sum_{i=0}^{k-1} (k - 1 - i) * d_i}` *)
                    fun decSign ([], _, acc) = acc
                      | decSign ((d, _) :: rest, i, acc) =
                          decSign (rest, i + 1, (acc + (arity - 1 - i) * d) mod 2)
                    val parity = decSign (inputs, 0, 0)
                  in
                    if parity = 1 then vecNeg (ctx, projV) else projV
                  end
              end
          }
      in
        List.tabulate (maxArity - 1, fn idx => makeMap (idx + 2))
      end

  fun verifyStasheff (ctx : 'k RC.field_ctx, maps : 'k a_infinity_map list,
                      inputs : (int * 'k vector) list) : bool =
    let
      val n = List.length inputs
    in
      if n < 3 then true
      else
        let
          fun findMap k =
            case List.find (fn m => #arity m = k) maps of
              SOME mp => mp
            | NONE =>
                E.raiseError (E.Domain, "BasicAlg.verifyStasheff",
                  "missing A_infinity map m_" ^ Int.toString k)
          val sumDeg = List.foldl (fn ((d, _), acc) => acc + d) 0 inputs
          val targetDeg = sumDeg + 3 - n
          (* Enumerate all `(r, s, t)` with `r >= 0, t >= 0, s >= 2, r + s + t = n, u = r + 1 + t >= 2` *)
          val terms =
            let
              fun loopS (s, acc) =
                if s >= n then acc
                else
                  let
                    val u = n - s + 1
                    val ms = findMap s
                    val mu = findMap u
                    fun loopR (r, a2) =
                      if r > n - s then a2
                      else
                        let
                          val t = n - r - s
                          val pre = List.take (inputs, r)
                          val midIn = List.take (List.drop (inputs, r), s)
                          val post = List.drop (inputs, r + s)
                          val midDeg = List.foldl (fn ((d, _), a) => a + d) 0 midIn + 2 - s
                          val midVal = #eval ms midIn
                          val outVal = #eval mu (pre @ [(midDeg, midVal)] @ post)
                          (* Keller sign: `(-1)^{r + s*t + s * sum_{i < r} deg_i}` *)
                          val preDegSum = List.foldl (fn ((d, _), a) => a + d) 0 pre
                          val expMod2 = (r + s * t + s * preDegSum) mod 2
                          val signed = if expMod2 = 1 then vecNeg (ctx, outVal) else outVal
                        in
                          loopR (r + 1, signed :: a2)
                        end
                  in
                    loopS (s + 1, loopR (0, acc))
                  end
            in
              loopS (2, [])
            end
          val nonEmpty = List.filter (fn v => Vector.length v > 0) terms
        in
          case nonEmpty of
            [] => true
          | first :: rest =>
              let
                val total = List.foldl (fn (v, acc) => vecAdd (ctx, acc, v)) first rest
              in
                vecIsZero (ctx, total)
              end
        end
    end
end
