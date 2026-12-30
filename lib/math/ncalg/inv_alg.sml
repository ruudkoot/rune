(* Brooksbank-Wilson algebras with involution (`H96`): `*`-algebras, adjoint
   algebras of systems of reflexive bilinear forms, Cohen-Ivanyos-Wales
   Jacobson radical across all characteristics, Taft `*`-invariant Wedderburn
   decomposition, Brooksbank-Wilson classification of simple `*`-algebras into
   `SymplecticStar` / `OrthogonalStar` / `UnitaryStar` / `ExchangeStar`, and
   isometry / pseudo-isometry group generators over finite fields.

   Implements: INV_ALG *)
structure InvAlg :> INV_ALG =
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

  datatype star_simple_type =
      SymplecticStar
    | OrthogonalStar
    | UnitaryStar
    | ExchangeStar

  datatype star_kind =
      TransposeStar
    | AdjointFormStar
    | GroupInvolutionStar
    | ExplicitStar

  type 'k mat_rep = {
    deg : int,
    basisMats : 'k MatCtx.mat vector
  }

  type 'k t = {
    ctx : 'k RC.field_ctx,
    dim : int,
    mulTables : 'k MatCtx.mat vector,
    starMat : 'k MatCtx.mat,
    starKind : star_kind,
    oneCoordsOpt : 'k vector option,
    matRepOpt : 'k mat_rep option
  }

  type 'k elt = 'k vector

  type 'k simple_star_factor = {
    factor : 'k t,
    starType : star_simple_type,
    dim : int,
    idempotent : 'k elt,
    formOpt : 'k MatCtx.mat option,
    fieldInvolutionOpt : ('k -> 'k) option
  }

  type 'k taft_decomp = {
    radicalBasis : 'k elt vector,
    semisimpleSubalg : 'k t,
    simpleSummands : 'k simple_star_factor list,
    isRecognised : bool
  }

  type 'k isometry_group = {
    degree : int,
    generators : 'k MatCtx.mat list,
    forms : 'k MatCtx.mat list,
    isPseudoIsometry : bool
  }

  (* ---- Vector & matrix utilities ---- *)

  fun isChar2 (ctx : 'k RC.field_ctx) : bool =
    let val r = #ring ctx
    in #isZero r (#add r (#one r, #one r)) end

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

  fun matEqual (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        if i >= Vector.length a then true
        else vecEqual (ctx, Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun idMat (ctx : 'k RC.field_ctx, n : int) : 'k MatCtx.mat =
    let val r = #ring ctx
    in Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then #one r else #zero r)) end

  fun zeroMat (ctx : 'k RC.field_ctx, rows : int, cols : int) : 'k MatCtx.mat =
    let val z = #zero (#ring ctx)
    in Vector.tabulate (rows, fn _ => Vector.tabulate (cols, fn _ => z)) end

  fun scaleMat (ctx : 'k RC.field_ctx, c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val mulK = #mul (#ring ctx)
    in Vector.map (fn row => Vector.map (fn x => mulK (c, x)) row) m end

  fun matTrace (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat) : 'k =
    let
      val r = #ring ctx
      val addK = #add r
      val n = Vector.length m
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, addK (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, #zero r)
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

  fun checkSquareMat (oper : string, m : 'k MatCtx.mat) : int =
    let val n = Vector.length m
    in
      Vector.app (fn row =>
        if Vector.length row <> n then
          E.raiseError (E.DimensionMismatch, oper, "matrix must be square")
        else ()) m;
      n
    end

  fun flattenMat (m : 'k MatCtx.mat) : 'k vector =
    let
      val rows = Vector.length m
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (rows * cols, fn idx => Vector.sub (Vector.sub (m, idx div cols), idx mod cols))
    end

  fun unflattenMat (rows : int, cols : int, v : 'k vector) : 'k MatCtx.mat =
    Vector.tabulate (rows, fn i => Vector.tabulate (cols, fn j => Vector.sub (v, i * cols + j)))

  fun rawMul (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector, x : 'k vector, y : 'k vector) : 'k vector =
    let
      val d = Vector.length tables
      val isZeroK = #isZero (#ring ctx)
      fun loop (j, acc) =
        if j >= d then acc
        else
          let val yj = Vector.sub (y, j)
          in
            if isZeroK yj then loop (j + 1, acc)
            else loop (j + 1, vecAdd (ctx, acc, vecScale (ctx, yj, vecMatMul (ctx, x, Vector.sub (tables, j)))))
          end
    in
      loop (0, vecZero (ctx, d))
    end

  fun rightMulMat (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector, x : 'k vector) : 'k MatCtx.mat =
    let
      val d = Vector.length tables
      val isZeroK = #isZero (#ring ctx)
      val r = #ring ctx
      fun loop (j, acc) =
        if j >= d then acc
        else
          let val xj = Vector.sub (x, j)
          in
            if isZeroK xj then loop (j + 1, acc)
            else loop (j + 1, MatCtx.add r (acc, scaleMat (ctx, xj, Vector.sub (tables, j))))
          end
    in
      loop (0, zeroMat (ctx, d, d))
    end

  fun findOneOpt (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector) : 'k vector option =
    let
      val d = Vector.length tables
      val r = #ring ctx
      val zeroK = #zero r
      val oneK = #one r
    in
      if d = 0 then SOME (Vector.fromList [])
      else
        let
          val eqMat =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (d * d, fn idx =>
                let val j = idx div d val k = idx mod d
                in Vector.sub (Vector.sub (Vector.sub (tables, j), i), k) end))
          val rhs =
            Vector.fromList [
              Vector.tabulate (d * d, fn idx =>
                let val j = idx div d val k = idx mod d
                in if j = k then oneK else zeroK end)
            ]
        in
          case MatCtx.inverseImage ctx (eqMat, rhs) of
            NONE => NONE
          | SOME sol =>
              let
                val u = Vector.sub (sol, 0)
                fun chk i =
                  if i >= d then true
                  else
                    let val ei = vecBasis (ctx, d, i)
                    in
                      vecEqual (ctx, rawMul (ctx, tables, u, ei), ei)
                      andalso vecEqual (ctx, rawMul (ctx, tables, ei, u), ei)
                      andalso chk (i + 1)
                    end
              in
                if chk 0 then SOME u else NONE
              end
        end
    end

  fun checkAssociative (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector) : bool =
    let
      val d = Vector.length tables
      val r = #ring ctx
      fun chkI i =
        if i >= d then true
        else
          let
            val ri = Vector.sub (tables, i)
            fun chkJ j =
              if j >= d then true
              else
                let
                  val rj = Vector.sub (tables, j)
                  val ij = Vector.sub (rj, i) (* e_i * e_j *)
                  val rij = rightMulMat (ctx, tables, ij)
                in
                  matEqual (ctx, rij, MatCtx.mul r (ri, rj)) andalso chkJ (j + 1)
                end
          in
            chkJ 0 andalso chkI (i + 1)
          end
    in
      chkI 0
    end

  fun checkInvolutionRaw (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector, starMat : 'k MatCtx.mat) : bool =
    let
      val d = Vector.length tables
      val r = #ring ctx
    in
      matEqual (ctx, MatCtx.mul r (starMat, starMat), idMat (ctx, d)) andalso
      let
        fun chkI i =
          if i >= d then true
          else
            let
              val si = Vector.sub (starMat, i)
              fun chkJ j =
                if j >= d then true
                else
                  let
                    val sj = Vector.sub (starMat, j)
                    val eij = Vector.sub (Vector.sub (tables, j), i)
                    val lhs = vecMatMul (ctx, eij, starMat)
                    val rhs = rawMul (ctx, tables, sj, si)
                  in
                    vecEqual (ctx, lhs, rhs) andalso chkJ (j + 1)
                  end
            in
              chkJ 0 andalso chkI (i + 1)
            end
      in
        chkI 0
      end
    end

  (* ---- Construction and inspection ---- *)

  fun fromMulTablesAndStar (ctx : 'k RC.field_ctx, mulTables : 'k MatCtx.mat vector, starMat : 'k MatCtx.mat) : 'k t =
    let
      val d = Vector.length mulTables
      val () =
        Vector.app (fn m =>
          if checkSquareMat ("InvAlg.fromMulTablesAndStar", m) <> d then
            E.raiseError (E.DimensionMismatch, "InvAlg.fromMulTablesAndStar", "multiplication table size mismatch")
          else ()) mulTables
      val () =
        if checkSquareMat ("InvAlg.fromMulTablesAndStar", starMat) <> d then
          E.raiseError (E.DimensionMismatch, "InvAlg.fromMulTablesAndStar", "starMat dimension mismatch")
        else ()
      val () =
        if not (checkAssociative (ctx, mulTables)) then
          E.raiseError (E.Domain, "InvAlg.fromMulTablesAndStar", "multiplication tables are not associative")
        else if not (checkInvolutionRaw (ctx, mulTables, starMat)) then
          E.raiseError (E.Domain, "InvAlg.fromMulTablesAndStar", "starMat is not an order-2 anti-automorphism")
        else ()
    in
      {
        ctx = ctx,
        dim = d,
        mulTables = mulTables,
        starMat = starMat,
        starKind = ExplicitStar,
        oneCoordsOpt = findOneOpt (ctx, mulTables),
        matRepOpt = NONE
      }
    end

  fun fromMatrixGensAndStar (bdg : budget)
      (ctx : 'k RC.field_ctx, deg : int, gens : 'k MatCtx.mat list, starFn : 'k MatCtx.mat -> 'k MatCtx.mat) : 'k t =
    let
      val r = #ring ctx
      val () =
        if deg < 0 then
          E.raiseError (E.Domain, "InvAlg.fromMatrixGensAndStar", "matrix degree must be non-negative")
        else if deg > #maxMatrixDim (#math bdg) then
          E.raiseError (E.Budget, "InvAlg.fromMatrixGensAndStar", "matrix degree exceeds maxMatrixDim")
        else
          List.app (fn m =>
            if checkSquareMat ("InvAlg.fromMatrixGensAndStar", m) <> deg then
              E.raiseError (E.DimensionMismatch, "InvAlg.fromMatrixGensAndStar", "generator matrix size mismatch")
            else ()) gens
      val maxDim = #maxAlgDim bdg
      val flatDim = deg * deg
      (* Spin unital *-subalgebra of M_deg(K) *)
      fun tryAdd (m : 'k MatCtx.mat, vs : 'k VecSpace.t, matsRev : 'k MatCtx.mat list)
          : 'k VecSpace.t * 'k MatCtx.mat list * bool =
        let val fm = flattenMat m
        in
          if VecSpace.member (vs, fm) then (vs, matsRev, false)
          else
            let val nextDim = VecSpace.dimension vs + 1
            in
              if nextDim > maxDim then
                E.raiseError (E.Budget, "InvAlg.fromMatrixGensAndStar",
                  "spun *-algebra dimension exceeds maxAlgDim (" ^ Int.toString maxDim ^ ")")
              else
                let
                  val newList = m :: matsRev
                  val newVs = VecSpace.withBasis (ctx, flatDim, List.map flattenMat (List.rev newList))
                in
                  (newVs, newList, true)
                end
            end
        end
      val seeds =
        if deg = 0 then []
        else idMat (ctx, deg) :: gens
      val (vs0, mats0) =
        List.foldl (fn (m, (vs, ms)) =>
          let val (vs', ms', _) = tryAdd (m, vs, ms) in (vs', ms') end)
          (VecSpace.zeroSpace (ctx, flatDim), []) seeds
      fun spin (vs, matsRev) =
        let
          val curMats = List.rev matsRev
          (* Close under starFn *)
          val (vs1, mats1, ch1) =
            List.foldl (fn (m, (vAcc, mAcc, ch)) =>
              let
                val sm = starFn m
                val () =
                  if checkSquareMat ("InvAlg.fromMatrixGensAndStar", sm) <> deg then
                    E.raiseError (E.DimensionMismatch, "InvAlg.fromMatrixGensAndStar", "starFn returned wrong matrix size")
                  else if not (matEqual (ctx, starFn sm, m)) then
                    E.raiseError (E.Domain, "InvAlg.fromMatrixGensAndStar", "starFn is not involutive")
                  else ()
                val (v', m', added) = tryAdd (sm, vAcc, mAcc)
              in
                (v', m', ch orelse added)
              end) (vs, matsRev, false) curMats
          (* Close under multiplication *)
          val curMats1 = List.rev mats1
          val (vs2, mats2, ch2) =
            List.foldl (fn (a, st1) =>
              List.foldl (fn (b, (vAcc, mAcc, ch)) =>
                let val (v', m', added) = tryAdd (MatCtx.mul r (a, b), vAcc, mAcc)
                in (v', m', ch orelse added) end) st1 curMats1)
              (vs1, mats1, ch1) curMats1
        in
          if ch2 then spin (vs2, mats2)
          else (vs2, Vector.fromList (List.rev mats2))
        end
      val (finalVs, basisMats) = spin (vs0, mats0)
      val d = Vector.length basisMats
      val mulTables =
        Vector.tabulate (d, fn j =>
          let val bj = Vector.sub (basisMats, j)
          in
            Vector.tabulate (d, fn i =>
              VecSpace.coordinates (finalVs, flattenMat (MatCtx.mul r (Vector.sub (basisMats, i), bj))))
          end)
      val starMat =
        Vector.tabulate (d, fn i =>
          VecSpace.coordinates (finalVs, flattenMat (starFn (Vector.sub (basisMats, i)))))
      val () =
        if not (checkInvolutionRaw (ctx, mulTables, starMat)) then
          E.raiseError (E.Domain, "InvAlg.fromMatrixGensAndStar",
            "starFn violates anti-automorphism law (x * y)* = y* * x*")
        else ()
      val isTrans =
        Vector.all (fn m => matEqual (ctx, starFn m, MatCtx.transpose m)) basisMats
      val oneCoords =
        if deg = 0 then SOME (Vector.fromList [])
        else SOME (VecSpace.coordinates (finalVs, flattenMat (idMat (ctx, deg))))
    in
      {
        ctx = ctx,
        dim = d,
        mulTables = mulTables,
        starMat = starMat,
        starKind = if isTrans then TransposeStar else ExplicitStar,
        oneCoordsOpt = oneCoords,
        matRepOpt = SOME {deg = deg, basisMats = basisMats}
      }
    end

  fun isReflexiveForm (ctx : 'k RC.field_ctx, f : 'k MatCtx.mat) : bool =
    let
      val ft = MatCtx.transpose f
      val negF = Vector.map (fn row => Vector.map (#neg (#ring ctx)) row) f
    in
      matEqual (ctx, ft, f) orelse matEqual (ctx, ft, negF)
    end

  (* Brooksbank-Wilson adjoint *-algebra:
     `Adj(F_1, ..., F_m) = {(X, Y) in M_n(K) x M_n(K)^op : X * F_k = F_k * Y^T for all k}`
     with multiplication `(X1, Y1)(X2, Y2) = (X1*X2, Y2*Y1)` and involution `(X, Y)* = (Y, X)`. *)
  fun adjointAlgebra (bdg : budget) (ctx : 'k RC.field_ctx, forms : 'k MatCtx.mat list) : 'k t =
    let
      val r = #ring ctx
      val isZeroK = #isZero r
      val negK = #neg r
      val () =
        if List.null forms then
          E.raiseError (E.Domain, "InvAlg.adjointAlgebra", "forms list must be non-empty")
        else ()
      val n = checkSquareMat ("InvAlg.adjointAlgebra", List.hd forms)
      val () =
        if n < 1 then
          E.raiseError (E.Domain, "InvAlg.adjointAlgebra", "form dimension must be >= 1")
        else if n > #maxMatrixDim (#math bdg) then
          E.raiseError (E.Budget, "InvAlg.adjointAlgebra", "form dimension exceeds maxMatrixDim")
        else
          List.app (fn f =>
            if checkSquareMat ("InvAlg.adjointAlgebra", f) <> n then
              E.raiseError (E.DimensionMismatch, "InvAlg.adjointAlgebra", "form matrix dimensions do not match")
            else if not (isReflexiveForm (ctx, f)) then
              E.raiseError (E.Domain, "InvAlg.adjointAlgebra", "forms must be reflexive (symmetric or skew-symmetric)")
            else ()) forms
      val n2 = n * n
      val numVars = 2 * n2
      (* Build sparse linear system `X * F_k - F_k * Y^T = 0` for each form `F_k`.
         Var `i*n + j` = `X[i, j]`; var `n2 + i*n + j` = `Y[i, j]`.
         Equation `(k, i, j)`: `sum_t X[i, t] * F_k[t, j] - sum_t F_k[i, t] * Y[j, t] = 0`. *)
      val numForms = List.length forms
      val numEqs = numForms * n2
      val triplets =
        let
          fun loopForms (_, [], acc) = acc
            | loopForms (k, f :: rest, acc) =
                let
                  val baseRow = k * n2
                  fun loopI (i, a1) =
                    if i >= n then a1
                    else
                      let
                        fun loopJ (j, a2) =
                          if j >= n then a2
                          else
                            let
                              val eqRow = baseRow + i * n + j
                              fun loopT (t, a3) =
                                if t >= n then a3
                                else
                                  let
                                    val ftj = Vector.sub (Vector.sub (f, t), j)
                                    val fit = Vector.sub (Vector.sub (f, i), t)
                                    val a4 =
                                      if isZeroK ftj then a3
                                      else (eqRow, i * n + t, ftj) :: a3
                                    val a5 =
                                      if isZeroK fit then a4
                                      else (eqRow, n2 + j * n + t, negK fit) :: a4
                                  in
                                    loopT (t + 1, a5)
                                  end
                            in
                              loopJ (j + 1, loopT (0, a2))
                            end
                      in
                        loopI (i + 1, loopJ (0, a1))
                      end
                in
                  loopForms (k + 1, rest, loopI (0, acc))
                end
        in
          loopForms (0, forms, [])
        end
      val csr = SparseExactCore.fromTriplets r {rows = numEqs, cols = numVars, entries = triplets}
      val basisList = SparseExactCore.rightNullspace SparseExactCore.defaultBudget ctx csr
      val d = List.length basisList
      val () =
        if d > #maxAlgDim bdg then
          E.raiseError (E.Budget, "InvAlg.adjointAlgebra",
            "adjoint algebra dimension " ^ Int.toString d ^ " exceeds maxAlgDim (" ^ Int.toString (#maxAlgDim bdg) ^ ")")
        else ()
      val basisVs = VecSpace.withBasis (ctx, numVars, basisList)
      val basisPairs =
        Vector.fromList (List.map (fn v =>
          let
            val x = unflattenMat (n, n, Vector.tabulate (n2, fn i => Vector.sub (v, i)))
            val y = unflattenMat (n, n, Vector.tabulate (n2, fn i => Vector.sub (v, n2 + i)))
          in (x, y) end) basisList)
      fun packPair (x : 'k MatCtx.mat, y : 'k MatCtx.mat) : 'k vector =
        let
          val fx = flattenMat x
          val fy = flattenMat y
        in
          Vector.tabulate (numVars, fn i =>
            if i < n2 then Vector.sub (fx, i) else Vector.sub (fy, i - n2))
        end
      val mulTables =
        Vector.tabulate (d, fn j =>
          let val (xj, yj) = Vector.sub (basisPairs, j)
          in
            Vector.tabulate (d, fn i =>
              let val (xi, yi) = Vector.sub (basisPairs, i)
              in
                VecSpace.coordinates (basisVs,
                  packPair (MatCtx.mul r (xi, xj), MatCtx.mul r (yj, yi)))
              end)
          end)
      val starMat =
        Vector.tabulate (d, fn i =>
          let val (xi, yi) = Vector.sub (basisPairs, i)
          in VecSpace.coordinates (basisVs, packPair (yi, xi)) end)
      val idN = idMat (ctx, n)
      val oneCoordsOpt = VecSpace.coordinatesOpt (basisVs, packPair (idN, idN))
      (* Check if X-projection is faithful (true for all non-degenerate systems) *)
      val xFlat = Vector.map (fn (x, _) => flattenMat x) basisPairs
      val xFaithful = d = 0 orelse MatCtx.rank ctx xFlat = d
      val matRep =
        if xFaithful then
          {deg = n, basisMats = Vector.map #1 basisPairs}
        else
          {deg = 2 * n, basisMats = Vector.map (fn (x, y) => MatCtx.directSum r [x, MatCtx.transpose y]) basisPairs}
    in
      {
        ctx = ctx,
        dim = d,
        mulTables = mulTables,
        starMat = starMat,
        starKind = AdjointFormStar,
        oneCoordsOpt = oneCoordsOpt,
        matRepOpt = SOME matRep
      }
    end

  fun adjointOfPolarSpace (bdg : budget) (space : 'k PolarSpace.t) : 'k t =
    let
      val () =
        if not (PolarSpace.isNondegenerate space) then
          E.raiseError (E.Domain, "InvAlg.adjointOfPolarSpace", "polar space must be non-degenerate")
        else ()
      val ctx = PolarSpace.field space
      val f = PolarSpace.gramMatrix space
    in
      case PolarSpace.kind space of
        PolarSpace.Unitary =>
          (* Check whether unitary involution sigma is trivial on K *)
          if matEqual (ctx, f, MatCtx.transpose f) then
            adjointAlgebra bdg (ctx, [f])
          else
            E.raiseError (E.Unsupported, "InvAlg.adjointOfPolarSpace",
              "non-trivial semilinear unitary involution requires restriction of scalars to fixed subfield")
      | _ => adjointAlgebra bdg (ctx, [f])
    end

  fun fromGroupInvolution (bdg : budget)
      (ctx : 'k RC.field_ctx, gCtx : 'g RC.group_ctx, elems : 'g vector) : 'k t =
    let
      val n = Vector.length elems
      val r = #ring ctx
      val zeroK = #zero r
      val oneK = #one r
      val () =
        if n < 1 then
          E.raiseError (E.Domain, "InvAlg.fromGroupInvolution", "group element vector must be non-empty")
        else if n > #maxGroupOrder bdg orelse n > #maxAlgDim bdg then
          E.raiseError (E.Budget, "InvAlg.fromGroupInvolution", "group order exceeds budget")
        else ()
      val eqG = #equal gCtx
      fun findIdx (g : 'g) : int option =
        let
          fun go i =
            if i >= n then NONE
            else if eqG (Vector.sub (elems, i), g) then SOME i
            else go (i + 1)
        in
          go 0
        end
      (* Validate no duplicates *)
      val () =
        let
          fun chk i =
            if i >= n then ()
            else
              let
                fun inner j =
                  if j >= n then ()
                  else if eqG (Vector.sub (elems, i), Vector.sub (elems, j)) then
                    E.raiseError (E.Domain, "InvAlg.fromGroupInvolution", "duplicate group element")
                  else inner (j + 1)
              in
                inner (i + 1); chk (i + 1)
              end
        in
          chk 0
        end
      val idIdx =
        case findIdx (#identity gCtx) of
          SOME idx => idx
        | NONE => E.raiseError (E.Domain, "InvAlg.fromGroupInvolution", "identity element missing from group")
      val mulTables =
        Vector.tabulate (n, fn j =>
          let val gj = Vector.sub (elems, j)
          in
            Vector.tabulate (n, fn i =>
              let
                val prod = #mul gCtx (Vector.sub (elems, i), gj)
                val target =
                  case findIdx prod of
                    SOME idx => idx
                  | NONE => E.raiseError (E.Domain, "InvAlg.fromGroupInvolution", "elements not closed under group product")
              in
                Vector.tabulate (n, fn k => if k = target then oneK else zeroK)
              end)
          end)
      val starMat =
        Vector.tabulate (n, fn i =>
          let
            val invG = #inv gCtx (Vector.sub (elems, i))
            val target =
              case findIdx invG of
                SOME idx => idx
              | NONE => E.raiseError (E.Domain, "InvAlg.fromGroupInvolution", "elements not closed under inversion")
          in
            Vector.tabulate (n, fn k => if k = target then oneK else zeroK)
          end)
    in
      {
        ctx = ctx,
        dim = n,
        mulTables = mulTables,
        starMat = starMat,
        starKind = GroupInvolutionStar,
        oneCoordsOpt = SOME (vecBasis (ctx, n, idIdx)),
        matRepOpt = NONE
      }
    end

  fun verifyInvolution (alg : 'k t) : bool =
    checkInvolutionRaw (#ctx alg, #mulTables alg, #starMat alg)

  fun field (alg : 'k t) : 'k RC.field_ctx = #ctx alg
  fun dim (alg : 'k t) : int = #dim alg
  fun degreeOpt (alg : 'k t) : int option = Option.map #deg (#matRepOpt alg)
  fun starKind (alg : 'k t) : star_kind = #starKind alg

  fun basis (alg : 'k t) : 'k elt vector =
    Vector.tabulate (#dim alg, fn i => vecBasis (#ctx alg, #dim alg, i))

  fun zero (alg : 'k t) : 'k elt = vecZero (#ctx alg, #dim alg)
  fun oneOpt (alg : 'k t) : 'k elt option = #oneCoordsOpt alg

  fun fromCoords (alg : 'k t, cs : 'k vector) : 'k elt =
    if Vector.length cs <> #dim alg then
      E.raiseError (E.DimensionMismatch, "InvAlg.fromCoords", "coordinate length mismatch")
    else cs

  fun toCoords (_ : 'k t, x : 'k elt) : 'k vector = x

  fun toMatrixOpt (alg : 'k t, x : 'k elt) : 'k MatCtx.mat option =
    case #matRepOpt alg of
      NONE => NONE
    | SOME {deg, basisMats} =>
        let
          val ctx = #ctx alg
          val r = #ring ctx
          val isZeroK = #isZero r
          val d = #dim alg
          fun loop (i, acc) =
            if i >= d then acc
            else
              let val xi = Vector.sub (x, i)
              in
                if isZeroK xi then loop (i + 1, acc)
                else loop (i + 1, MatCtx.add r (acc, scaleMat (ctx, xi, Vector.sub (basisMats, i))))
              end
        in
          SOME (loop (0, zeroMat (ctx, deg, deg)))
        end

  (* ---- Arithmetic and involution subspaces ---- *)

  fun add (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt = vecAdd (#ctx alg, x, y)
  fun sub (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt = vecSub (#ctx alg, x, y)
  fun neg (alg : 'k t, x : 'k elt) : 'k elt = vecNeg (#ctx alg, x)
  fun scale (alg : 'k t, c : 'k, x : 'k elt) : 'k elt = vecScale (#ctx alg, c, x)
  fun mul (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt = rawMul (#ctx alg, #mulTables alg, x, y)
  fun star (alg : 'k t, x : 'k elt) : 'k elt = vecMatMul (#ctx alg, x, #starMat alg)

  fun isSymmetric (alg : 'k t, x : 'k elt) : bool =
    vecEqual (#ctx alg, star (alg, x), x)

  fun isSkewSymmetric (alg : 'k t, x : 'k elt) : bool =
    vecEqual (#ctx alg, star (alg, x), neg (alg, x))

  fun isUnitaryElt (alg : 'k t, x : 'k elt) : bool =
    case #oneCoordsOpt alg of
      NONE => false
    | SOME u =>
        let val sx = star (alg, x)
        in
          vecEqual (#ctx alg, mul (alg, x, sx), u)
          andalso vecEqual (#ctx alg, mul (alg, sx, x), u)
        end

  fun symmetricSpace (alg : 'k t) : 'k VecSpace.t =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val d = #dim alg
      val kMat = MatCtx.ker ctx (MatCtx.subMat r (#starMat alg, idMat (ctx, d)))
    in
      VecSpace.fromGenerators (ctx, d, Vector.foldr op:: [] kMat)
    end

  fun skewSymmetricSpace (alg : 'k t) : 'k VecSpace.t =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val d = #dim alg
      val kMat = MatCtx.ker ctx (MatCtx.add r (#starMat alg, idMat (ctx, d)))
    in
      VecSpace.fromGenerators (ctx, d, Vector.foldr op:: [] kMat)
    end

  (* ---- Subalgebra & quotient helpers for radical and Taft decomposition ---- *)

  fun algPow (alg : 'k t, x : 'k elt, e : IntInf.int) : 'k elt =
    let
      val zeroI = IntInf.fromInt 0
      val oneI = IntInf.fromInt 1
      val twoI = IntInf.fromInt 2
      fun go (base, ex, acc) =
        if ex = zeroI then acc
        else
          let
            val acc' = if IntInf.rem (ex, twoI) = oneI then mul (alg, acc, base) else acc
            val ex' = IntInf.quot (ex, twoI)
          in
            if ex' = zeroI then acc' else go (mul (alg, base, base), ex', acc')
          end
    in
      if IntInf.<= (e, oneI) then x
      else go (x, IntInf.- (e, oneI), x)
    end

  (* Detect finite subfield degree `e >= 1` for entries of `alg` in char `p > 0`. *)
  fun detectPrimePowerExp (alg : 'k t, p : IntInf.int) : int =
    let
      val r = #ring (#ctx alg)
      val eqK = #equal r
      val isZeroK = #isZero r
      fun powK (c, exp) = RC.pow r (c, exp)
      fun collectEntries () =
        let
          fun addMat (m, acc) =
            Vector.foldl (fn (row, a1) =>
              Vector.foldl (fn (v, a2) => if isZeroK v then a2 else v :: a2) a1 row) acc m
          val s0 = addMat (#starMat alg, [])
        in
          Vector.foldl addMat s0 (#mulTables alg)
        end
      val entries = collectEntries ()
      fun tryE (e, pe) =
        if e > 12 then 1
        else if List.all (fn c => eqK (powK (c, pe), c)) entries then e
        else tryE (e + 1, IntInf.* (pe, p))
    in
      tryE (1, p)
    end

  (* Exact Jacobson radical via Dickson trace form (char 0) and Cohen-Ivanyos-Wales
     Frobenius-commutator iteration (char p > 0, valid for all primes including p = 2). *)
  fun jacobsonRadicalWithExp (alg : 'k t, ffDegOpt : int option) : 'k elt vector =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val d = #dim alg
      val charP = #characteristic r
    in
      if d = 0 then Vector.fromList []
      else if charP = IntInf.fromInt 0 then
        let
          val tables = #mulTables alg
          val gram =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (d, fn j =>
                matTrace (ctx, MatCtx.mul r (Vector.sub (tables, i), Vector.sub (tables, j)))))
          val kMat = MatCtx.ker ctx gram
        in
          kMat
        end
      else
        (* Cohen-Ivanyos-Wales exact radical in char p > 0 *)
        let
          val degE =
            case ffDegOpt of
              SOME e => e
            | NONE => detectPrimePowerExp (alg, charP)
          val pe = IntInf.pow (charP, degE)
          fun minPowerGe (bound : int) : IntInf.int =
            let
              val bInf = IntInf.fromInt bound
              fun go cur = if IntInf.>= (cur, bInf) then cur else go (IntInf.* (cur, pe))
            in
              go pe
            end
          fun iterate (curVs : 'k VecSpace.t) : 'k VecSpace.t =
            let
              val k = VecSpace.dimension curVs
            in
              if k = 0 then curVs
              else
                let
                  val bs = VecSpace.basis curVs
                  (* Commutator subspace [I, I] inside I *)
                  val commGens =
                    let
                      fun outer (i, acc) =
                        if i >= k then acc
                        else
                          let
                            val bi = Vector.sub (bs, i)
                            fun inner (j, a2) =
                              if j >= k then a2
                              else
                                let
                                  val bj = Vector.sub (bs, j)
                                  val c = sub (alg, mul (alg, bi, bj), mul (alg, bj, bi))
                                in
                                  inner (j + 1, c :: a2)
                                end
                          in
                            outer (i + 1, inner (i + 1, acc))
                          end
                    in
                      outer (0, [])
                    end
                  val commVs = VecSpace.fromGenerators (ctx, d, commGens)
                  val qInfo = VecSpace.quotient (curVs, commVs)
                  val qDim = VecSpace.dimension (#quot qInfo)
                  val proj = #projection qInfo
                  val expPow = minPowerGe k
                  (* Map x |-> x^(p^m) mod [I, I] is K-linear because p^m is a power of p^degE *)
                  val phiRows =
                    Vector.tabulate (k, fn i =>
                      let val pwr = algPow (alg, Vector.sub (bs, i), expPow)
                      in MathMap.applyHom (proj, pwr) end)
                  val kerPhi =
                    if qDim = 0 then idMat (ctx, k)
                    else MatCtx.ker ctx phiRows
                  val kerVecs =
                    Vector.foldr (fn (cs, acc) => VecSpace.fromCoordinates (curVs, cs) :: acc) [] kerPhi
                  val kerVs = VecSpace.fromGenerators (ctx, d, kerVecs)
                  (* Largest left/two-sided ideal I_next = {x in I : x * I <= kerVs} *)
                  val qKer = VecSpace.quotient (curVs, kerVs)
                  val qKerDim = VecSpace.dimension (#quot qKer)
                  val projKer = #projection qKer
                in
                  if qKerDim = 0 then curVs
                  else
                    let
                      val eqRows =
                        Vector.tabulate (k, fn i =>
                          let val bi = Vector.sub (bs, i)
                          in
                            Vector.tabulate (k * qKerDim, fn idx =>
                              let
                                val j = idx div qKerDim
                                val t = idx mod qKerDim
                                val pr = MathMap.applyHom (projKer, mul (alg, bi, Vector.sub (bs, j)))
                              in
                                Vector.sub (pr, t)
                              end)
                          end)
                      val nextKer = MatCtx.ker ctx eqRows
                      val nextVecs =
                        Vector.foldr (fn (cs, acc) => VecSpace.fromCoordinates (curVs, cs) :: acc) [] nextKer
                      val nextVs = VecSpace.fromGenerators (ctx, d, nextVecs)
                    in
                      if VecSpace.dimension nextVs = k then curVs
                      else iterate nextVs
                    end
                end
            end
          val full = VecSpace.fullSpace (ctx, d)
          val radVs = iterate full
        in
          VecSpace.basis radVs
        end
    end

  fun jacobsonRadical (_ : budget) (alg : 'k t) : 'k elt vector =
    jacobsonRadicalWithExp (alg, NONE)

  fun subalgebraFromVs (alg : 'k t, vs : 'k VecSpace.t) : 'k t =
    let
      val ctx = #ctx alg
      val sDim = VecSpace.dimension vs
      val bs = VecSpace.basis vs
      val mulTables =
        Vector.tabulate (sDim, fn j =>
          let val bj = Vector.sub (bs, j)
          in
            Vector.tabulate (sDim, fn i =>
              VecSpace.coordinates (vs, mul (alg, Vector.sub (bs, i), bj)))
          end)
      val starMat =
        Vector.tabulate (sDim, fn i =>
          VecSpace.coordinates (vs, star (alg, Vector.sub (bs, i))))
      val matRepOpt =
        case #matRepOpt alg of
          NONE => NONE
        | SOME {deg, ...} =>
            SOME {deg = deg, basisMats = Vector.map (fn b => Option.valOf (toMatrixOpt (alg, b))) bs}
    in
      {
        ctx = ctx,
        dim = sDim,
        mulTables = mulTables,
        starMat = starMat,
        starKind = #starKind alg,
        oneCoordsOpt = findOneOpt (ctx, mulTables),
        matRepOpt = matRepOpt
      }
    end

  fun quotientByStarIdeal (alg : 'k t, idealVs : 'k VecSpace.t)
      : {quot : 'k t, proj : 'k elt -> 'k elt, lift : 'k elt -> 'k elt} =
    let
      val ctx = #ctx alg
      val d = #dim alg
      val full = VecSpace.fullSpace (ctx, d)
      val qInfo = VecSpace.quotient (full, idealVs)
      val qDim = VecSpace.dimension (#quot qInfo)
      val projFn = fn x => MathMap.applyHom (#projection qInfo, x)
      val liftFn = #lift qInfo
      val liftedBasis = Vector.tabulate (qDim, fn i => liftFn (vecBasis (ctx, qDim, i)))
      val mulTables =
        Vector.tabulate (qDim, fn j =>
          let val bj = Vector.sub (liftedBasis, j)
          in
            Vector.tabulate (qDim, fn i =>
              projFn (mul (alg, Vector.sub (liftedBasis, i), bj)))
          end)
      val starMat =
        Vector.tabulate (qDim, fn i => projFn (star (alg, Vector.sub (liftedBasis, i))))
      val qAlg : 'k t = {
        ctx = ctx,
        dim = qDim,
        mulTables = mulTables,
        starMat = starMat,
        starKind = #starKind alg,
        oneCoordsOpt = Option.map projFn (#oneCoordsOpt alg),
        matRepOpt = NONE
      }
    in
      {quot = qAlg, proj = projFn, lift = liftFn}
    end

  (* Center `Z(A)` as a `VecSpace.t`. *)
  fun centerSpace (alg : 'k t) : 'k VecSpace.t =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val isZeroK = #isZero r
      val d = #dim alg
      val bs = basis alg
      val triplets =
        let
          fun loopJ (j, acc) =
            if j >= d then acc
            else
              let
                val bj = Vector.sub (bs, j)
                fun loopI (i, a1) =
                  if i >= d then a1
                  else
                    let
                      val bi = Vector.sub (bs, i)
                      val comm = sub (alg, mul (alg, bi, bj), mul (alg, bj, bi))
                      val a2 =
                        Vector.foldli (fn (k, c, a3) =>
                          if isZeroK c then a3 else (i, j * d + k, c) :: a3) a1 comm
                    in
                      loopI (i + 1, a2)
                    end
              in
                loopJ (j + 1, loopI (0, acc))
              end
        in
          loopJ (0, [])
        end
      val csr = SparseExactCore.fromTriplets r {rows = d, cols = d * d, entries = triplets}
      val nullRows = SparseExactCore.leftNullspace SparseExactCore.defaultBudget ctx csr
    in
      VecSpace.fromGenerators (ctx, d, nullRows)
    end

  (* Evaluate univariate polynomial `p(x)` inside unital algebra `alg` (with identity `u`). *)
  fun evalPolyInAlg (alg : 'k t, u : 'k elt, p : 'k PolyCtx.poly, x : 'k elt) : 'k elt =
    let
      val deg = PolyCtx.degree p
      fun horner (k, acc) =
        if k < 0 then acc
        else horner (k - 1, add (alg, mul (alg, acc, x), scale (alg, Vector.sub (p, k), u)))
    in
      if deg < 0 then zero alg
      else horner (deg, zero alg)
    end

  (* Test whether a reduced finite-dimensional commutative unital subalgebra `cVs` is a field. *)
  fun isCommEtaleField (alg : 'k t, cVs : 'k VecSpace.t,
                        factorPolyOpt : ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) option,
                        ffCtxOpt : 'k RC.finite_field_ctx option) : bool =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val k = VecSpace.dimension cVs
    in
      if k = 0 then false
      else if k = 1 then true
      else
        let
          val bs = VecSpace.basis cVs
          fun mulMatOnC (x : 'k elt) : 'k MatCtx.mat =
            Vector.tabulate (k, fn i => VecSpace.coordinates (cVs, mul (alg, Vector.sub (bs, i), x)))
          (* Check finite field Frobenius fixed space dim = 1 (exact!) *)
          val frobOpt =
            case ffCtxOpt of
              SOME ffCtx =>
                let
                  val q = #order ffCtx
                  val rows =
                    Vector.tabulate (k, fn i =>
                      let val bi = Vector.sub (bs, i)
                      in VecSpace.coordinates (cVs, sub (alg, algPow (alg, bi, q), bi)) end)
                  val ker = MatCtx.ker ctx rows
                in
                  SOME (Vector.length ker = 1)
                end
            | NONE =>
                let val charP = #characteristic r
                in
                  if IntInf.> (charP, IntInf.fromInt 0) then
                    let
                      val e = detectPrimePowerExp (alg, charP)
                      val q = IntInf.pow (charP, e)
                      val rows =
                        Vector.tabulate (k, fn i =>
                          let val bi = Vector.sub (bs, i)
                          in VecSpace.coordinates (cVs, sub (alg, algPow (alg, bi, q), bi)) end)
                      val ker = MatCtx.ker ctx rows
                    in
                      SOME (Vector.length ker = 1)
                    end
                  else NONE
                end
        in
          case frobOpt of
            SOME b => b
          | NONE =>
              (* Characteristic 0 check: test basis elements and small linear combinations *)
              let
                fun checkElt (x : 'k elt) : bool =
                  let
                    val mx = mulMatOnC x
                    val mp = MatCtx.minPoly ctx mx
                  in
                    case factorPolyOpt of
                      SOME factorPoly =>
                        let val facs = factorPoly mp
                        in List.length facs = 1 andalso #2 (List.hd facs) = 1 end
                    | NONE =>
                        (* Without factorizer: check invertible and check no small linear root *)
                        not (#isZero r (MatCtx.det ctx mx))
                  end
                fun checkPairs i =
                  if i >= k then true
                  else
                    let
                      val bi = Vector.sub (bs, i)
                      fun inner j =
                        if j >= k then true
                        else
                          let
                            val bj = Vector.sub (bs, j)
                            val p1 = add (alg, bi, bj)
                            val p2 = sub (alg, bi, bj)
                            val p3 = add (alg, bi, scale (alg, #fromInt r (IntInf.fromInt 2), bj))
                          in
                            (vecIsZero (ctx, p1) orelse checkElt p1)
                            andalso (vecIsZero (ctx, p2) orelse checkElt p2)
                            andalso (vecIsZero (ctx, p3) orelse checkElt p3)
                            andalso inner (j + 1)
                          end
                    in
                      checkElt bi andalso inner (i + 1) andalso checkPairs (i + 1)
                    end
              in
                checkPairs 0
              end
        end
    end

  fun isSimpleStar (bdg : budget) (alg : 'k t) : bool =
    if #dim alg = 0 then false
    else if Vector.length (jacobsonRadical bdg alg) > 0 then false
    else
      let
        val zVs = centerSpace alg
        val symVs = symmetricSpace alg
        val zPlus = VecSpace.meet (zVs, symVs)
      in
        isCommEtaleField (alg, zPlus, NONE, NONE)
      end

  (* ---- Taft *-invariant Wedderburn lifting ---- *)

  fun squareOfIdeal (alg : 'k t, jVs : 'k VecSpace.t) : 'k VecSpace.t =
    let
      val k = VecSpace.dimension jVs
      val bs = VecSpace.basis jVs
      val prods =
        let
          fun outer (i, acc) =
            if i >= k then acc
            else
              let
                val bi = Vector.sub (bs, i)
                fun inner (j, a2) =
                  if j >= k then a2
                  else inner (j + 1, mul (alg, bi, Vector.sub (bs, j)) :: a2)
              in
                outer (i + 1, inner (0, acc))
              end
        in
          outer (0, [])
        end
    in
      VecSpace.fromGenerators (#ctx alg, #dim alg, prods)
    end

  (* Lift a *-invariant Wedderburn complement when `J^2 = 0` via exact sparse linear system. *)
  fun taftLiftSquareZero (alg : 'k t, jVs : 'k VecSpace.t) : 'k VecSpace.t =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val d = #dim alg
      val jDim = VecSpace.dimension jVs
      val full = VecSpace.fullSpace (ctx, d)
    in
      if jDim = 0 then full
      else
        let
          val isZeroK = #isZero r
          val negK = #neg r
          val oneK = #one r
          val addK = #add r
          val subK = #sub r
          (* Pick initial linear complement V of J (choosing *-invariant V = V+ (+) V- when char <> 2) *)
          val vBasis =
            if not (isChar2 ctx) then
              let
                val symA = symmetricSpace alg
                val skewA = skewSymmetricSpace alg
                val symJ = VecSpace.meet (symA, jVs)
                val skewJ = VecSpace.meet (skewA, jVs)
                val compPlus = VecSpace.complement (symA, symJ)
                val compMinus = VecSpace.complement (skewA, skewJ)
                val bPlus = Vector.foldr op:: [] (VecSpace.basis compPlus)
                val bMinus = Vector.foldr op:: [] (VecSpace.basis compMinus)
              in
                Vector.fromList (bPlus @ bMinus)
              end
            else
              VecSpace.basis (VecSpace.complement (full, jVs))
          val sDim = Vector.length vBasis
          val vVs = VecSpace.withBasis (ctx, d, Vector.foldr op:: [] vBasis)
          val jBasis = VecSpace.basis jVs
          (* Basis of A as V (+) J: decompose any x in A into (vCoords, jCoords) *)
          val vjBasis =
            VecSpace.withBasis (ctx, d,
              Vector.foldr op:: (Vector.foldr op:: [] jBasis) vBasis)
          fun splitVJ (x : 'k elt) : 'k vector * 'k vector =
            let val cs = VecSpace.coordinates (vjBasis, x)
            in
              (Vector.tabulate (sDim, fn i => Vector.sub (cs, i)),
               Vector.tabulate (jDim, fn i => Vector.sub (cs, sDim + i)))
            end
          (* Unknowns: h(v_i) = sum_a H[i, a] * j_a, variable idx `i * jDim + a` (total sDim * jDim).
             1. Subalgebra equations (for each i, j in 0..sDim-1):
                `v_i * h(v_j) + h(v_i) * v_j - sum_k c_{ij}^k h(v_k) = - f_{ij}` (in J, `jDim` eqs each).
             2. *-invariance equations (for each i in 0..sDim-1):
                `w_i* = sum_k s_{ik} w_k` where `v_i* = sum_k s_{ik} v_k + r_i` (`r_i in J`),
                so `h(v_i)* - sum_k s_{ik} h(v_k) = - r_i` (in J, `jDim` eqs each). *)
          val numVars = sDim * jDim
          val numMulEqs = sDim * sDim * jDim
          val numStarEqs = sDim * jDim
          val totalEqs = numMulEqs + numStarEqs
          (* Precompute action of v_i on j_a (left and right) and j_a* in J-coordinates *)
          val vLeftJ =
            Vector.tabulate (sDim, fn i =>
              let val vi = Vector.sub (vBasis, i)
              in Vector.tabulate (jDim, fn a => VecSpace.coordinates (jVs, mul (alg, vi, Vector.sub (jBasis, a)))) end)
          val vRightJ =
            Vector.tabulate (sDim, fn i =>
              let val vi = Vector.sub (vBasis, i)
              in Vector.tabulate (jDim, fn a => VecSpace.coordinates (jVs, mul (alg, Vector.sub (jBasis, a), vi))) end)
          val starJ =
            Vector.tabulate (jDim, fn a => VecSpace.coordinates (jVs, star (alg, Vector.sub (jBasis, a))))

          fun addMulEqs (i, j, eqAcc, rhsMap) =
            let
              val (cVec, fVec) = splitVJ (mul (alg, Vector.sub (vBasis, i), Vector.sub (vBasis, j)))
              val baseEq = (i * sDim + j) * jDim
              val rMap' =
                Vector.foldli (fn (b, fb, mp) =>
                  if isZeroK fb then mp else IMap.insert (mp, baseEq + b, negK fb)) rhsMap fVec
              (* + v_i * h(v_j): var (j, a) gets coeff vLeftJ[i][a][b] *)
              fun addLeft (a, acc) =
                if a >= jDim then acc
                else
                  let
                    val vec = Vector.sub (Vector.sub (vLeftJ, i), a)
                    val col = j * jDim + a
                    val acc' =
                      Vector.foldli (fn (b, v, a2) =>
                        if isZeroK v then a2 else (baseEq + b, col, v) :: a2) acc vec
                  in
                    addLeft (a + 1, acc')
                  end
              (* + h(v_i) * v_j: var (i, a) gets coeff vRightJ[j][a][b] *)
              fun addRight (a, acc) =
                if a >= jDim then acc
                else
                  let
                    val vec = Vector.sub (Vector.sub (vRightJ, j), a)
                    val col = i * jDim + a
                    val acc' =
                      Vector.foldli (fn (b, v, a2) =>
                        if isZeroK v then a2 else (baseEq + b, col, v) :: a2) acc vec
                  in
                    addRight (a + 1, acc')
                  end
              (* - sum_k c_{ij}^k h(v_k): var (k, b) gets coeff -cVec[k] *)
              fun addSubC (k, acc) =
                if k >= sDim then acc
                else
                  let val ck = Vector.sub (cVec, k)
                  in
                    if isZeroK ck then addSubC (k + 1, acc)
                    else
                      let
                        val negCk = negK ck
                        fun loopB (b, a2) =
                          if b >= jDim then a2
                          else loopB (b + 1, (baseEq + b, k * jDim + b, negCk) :: a2)
                      in
                        addSubC (k + 1, loopB (0, acc))
                      end
                  end
            in
              (addSubC (0, addRight (0, addLeft (0, eqAcc))), rMap')
            end

          fun addStarEqs (i, eqAcc, rhsMap) =
            let
              val (sVec, rVec) = splitVJ (star (alg, Vector.sub (vBasis, i)))
              val baseEq = numMulEqs + i * jDim
              val rMap' =
                Vector.foldli (fn (b, rb, mp) =>
                  if isZeroK rb then mp else IMap.insert (mp, baseEq + b, negK rb)) rhsMap rVec
              (* + h(v_i)*: var (i, a) gets starJ[a][b] *)
              fun addSt (a, acc) =
                if a >= jDim then acc
                else
                  let
                    val vec = Vector.sub (starJ, a)
                    val col = i * jDim + a
                    val acc' =
                      Vector.foldli (fn (b, v, a2) =>
                        if isZeroK v then a2 else (baseEq + b, col, v) :: a2) acc vec
                  in
                    addSt (a + 1, acc')
                  end
              (* - sum_k s_{ik} h(v_k) *)
              fun addSubS (k, acc) =
                if k >= sDim then acc
                else
                  let val sk = Vector.sub (sVec, k)
                  in
                    if isZeroK sk then addSubS (k + 1, acc)
                    else
                      let
                        val negSk = negK sk
                        fun loopB (b, a2) =
                          if b >= jDim then a2
                          else loopB (b + 1, (baseEq + b, k * jDim + b, negSk) :: a2)
                      in
                        addSubS (k + 1, loopB (0, acc))
                      end
                  end
            in
              (addSubS (0, addSt (0, eqAcc)), rMap')
            end

          val (trips1, rhs1) =
            let
              fun loopI (i, st) =
                if i >= sDim then st
                else
                  let
                    fun loopJ (j, st2) =
                      if j >= sDim then st2
                      else loopJ (j + 1, addMulEqs (i, j, #1 st2, #2 st2))
                  in
                    loopI (i + 1, loopJ (0, st))
                  end
            in
              loopI (0, ([], IMap.empty))
            end
          val (allTrips, allRhsMap) =
            let
              fun loopI (i, st) =
                if i >= sDim then st
                else loopI (i + 1, addStarEqs (i, #1 st, #2 st))
            in
              loopI (0, (trips1, rhs1))
            end
          (* Solve `A * x = b` via `x^T * A^T = b^T` using SparseExactCore.solveAllLeft *)
          val aT = SparseExactCore.fromTriplets r {
            rows = numVars,
            cols = totalEqs,
            entries = List.map (fn (eq, v, c) => (v, eq, c)) allTrips
          }
          val rhsVec = Vector.tabulate (totalEqs, fn eq => Option.getOpt (IMap.find (allRhsMap, eq), #zero r))
        in
          case SparseExactCore.solveAllLeft SparseExactCore.defaultBudget ctx (aT, rhsVec) of
            NONE =>
              E.raiseError (E.Unsupported, "InvAlg.taftDecomposition",
                if isChar2 ctx then "no *-invariant Wedderburn complement exists in characteristic 2"
                else "Wedderburn complement linear system has no solution (inseparable quotient)")
          | SOME {particular, ...} =>
              let
                val wGens =
                  List.tabulate (sDim, fn i =>
                    let
                      val vi = Vector.sub (vBasis, i)
                      val hi =
                        VecSpace.fromCoordinates (jVs,
                          Vector.tabulate (jDim, fn a => Vector.sub (particular, i * jDim + a)))
                    in
                      add (alg, vi, hi)
                    end)
              in
                VecSpace.fromGenerators (ctx, d, wGens)
              end
        end
    end

  (* Recursive Taft lifting reducing arbitrary nilpotent radical to square-zero steps. *)
  fun taftComplementSpace (alg : 'k t, jVs : 'k VecSpace.t) : 'k VecSpace.t =
    let
      val ctx = #ctx alg
      val d = #dim alg
      val jDim = VecSpace.dimension jVs
    in
      if jDim = 0 then VecSpace.fullSpace (ctx, d)
      else
        let val j2Vs = squareOfIdeal (alg, jVs)
        in
          if VecSpace.dimension j2Vs = 0 then
            taftLiftSquareZero (alg, jVs)
          else
            let
              val {quot = qAlg, proj, lift} = quotientByStarIdeal (alg, j2Vs)
              val qJVs = VecSpace.fromGenerators (ctx, #dim qAlg,
                Vector.foldr (fn (b, acc) => proj b :: acc) [] (VecSpace.basis jVs))
              val qComp = taftComplementSpace (qAlg, qJVs)
              (* Preimage B = pi^{-1}(qComp) inside alg *)
              val liftedGens = Vector.foldr (fn (b, acc) => lift b :: acc) [] (VecSpace.basis qComp)
              val j2Gens = Vector.foldr op:: [] (VecSpace.basis j2Vs)
              val bVs = VecSpace.fromGenerators (ctx, d, liftedGens @ j2Gens)
              val bAlg = subalgebraFromVs (alg, bVs)
              val bJ2 = VecSpace.fromGenerators (ctx, #dim bAlg,
                List.map (fn g => VecSpace.coordinates (bVs, g)) j2Gens)
              val sInB = taftComplementSpace (bAlg, bJ2)
              val sInA =
                Vector.foldr (fn (cs, acc) => VecSpace.fromCoordinates (bVs, cs) :: acc)
                  [] (VecSpace.basis sInB)
            in
              VecSpace.fromGenerators (ctx, d, sInA)
            end
        end
    end

  (* ---- Classification and splitting of semisimple *-algebras ---- *)

  fun tryRecoverFormOpt (alg : 'k t) : 'k MatCtx.mat option =
    case #matRepOpt alg of
      NONE => NONE
    | SOME {deg, basisMats} =>
        if deg = 0 then NONE
        else
          let
            val ctx = #ctx alg
            val r = #ring ctx
            val isZeroK = #isZero r
            val negK = #neg r
            val d = #dim alg
            val n2 = deg * deg
            (* Solve `B_k * F = F * (star(B_k))^T` for `F` in `M_deg(K)` *)
            val triplets =
              let
                fun loopK (k, acc) =
                  if k >= d then acc
                  else
                    let
                      val bk = Vector.sub (basisMats, k)
                      val skMat = Option.valOf (toMatrixOpt (alg, star (alg, vecBasis (ctx, d, k))))
                      val skT = MatCtx.transpose skMat
                      val baseEq = k * n2
                      fun loopI (i, a1) =
                        if i >= deg then a1
                        else
                          let
                            fun loopJ (j, a2) =
                              if j >= deg then a2
                              else
                                let
                                  val eq = baseEq + i * deg + j
                                  fun loopT (t, a3) =
                                    if t >= deg then a3
                                    else
                                      let
                                        val bit = Vector.sub (Vector.sub (bk, i), t)
                                        val stj = Vector.sub (Vector.sub (skT, t), j)
                                        val a4 =
                                          if isZeroK bit then a3
                                          else (eq, t * deg + j, bit) :: a3
                                        val a5 =
                                          if isZeroK stj then a4
                                          else (eq, i * deg + t, negK stj) :: a4
                                      in
                                        loopT (t + 1, a5)
                                      end
                                in
                                  loopJ (j + 1, loopT (0, a2))
                                end
                          in
                            loopI (i + 1, loopJ (0, a1))
                          end
                    in
                      loopK (k + 1, loopI (0, acc))
                    end
              in
                loopK (0, [])
              end
            val csr = SparseExactCore.fromTriplets r {rows = d * n2, cols = n2, entries = triplets}
            val sols = SparseExactCore.rightNullspace SparseExactCore.defaultBudget ctx csr
          in
            case List.find (fn v => Option.isSome (MatCtx.invOpt ctx (unflattenMat (deg, deg, v)))) sols of
              SOME v => SOME (unflattenMat (deg, deg, v))
            | NONE =>
                (case sols of
                   v :: _ => SOME (unflattenMat (deg, deg, v))
                 | [] => NONE)
          end

  fun classifySimpleStarCore (alg : 'k t,
                              factorPolyOpt : ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) option,
                              ffCtxOpt : 'k RC.finite_field_ctx option) : star_simple_type =
    let
      val ctx = #ctx alg
      val zVs = centerSpace alg
      val symVs = symmetricSpace alg
      val skewVs = skewSymmetricSpace alg
      val zPlus = VecSpace.meet (zVs, symVs)
      val zDim = VecSpace.dimension zVs
      val zPlusDim = VecSpace.dimension zPlus
    in
      if zDim = 2 * zPlusDim then
        if isCommEtaleField (alg, zVs, factorPolyOpt, ffCtxOpt) then UnitaryStar
        else ExchangeStar
      else
        (* Involution of first kind on central simple algebra *)
        if isChar2 ctx then
          (* In char 2, first-kind involution is Symplectic iff `1 in {a + a* : a in B}` *)
          let
            val d = #dim alg
            val traceGens =
              List.tabulate (d, fn i =>
                let val bi = vecBasis (ctx, d, i)
                in add (alg, bi, star (alg, bi)) end)
            val trVs = VecSpace.fromGenerators (ctx, d, traceGens)
          in
            case #oneCoordsOpt alg of
              SOME u => if VecSpace.member (trVs, u) then SymplecticStar else OrthogonalStar
            | NONE => OrthogonalStar
          end
        else
          if VecSpace.dimension symVs < VecSpace.dimension skewVs then SymplecticStar
          else OrthogonalStar
    end

  fun splitIdempotent (alg : 'k t, e : 'k elt,
                       factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
                       ffCtxOpt : 'k RC.finite_field_ctx option,
                       rngOpt : Random.gen option) : ('k elt list * Random.gen option) =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val d = #dim alg
      (* Subspace `e * Z^+(alg)` *)
      val zPlus = VecSpace.meet (centerSpace alg, symmetricSpace alg)
      val ezGens =
        Vector.foldr (fn (b, acc) => mul (alg, e, b) :: acc) [] (VecSpace.basis zPlus)
      val ezVs = VecSpace.fromGenerators (ctx, d, ezGens)
      val ezDim = VecSpace.dimension ezVs
    in
      if ezDim <= 1 then ([e], rngOpt)
      else
        let
          val bs = VecSpace.basis ezVs
          fun mulOnEZ (x : 'k elt) : 'k MatCtx.mat =
            Vector.tabulate (ezDim, fn i => VecSpace.coordinates (ezVs, mul (alg, Vector.sub (bs, i), x)))
          fun trySplitWith (x : 'k elt) : 'k elt list option =
            let
              val mx = mulOnEZ x
              val mp = MatCtx.minPoly ctx mx
              val facs = List.map #1 (factorPoly mp)
            in
              if List.length facs <= 1 then NONE
              else
                (* CRT idempotent splitting: u_j = 1 mod f_j, 0 mod prod_{l<>j} f_l *)
                let
                  fun mkIdem (fj, others) =
                    let
                      val prodOthers =
                        List.foldl (fn (g, acc) => PolyCtx.mul r (acc, g))
                          (Vector.fromList [#one r]) others
                      val {u, ...} = PolyCtx.gcdExt ctx (prodOthers, fj)
                      val idemPoly = PolyCtx.mul r (u, prodOthers)
                    in
                      evalPolyInAlg (alg, e, idemPoly, x)
                    end
                  fun splitAll (_, [], acc) = List.rev acc
                    | splitAll (prev, f :: rest, acc) =
                        splitAll (f :: prev, rest, mkIdem (f, List.revAppend (prev, rest)) :: acc)
                  val pieces = splitAll ([], facs, [])
                  val nzPieces = List.filter (fn p => not (vecIsZero (ctx, p))) pieces
                in
                  if List.length nzPieces >= 2 then SOME nzPieces else NONE
                end
            end
          (* First try basis elements and pairwise sums *)
          fun searchBasis i =
            if i >= ezDim then NONE
            else
              case trySplitWith (Vector.sub (bs, i)) of
                SOME ps => SOME ps
              | NONE => searchBasis (i + 1)
          fun searchPairs (i, j) =
            if i >= ezDim then NONE
            else if j >= ezDim then searchPairs (i + 1, i + 2)
            else
              let
                val bi = Vector.sub (bs, i)
                val bj = Vector.sub (bs, j)
              in
                case trySplitWith (add (alg, bi, bj)) of
                  SOME ps => SOME ps
                | NONE =>
                    (case trySplitWith (sub (alg, bi, bj)) of
                       SOME ps => SOME ps
                     | NONE => searchPairs (i, j + 1))
              end
          (* Over finite field, also search Frobenius fixed space `{x : x^q = x}` *)
          fun searchFrob () =
            case ffCtxOpt of
              NONE => NONE
            | SOME ffCtx =>
                let
                  val q = #order ffCtx
                  val rows =
                    Vector.tabulate (ezDim, fn i =>
                      let val bi = Vector.sub (bs, i)
                      in VecSpace.coordinates (ezVs, sub (alg, algPow (alg, bi, q), bi)) end)
                  val ker = MatCtx.ker ctx rows
                  fun loopF idx =
                    if idx >= Vector.length ker then NONE
                    else
                      let val x = VecSpace.fromCoordinates (ezVs, Vector.sub (ker, idx))
                      in
                        case trySplitWith x of
                          SOME ps => SOME ps
                        | NONE => loopF (idx + 1)
                      end
                in
                  loopF 0
                end
          (* Random fallback if rng provided *)
          fun searchRand (0, ro) = (NONE, ro)
            | searchRand (tries, NONE) = (NONE, NONE)
            | searchRand (tries, SOME rg) =
                let
                  fun randElem (g, i, acc) =
                    if i >= ezDim then (acc, g)
                    else
                      let
                        val (c, g') =
                          case ffCtxOpt of
                            SOME ffCtx =>
                              let
                                val caps = RC.finiteFieldCaps ffCtx
                              in
                                case #randomOpt caps of
                                  SOME rf => rf g
                                | NONE =>
                                    let val (k, g2) = Random.int (0, 7) g
                                    in (#fromInt r (IntInf.fromInt k), g2) end
                              end
                          | NONE =>
                              let val (k, g2) = Random.int (~3, 3) g
                              in (#fromInt r (IntInf.fromInt k), g2) end
                      in
                        randElem (g', i + 1, add (alg, acc, scale (alg, c, Vector.sub (bs, i))))
                      end
                  val (x, rg') = randElem (rg, 0, zero alg)
                in
                  case trySplitWith x of
                    SOME ps => (SOME ps, SOME rg')
                  | NONE => searchRand (tries - 1, SOME rg')
                end
        in
          case searchBasis 0 of
            SOME ps => (ps, rngOpt)
          | NONE =>
              (case searchPairs (0, 1) of
                 SOME ps => (ps, rngOpt)
               | NONE =>
                   (case searchFrob () of
                      SOME ps => (ps, rngOpt)
                    | NONE =>
                        let val (optPs, ro') = searchRand (16, rngOpt)
                        in
                          case optPs of
                            SOME ps => (ps, ro')
                          | NONE => ([e], ro')
                        end))
        end
    end

  fun decomposeSemisimpleStar (sAlg : 'k t, liftToAmbient : 'k elt -> 'k elt,
                               factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
                               ffCtxOpt : 'k RC.finite_field_ctx option,
                               rngOpt : Random.gen option)
      : ('k simple_star_factor list * Random.gen option) =
    if #dim sAlg = 0 then ([], rngOpt)
    else
      case #oneCoordsOpt sAlg of
        NONE => ([], rngOpt)
      | SOME u =>
          let
            fun work ([], doneRev, ro) = (List.rev doneRev, ro)
              | work (e :: rest, doneRev, ro) =
                  let val (pieces, ro') = splitIdempotent (sAlg, e, factorPoly, ffCtxOpt, ro)
                  in
                    case pieces of
                      [single] => work (rest, single :: doneRev, ro')
                    | many => work (many @ rest, doneRev, ro')
                  end
            val (idems, roFin) = work ([u], [], rngOpt)
            val factors =
              List.map (fn e =>
                let
                  val ctx = #ctx sAlg
                  val d = #dim sAlg
                  val gens = List.tabulate (d, fn i => mul (sAlg, e, vecBasis (ctx, d, i)))
                  val fVs = VecSpace.fromGenerators (ctx, d, gens)
                  val fAlg = subalgebraFromVs (sAlg, fVs)
                  val sType = classifySimpleStarCore (fAlg, SOME factorPoly, ffCtxOpt)
                in
                  {
                    factor = fAlg,
                    starType = sType,
                    dim = #dim fAlg,
                    idempotent = liftToAmbient e,
                    formOpt = tryRecoverFormOpt fAlg,
                    fieldInvolutionOpt = NONE
                  }
                end) idems
          in
            (factors, roFin)
          end

  fun taftDecomposition (bdg : budget)
      (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      (alg : 'k t) : 'k taft_decomp =
    let
      val ctx = #ctx alg
      val d = #dim alg
      val radBasis = jacobsonRadical bdg alg
      val radVs = VecSpace.fromGenerators (ctx, d, Vector.foldr op:: [] radBasis)
      val compVs = taftComplementSpace (alg, radVs)
      val sAlg = subalgebraFromVs (alg, compVs)
      val (summands, _) =
        decomposeSemisimpleStar (sAlg, fn cs => VecSpace.fromCoordinates (compVs, cs), factorPoly, NONE, NONE)
      val sumDims = List.foldl (fn (f, acc) => acc + #dim f) 0 summands
    in
      {
        radicalBasis = radBasis,
        semisimpleSubalg = sAlg,
        simpleSummands = summands,
        isRecognised = sumDims = #dim sAlg
      }
    end

  fun taftDecompositionFinite (_ : budget) (ffCtx : 'k RC.finite_field_ctx)
      (rng : Random.gen, alg : 'k t) : 'k taft_decomp * Random.gen =
    let
      val ctx = #ctx alg
      val d = #dim alg
      val radBasis = jacobsonRadicalWithExp (alg, SOME (#degree ffCtx))
      val radVs = VecSpace.fromGenerators (ctx, d, Vector.foldr op:: [] radBasis)
      val compVs = taftComplementSpace (alg, radVs)
      val sAlg = subalgebraFromVs (alg, compVs)
      fun factorPoly p = #2 (PolyCtx.factorFiniteField ffCtx p)
      val (summands, rngOpt) =
        decomposeSemisimpleStar (sAlg, fn cs => VecSpace.fromCoordinates (compVs, cs),
                                 factorPoly, SOME ffCtx, SOME rng)
      val sumDims = List.foldl (fn (f, acc) => acc + #dim f) 0 summands
    in
      (
        {
          radicalBasis = radBasis,
          semisimpleSubalg = sAlg,
          simpleSummands = summands,
          isRecognised = sumDims = #dim sAlg
        },
        Option.getOpt (rngOpt, rng)
      )
    end

  fun classifySimpleStar (_ : budget) (ffCtx : 'k RC.finite_field_ctx)
      (rng : Random.gen, alg : 'k t) : star_simple_type * Random.gen =
    let
      val () =
        if #dim alg = 0 orelse Vector.length (jacobsonRadicalWithExp (alg, SOME (#degree ffCtx))) > 0 then
          E.raiseError (E.Domain, "InvAlg.classifySimpleStar", "algebra is not *-simple (nonzero radical)")
        else ()
      fun factorPoly p = #2 (PolyCtx.factorFiniteField ffCtx p)
      val zPlus = VecSpace.meet (centerSpace alg, symmetricSpace alg)
      val () =
        if not (isCommEtaleField (alg, zPlus, SOME factorPoly, SOME ffCtx)) then
          E.raiseError (E.Domain, "InvAlg.classifySimpleStar", "algebra is not *-simple (splits centrally)")
        else ()
    in
      (classifySimpleStarCore (alg, SOME factorPoly, SOME ffCtx), rng)
    end

  (* ---- Isometry and pseudo-isometry groups over finite fields ---- *)

  fun isIsometryOfForms (ctx : 'k RC.field_ctx) (forms : 'k MatCtx.mat list, g : 'k MatCtx.mat) : bool =
    let
      val r = #ring ctx
      val n = Vector.length g
      val gT = MatCtx.transpose g
    in
      Vector.all (fn row => Vector.length row = n) g
      andalso Option.isSome (MatCtx.invOpt ctx g)
      andalso List.all (fn f =>
        Vector.length f = n andalso
        matEqual (ctx, MatCtx.mul r (MatCtx.mul r (g, f), gT), f)) forms
    end

  fun dedupMats (ctx : 'k RC.field_ctx, mats : 'k MatCtx.mat list) : 'k MatCtx.mat list =
    List.foldr (fn (m, acc) =>
      if List.exists (fn x => matEqual (ctx, x, m)) acc then acc
      else m :: acc) [] mats

  fun matInvAlgOpt (alg : 'k t, x : 'k elt) : 'k elt option =
    case #oneCoordsOpt alg of
      NONE => NONE
    | SOME u =>
        let val rx = rightMulMat (#ctx alg, #mulTables alg, x)
        in
          case MatCtx.solveOpt (#ctx alg) (rx, Vector.fromList [u]) of
            NONE => NONE
          | SOME sol => SOME (Vector.sub (sol, 0))
        end

  (* Outer product `u^T * v` (column `u` times row `v`). *)
  fun outerProd (r : 'k RC.ring_ctx, u : 'k vector, v : 'k vector) : 'k MatCtx.mat =
    Vector.tabulate (Vector.length u, fn i =>
      let val ui = Vector.sub (u, i)
      in Vector.tabulate (Vector.length v, fn j => #mul r (ui, Vector.sub (v, j))) end)

  fun isometryGroup (bdg : budget) (ffCtx : 'k RC.finite_field_ctx)
      (rng : Random.gen, forms : 'k MatCtx.mat list) : 'k isometry_group * Random.gen =
    let
      val ctx = #field ffCtx
      val r = #ring ctx
      val isZeroK = #isZero r
      val oneK = #one r
      val negOneK = #neg r oneK
      val twoK = #add r (oneK, oneK)
      val adj = adjointAlgebra bdg (ctx, forms)
      val n = checkSquareMat ("InvAlg.isometryGroup", List.hd forms)
      val idN = idMat (ctx, n)
      val oneAlg = Option.valOf (#oneCoordsOpt adj)

      fun toMat (x : 'k elt) : 'k MatCtx.mat =
        case toMatrixOpt (adj, x) of
          SOME m =>
            if Vector.length m = n then m
            else Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => Vector.sub (Vector.sub (m, i), j)))
        | NONE => idN

      (* 1. Cayley transform `(1 - s)(1 + s)^-1` on skew-symmetric space A^- (valid for char <> 2) *)
      val skewVs = skewSymmetricSpace adj
      val skewBasis = VecSpace.basis skewVs
      val sDim = Vector.length skewBasis

      fun tryCayley (s : 'k elt) : 'k MatCtx.mat option =
        let
          val denom = add (adj, oneAlg, s)
        in
          case matInvAlgOpt (adj, denom) of
            NONE => NONE
          | SOME invD =>
              let val g = toMat (mul (adj, sub (adj, oneAlg, s), invD))
              in if isIsometryOfForms ctx (forms, g) then SOME g else NONE end
        end

      val cayleyGens =
        if isChar2 ctx then []
        else
          let
            val prim = #primRoot ffCtx
            val baseCands =
              Vector.foldr (fn (b, acc) =>
                b :: scale (adj, prim, b) :: acc) [] skewBasis
          in
            List.mapPartial tryCayley baseCands
          end

      (* 2. Single-form classical generators: reflections (orthogonal, char <> 2) & transvections (symplectic, all chars) *)
      val formGens =
        case forms of
          [f] =>
            let
              val fT = MatCtx.transpose f
              val isSym = matEqual (ctx, f, fT)
              val isAlt =
                matEqual (ctx, f, Vector.map (fn row => Vector.map (#neg r) row) fT)
                andalso Vector.all (fn i => isZeroK (Vector.sub (Vector.sub (f, i), i)))
                          (Vector.tabulate (n, fn i => i))
              val prim = #primRoot ffCtx
              fun basisAndPairVecs () =
                let
                  val bs = List.tabulate (n, fn i => vecBasis (ctx, n, i))
                  fun pairs (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val ei = vecBasis (ctx, n, i)
                        fun inner (j, a2) =
                          if j >= n then a2
                          else inner (j + 1, vecAdd (ctx, ei, vecBasis (ctx, n, j)) :: a2)
                      in
                        pairs (i + 1, inner (i + 1, acc))
                      end
                in
                  bs @ pairs (0, [])
                end
              val probeVecs = basisAndPairVecs ()
            in
              if isAlt then
                (* Symplectic transvections: `x |-> x + c * (x * F * v^T) * v`, matrix `I + c * (F * v^T) * v` *)
                List.foldl (fn (v, acc) =>
                  let
                    val fv = vecMatMul (ctx, v, fT) (* column F*v^T = (v*F^T)^T *)
                    fun mkTrans c = MatCtx.add r (idN, scaleMat (ctx, c, outerProd (r, fv, v)))
                    val g1 = mkTrans oneK
                    val g2 = mkTrans prim
                    val acc1 = if isIsometryOfForms ctx (forms, g1) then g1 :: acc else acc
                    val acc2 = if isIsometryOfForms ctx (forms, g2) then g2 :: acc1 else acc1
                  in
                    acc2
                  end) [] probeVecs
              else if isSym andalso not (isChar2 ctx) then
                (* Orthogonal reflections: `I - (2 / (v*F*v^T)) * (F*v^T) * v` *)
                List.mapPartial (fn v =>
                  let
                    val vf = vecMatMul (ctx, v, f)
                    val qv =
                      let
                        fun dot (i, acc) =
                          if i >= n then acc
                          else dot (i + 1, #add r (acc, #mul r (Vector.sub (vf, i), Vector.sub (v, i))))
                      in dot (0, #zero r) end
                  in
                    if isZeroK qv then NONE
                    else
                      let
                        val coeff = #neg r (#divF ctx (twoK, qv))
                        val refl = MatCtx.add r (idN, scaleMat (ctx, coeff, outerProd (r, vf, v)))
                      in
                        if isIsometryOfForms ctx (forms, refl) then SOME refl else NONE
                      end
                  end) probeVecs
              else []
            end
        | _ => []

      (* 3. Factor-level generators from Taft decomposition (if char <> 2) and -I *)
      val (taftGens, rng1) =
        if isChar2 ctx then ([], rng)
        else
          let
            val (td, rg1) = taftDecompositionFinite bdg ffCtx (rng, adj)
            val prim = #primRoot ffCtx
            val invPrim = #inv ctx prim
            fun genFromSummand (sf : 'k simple_star_factor) : 'k MatCtx.mat list =
              let
                val e = #idempotent sf
                val compE = sub (adj, oneAlg, e)
                (* Sign flip on summand `1 - 2*e` *)
                val flip = toMat (sub (adj, compE, e))
                val base = if isIsometryOfForms ctx (forms, flip) then [flip] else []
              in
                case #starType sf of
                  ExchangeStar =>
                    (* Split central idempotent `e = f1 + f2` with `f1* = f2`, form `c*f1 + c^-1*f2 + (1-e)` *)
                    let
                      val fAlg = #factor sf
                      val zF = centerSpace fAlg
                      val zDim = VecSpace.dimension zF
                      val bs = VecSpace.basis zF
                      val extra =
                        if zDim >= 2 then
                          let
                            fun factorPoly p = #2 (PolyCtx.factorFiniteField ffCtx p)
                            fun tryZ i =
                              if i >= zDim then []
                              else
                                let
                                  val z = Vector.sub (bs, i)
                                  val mz = Vector.tabulate (zDim, fn a =>
                                    VecSpace.coordinates (zF, mul (fAlg, Vector.sub (bs, a), z)))
                                  val facs = List.map #1 (factorPoly (MatCtx.minPoly ctx mz))
                                in
                                  if List.length facs >= 2 then
                                    let
                                      val f1 = List.hd facs
                                      val restP = List.foldl (fn (p, acc) => PolyCtx.mul r (acc, p))
                                        (Vector.fromList [oneK]) (List.tl facs)
                                      val {u = uP, ...} = PolyCtx.gcdExt ctx (restP, f1)
                                      val p1 = PolyCtx.mul r (uP, restP)
                                      val eF = Option.valOf (#oneCoordsOpt fAlg)
                                      val id1InF = evalPolyInAlg (fAlg, eF, p1, z)
                                      (* Lift via matrix rep *)
                                      val m1 = Option.valOf (toMatrixOpt (fAlg, id1InF))
                                      val mE = toMat e
                                      val m2 = MatCtx.subMat r (mE, m1)
                                      val mComp = toMat compE
                                      val g = MatCtx.add r (mComp,
                                        MatCtx.add r (scaleMat (ctx, prim, m1), scaleMat (ctx, invPrim, m2)))
                                    in
                                      if isIsometryOfForms ctx (forms, g) then [g] else []
                                    end
                                  else tryZ (i + 1)
                                end
                          in
                            tryZ 0
                          end
                        else []
                    in
                      extra @ base
                    end
                | _ => base
              end
          in
            (List.concat (List.map genFromSummand (#simpleSummands td)), rg1)
          end

      (* 4. Random Cayley / char-2 unipotent probes *)
      fun randProbes (0, rg, acc) = (acc, rg)
        | randProbes (k, rg, acc) =
            if isChar2 ctx then
              (* In char 2, elements `1 + t` with `t in A` and `t*t* + t + t* = 0` (e.g., `t* = t` and `t^2 = 0`) *)
              let
                val symVs = symmetricSpace adj
                val symBs = VecSpace.basis symVs
                val symD = Vector.length symBs
                val caps = RC.finiteFieldCaps ffCtx
                fun mkRand (g, i, vAcc) =
                  if i >= symD then (vAcc, g)
                  else
                    let
                      val (c, g') =
                        case #randomOpt caps of
                          SOME rf => rf g
                        | NONE => (#one r, g)
                    in
                      mkRand (g', i + 1, add (adj, vAcc, scale (adj, c, Vector.sub (symBs, i))))
                    end
                val (cand, rg') = mkRand (rg, 0, zero adj)
                val g = toMat (add (adj, oneAlg, cand))
                val acc' = if isIsometryOfForms ctx (forms, g) then g :: acc else acc
              in
                randProbes (k - 1, rg', acc')
              end
            else if sDim = 0 then (acc, rg)
            else
              let
                val caps = RC.finiteFieldCaps ffCtx
                fun mkRand (g, i, vAcc) =
                  if i >= sDim then (vAcc, g)
                  else
                    let
                      val (c, g') =
                        case #randomOpt caps of
                          SOME rf => rf g
                        | NONE => (#one r, g)
                    in
                      mkRand (g', i + 1, add (adj, vAcc, scale (adj, c, Vector.sub (skewBasis, i))))
                    end
                val (s, rg') = mkRand (rg, 0, zero adj)
                val acc' =
                  case tryCayley s of
                    SOME g => g :: acc
                  | NONE => acc
              in
                randProbes (k - 1, rg', acc')
              end
      val (randGens, rng2) = randProbes (12, rng1, [])
      val negId = scaleMat (ctx, negOneK, idN)
      val baseNeg = if isIsometryOfForms ctx (forms, negId) then [negId] else []
      val allRaw = dedupMats (ctx, formGens @ cayleyGens @ taftGens @ randGens @ baseNeg)
      val nonTriv = List.filter (fn m => not (matEqual (ctx, m, idN))) allRaw
      val finalGens = if List.null nonTriv then [idN] else nonTriv
    in
      (
        {
          degree = n,
          generators = finalGens,
          forms = forms,
          isPseudoIsometry = false
        },
        rng2
      )
    end

  fun pseudoIsometryGroup (bdg : budget) (ffCtx : 'k RC.finite_field_ctx)
      (rng : Random.gen, forms : 'k MatCtx.mat list) : 'k isometry_group * Random.gen =
    let
      val (isoGrp, rng1) = isometryGroup bdg ffCtx (rng, forms)
      val ctx = #field ffCtx
      val r = #ring ctx
      val n = #degree isoGrp
      val prim = #primRoot ffCtx
      val idN = idMat (ctx, n)
      val formSpan = VecSpace.fromGenerators (ctx, n * n, List.map flattenMat forms)
      fun isPseudo (g : 'k MatCtx.mat) : bool =
        let val gT = MatCtx.transpose g
        in
          Option.isSome (MatCtx.invOpt ctx g) andalso
          List.all (fn f =>
            VecSpace.member (formSpan, flattenMat (MatCtx.mul r (MatCtx.mul r (g, f), gT)))) forms
        end
      (* Scalar homothety `prim * I_n` *)
      val homothety = scaleMat (ctx, prim, idN)
      val extras0 = if isPseudo homothety then [homothety] else []
      (* For a single form, also attempt Witt-basis similarity scaling e_i -> prim*e_i, f_i -> f_i *)
      val extras1 =
        case forms of
          [f] =>
            let
              val fT = MatCtx.transpose f
              val isAlt =
                matEqual (ctx, f, Vector.map (fn row => Vector.map (#neg r) row) fT)
                andalso Vector.all (fn i => #isZero r (Vector.sub (Vector.sub (f, i), i)))
                          (Vector.tabulate (n, fn i => i))
              val psOpt =
                if isAlt then SOME (PolarSpace.symplecticFinite (ffCtx, f))
                else if matEqual (ctx, f, fT) then SOME (PolarSpace.orthogonalSymFinite (ffCtx, f))
                else NONE
            in
              case psOpt of
                NONE => extras0
              | SOME ps =>
                  let
                    val witt = PolarSpace.wittDecomposition ps
                  in
                    if Vector.length (#radical witt) = 0 andalso Vector.length (#anisotropic witt) = 0 then
                      let
                        val pairs = #hyperbolicPairs witt
                        val basisRows =
                          Vector.fromList (List.concat (List.map (fn (e, fl) => [e, fl]) pairs))
                        val scaledRows =
                          Vector.fromList (List.concat (List.map (fn (e, fl) => [vecScale (ctx, prim, e), fl]) pairs))
                      in
                        case MatCtx.solveOpt ctx (basisRows, scaledRows) of
                          SOME simMat =>
                            if isPseudo simMat then simMat :: extras0 else extras0
                        | NONE => extras0
                      end
                    else extras0
                  end
            end
        | _ => extras0
      val merged = dedupMats (ctx, #generators isoGrp @ extras1)
      val nonTriv = List.filter (fn m => not (matEqual (ctx, m, idN))) merged
      val finalGens = if List.null nonTriv then [idN] else nonTriv
    in
      (
        {
          degree = n,
          generators = finalGens,
          forms = forms,
          isPseudoIsometry = true
        },
        rng1
      )
    end
end
