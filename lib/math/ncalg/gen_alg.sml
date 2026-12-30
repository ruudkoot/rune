(* General finite-dimensional algebras (`H88`) over arbitrary runtime fields
   `'k RingCtx.field_ctx`, not required to be associative, commutative, or
   unital.

   Implements: GEN_ALG *)

structure GenAlg :> GEN_ALG =
struct
  structure RC = RingCtx
  structure E = MathError
  structure VS = VecSpace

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

  type 'k elt = 'k vector

  datatype ideal_side =
      LeftIdeal
    | RightIdeal
    | TwoSidedIdeal

  type 'k t = {
    field : 'k RC.field_ctx,
    dim : int,
    products : 'k vector vector vector,
    oneOpt : 'k elt option
  }

  type 'k ideal = {
    alg : 'k t,
    side : ideal_side,
    space : 'k VS.t
  }

  type 'k subalg_result = {
    subalg : 'k t,
    basis : 'k MatCtx.mat,
    inclusion : ('k elt, 'k elt) MathMap.hom
  }

  type 'k quotient_result = {
    quot : 'k t,
    projection : ('k elt, 'k elt) MathMap.hom,
    lift : 'k elt -> 'k elt
  }

  (* ---- Field and vector utilities ---- *)

  fun checkSameField (oper : string, c1 : 'k RC.field_ctx, c2 : 'k RC.field_ctx) : unit =
    let
      val r1 = #ring c1
      val r2 = #ring c2
    in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, oper,
          "algebras over incompatible fields " ^ #name r1 ^ " and " ^ #name r2)
      else ()
    end

  fun checkSameAlg (oper : string, a1 : 'k t, a2 : 'k t) : unit =
    let
      val () = checkSameField (oper, #field a1, #field a2)
      val d1 = #dim a1
      val d2 = #dim a2
    in
      if d1 <> d2 then
        E.raiseError (E.RingMismatch, oper,
          "ideals belong to algebras of different dimensions")
      else
        let
          val eqK = #equal (#ring (#field a1))
          val p1 = #products a1
          val p2 = #products a2
          fun chk (i, j, k) =
            if i >= d1 then true
            else if j >= d1 then chk (i + 1, 0, 0)
            else if k >= d1 then chk (i, j + 1, 0)
            else
              let
                val v1 = Vector.sub (Vector.sub (Vector.sub (p1, i), j), k)
                val v2 = Vector.sub (Vector.sub (Vector.sub (p2, i), j), k)
              in
                if eqK (v1, v2) then chk (i, j, k + 1) else false
              end
        in
          if chk (0, 0, 0) then ()
          else E.raiseError (E.RingMismatch, oper,
            "ideals belong to different algebras")
        end
    end

  fun checkElt (oper : string, alg : 'k t, x : 'k elt) : unit =
    if Vector.length x <> #dim alg then
      E.raiseError (E.DimensionMismatch, oper,
        "element length " ^ Int.toString (Vector.length x) ^
        " does not match algebra dimension " ^ Int.toString (#dim alg))
    else ()

  fun zeroVec (ctx : 'k RC.field_ctx, n : int) : 'k vector =
    Vector.tabulate (n, fn _ => #zero (#ring ctx))

  fun basisVec (ctx : 'k RC.field_ctx, n : int, idx : int) : 'k vector =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
    in
      Vector.tabulate (n, fn j => if j = idx then o1 else z)
    end

  fun vecEqual (ctx : 'k RC.field_ctx) (x : 'k vector, y : 'k vector) : bool =
    let
      val n = Vector.length x
      val eqK = #equal (#ring ctx)
      fun go i =
        if i >= n then true
        else if eqK (Vector.sub (x, i), Vector.sub (y, i)) then go (i + 1)
        else false
    in
      n = Vector.length y andalso go 0
    end

  fun vecIsZero (ctx : 'k RC.field_ctx) (x : 'k vector) : bool =
    Vector.all (#isZero (#ring ctx)) x

  fun vecAdd (ctx : 'k RC.field_ctx) (x : 'k vector, y : 'k vector) : 'k vector =
    let val addK = #add (#ring ctx) in
      Vector.tabulate (Vector.length x, fn i => addK (Vector.sub (x, i), Vector.sub (y, i)))
    end

  fun vecSub (ctx : 'k RC.field_ctx) (x : 'k vector, y : 'k vector) : 'k vector =
    let val subK = #sub (#ring ctx) in
      Vector.tabulate (Vector.length x, fn i => subK (Vector.sub (x, i), Vector.sub (y, i)))
    end

  fun vecNeg (ctx : 'k RC.field_ctx) (x : 'k vector) : 'k vector =
    Vector.map (#neg (#ring ctx)) x

  fun vecScale (ctx : 'k RC.field_ctx) (c : 'k, x : 'k vector) : 'k vector =
    let val mulK = #mul (#ring ctx) in
      Vector.map (fn xi => mulK (c, xi)) x
    end

  (* ---- Incremental Gaussian elimination solver (O(n^2) memory, pure arrays) ---- *)

  type 'k lin_solver = {
    ctx : 'k RC.field_ctx,
    numVars : int,
    pivots : ('k vector * 'k) option Array.array
  }

  fun newLinSolver (ctx : 'k RC.field_ctx, numVars : int) : 'k lin_solver =
    {
      ctx = ctx,
      numVars = numVars,
      pivots = Array.array (numVars, NONE)
    }

  (* Adds linear equation `sum_j rowArr[j] * x_j = rhsVal`.
     Returns `true` if consistent, `false` if inconsistent. *)
  fun solverAddEq (s : 'k lin_solver, rowArr : 'k Array.array, rhsVal : 'k) : bool =
    let
      val ctx = #ctx s
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val n = #numVars s
      val pivs = #pivots s

      fun reduce (col : int, curRhs : 'k) : bool =
        if col >= n then
          isZ curRhs
        else
          let val c = Array.sub (rowArr, col) in
            if isZ c then reduce (col + 1, curRhs)
            else
              case Array.sub (pivs, col) of
                SOME (pRow, pRhs) =>
                  let
                    fun elim j =
                      if j >= n then ()
                      else
                        let val pj = Vector.sub (pRow, j) in
                          if not (isZ pj) then
                            Array.update (rowArr, j, subK (Array.sub (rowArr, j), mulK (c, pj)))
                          else ();
                          elim (j + 1)
                        end
                    val () = elim col
                    val nextRhs = subK (curRhs, mulK (c, pRhs))
                  in
                    reduce (col + 1, nextRhs)
                  end
              | NONE =>
                  let
                    val invC = invK c
                    val normRow = Vector.tabulate (n, fn j =>
                      if j < col then #zero r
                      else if j = col then #one r
                      else mulK (Array.sub (rowArr, j), invC))
                    val normRhs = mulK (curRhs, invC)
                    val () = Array.update (pivs, col, SOME (normRow, normRhs))
                  in
                    true
                  end
          end
    in
      reduce (0, rhsVal)
    end

  fun solverBackReduce (s : 'k lin_solver) : ('k vector * 'k) option vector =
    let
      val r = #ring (#ctx s)
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val n = #numVars s
      val pivs = #pivots s
      val reduced = Array.tabulate (n, fn i => Array.sub (pivs, i))
      fun goUp col =
        if col < 0 then ()
        else
          (case Array.sub (reduced, col) of
             NONE => ()
           | SOME (row0, rhs0) =>
               let
                 val work = Array.tabulate (n, fn j => Vector.sub (row0, j))
                 fun elimRight (q, accRhs) =
                   if q >= n then accRhs
                   else
                     let val coeff = Array.sub (work, q) in
                       if isZ coeff then elimRight (q + 1, accRhs)
                       else
                         case Array.sub (reduced, q) of
                           NONE => elimRight (q + 1, accRhs)
                         | SOME (qRow, qRhs) =>
                             let
                               fun subLoop j =
                                 if j >= n then ()
                                 else
                                   let val qj = Vector.sub (qRow, j) in
                                     if not (isZ qj) then
                                       Array.update (work, j, subK (Array.sub (work, j), mulK (coeff, qj)))
                                     else ();
                                     subLoop (j + 1)
                                   end
                               val () = subLoop q
                             in
                               elimRight (q + 1, subK (accRhs, mulK (coeff, qRhs)))
                             end
                     end
                 val finalRhs = elimRight (col + 1, rhs0)
                 val finalRow = Array.vector work
               in
                 Array.update (reduced, col, SOME (finalRow, finalRhs))
               end;
           goUp (col - 1))
      val () = goUp (n - 1)
    in
      Array.vector reduced
    end

  fun solverParticular (s : 'k lin_solver) : 'k vector =
    let
      val z = #zero (#ring (#ctx s))
      val red = solverBackReduce s
    in
      Vector.tabulate (#numVars s, fn i =>
        case Vector.sub (red, i) of
          NONE => z
        | SOME (_, rhs) => rhs)
    end

  fun solverNullspace (s : 'k lin_solver) : 'k vector list =
    let
      val r = #ring (#ctx s)
      val z = #zero r
      val o1 = #one r
      val negK = #neg r
      val n = #numVars s
      val red = solverBackReduce s
      fun collect (f, acc) =
        if f < 0 then acc
        else
          case Vector.sub (red, f) of
            SOME _ => collect (f - 1, acc)
          | NONE =>
              let
                val v = Vector.tabulate (n, fn i =>
                  if i = f then o1
                  else
                    case Vector.sub (red, i) of
                      NONE => z
                    | SOME (row, _) => negK (Vector.sub (row, f)))
              in
                collect (f - 1, v :: acc)
              end
    in
      collect (n - 1, [])
    end

  (* ---- Core bilinear product and identity discovery ---- *)

  fun mulRaw (ctx : 'k RC.field_ctx, d : int, products : 'k vector vector vector,
              x : 'k elt, y : 'k elt) : 'k elt =
    if d = 0 then Vector.fromList []
    else
      let
        val r = #ring ctx
        val z = #zero r
        val isZ = #isZero r
        val addK = #add r
        val mulK = #mul r
        val out = Array.array (d, z)
        fun loopI i =
          if i >= d then ()
          else
            let val xi = Vector.sub (x, i) in
              if isZ xi then loopI (i + 1)
              else
                let
                  val pi = Vector.sub (products, i)
                  fun loopJ j =
                    if j >= d then ()
                    else
                      let val yj = Vector.sub (y, j) in
                        if isZ yj then loopJ (j + 1)
                        else
                          let
                            val c = mulK (xi, yj)
                            val pij = Vector.sub (pi, j)
                            fun loopK k =
                              if k >= d then ()
                              else
                                let val v = Vector.sub (pij, k) in
                                  if not (isZ v) then
                                    Array.update (out, k, addK (Array.sub (out, k), mulK (c, v)))
                                  else ();
                                  loopK (k + 1)
                                end
                          in
                            loopK 0;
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
        Array.vector out
      end

  fun findOneRaw (ctx : 'k RC.field_ctx, d : int, products : 'k vector vector vector) : 'k elt option =
    if d = 0 then SOME (Vector.fromList [])
    else
      let
        val r = #ring ctx
        val z = #zero r
        val o1 = #one r
        val solver = newLinSolver (ctx, d)
        (* Left unit: u * e_j = e_j => sum_i u_i * products[i][j][k] = delta_{j,k}
           Right unit: e_j * u = e_j => sum_i u_i * products[j][i][k] = delta_{j,k} *)
        fun addLeft (j, k) =
          if j >= d then true
          else if k >= d then addLeft (j + 1, 0)
          else
            let
              val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (products, i), j), k))
              val rhs = if j = k then o1 else z
            in
              if solverAddEq (solver, row, rhs) then addLeft (j, k + 1)
              else false
            end
        fun addRight (j, k) =
          if j >= d then true
          else if k >= d then addRight (j + 1, 0)
          else
            let
              val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (products, j), i), k))
              val rhs = if j = k then o1 else z
            in
              if solverAddEq (solver, row, rhs) then addRight (j, k + 1)
              else false
            end
      in
        if addLeft (0, 0) andalso addRight (0, 0) then
          SOME (solverParticular solver)
        else
          NONE
      end

  fun makeAlgUnchecked (ctx : 'k RC.field_ctx, d : int, products : 'k vector vector vector) : 'k t =
    {
      field = ctx,
      dim = d,
      products = products,
      oneOpt = findOneRaw (ctx, d, products)
    }

  (* ---- Construction and inspection ---- *)

  fun fromBasisProducts (bdg : budget) (ctx : 'k RC.field_ctx, products : 'k vector vector vector) : 'k t =
    let
      val d = Vector.length products
      val () = NcalgBudget.checkAlgDim (bdg, "GenAlg.fromBasisProducts", d)
      val () =
        Vector.app (fn row =>
          if Vector.length row <> d then
            E.raiseError (E.DimensionMismatch, "GenAlg.fromBasisProducts",
              "basis product table row length mismatch")
          else
            Vector.app (fn cell =>
              if Vector.length cell <> d then
                E.raiseError (E.DimensionMismatch, "GenAlg.fromBasisProducts",
                  "basis product vector length mismatch")
              else ()) row) products
    in
      makeAlgUnchecked (ctx, d, products)
    end

  fun fromStructureConstants (bdg : budget)
        (ctx : 'k RC.field_ctx, d : int, mulBasis : int * int -> 'k vector) : 'k t =
    let
      val () =
        if d < 0 then
          E.raiseError (E.Domain, "GenAlg.fromStructureConstants", "dimension must be >= 0")
        else ()
      val () = NcalgBudget.checkAlgDim (bdg, "GenAlg.fromStructureConstants", d)
      val products = Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          let val v = mulBasis (i, j) in
            if Vector.length v <> d then
              E.raiseError (E.DimensionMismatch, "GenAlg.fromStructureConstants",
                "mulBasis returned vector of wrong length")
            else v
          end))
    in
      makeAlgUnchecked (ctx, d, products)
    end

  fun fromAssocGen (al : 'k AssocAlg.gen_alg) : 'k t =
    let
      val ctx = #field al
      val d = #dim al
      val tables = #mulTables al
      (* AssocAlg convention: (e_i * e_j)_k = (tables[i])[k][j] *)
      val products = Vector.tabulate (d, fn i =>
        let val mi = Vector.sub (tables, i) in
          Vector.tabulate (d, fn j =>
            Vector.tabulate (d, fn k => Vector.sub (Vector.sub (mi, k), j)))
        end)
    in
      {
        field = ctx,
        dim = d,
        products = products,
        oneOpt = #oneOpt al
      }
    end

  fun field (alg : 'k t) : 'k RC.field_ctx = #field alg
  fun dim (alg : 'k t) : int = #dim alg
  fun basisProducts (alg : 'k t) : 'k vector vector vector = #products alg
  fun basis (alg : 'k t) : 'k elt vector =
    Vector.tabulate (#dim alg, fn i => basisVec (#field alg, #dim alg, i))
  fun zero (alg : 'k t) : 'k elt = zeroVec (#field alg, #dim alg)
  fun oneOpt (alg : 'k t) : 'k elt option = #oneOpt alg
  fun hasUnit (alg : 'k t) : bool = Option.isSome (#oneOpt alg)

  fun equal (alg : 'k t, x : 'k elt, y : 'k elt) : bool =
    let
      val () = checkElt ("GenAlg.equal", alg, x)
      val () = checkElt ("GenAlg.equal", alg, y)
    in
      vecEqual (#field alg) (x, y)
    end

  fun toString (alg : 'k t, x : 'k elt) : string =
    let
      val () = checkElt ("GenAlg.toString", alg, x)
      val r = #ring (#field alg)
      val isZ = #isZero r
      val eqK = #equal r
      val o1 = #one r
      val strK = #toString r
      val d = #dim alg
      fun collect (i, acc) =
        if i >= d then List.rev acc
        else
          let val ci = Vector.sub (x, i) in
            if isZ ci then collect (i + 1, acc)
            else
              let
                val term =
                  if eqK (ci, o1) then "e" ^ Int.toString i
                  else "(" ^ strK ci ^ ")*e" ^ Int.toString i
              in
                collect (i + 1, term :: acc)
              end
          end
    in
      case collect (0, []) of
        [] => "0"
      | terms => String.concatWith " + " terms
    end

  fun toMultilinear (alg : 'k t) : 'k Multilinear.tensor =
    let val prods = #products alg in
      Multilinear.fromAlgebraTable (#field alg, #dim alg, fn (i, j) =>
        Vector.sub (Vector.sub (prods, i), j))
    end

  (* ---- Element arithmetic and regular representations ---- *)

  fun add (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("GenAlg.add", alg, x);
     checkElt ("GenAlg.add", alg, y);
     vecAdd (#field alg) (x, y))

  fun sub (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("GenAlg.sub", alg, x);
     checkElt ("GenAlg.sub", alg, y);
     vecSub (#field alg) (x, y))

  fun neg (alg : 'k t, x : 'k elt) : 'k elt =
    (checkElt ("GenAlg.neg", alg, x);
     vecNeg (#field alg) x)

  fun scale (alg : 'k t, c : 'k, x : 'k elt) : 'k elt =
    (checkElt ("GenAlg.scale", alg, x);
     vecScale (#field alg) (c, x))

  fun mul (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("GenAlg.mul", alg, x);
     checkElt ("GenAlg.mul", alg, y);
     mulRaw (#field alg, #dim alg, #products alg, x, y))

  fun commutator (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    sub (alg, mul (alg, x, y), mul (alg, y, x))

  fun associator (alg : 'k t, x : 'k elt, y : 'k elt, z : 'k elt) : 'k elt =
    sub (alg, mul (alg, mul (alg, x, y), z), mul (alg, x, mul (alg, y, z)))

  (* Row j of L_x is x * e_j, so v * L_x = x * v *)
  fun leftMulMatrix (alg : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("GenAlg.leftMulMatrix", alg, x)
      val d = #dim alg
      val ctx = #field alg
      val r = #ring ctx
      val z = #zero r
      val isZ = #isZero r
      val addK = #add r
      val mulK = #mul r
      val prods = #products alg
    in
      Vector.tabulate (d, fn j =>
        let
          val row = Array.array (d, z)
          fun loopI i =
            if i >= d then ()
            else
              let val xi = Vector.sub (x, i) in
                if isZ xi then loopI (i + 1)
                else
                  let
                    val pij = Vector.sub (Vector.sub (prods, i), j)
                    fun loopK k =
                      if k >= d then ()
                      else
                        let val v = Vector.sub (pij, k) in
                          if not (isZ v) then
                            Array.update (row, k, addK (Array.sub (row, k), mulK (xi, v)))
                          else ();
                          loopK (k + 1)
                        end
                  in
                    loopK 0;
                    loopI (i + 1)
                  end
              end
          val () = loopI 0
        in
          Array.vector row
        end)
    end

  (* Row i of R_x is e_i * x, so v * R_x = v * x *)
  fun rightMulMatrix (alg : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("GenAlg.rightMulMatrix", alg, x)
      val d = #dim alg
      val ctx = #field alg
      val r = #ring ctx
      val z = #zero r
      val isZ = #isZero r
      val addK = #add r
      val mulK = #mul r
      val prods = #products alg
    in
      Vector.tabulate (d, fn i =>
        let
          val row = Array.array (d, z)
          val pi = Vector.sub (prods, i)
          fun loopJ j =
            if j >= d then ()
            else
              let val xj = Vector.sub (x, j) in
                if isZ xj then loopJ (j + 1)
                else
                  let
                    val pij = Vector.sub (pi, j)
                    fun loopK k =
                      if k >= d then ()
                      else
                        let val v = Vector.sub (pij, k) in
                          if not (isZ v) then
                            Array.update (row, k, addK (Array.sub (row, k), mulK (xj, v)))
                          else ();
                          loopK (k + 1)
                        end
                  in
                    loopK 0;
                    loopJ (j + 1)
                  end
              end
          val () = loopJ 0
        in
          Array.vector row
        end)
    end

  fun invOpt (alg : 'k t, x : 'k elt) : 'k elt option =
    let
      val () = checkElt ("GenAlg.invOpt", alg, x)
      val d = #dim alg
      val ctx = #field alg
    in
      case #oneOpt alg of
        NONE => NONE
      | SOME u =>
          if d = 0 then SOME u
          else
            let
              (* Two-sided inverse y satisfies y * L_x = u and y * R_x = u *)
              val lx = leftMulMatrix (alg, x)
              val rx = rightMulMatrix (alg, x)
              val solver = newLinSolver (ctx, d)
              fun addMatCols (mat : 'k MatCtx.mat, col : int) : bool =
                if col >= d then true
                else
                  let
                    val eqRow = Array.tabulate (d, fn i => Vector.sub (Vector.sub (mat, i), col))
                    val rhs = Vector.sub (u, col)
                  in
                    if solverAddEq (solver, eqRow, rhs) then addMatCols (mat, col + 1)
                    else false
                  end
            in
              if addMatCols (lx, 0) andalso addMatCols (rx, 0) then
                SOME (solverParticular solver)
              else
                NONE
            end
    end

  fun isUnit (alg : 'k t, x : 'k elt) : bool =
    Option.isSome (invOpt (alg, x))

  fun random (rng : Random.gen, drawScalar : Random.gen -> 'k * Random.gen, alg : 'k t)
        : 'k elt * Random.gen =
    let
      val d = #dim alg
      fun go (i, g, acc) =
        if i >= d then (Vector.fromList (List.rev acc), g)
        else
          let val (c, g') = drawScalar g in
            go (i + 1, g', c :: acc)
          end
    in
      go (0, rng, [])
    end

  (* ---- Structural predicates ---- *)

  fun basisProd (alg : 'k t, i : int, j : int) : 'k elt =
    Vector.sub (Vector.sub (#products alg, i), j)

  fun isAssociative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val prods = #products alg
      fun chk (i, j, k) =
        if i >= d then true
        else if j >= d then chk (i + 1, 0, 0)
        else if k >= d then chk (i, j + 1, 0)
        else
          let
            val eij = Vector.sub (Vector.sub (prods, i), j)
            val ejk = Vector.sub (Vector.sub (prods, j), k)
            val ek = basisVec (ctx, d, k)
            val ei = basisVec (ctx, d, i)
            val lhs = mulRaw (ctx, d, prods, eij, ek)
            val rhs = mulRaw (ctx, d, prods, ei, ejk)
          in
            if vecEqual ctx (lhs, rhs) then chk (i, j, k + 1)
            else false
          end
    in
      chk (0, 0, 0)
    end

  fun toAssocGenOpt (alg : 'k t) : 'k AssocAlg.gen_alg option =
    let val d = #dim alg in
      if d = 0 orelse not (isAssociative alg) then NONE
      else
        let
          val prods = #products alg
          val tables = Vector.tabulate (d, fn i =>
            let val pi = Vector.sub (prods, i) in
              Vector.tabulate (d, fn k =>
                Vector.tabulate (d, fn j => Vector.sub (Vector.sub (pi, j), k)))
            end)
        in
          SOME (AssocAlg.genInit (#field alg, tables))
        end
    end

  fun isCommutative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      fun chk (i, j) =
        if i >= d then true
        else if j >= d then chk (i + 1, i + 2)
        else if vecEqual ctx (basisProd (alg, i, j), basisProd (alg, j, i)) then
          chk (i, j + 1)
        else false
    in
      chk (0, 1)
    end

  fun isAlternative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val bs = basis alg
      fun assocB (i, j, k) =
        associator (alg, Vector.sub (bs, i), Vector.sub (bs, j), Vector.sub (bs, k))
      (* Left alternative: (e_i, e_i, e_j) = 0 and (e_i, e_k, e_j) + (e_k, e_i, e_j) = 0 *)
      fun chkLeftDiag (i, j) =
        if i >= d then true
        else if j >= d then chkLeftDiag (i + 1, 0)
        else if vecIsZero ctx (assocB (i, i, j)) then chkLeftDiag (i, j + 1)
        else false
      fun chkLeftLin (i, k, j) =
        if i >= d then true
        else if k >= d then chkLeftLin (i + 1, i + 2, 0)
        else if j >= d then chkLeftLin (i, k + 1, 0)
        else if vecIsZero ctx (vecAdd ctx (assocB (i, k, j), assocB (k, i, j))) then
          chkLeftLin (i, k, j + 1)
        else false
      (* Right alternative: (e_j, e_i, e_i) = 0 and (e_j, e_i, e_k) + (e_j, e_k, e_i) = 0 *)
      fun chkRightDiag (i, j) =
        if i >= d then true
        else if j >= d then chkRightDiag (i + 1, 0)
        else if vecIsZero ctx (assocB (j, i, i)) then chkRightDiag (i, j + 1)
        else false
      fun chkRightLin (i, k, j) =
        if i >= d then true
        else if k >= d then chkRightLin (i + 1, i + 2, 0)
        else if j >= d then chkRightLin (i, k + 1, 0)
        else if vecIsZero ctx (vecAdd ctx (assocB (j, i, k), assocB (j, k, i))) then
          chkRightLin (i, k, j + 1)
        else false
    in
      chkLeftDiag (0, 0) andalso chkLeftLin (0, 1, 0) andalso
      chkRightDiag (0, 0) andalso chkRightLin (0, 1, 0)
    end

  fun isLie (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val bs = basis alg
      fun chkDiag i =
        if i >= d then true
        else if vecIsZero ctx (basisProd (alg, i, i)) then chkDiag (i + 1)
        else false
      fun chkSkew (i, j) =
        if i >= d then true
        else if j >= d then chkSkew (i + 1, i + 2)
        else if vecIsZero ctx (vecAdd ctx (basisProd (alg, i, j), basisProd (alg, j, i))) then
          chkSkew (i, j + 1)
        else false
      fun chkJacobi (i, j, k) =
        if i >= d then true
        else if j >= d then chkJacobi (i + 1, i + 2, i + 3)
        else if k >= d then chkJacobi (i, j + 1, j + 2)
        else
          let
            val t1 = mul (alg, basisProd (alg, i, j), Vector.sub (bs, k))
            val t2 = mul (alg, basisProd (alg, j, k), Vector.sub (bs, i))
            val t3 = mul (alg, basisProd (alg, k, i), Vector.sub (bs, j))
          in
            if vecIsZero ctx (vecAdd ctx (t1, vecAdd ctx (t2, t3))) then
              chkJacobi (i, j, k + 1)
            else false
          end
    in
      chkDiag 0 andalso chkSkew (0, 1) andalso chkJacobi (0, 1, 2)
    end

  fun isJordan (alg : 'k t) : bool =
    if not (isCommutative alg) then false
    else
      let
        val d = #dim alg
        val ctx = #field alg
        val r = #ring ctx
        val twoK = #fromInt r (IntInf.fromInt 2)
        val charIsTwo = #characteristic r = IntInf.fromInt 2
        val bs = basis alg
        (* T(a, b, c; m) = ((e_a * e_b) * e_m) * e_c - (e_a * e_b) * (e_m * e_c) *)
        fun term (a, b, c, m) =
          let
            val ab = basisProd (alg, a, b)
            val em = Vector.sub (bs, m)
            val ec = Vector.sub (bs, c)
            val mc = basisProd (alg, m, c)
            val lhs = mul (alg, mul (alg, ab, em), ec)
            val rhs = mul (alg, ab, mc)
          in
            vecSub ctx (lhs, rhs)
          end
        fun chk1 (i, m) =
          if i >= d then true
          else if m >= d then chk1 (i + 1, 0)
          else if vecIsZero ctx (term (i, i, i, m)) then chk1 (i, m + 1)
          else false
        fun chk2 (i, k, m) =
          if i >= d then true
          else if k >= d then chk2 (i + 1, 0, 0)
          else if i = k then chk2 (i, k + 1, 0)
          else if m >= d then chk2 (i, k + 1, 0)
          else
            let
              val v = vecAdd ctx (term (i, i, k, m), vecScale ctx (twoK, term (i, k, i, m)))
            in
              if vecIsZero ctx v then chk2 (i, k, m + 1)
              else false
            end
        fun chk3 (i, j, k, m) =
          if i >= d then true
          else if j >= d then chk3 (i + 1, i + 2, i + 3, 0)
          else if k >= d then chk3 (i, j + 1, j + 2, 0)
          else if m >= d then chk3 (i, j, k + 1, 0)
          else
            let
              val v = vecAdd ctx (term (i, j, k, m),
                        vecAdd ctx (term (j, k, i, m), term (k, i, j, m)))
            in
              if vecIsZero ctx v then chk3 (i, j, k, m + 1)
              else false
            end
      in
        chk1 (0, 0) andalso chk2 (0, 0, 0) andalso (charIsTwo orelse chk3 (0, 1, 2, 0))
      end

  (* ---- Incremental row-echelon spanning engine for spinning ---- *)

  fun spinTryInsert (ctx : 'k RC.field_ctx, d : int,
                     pivots : 'k vector option Array.array, v : 'k vector) : 'k vector option =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val work = Array.tabulate (d, fn j => Vector.sub (v, j))
      fun go col =
        if col >= d then NONE
        else
          let val c = Array.sub (work, col) in
            if isZ c then go (col + 1)
            else
              case Array.sub (pivots, col) of
                SOME pRow =>
                  let
                    fun elim j =
                      if j >= d then ()
                      else
                        let val pj = Vector.sub (pRow, j) in
                          if not (isZ pj) then
                            Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                          else ();
                          elim (j + 1)
                        end
                    val () = elim col
                  in
                    go (col + 1)
                  end
              | NONE =>
                  let
                    val invC = invK c
                    val norm = Vector.tabulate (d, fn j =>
                      if j < col then #zero r
                      else if j = col then #one r
                      else mulK (Array.sub (work, j), invC))
                    val () = Array.update (pivots, col, SOME norm)
                  in
                    SOME norm
                  end
          end
    in
      go 0
    end

  fun buildSubalgResult (alg : 'k t, sp : 'k VS.t) : 'k subalg_result =
    let
      val ctx = #field alg
      val d = #dim alg
      val k = VS.dimension sp
      val bVecs = VS.basis sp
      val bMat = VS.basisMatrix sp
      val subProds = Vector.tabulate (k, fn i =>
        let val bi = Vector.sub (bVecs, i) in
          Vector.tabulate (k, fn j =>
            VS.coordinates (sp, mul (alg, bi, Vector.sub (bVecs, j))))
        end)
      val subalg = makeAlgUnchecked (ctx, k, subProds)
      val incMap = MathMap.totalMap {
        domainName = "SubAlg(dim=" ^ Int.toString k ^ ")",
        codomainName = "GenAlg(dim=" ^ Int.toString d ^ ")",
        apply = fn c => VS.fromCoordinates (sp, c),
        preimageOpt = SOME (fn x => VS.coordinatesOpt (sp, x))
      }
      val inclusion = MathMap.makeHom {
        kind = MathMap.AlgebraHom,
        map = incMap,
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME (k = d),
        kernelGensOpt = SOME [],
        imageGensOpt = SOME (Vector.foldr op:: [] bVecs)
      }
    in
      {subalg = subalg, basis = bMat, inclusion = inclusion}
    end

  (* ---- Subalgebras, ideals, quotients, and annihilators ---- *)

  fun subalgebra (bdg : budget) (alg : 'k t, gens : 'k elt list) : 'k subalg_result =
    let
      val ctx = #field alg
      val d = #dim alg
      val () = NcalgBudget.checkAlgDim (bdg, "GenAlg.subalgebra", d)
      val () = List.app (fn g => checkElt ("GenAlg.subalgebra", alg, g)) gens
      val pivots = Array.array (d, NONE)
      fun seed ([], acc) = List.rev acc
        | seed (g :: gs, acc) =
            case spinTryInsert (ctx, d, pivots, g) of
              SOME nv => seed (gs, nv :: acc)
            | NONE => seed (gs, acc)
      val initBasis = seed (gens, [])
      fun bfs ([], [], allBasis) = allBasis
        | bfs ([], qBack, allBasis) = bfs (List.rev qBack, [], allBasis)
        | bfs (v :: qFront, qBack, allBasis) =
            let
              fun tryMul ([], qb, ab) = (qb, ab)
                | tryMul (w :: ws, qb, ab) =
                    let
                      val (qb1, ab1) =
                        case spinTryInsert (ctx, d, pivots, mul (alg, v, w)) of
                          SOME nv => (nv :: qb, nv :: ab)
                        | NONE => (qb, ab)
                      val (qb2, ab2) =
                        case spinTryInsert (ctx, d, pivots, mul (alg, w, v)) of
                          SOME nv => (nv :: qb1, nv :: ab1)
                        | NONE => (qb1, ab1)
                    in
                      tryMul (ws, qb2, ab2)
                    end
              val (qb', ab') = tryMul (allBasis, qBack, allBasis)
            in
              bfs (qFront, qb', ab')
            end
      val spun = bfs (initBasis, [], initBasis)
      val sp = VS.fromGenerators (ctx, d, spun)
    in
      buildSubalgResult (alg, sp)
    end

  fun ideal (bdg : budget) (alg : 'k t, side : ideal_side, gens : 'k elt list) : 'k ideal =
    let
      val ctx = #field alg
      val d = #dim alg
      val () = NcalgBudget.checkAlgDim (bdg, "GenAlg.ideal", d)
      val () = List.app (fn g => checkElt ("GenAlg.ideal", alg, g)) gens
      val bs = basis alg
      val pivots = Array.array (d, NONE)
      fun seed ([], acc) = List.rev acc
        | seed (g :: gs, acc) =
            case spinTryInsert (ctx, d, pivots, g) of
              SOME nv => seed (gs, nv :: acc)
            | NONE => seed (gs, acc)
      val initBasis = seed (gens, [])
      val doLeft = (side = LeftIdeal orelse side = TwoSidedIdeal)
      val doRight = (side = RightIdeal orelse side = TwoSidedIdeal)
      fun bfs ([], [], allBasis) = allBasis
        | bfs ([], qBack, allBasis) = bfs (List.rev qBack, [], allBasis)
        | bfs (v :: qFront, qBack, allBasis) =
            let
              fun stepBasis (i, qb, ab) =
                if i >= d then (qb, ab)
                else
                  let
                    val ei = Vector.sub (bs, i)
                    val (qb1, ab1) =
                      if doLeft then
                        case spinTryInsert (ctx, d, pivots, mul (alg, ei, v)) of
                          SOME nv => (nv :: qb, nv :: ab)
                        | NONE => (qb, ab)
                      else (qb, ab)
                    val (qb2, ab2) =
                      if doRight then
                        case spinTryInsert (ctx, d, pivots, mul (alg, v, ei)) of
                          SOME nv => (nv :: qb1, nv :: ab1)
                        | NONE => (qb1, ab1)
                      else (qb1, ab1)
                  in
                    stepBasis (i + 1, qb2, ab2)
                  end
              val (qb', ab') = stepBasis (0, qBack, allBasis)
            in
              bfs (qFront, qb', ab')
            end
      val spun = bfs (initBasis, [], initBasis)
      val sp = VS.fromGenerators (ctx, d, spun)
    in
      {alg = alg, side = side, space = sp}
    end

  fun idealSide (id : 'k ideal) : ideal_side = #side id
  fun idealDim (id : 'k ideal) : int = VS.dimension (#space id)
  fun idealBasis (id : 'k ideal) : 'k MatCtx.mat = VS.basisMatrix (#space id)
  fun idealSpace (id : 'k ideal) : 'k VS.t = #space id

  fun idealMember (id : 'k ideal, x : 'k elt) : bool =
    (checkElt ("GenAlg.idealMember", #alg id, x);
     VS.member (#space id, x))

  fun isLeftClosed (alg : 'k t, sp : 'k VS.t) : bool =
    let
      val d = #dim alg
      val bs = basis alg
      val sBasis = VS.basis sp
      val k = Vector.length sBasis
      fun chk (i, j) =
        if i >= d then true
        else if j >= k then chk (i + 1, 0)
        else if VS.member (sp, mul (alg, Vector.sub (bs, i), Vector.sub (sBasis, j))) then
          chk (i, j + 1)
        else false
    in
      chk (0, 0)
    end

  fun isRightClosed (alg : 'k t, sp : 'k VS.t) : bool =
    let
      val d = #dim alg
      val bs = basis alg
      val sBasis = VS.basis sp
      val k = Vector.length sBasis
      fun chk (i, j) =
        if i >= d then true
        else if j >= k then chk (i + 1, 0)
        else if VS.member (sp, mul (alg, Vector.sub (sBasis, j), Vector.sub (bs, i))) then
          chk (i, j + 1)
        else false
    in
      chk (0, 0)
    end

  fun classifyClosedSide (alg : 'k t, sp : 'k VS.t, fallback : ideal_side) : ideal_side option =
    let
      val lOk = isLeftClosed (alg, sp)
      val rOk = isRightClosed (alg, sp)
    in
      if lOk andalso rOk then SOME TwoSidedIdeal
      else if lOk then SOME LeftIdeal
      else if rOk then SOME RightIdeal
      else
        case fallback of
          LeftIdeal => if lOk then SOME LeftIdeal else NONE
        | RightIdeal => if rOk then SOME RightIdeal else NONE
        | TwoSidedIdeal => NONE
    end

  fun idealSum (i1 : 'k ideal, i2 : 'k ideal) : 'k ideal =
    let
      val () = checkSameAlg ("GenAlg.idealSum", #alg i1, #alg i2)
      val alg = #alg i1
      val sp = VS.sum (#space i1, #space i2)
      val fallback =
        if #side i1 = #side i2 then #side i1
        else if #side i1 = TwoSidedIdeal then #side i2
        else if #side i2 = TwoSidedIdeal then #side i1
        else TwoSidedIdeal
    in
      case classifyClosedSide (alg, sp, fallback) of
        SOME s => {alg = alg, side = s, space = sp}
      | NONE =>
          E.raiseError (E.Domain, "GenAlg.idealSum",
            "sum of incompatible left and right ideals is not closed as an ideal")
    end

  fun idealMeet (i1 : 'k ideal, i2 : 'k ideal) : 'k ideal =
    let
      val () = checkSameAlg ("GenAlg.idealMeet", #alg i1, #alg i2)
      val alg = #alg i1
      val sp = VS.meet (#space i1, #space i2)
      val fallback =
        if #side i1 = #side i2 then #side i1
        else if #side i1 = TwoSidedIdeal then #side i2
        else if #side i2 = TwoSidedIdeal then #side i1
        else TwoSidedIdeal
    in
      case classifyClosedSide (alg, sp, fallback) of
        SOME s => {alg = alg, side = s, space = sp}
      | NONE =>
          E.raiseError (E.Domain, "GenAlg.idealMeet",
            "intersection of incompatible left and right ideals is not closed as an ideal")
    end

  fun idealProduct (bdg : budget) (i1 : 'k ideal, i2 : 'k ideal) : 'k ideal =
    let
      val () = checkSameAlg ("GenAlg.idealProduct", #alg i1, #alg i2)
      val alg = #alg i1
      val ctx = #field alg
      val d = #dim alg
      val () = NcalgBudget.checkAlgDim (bdg, "GenAlg.idealProduct", d)
      val b1 = VS.basis (#space i1)
      val b2 = VS.basis (#space i2)
      val k1 = Vector.length b1
      val k2 = Vector.length b2
      fun collectProds (i, j, acc) =
        if i >= k1 then acc
        else if j >= k2 then collectProds (i + 1, 0, acc)
        else collectProds (i, j + 1, mul (alg, Vector.sub (b1, i), Vector.sub (b2, j)) :: acc)
      val gens = collectProds (0, 0, [])
      val sp = VS.fromGenerators (ctx, d, gens)
      val fallback =
        case (#side i1, #side i2) of
          (TwoSidedIdeal, TwoSidedIdeal) => TwoSidedIdeal
        | (LeftIdeal, RightIdeal) => TwoSidedIdeal
        | (LeftIdeal, TwoSidedIdeal) => TwoSidedIdeal
        | (TwoSidedIdeal, RightIdeal) => TwoSidedIdeal
        | (LeftIdeal, LeftIdeal) => LeftIdeal
        | (TwoSidedIdeal, LeftIdeal) => LeftIdeal
        | (RightIdeal, RightIdeal) => RightIdeal
        | (RightIdeal, TwoSidedIdeal) => RightIdeal
        | (RightIdeal, LeftIdeal) => TwoSidedIdeal
    in
      case classifyClosedSide (alg, sp, fallback) of
        SOME s => {alg = alg, side = s, space = sp}
      | NONE => ideal bdg (alg, fallback, gens)
    end

  fun quotient (alg : 'k t, id : 'k ideal) : 'k quotient_result =
    let
      val () = checkSameAlg ("GenAlg.quotient", alg, #alg id)
      val () =
        if #side id <> TwoSidedIdeal andalso
           not (isLeftClosed (alg, #space id) andalso isRightClosed (alg, #space id)) then
          E.raiseError (E.Domain, "GenAlg.quotient",
            "quotient requires a two-sided ideal")
        else ()
      val ctx = #field alg
      val d = #dim alg
      val full = VS.fullSpace (ctx, d)
      val {quot = qSpace, projection = projVS, lift = liftVS} = VS.quotient (full, #space id)
      val qDim = VS.dimension qSpace
      val lifts = Vector.tabulate (qDim, fn i => liftVS (basisVec (ctx, qDim, i)))
      val qProds = Vector.tabulate (qDim, fn i =>
        let val li = Vector.sub (lifts, i) in
          Vector.tabulate (qDim, fn j =>
            MathMap.applyHom (projVS, mul (alg, li, Vector.sub (lifts, j))))
        end)
      val qAlg = makeAlgUnchecked (ctx, qDim, qProds)
      val projMap = MathMap.totalMap {
        domainName = "GenAlg(dim=" ^ Int.toString d ^ ")",
        codomainName = "GenAlg(dim=" ^ Int.toString qDim ^ ")",
        apply = fn x => (checkElt ("GenAlg.quotient.projection", alg, x); MathMap.applyHom (projVS, x)),
        preimageOpt = SOME (fn y =>
          if Vector.length y <> qDim then NONE else SOME (liftVS y))
      }
      val projection = MathMap.makeHom {
        kind = MathMap.AlgebraHom,
        map = projMap,
        isInjectiveOpt = SOME (qDim = d),
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME (Vector.foldr op:: [] (VS.basis (#space id))),
        imageGensOpt = SOME (Vector.foldr op:: [] (basis qAlg))
      }
    in
      {quot = qAlg, projection = projection, lift = liftVS}
    end

  fun leftAnnihilator (alg : 'k t, subSp : 'k VS.t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val () = checkSameField ("GenAlg.leftAnnihilator", ctx, VS.field subSp)
      val () =
        if VS.degree subSp <> d then
          E.raiseError (E.DimensionMismatch, "GenAlg.leftAnnihilator",
            "subspace degree does not match algebra dimension")
        else ()
      val z = #zero (#ring ctx)
      val solver = newLinSolver (ctx, d)
      val sBasis = VS.basis subSp
      fun addForVec v =
        let
          val rv = rightMulMatrix (alg, v)
          fun addCol k =
            if k >= d then ()
            else
              let val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (rv, i), k)) in
                ignore (solverAddEq (solver, eq, z));
                addCol (k + 1)
              end
        in
          addCol 0
        end
      val () = Vector.app addForVec sBasis
    in
      VS.fromGenerators (ctx, d, solverNullspace solver)
    end

  fun rightAnnihilator (alg : 'k t, subSp : 'k VS.t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val () = checkSameField ("GenAlg.rightAnnihilator", ctx, VS.field subSp)
      val () =
        if VS.degree subSp <> d then
          E.raiseError (E.DimensionMismatch, "GenAlg.rightAnnihilator",
            "subspace degree does not match algebra dimension")
        else ()
      val z = #zero (#ring ctx)
      val solver = newLinSolver (ctx, d)
      val sBasis = VS.basis subSp
      fun addForVec v =
        let
          val lv = leftMulMatrix (alg, v)
          fun addCol k =
            if k >= d then ()
            else
              let val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (lv, i), k)) in
                ignore (solverAddEq (solver, eq, z));
                addCol (k + 1)
              end
        in
          addCol 0
        end
      val () = Vector.app addForVec sBasis
    in
      VS.fromGenerators (ctx, d, solverNullspace solver)
    end

  fun annihilator (alg : 'k t, subSp : 'k VS.t) : 'k VS.t =
    VS.meet (leftAnnihilator (alg, subSp), rightAnnihilator (alg, subSp))

  (* ---- Center, nuclei, centroid, derivations, and algebra products ---- *)

  fun leftNucleus (alg : 'k t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val z = #zero (#ring ctx)
      val bs = basis alg
      val solver = newLinSolver (ctx, d)
      fun loop (j, k) =
        if j >= d then ()
        else if k >= d then loop (j + 1, 0)
        else
          let
            val ej = Vector.sub (bs, j)
            val ek = Vector.sub (bs, k)
            val assocs = Vector.tabulate (d, fn i => associator (alg, Vector.sub (bs, i), ej, ek))
            fun addCoord m =
              if m >= d then ()
              else
                let val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (assocs, i), m)) in
                  ignore (solverAddEq (solver, eq, z));
                  addCoord (m + 1)
                end
          in
            addCoord 0;
            loop (j, k + 1)
          end
      val () = loop (0, 0)
    in
      VS.fromGenerators (ctx, d, solverNullspace solver)
    end

  fun midNucleus (alg : 'k t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val z = #zero (#ring ctx)
      val bs = basis alg
      val solver = newLinSolver (ctx, d)
      fun loop (i, k) =
        if i >= d then ()
        else if k >= d then loop (i + 1, 0)
        else
          let
            val ei = Vector.sub (bs, i)
            val ek = Vector.sub (bs, k)
            val assocs = Vector.tabulate (d, fn j => associator (alg, ei, Vector.sub (bs, j), ek))
            fun addCoord m =
              if m >= d then ()
              else
                let val eq = Array.tabulate (d, fn j => Vector.sub (Vector.sub (assocs, j), m)) in
                  ignore (solverAddEq (solver, eq, z));
                  addCoord (m + 1)
                end
          in
            addCoord 0;
            loop (i, k + 1)
          end
      val () = loop (0, 0)
    in
      VS.fromGenerators (ctx, d, solverNullspace solver)
    end

  fun rightNucleus (alg : 'k t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val z = #zero (#ring ctx)
      val bs = basis alg
      val solver = newLinSolver (ctx, d)
      fun loop (i, j) =
        if i >= d then ()
        else if j >= d then loop (i + 1, 0)
        else
          let
            val ei = Vector.sub (bs, i)
            val ej = Vector.sub (bs, j)
            val assocs = Vector.tabulate (d, fn k => associator (alg, ei, ej, Vector.sub (bs, k)))
            fun addCoord m =
              if m >= d then ()
              else
                let val eq = Array.tabulate (d, fn k => Vector.sub (Vector.sub (assocs, k), m)) in
                  ignore (solverAddEq (solver, eq, z));
                  addCoord (m + 1)
                end
          in
            addCoord 0;
            loop (i, j + 1)
          end
      val () = loop (0, 0)
    in
      VS.fromGenerators (ctx, d, solverNullspace solver)
    end

  fun nucleus (alg : 'k t) : 'k VS.t =
    VS.meet (leftNucleus alg, VS.meet (midNucleus alg, rightNucleus alg))

  fun center (alg : 'k t) : 'k subalg_result =
    let
      val ctx = #field alg
      val d = #dim alg
      val z = #zero (#ring ctx)
      val solver = newLinSolver (ctx, d)
      fun loopJ j =
        if j >= d then ()
        else
          let
            val comms = Vector.tabulate (d, fn i =>
              vecSub ctx (basisProd (alg, i, j), basisProd (alg, j, i)))
            fun addCoord m =
              if m >= d then ()
              else
                let val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (comms, i), m)) in
                  ignore (solverAddEq (solver, eq, z));
                  addCoord (m + 1)
                end
          in
            addCoord 0;
            loopJ (j + 1)
          end
      val () = loopJ 0
      val commSpace = VS.fromGenerators (ctx, d, solverNullspace solver)
      val zSpace =
        if isAssociative alg then commSpace
        else VS.meet (commSpace, nucleus alg)
    in
      buildSubalgResult (alg, zSpace)
    end

  fun unflattenMat (d : int, v : 'k vector) : 'k MatCtx.mat =
    Vector.tabulate (d, fn p =>
      Vector.tabulate (d, fn q => Vector.sub (v, p * d + q)))

  fun centroid (alg : 'k t) : 'k MatCtx.mat list =
    let
      val ctx = #field alg
      val d = #dim alg
    in
      if d = 0 then []
      else
        let
          val r = #ring ctx
          val z = #zero r
          val addK = #add r
          val subK = #sub r
          val isZ = #isZero r
          val prods = #products alg
          val solver = newLinSolver (ctx, d * d)
          (* Unknowns: C_{p, q} at index p * d + q.
             Eq1: sum_p c_{i,j}^p * C_{p, k} - sum_q c_{q,j}^k * C_{i, q} = 0
             Eq2: sum_p c_{i,j}^p * C_{p, k} - sum_q c_{i,q}^k * C_{j, q} = 0 *)
          fun loop (i, j, k) =
            if i >= d then ()
            else if j >= d then loop (i + 1, 0, 0)
            else if k >= d then loop (i, j + 1, 0)
            else
              let
                val pij = Vector.sub (Vector.sub (prods, i), j)
                val eq1 = Array.array (d * d, z)
                val eq2 = Array.array (d * d, z)
                fun fillP p =
                  if p >= d then ()
                  else
                    let val v = Vector.sub (pij, p) in
                      if not (isZ v) then
                        let val idx = p * d + k in
                          Array.update (eq1, idx, addK (Array.sub (eq1, idx), v));
                          Array.update (eq2, idx, addK (Array.sub (eq2, idx), v))
                        end
                      else ();
                      fillP (p + 1)
                    end
                fun fillQ q =
                  if q >= d then ()
                  else
                    let
                      val v1 = Vector.sub (Vector.sub (Vector.sub (prods, q), j), k)
                      val v2 = Vector.sub (Vector.sub (Vector.sub (prods, i), q), k)
                    in
                      if not (isZ v1) then
                        let val idx = i * d + q in
                          Array.update (eq1, idx, subK (Array.sub (eq1, idx), v1))
                        end
                      else ();
                      if not (isZ v2) then
                        let val idx = j * d + q in
                          Array.update (eq2, idx, subK (Array.sub (eq2, idx), v2))
                        end
                      else ();
                      fillQ (q + 1)
                    end
                val () = fillP 0
                val () = fillQ 0
                val _ = solverAddEq (solver, eq1, z)
                val _ = solverAddEq (solver, eq2, z)
              in
                loop (i, j, k + 1)
              end
          val () = loop (0, 0, 0)
        in
          List.map (fn v => unflattenMat (d, v)) (solverNullspace solver)
        end
    end

  fun derivations (alg : 'k t) : 'k MatCtx.mat list =
    let
      val ctx = #field alg
      val d = #dim alg
    in
      if d = 0 then []
      else
        let
          val r = #ring ctx
          val z = #zero r
          val addK = #add r
          val subK = #sub r
          val isZ = #isZero r
          val prods = #products alg
          val solver = newLinSolver (ctx, d * d)
          (* (e_i * e_j) * D - (e_i * D) * e_j - e_i * (e_j * D) = 0 *)
          fun loop (i, j, k) =
            if i >= d then ()
            else if j >= d then loop (i + 1, 0, 0)
            else if k >= d then loop (i, j + 1, 0)
            else
              let
                val pij = Vector.sub (Vector.sub (prods, i), j)
                val eq = Array.array (d * d, z)
                fun fillP p =
                  if p >= d then ()
                  else
                    let val v = Vector.sub (pij, p) in
                      if not (isZ v) then
                        let val idx = p * d + k in
                          Array.update (eq, idx, addK (Array.sub (eq, idx), v))
                        end
                      else ();
                      fillP (p + 1)
                    end
                fun fillQ q =
                  if q >= d then ()
                  else
                    let
                      val v1 = Vector.sub (Vector.sub (Vector.sub (prods, q), j), k)
                      val v2 = Vector.sub (Vector.sub (Vector.sub (prods, i), q), k)
                    in
                      if not (isZ v1) then
                        let val idx = i * d + q in
                          Array.update (eq, idx, subK (Array.sub (eq, idx), v1))
                        end
                      else ();
                      if not (isZ v2) then
                        let val idx = j * d + q in
                          Array.update (eq, idx, subK (Array.sub (eq, idx), v2))
                        end
                      else ();
                      fillQ (q + 1)
                    end
                val () = fillP 0
                val () = fillQ 0
                val _ = solverAddEq (solver, eq, z)
              in
                loop (i, j, k + 1)
              end
          val () = loop (0, 0, 0)
        in
          List.map (fn v => unflattenMat (d, v)) (solverNullspace solver)
        end
    end

  fun directSum (a1 : 'k t, a2 : 'k t) : 'k t =
    let
      val () = checkSameField ("GenAlg.directSum", #field a1, #field a2)
      val ctx = #field a1
      val z = #zero (#ring ctx)
      val d1 = #dim a1
      val d2 = #dim a2
      val d = d1 + d2
      val p1 = #products a1
      val p2 = #products a2
      val prods = Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          if i < d1 andalso j < d1 then
            let val v = Vector.sub (Vector.sub (p1, i), j) in
              Vector.tabulate (d, fn k => if k < d1 then Vector.sub (v, k) else z)
            end
          else if i >= d1 andalso j >= d1 then
            let val v = Vector.sub (Vector.sub (p2, i - d1), j - d1) in
              Vector.tabulate (d, fn k => if k >= d1 then Vector.sub (v, k - d1) else z)
            end
          else
            zeroVec (ctx, d)))
      val uOpt =
        case (#oneOpt a1, #oneOpt a2) of
          (SOME u1, SOME u2) => SOME (Vector.concat [u1, u2])
        | _ => NONE
    in
      {field = ctx, dim = d, products = prods, oneOpt = uOpt}
    end

  fun tensorProduct (bdg : budget) (a1 : 'k t, a2 : 'k t) : 'k t =
    let
      val () = checkSameField ("GenAlg.tensorProduct", #field a1, #field a2)
      val ctx = #field a1
      val mulK = #mul (#ring ctx)
      val d1 = #dim a1
      val d2 = #dim a2
      val d = d1 * d2
      val () = NcalgBudget.checkAlgDim (bdg, "GenAlg.tensorProduct", d)
      val p1 = #products a1
      val p2 = #products a2
      val prods = Vector.tabulate (d, fn i =>
        let
          val i1 = i div d2
          val i2 = i mod d2
        in
          Vector.tabulate (d, fn j =>
            let
              val j1 = j div d2
              val j2 = j mod d2
              val v1 = Vector.sub (Vector.sub (p1, i1), j1)
              val v2 = Vector.sub (Vector.sub (p2, i2), j2)
            in
              Vector.tabulate (d, fn k =>
                mulK (Vector.sub (v1, k div d2), Vector.sub (v2, k mod d2)))
            end)
        end)
      val uOpt =
        case (#oneOpt a1, #oneOpt a2) of
          (SOME u1, SOME u2) =>
            SOME (Vector.tabulate (d, fn k =>
              mulK (Vector.sub (u1, k div d2), Vector.sub (u2, k mod d2))))
        | _ => findOneRaw (ctx, d, prods)
    in
      {field = ctx, dim = d, products = prods, oneOpt = uOpt}
    end

  fun opposite (alg : 'k t) : 'k t =
    let
      val d = #dim alg
      val prods = #products alg
      val opProds = Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j => Vector.sub (Vector.sub (prods, j), i)))
    in
      {
        field = #field alg,
        dim = d,
        products = opProds,
        oneOpt = #oneOpt alg
      }
    end

  fun algebraCtx (alg : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    let
      val ctx = #field alg
      val r = #ring ctx
      val d = #dim alg
      val zVec = zero alg
      val cmpK = #compare r
      val modCtx : ('k, 'k elt) RC.module_ctx = {
        name = "GenAlg(" ^ #name r ^ ", dim=" ^ Int.toString d ^ ")",
        ring = r,
        zero = zVec,
        isZero = fn v => (checkElt ("GenAlg.algebraCtx.isZero", alg, v); vecIsZero ctx v),
        equal = fn (x, y) => equal (alg, x, y),
        compare = fn (x, y) =>
          let
            val () = checkElt ("GenAlg.algebraCtx.compare", alg, x)
            val () = checkElt ("GenAlg.algebraCtx.compare", alg, y)
            fun go i =
              if i >= d then EQUAL
              else
                case cmpK (Vector.sub (x, i), Vector.sub (y, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end,
        toString = fn x => toString (alg, x),
        add = fn (x, y) => add (alg, x, y),
        sub = fn (x, y) => sub (alg, x, y),
        neg = fn x => neg (alg, x),
        scale = fn (c, x) => scale (alg, c, x),
        isFree = true,
        rankOpt = SOME d
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = #oneOpt alg,
        mul = fn (x, y) => mul (alg, x, y),
        isAssociative = isAssociative alg,
        isCommutative = isCommutative alg,
        dimOpt = SOME d
      }
    end
end
