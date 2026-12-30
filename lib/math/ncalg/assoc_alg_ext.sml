(* Associative algebra extensions (`H90`) over arbitrary runtime fields
   `'k RingCtx.field_ctx` and maximal orders over `Z`.

   Implements: ASSOC_ALG_EXT *)

structure AssocAlgExt :> ASSOC_ALG_EXT =
struct
  structure RC = RingCtx
  structure E = MathError
  structure VS = VecSpace
  structure R = Rational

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

  type 'k wedderburn_factor = {
    algebra : 'k t,
    projection : ('k elt, 'k elt) MathMap.hom,
    idempotent : 'k elt,
    centerDim : int,
    degree : int,
    isSplitMatrix : bool
  }

  type 'k wedderburn_malcev = {
    radical : 'k VS.t,
    semisimpleQuotient : 'k t,
    splittingBasisOpt : 'k MatCtx.mat option,
    factors : 'k wedderburn_factor list,
    isSeparable : bool
  }

  type z_order = {
    ambient : R.t t,
    basis : RatMat.t,
    basisInv : RatMat.t
  }

  type z_ideal = {
    order : z_order,
    side : ideal_side,
    basis : RatMat.t
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Integer, vector, and field helpers ---- *)

  fun modPos (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, p) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, p) else r
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun isqrtInt (n : int) : int =
    if n <= 0 then 0
    else
      let
        fun go k =
          if k * k > n then k - 1
          else go (k + 1)
      in
        go 1
      end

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
        E.raiseError (E.RingMismatch, oper, "algebras have different dimensions")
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
          else E.raiseError (E.RingMismatch, oper, "algebras have different multiplication tables")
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

  fun unitVec (ctx : 'k RC.field_ctx, n : int, idx : int) : 'k vector =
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

  fun idMat (ctx : 'k RC.field_ctx, n : int) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
    in
      Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then o1 else z))
    end

  fun vecMatMul (ctx : 'k RC.field_ctx) (v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val r = #ring ctx
      val z = #zero r
      val isZ = #isZero r
      val addK = #add r
      val mulK = #mul r
      val rows = Vector.length m
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
      val out = Array.array (cols, z)
      fun loopI i =
        if i >= rows then ()
        else
          let val vi = Vector.sub (v, i) in
            if isZ vi then loopI (i + 1)
            else
              let
                val row = Vector.sub (m, i)
                fun loopJ j =
                  if j >= cols then ()
                  else
                    let val mij = Vector.sub (row, j) in
                      if not (isZ mij) then
                        Array.update (out, j, addK (Array.sub (out, j), mulK (vi, mij)))
                      else ();
                      loopJ (j + 1)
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

  fun scalarPow (ctx : 'k RC.field_ctx, c : 'k, e : IntInf.int) : 'k =
    let
      val r = #ring ctx
      val mulK = #mul r
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (exp, oneI) <> zeroI then mulK (acc, base) else acc
            val nextE = IntInf.~>> (exp, 0w1)
          in
            if nextE = zeroI then acc'
            else go (mulK (base, base), nextE, acc')
          end
    in
      if e = zeroI then #one r
      else if #isZero r c then #zero r
      else go (c, e, #one r)
    end

  (* ---- Incremental Gaussian elimination solver ---- *)

  type 'k lin_solver = {
    ctx : 'k RC.field_ctx,
    numVars : int,
    pivots : ('k vector * 'k) option Array.array
  }

  fun newLinSolver (ctx : 'k RC.field_ctx, numVars : int) : 'k lin_solver =
    {ctx = ctx, numVars = numVars, pivots = Array.array (numVars, NONE)}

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
      fun reduce (col, curRhs) =
        if col >= n then isZ curRhs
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
                  in
                    reduce (col + 1, subK (curRhs, mulK (c, pRhs)))
                  end
              | NONE =>
                  let
                    val invC = invK c
                    val normRow = Vector.tabulate (n, fn j =>
                      if j < col then #zero r
                      else if j = col then #one r
                      else mulK (Array.sub (rowArr, j), invC))
                    val () = Array.update (pivs, col, SOME (normRow, mulK (curRhs, invC)))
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
               in
                 Array.update (reduced, col, SOME (Array.vector work, finalRhs))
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

  (* ---- Core multiplication and validation ---- *)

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
        fun addLeft (j, k) =
          if j >= d then true
          else if k >= d then addLeft (j + 1, 0)
          else
            let
              val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (products, i), j), k))
              val rhs = if j = k then o1 else z
            in
              if solverAddEq (solver, row, rhs) then addLeft (j, k + 1) else false
            end
        fun addRight (j, k) =
          if j >= d then true
          else if k >= d then addRight (j + 1, 0)
          else
            let
              val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (products, j), i), k))
              val rhs = if j = k then o1 else z
            in
              if solverAddEq (solver, row, rhs) then addRight (j, k + 1) else false
            end
      in
        if addLeft (0, 0) andalso addRight (0, 0) then SOME (solverParticular solver)
        else NONE
      end

  fun isAssociativeRaw (ctx : 'k RC.field_ctx, d : int, products : 'k vector vector vector) : bool =
    let
      fun chk (i, j, k) =
        if i >= d then true
        else if j >= d then chk (i + 1, 0, 0)
        else if k >= d then chk (i, j + 1, 0)
        else
          let
            val eij = Vector.sub (Vector.sub (products, i), j)
            val ejk = Vector.sub (Vector.sub (products, j), k)
            val lhs = mulRaw (ctx, d, products, eij, unitVec (ctx, d, k))
            val rhs = mulRaw (ctx, d, products, unitVec (ctx, d, i), ejk)
          in
            if vecEqual ctx (lhs, rhs) then chk (i, j, k + 1) else false
          end
    in
      chk (0, 0, 0)
    end

  fun makeUnchecked (ctx : 'k RC.field_ctx, d : int, products : 'k vector vector vector) : 'k t =
    {field = ctx, dim = d, products = products, oneOpt = findOneRaw (ctx, d, products)}

  (* ---- Construction and adapters ---- *)

  fun fromBasisProducts (bdg : budget) (ctx : 'k RC.field_ctx, products : 'k vector vector vector) : 'k t =
    let
      val d = Vector.length products
      val () = NcalgBudget.checkAlgDim (bdg, "AssocAlgExt.fromBasisProducts", d)
      val () =
        Vector.app (fn row =>
          if Vector.length row <> d then
            E.raiseError (E.DimensionMismatch, "AssocAlgExt.fromBasisProducts",
              "multiplication table row length mismatch")
          else
            Vector.app (fn cell =>
              if Vector.length cell <> d then
                E.raiseError (E.DimensionMismatch, "AssocAlgExt.fromBasisProducts",
                  "multiplication table vector length mismatch")
              else ()) row) products
      val () =
        if not (isAssociativeRaw (ctx, d, products)) then
          E.raiseError (E.Domain, "AssocAlgExt.fromBasisProducts",
            "multiplication table is not associative")
        else ()
    in
      makeUnchecked (ctx, d, products)
    end

  fun fromAssocGen (al : 'k AssocAlg.gen_alg) : 'k t =
    let
      val ctx = #field al
      val d = #dim al
      val tables = #mulTables al
      val products = Vector.tabulate (d, fn i =>
        let val mi = Vector.sub (tables, i) in
          Vector.tabulate (d, fn j =>
            Vector.tabulate (d, fn k => Vector.sub (Vector.sub (mi, k), j)))
        end)
    in
      {field = ctx, dim = d, products = products, oneOpt = #oneOpt al}
    end

  fun toAssocGen (alg : 'k t) : 'k AssocAlg.gen_alg =
    let
      val d = #dim alg
      val prods = #products alg
      val tables = Vector.tabulate (d, fn i =>
        let val pi = Vector.sub (prods, i) in
          Vector.tabulate (d, fn k =>
            Vector.tabulate (d, fn j => Vector.sub (Vector.sub (pi, j), k)))
        end)
    in
      AssocAlg.genInit (#field alg, tables)
    end

  fun fromLegacyAssoc (al : AssocAlg.t) : R.t t =
    let
      val () =
        if AssocAlg.char al <> zeroI then
          E.raiseError (E.Domain, "AssocAlgExt.fromLegacyAssoc",
            "legacy AssocAlg must have characteristic 0")
        else ()
      val d = AssocAlg.dim al
      val tables = AssocAlg.mulTable al
      val products = Vector.tabulate (d, fn i =>
        let val mi = Vector.sub (tables, i) in
          Vector.tabulate (d, fn j =>
            Vector.tabulate (d, fn k => RatMat.sub (mi, k, j)))
        end)
    in
      makeUnchecked (RC.ratFieldCtx, d, products)
    end

  fun toLegacyAssocOpt (alg : R.t t) : AssocAlg.t option =
    let val d = #dim alg in
      if d = 0 orelse not (Option.isSome (#oneOpt alg)) then NONE
      else
        let
          val prods = #products alg
          val tables = Vector.tabulate (d, fn i =>
            let val pi = Vector.sub (prods, i) in
              RatMat.fromRows (Vector.tabulate (d, fn k =>
                Vector.tabulate (d, fn j => Vector.sub (Vector.sub (pi, j), k))))
            end)
        in
          SOME (AssocAlg.tableInit (tables, NONE))
        end
    end

  fun field (alg : 'k t) : 'k RC.field_ctx = #field alg
  fun dim (alg : 'k t) : int = #dim alg
  fun zero (alg : 'k t) : 'k elt = zeroVec (#field alg, #dim alg)
  fun oneOpt (alg : 'k t) : 'k elt option = #oneOpt alg
  fun hasUnit (alg : 'k t) : bool = Option.isSome (#oneOpt alg)

  fun basisElt (alg : 'k t, i : int) : 'k elt =
    if i < 0 orelse i >= #dim alg then
      E.raiseError (E.Domain, "AssocAlgExt.basisElt", "basis index out of range")
    else
      unitVec (#field alg, #dim alg, i)

  (* ---- Element arithmetic and polynomials ---- *)

  fun add (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("AssocAlgExt.add", alg, x);
     checkElt ("AssocAlgExt.add", alg, y);
     vecAdd (#field alg) (x, y))

  fun sub (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("AssocAlgExt.sub", alg, x);
     checkElt ("AssocAlgExt.sub", alg, y);
     vecSub (#field alg) (x, y))

  fun neg (alg : 'k t, x : 'k elt) : 'k elt =
    (checkElt ("AssocAlgExt.neg", alg, x);
     vecNeg (#field alg) x)

  fun scale (alg : 'k t, c : 'k, x : 'k elt) : 'k elt =
    (checkElt ("AssocAlgExt.scale", alg, x);
     vecScale (#field alg) (c, x))

  fun mul (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("AssocAlgExt.mul", alg, x);
     checkElt ("AssocAlgExt.mul", alg, y);
     mulRaw (#field alg, #dim alg, #products alg, x, y))

  fun leftMulMatrix (alg : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("AssocAlgExt.leftMulMatrix", alg, x)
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

  fun rightMulMatrix (alg : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("AssocAlgExt.rightMulMatrix", alg, x)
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
      val () = checkElt ("AssocAlgExt.invOpt", alg, x)
      val d = #dim alg
      val ctx = #field alg
    in
      case #oneOpt alg of
        NONE => NONE
      | SOME u =>
          if d = 0 then SOME u
          else
            let val rx = rightMulMatrix (alg, x) in
              case MatCtx.solveOpt ctx (rx, Vector.fromList [u]) of
                NONE => NONE
              | SOME sol =>
                  let val y = Vector.sub (sol, 0) in
                    if vecEqual ctx (mul (alg, x, y), u) andalso
                       vecEqual ctx (mul (alg, y, x), u) then SOME y
                    else NONE
                  end
            end
    end

  fun powPos (alg : 'k t, x : 'k elt, e : IntInf.int) : 'k elt =
    let
      fun go (base, exp, accOpt) =
        if exp = zeroI then Option.valOf accOpt
        else
          let
            val acc' =
              if IntInf.andb (exp, oneI) <> zeroI then
                (case accOpt of
                   NONE => SOME base
                 | SOME a => SOME (mul (alg, a, base)))
              else accOpt
            val nextE = IntInf.~>> (exp, 0w1)
          in
            if nextE = zeroI then Option.valOf acc'
            else go (mul (alg, base, base), nextE, acc')
          end
    in
      go (x, e, NONE)
    end

  fun pow (alg : 'k t, x : 'k elt, n : IntInf.int) : 'k elt =
    let
      val () = checkElt ("AssocAlgExt.pow", alg, x)
    in
      if n = zeroI then
        (case #oneOpt alg of
           SOME u => u
         | NONE => E.raiseError (E.Domain, "AssocAlgExt.pow",
                     "zero power undefined in non-unital algebra"))
      else if IntInf.> (n, zeroI) then
        powPos (alg, x, n)
      else
        (case #oneOpt alg of
           NONE => E.raiseError (E.Domain, "AssocAlgExt.pow",
                     "negative power undefined in non-unital algebra")
         | SOME _ =>
             (case invOpt (alg, x) of
                NONE => E.raiseError (E.DivByZero, "AssocAlgExt.pow",
                          "element is not invertible")
              | SOME xInv => powPos (alg, xInv, IntInf.~ n)))
    end

  fun leftDivOpt (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt option =
    let
      val () = checkElt ("AssocAlgExt.leftDivOpt", alg, x)
      val () = checkElt ("AssocAlgExt.leftDivOpt", alg, y)
      val d = #dim alg
      val ctx = #field alg
    in
      if d = 0 then SOME (Vector.fromList [])
      else
        case MatCtx.inverseImage ctx (leftMulMatrix (alg, x), Vector.fromList [y]) of
          NONE => NONE
        | SOME sol => SOME (Vector.sub (sol, 0))
    end

  fun rightDivOpt (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt option =
    let
      val () = checkElt ("AssocAlgExt.rightDivOpt", alg, x)
      val () = checkElt ("AssocAlgExt.rightDivOpt", alg, y)
      val d = #dim alg
      val ctx = #field alg
    in
      if d = 0 then SOME (Vector.fromList [])
      else
        case MatCtx.inverseImage ctx (rightMulMatrix (alg, y), Vector.fromList [x]) of
          NONE => NONE
        | SOME sol => SOME (Vector.sub (sol, 0))
    end

  fun evalPolyWithUnit (alg : 'k t, unitElt : 'k elt, p : 'k PolyCtx.poly, x : 'k elt) : 'k elt =
    let val deg = PolyCtx.degree p in
      if deg < 0 then zero alg
      else
        let
          val init = scale (alg, Vector.sub (p, deg), unitElt)
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val ax = mul (alg, acc, x)
                val term = scale (alg, Vector.sub (p, k), unitElt)
              in
                horner (k - 1, add (alg, ax, term))
              end
        in
          horner (deg - 1, init)
        end
    end

  fun evalPoly (alg : 'k t, poly : 'k PolyCtx.poly, x : 'k elt) : 'k elt =
    let
      val () = checkElt ("AssocAlgExt.evalPoly", alg, x)
      val r = #ring (#field alg)
      val p = PolyCtx.normalize r poly
      val deg = PolyCtx.degree p
    in
      if deg < 0 then zero alg
      else
        case #oneOpt alg of
          SOME u => evalPolyWithUnit (alg, u, p, x)
        | NONE =>
            if not (#isZero r (Vector.sub (p, 0))) then
              E.raiseError (E.Domain, "AssocAlgExt.evalPoly",
                "nonzero constant term in non-unital algebra")
            else
              let
                val init = scale (alg, Vector.sub (p, deg), x)
                fun horner (k, acc) =
                  if k <= 1 then acc
                  else
                    let
                      val term = scale (alg, Vector.sub (p, k - 1), x)
                    in
                      horner (k - 1, add (alg, mul (alg, acc, x), term))
                    end
              in
                horner (deg, init)
              end
    end

  fun charPoly (alg : 'k t, x : 'k elt) : 'k PolyCtx.poly =
    let
      val () = checkElt ("AssocAlgExt.charPoly", alg, x)
      val ctx = #field alg
    in
      if #dim alg = 0 then Vector.fromList [#one (#ring ctx)]
      else MatCtx.charPoly ctx (rightMulMatrix (alg, x))
    end

  fun minPolyWithUnit (alg : 'k t, unitElt : 'k elt, x : 'k elt) : 'k PolyCtx.poly =
    let
      val ctx = #field alg
      val r = #ring ctx
      val d = #dim alg
      val z = #zero r
      val o1 = #one r
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      (* Spin 1, x, x^2, ... keeping combinations in terms of powers of x *)
      val pivs = Array.array (d, NONE : ('k vector * 'k vector) option)
      fun reduceAndInsert (deg : int, curVec : 'k elt) : 'k PolyCtx.poly option =
        let
          val work = Array.tabulate (d, fn j => Vector.sub (curVec, j))
          val poly = Array.array (deg + 1, z)
          val () = Array.update (poly, deg, o1)
          fun go col =
            if col >= d then
              SOME (PolyCtx.normalize r (Array.vector poly))
            else
              let val c = Array.sub (work, col) in
                if isZ c then go (col + 1)
                else
                  case Array.sub (pivs, col) of
                    SOME (pRow, pPoly) =>
                      let
                        fun elimV j =
                          if j >= d then ()
                          else
                            let val pj = Vector.sub (pRow, j) in
                              if not (isZ pj) then
                                Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                              else ();
                              elimV (j + 1)
                            end
                        val pLen = Vector.length pPoly
                        fun elimP j =
                          if j >= pLen then ()
                          else
                            let val qj = Vector.sub (pPoly, j) in
                              if not (isZ qj) then
                                Array.update (poly, j, subK (Array.sub (poly, j), mulK (c, qj)))
                              else ();
                              elimP (j + 1)
                            end
                        val () = elimV col
                        val () = elimP 0
                      in
                        go (col + 1)
                      end
                  | NONE =>
                      let
                        val invC = invK c
                        val normV = Vector.tabulate (d, fn j =>
                          if j < col then z
                          else if j = col then o1
                          else mulK (Array.sub (work, j), invC))
                        val normP = Vector.tabulate (deg + 1, fn j => mulK (Array.sub (poly, j), invC))
                        val () = Array.update (pivs, col, SOME (normV, normP))
                      in
                        NONE
                      end
              end
        in
          go 0
        end
      fun loop (k, curPow) =
        case reduceAndInsert (k, curPow) of
          SOME p => p
        | NONE => loop (k + 1, mul (alg, curPow, x))
    in
      loop (0, unitElt)
    end

  fun minPoly (alg : 'k t, x : 'k elt) : 'k PolyCtx.poly =
    let
      val () = checkElt ("AssocAlgExt.minPoly", alg, x)
      val ctx = #field alg
    in
      if #dim alg = 0 then Vector.fromList [#one (#ring ctx)]
      else
        case #oneOpt alg of
          SOME u => minPolyWithUnit (alg, u, x)
        | NONE => MatCtx.minPoly ctx (rightMulMatrix (alg, x))
    end

  fun trace (alg : 'k t, x : 'k elt) : 'k =
    let
      val () = checkElt ("AssocAlgExt.trace", alg, x)
      val d = #dim alg
      val r = #ring (#field alg)
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val prods = #products alg
      fun sumI (i, acc) =
        if i >= d then acc
        else
          let
            val pi = Vector.sub (prods, i)
            fun sumJ (j, acc2) =
              if j >= d then acc2
              else
                let val xj = Vector.sub (x, j) in
                  if isZ xj then sumJ (j + 1, acc2)
                  else
                    let val v = Vector.sub (Vector.sub (pi, j), i) in
                      if isZ v then sumJ (j + 1, acc2)
                      else sumJ (j + 1, addK (acc2, mulK (xj, v)))
                    end
                end
          in
            sumI (i + 1, sumJ (0, acc))
          end
    in
      sumI (0, #zero r)
    end

  fun norm (alg : 'k t, x : 'k elt) : 'k =
    let
      val () = checkElt ("AssocAlgExt.norm", alg, x)
      val ctx = #field alg
    in
      if #dim alg = 0 then #one (#ring ctx)
      else MatCtx.det ctx (rightMulMatrix (alg, x))
    end

  (* ---- Subalgebra, quotient, directSum, tensorProduct, opposite, center ---- *)

  fun isCommutative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val prods = #products alg
      fun chk (i, j) =
        if i >= d then true
        else if j >= d then chk (i + 1, i + 2)
        else if vecEqual ctx (Vector.sub (Vector.sub (prods, i), j),
                              Vector.sub (Vector.sub (prods, j), i)) then
          chk (i, j + 1)
        else false
    in
      chk (0, 1)
    end

  fun buildSubalg (alg : 'k t, sp : 'k VS.t)
        : {subalg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom} =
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
      val subalg = makeUnchecked (ctx, k, subProds)
      val incMap = MathMap.totalMap {
        domainName = "AssocAlgExt(dim=" ^ Int.toString k ^ ")",
        codomainName = "AssocAlgExt(dim=" ^ Int.toString d ^ ")",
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

  fun subalgebra (bdg : budget) (alg : 'k t, gens : 'k elt list)
        : {subalg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom} =
    let
      val ctx = #field alg
      val d = #dim alg
      val () = NcalgBudget.checkAlgDim (bdg, "AssocAlgExt.subalgebra", d)
      val () = List.app (fn g => checkElt ("AssocAlgExt.subalgebra", alg, g)) gens
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val pivots = Array.array (d, NONE : 'k vector option)
      fun tryInsert (v : 'k vector) : 'k vector option =
        let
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
      fun seed ([], acc) = List.rev acc
        | seed (g :: gs, acc) =
            case tryInsert g of
              SOME nv => seed (gs, nv :: acc)
            | NONE => seed (gs, acc)
      val initBasis = seed (gens, [])
      (* For an associative algebra, right multiplication by generators suffices *)
      fun bfs ([], [], allB) = allB
        | bfs ([], qb, allB) = bfs (List.rev qb, [], allB)
        | bfs (v :: qf, qb, allB) =
            let
              fun step ([], qbAcc, abAcc) = (qbAcc, abAcc)
                | step (g :: gs, qbAcc, abAcc) =
                    let
                      val (qb1, ab1) =
                        case tryInsert (mul (alg, v, g)) of
                          SOME nv => (nv :: qbAcc, nv :: abAcc)
                        | NONE => (qbAcc, abAcc)
                    in
                      step (gs, qb1, ab1)
                    end
              val (qb', ab') = step (initBasis, qb, allB)
            in
              bfs (qf, qb', ab')
            end
      val spun = bfs (initBasis, [], initBasis)
      val sp = VS.fromGenerators (ctx, d, spun)
    in
      buildSubalg (alg, sp)
    end

  fun center (alg : 'k t)
        : {centerAlg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom} =
    let
      val ctx = #field alg
      val d = #dim alg
      val z = #zero (#ring ctx)
      val prods = #products alg
      val solver = newLinSolver (ctx, d)
      fun loopJ j =
        if j >= d then ()
        else
          let
            val comms = Vector.tabulate (d, fn i =>
              vecSub ctx (Vector.sub (Vector.sub (prods, i), j),
                          Vector.sub (Vector.sub (prods, j), i)))
            fun addM m =
              if m >= d then ()
              else
                let val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (comms, i), m)) in
                  ignore (solverAddEq (solver, eq, z));
                  addM (m + 1)
                end
          in
            addM 0;
            loopJ (j + 1)
          end
      val () = loopJ 0
      val zSp = VS.fromGenerators (ctx, d, solverNullspace solver)
      val {subalg, basis, inclusion} = buildSubalg (alg, zSp)
    in
      {centerAlg = subalg, basis = basis, inclusion = inclusion}
    end

  fun quotientWithLift (alg : 'k t, idSp : 'k VS.t)
        : {quot : 'k t, projection : ('k elt, 'k elt) MathMap.hom, lift : 'k elt -> 'k elt} =
    let
      val ctx = #field alg
      val d = #dim alg
      val full = VS.fullSpace (ctx, d)
      val {quot = qSp, projection = projVS, lift = liftVS} = VS.quotient (full, idSp)
      val qDim = VS.dimension qSp
      val lifts = Vector.tabulate (qDim, fn i => liftVS (unitVec (ctx, qDim, i)))
      val qProds = Vector.tabulate (qDim, fn i =>
        let val li = Vector.sub (lifts, i) in
          Vector.tabulate (qDim, fn j =>
            MathMap.applyHom (projVS, mul (alg, li, Vector.sub (lifts, j))))
        end)
      val qAlg = makeUnchecked (ctx, qDim, qProds)
      val projMap = MathMap.totalMap {
        domainName = "AssocAlgExt(dim=" ^ Int.toString d ^ ")",
        codomainName = "AssocAlgExt(dim=" ^ Int.toString qDim ^ ")",
        apply = fn x => (checkElt ("AssocAlgExt.quotient.projection", alg, x); MathMap.applyHom (projVS, x)),
        preimageOpt = SOME (fn y => if Vector.length y <> qDim then NONE else SOME (liftVS y))
      }
      val projection = MathMap.makeHom {
        kind = MathMap.AlgebraHom,
        map = projMap,
        isInjectiveOpt = SOME (qDim = d),
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME (Vector.foldr op:: [] (VS.basis idSp)),
        imageGensOpt = SOME (List.tabulate (qDim, fn i => unitVec (ctx, qDim, i)))
      }
    in
      {quot = qAlg, projection = projection, lift = liftVS}
    end

  fun quotient (alg : 'k t, idealBasis : 'k MatCtx.mat)
        : {quot : 'k t, projection : ('k elt, 'k elt) MathMap.hom} =
    let
      val ctx = #field alg
      val d = #dim alg
      val () =
        Vector.app (fn row =>
          if Vector.length row <> d then
            E.raiseError (E.DimensionMismatch, "AssocAlgExt.quotient",
              "ideal basis row length mismatch")
          else ()) idealBasis
      val idSp = VS.fromGenerators (ctx, d, Vector.foldr op:: [] idealBasis)
      val idVecs = VS.basis idSp
      val k = Vector.length idVecs
      val bs = Vector.tabulate (d, fn i => unitVec (ctx, d, i))
      fun checkTwoSided (i, j) =
        if i >= d then true
        else if j >= k then checkTwoSided (i + 1, 0)
        else
          let
            val ei = Vector.sub (bs, i)
            val vj = Vector.sub (idVecs, j)
          in
            if VS.member (idSp, mul (alg, ei, vj)) andalso
               VS.member (idSp, mul (alg, vj, ei)) then
              checkTwoSided (i, j + 1)
            else false
          end
      val () =
        if not (checkTwoSided (0, 0)) then
          E.raiseError (E.Domain, "AssocAlgExt.quotient",
            "basis does not span a two-sided ideal")
        else ()
      val {quot, projection, ...} = quotientWithLift (alg, idSp)
    in
      {quot = quot, projection = projection}
    end

  fun directSum (a1 : 'k t, a2 : 'k t) : 'k t =
    let
      val () = checkSameField ("AssocAlgExt.directSum", #field a1, #field a2)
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
          else zeroVec (ctx, d)))
      val uOpt =
        case (#oneOpt a1, #oneOpt a2) of
          (SOME u1, SOME u2) => SOME (Vector.concat [u1, u2])
        | _ => NONE
    in
      {field = ctx, dim = d, products = prods, oneOpt = uOpt}
    end

  fun tensorProduct (bdg : budget) (a1 : 'k t, a2 : 'k t) : 'k t =
    let
      val () = checkSameField ("AssocAlgExt.tensorProduct", #field a1, #field a2)
      val ctx = #field a1
      val mulK = #mul (#ring ctx)
      val d1 = #dim a1
      val d2 = #dim a2
      val d = d1 * d2
      val () = NcalgBudget.checkAlgDim (bdg, "AssocAlgExt.tensorProduct", d)
      val p1 = #products a1
      val p2 = #products a2
      val prods = Vector.tabulate (d, fn i =>
        let val i1 = i div d2 val i2 = i mod d2 in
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
    in
      {
        field = #field alg,
        dim = d,
        products = Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j => Vector.sub (Vector.sub (prods, j), i))),
        oneOpt = #oneOpt alg
      }
    end

  (* ---- Jacobson Radical (Dickson trace radical in char 0 / p > d, Ronyai Frobenius in char p <= d) ---- *)

  (* Computes c^(p^(-k)) in any finite field (via Frobenius orbit period), or NONE if non-periodic *)
  fun frobInvKOpt (ctx : 'k RC.field_ctx, p : IntInf.int, k : int, c : 'k) : 'k option =
    let
      val r = #ring ctx
      val eqK = #equal r
    in
      if #isZero r c then SOME c
      else
        let
          fun orbit (cur, acc, steps) =
            if steps > 256 then NONE
            else
              let val nxt = scalarPow (ctx, cur, p) in
                if eqK (nxt, c) then
                  let
                    val vec = Vector.fromList (List.rev (cur :: acc))
                    val m = Vector.length vec
                    val idx = (m - (k mod m)) mod m
                  in
                    SOME (Vector.sub (vec, idx))
                  end
                else
                  orbit (nxt, cur :: acc, steps + 1)
              end
        in
          orbit (c, [], 1)
        end
    end

  fun jacobsonRadical (bdg : budget) (alg : 'k t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val () = NcalgBudget.checkAlgDim (bdg, "AssocAlgExt.jacobsonRadical", d)
      val r = #ring ctx
      val p = #characteristic r
    in
      if d = 0 then VS.zeroSpace (ctx, 0)
      else if p = zeroI orelse IntInf.> (p, IntInf.fromInt d) then
        (* Dickson trace radical: {x : tr(R_{e_i * x}) = 0 for all i} *)
        let
          val traces = Vector.tabulate (d, fn i => trace (alg, unitVec (ctx, d, i)))
          val prods = #products alg
          val z = #zero r
          val addK = #add r
          val mulK = #mul r
          val isZ = #isZero r
          val gram = Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j =>
              let
                val pij = Vector.sub (Vector.sub (prods, i), j)
                fun sumK (k, acc) =
                  if k >= d then acc
                  else
                    let val v = Vector.sub (pij, k) in
                      if isZ v then sumK (k + 1, acc)
                      else sumK (k + 1, addK (acc, mulK (v, Vector.sub (traces, k))))
                    end
              in
                sumK (0, z)
              end))
          val kMat = MatCtx.ker ctx gram
        in
          VS.fromGenerators (ctx, d, Vector.foldr op:: [] kMat)
        end
      else
        (* Ronyai characteristic-p exact radical with semi-linear Frob^{-k} correction for F_{p^r}:
           J(A) = {x : (e_j * x)^(p^k) in [A, A] for all j}, where p^k > d. *)
        let
          val prods = #products alg
          val z = #zero r
          val isZ = #isZero r
          val addK = #add r
          val mulK = #mul r
          (* Commutator subspace [A, A] *)
          fun collectComms (i, j, acc) =
            if i >= d then acc
            else if j >= d then collectComms (i + 1, i + 2, acc)
            else
              let
                val diff = vecSub ctx (Vector.sub (Vector.sub (prods, i), j),
                                       Vector.sub (Vector.sub (prods, j), i))
              in
                if vecIsZero ctx diff then collectComms (i, j + 1, acc)
                else collectComms (i, j + 1, diff :: acc)
              end
          val commSp = VS.fromGenerators (ctx, d, collectComms (0, 1, []))
          val m = d - VS.dimension commSp
        in
          if m = 0 then
            (* A = [A, A] implies A/J(A) = 0 (since every simple factor has codim-1 commutators) *)
            VS.fullSpace (ctx, d)
          else
            let
              val {projection = pi, ...} = VS.quotient (VS.fullSpace (ctx, d), commSp)
              fun smallestK (pk, k) =
                if IntInf.> (pk, IntInf.fromInt d) then (pk, k)
                else smallestK (IntInf.* (pk, p), k + 1)
              val (pk, kExp) = smallestK (p, 1)
              (* u_t = pi(e_t^(p^k)) in K^m for t = 0..d-1 *)
              val uVecs = Vector.tabulate (d, fn t =>
                let val etPk = powPos (alg, unitVec (ctx, d, t), pk) in
                  MathMap.applyHom (pi, etPk)
                end)
              (* Solve sum_i b_i * Phi_k(e_j * e_i) = 0 for all j = 0..d-1 *)
              val solver = newLinSolver (ctx, d)
              fun addForJ j =
                if j >= d then ()
                else
                  let
                    val phiJI = Vector.tabulate (d, fn i =>
                      let
                        val pji = Vector.sub (Vector.sub (prods, j), i)
                        val out = Array.array (m, z)
                        fun loopT t =
                          if t >= d then ()
                          else
                            let val coeff = Vector.sub (pji, t) in
                              if isZ coeff then loopT (t + 1)
                              else
                                let
                                  val cPk = scalarPow (ctx, coeff, pk)
                                  val ut = Vector.sub (uVecs, t)
                                  fun loopS s =
                                    if s >= m then ()
                                    else
                                      let val uts = Vector.sub (ut, s) in
                                        if not (isZ uts) then
                                          Array.update (out, s, addK (Array.sub (out, s), mulK (cPk, uts)))
                                        else ();
                                        loopS (s + 1)
                                      end
                                in
                                  loopS 0;
                                  loopT (t + 1)
                                end
                            end
                        val () = loopT 0
                      in
                        Array.vector out
                      end)
                    fun addCoord s =
                      if s >= m then ()
                      else
                        let val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (phiJI, i), s)) in
                          ignore (solverAddEq (solver, eq, z));
                          addCoord (s + 1)
                        end
                  in
                    addCoord 0;
                    addForJ (j + 1)
                  end
              val () = addForJ 0
              val wBasis = solverNullspace solver
              (* Apply Frob^{-k} coordinatewise to invert b_i = a_i^{p^k} *)
              fun invertVec (v : 'k vector) : 'k vector option =
                let
                  fun go (i, acc) =
                    if i >= d then SOME (Vector.fromList (List.rev acc))
                    else
                      case frobInvKOpt (ctx, p, kExp, Vector.sub (v, i)) of
                        SOME rVal => go (i + 1, rVal :: acc)
                      | NONE => NONE
                in
                  go (0, [])
                end
              val radGens = List.mapPartial invertVec wBasis
            in
              VS.fromGenerators (ctx, d, radGens)
            end
        end
    end

  fun idealProdSpace (alg : 'k t, s1 : 'k VS.t, s2 : 'k VS.t) : 'k VS.t =
    let
      val ctx = #field alg
      val d = #dim alg
      val b1 = VS.basis s1
      val b2 = VS.basis s2
      val k1 = Vector.length b1
      val k2 = Vector.length b2
      fun collect (i, j, acc) =
        if i >= k1 then acc
        else if j >= k2 then collect (i + 1, 0, acc)
        else collect (i, j + 1, mul (alg, Vector.sub (b1, i), Vector.sub (b2, j)) :: acc)
    in
      VS.fromGenerators (ctx, d, collect (0, 0, []))
    end

  fun radicalSeries (bdg : budget) (alg : 'k t) : 'k VS.t list =
    let
      val j1 = jacobsonRadical bdg alg
      fun loop (cur, acc) =
        if VS.dimension cur = 0 then List.rev (cur :: acc)
        else
          let val nxt = idealProdSpace (alg, cur, j1) in
            loop (nxt, cur :: acc)
          end
    in
      loop (j1, [])
    end

  fun isSemisimple (bdg : budget) (alg : 'k t) : bool =
    VS.dimension (jacobsonRadical bdg alg) = 0

  (* ---- Central primitive idempotents & Hensel lifting ---- *)

  fun liftIdempotentNewton (alg : 'k t, x0 : 'k elt) : 'k elt =
    let
      val ctx = #field alg
      val r = #ring ctx
      val three = #fromInt r (IntInf.fromInt 3)
      val two = #fromInt r twoI
      val maxSteps = #dim alg + 4
      fun step (x, iter) =
        let val x2 = mul (alg, x, x) in
          if vecEqual ctx (x2, x) orelse iter >= maxSteps then x
          else
            let
              val x3 = mul (alg, x2, x)
              val nxt = sub (alg, scale (alg, three, x2), scale (alg, two, x3))
            in
              step (nxt, iter + 1)
            end
        end
    in
      step (x0, 0)
    end

  (* Split a commutative semisimple unital associative algebra `zAlg` into primitive orthogonal idempotents *)
  fun splitCommSemisimple
      (ffOpt : 'k RC.finite_field_ctx option,
       factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
       zAlg : 'k t) : 'k elt list =
    let
      val ctx = #field zAlg
      val r = #ring ctx
      val o1 = #one r
      val eqK = #equal r
      val d = #dim zAlg
    in
      if d = 0 then []
      else
        let
          val u0 =
            case #oneOpt zAlg of
              SOME u => u
            | NONE => E.raiseError (E.Domain, "AssocAlgExt.centralPrimitiveIdempotents",
                        "semisimple center has no unit")

          fun polyPow (p : 'k PolyCtx.poly, e : int) : 'k PolyCtx.poly =
            if e <= 0 then Vector.fromList [o1]
            else if e = 1 then p
            else PolyCtx.mul r (p, polyPow (p, e - 1))

          fun polyEq (a : 'k PolyCtx.poly, b : 'k PolyCtx.poly) : bool =
            Vector.length a = Vector.length b andalso
            let
              fun go i =
                if i >= Vector.length a then true
                else eqK (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
            in
              go 0
            end

          fun factorDistinct (mu : 'k PolyCtx.poly) : ('k PolyCtx.poly * int) list =
            let
              fun merge ((p, e), acc) =
                let val pm = PolyCtx.makeMonic ctx (PolyCtx.normalize r p) in
                  if PolyCtx.degree pm <= 0 then acc
                  else
                    let
                      fun ins [] = [(pm, e)]
                        | ins ((q, eq) :: rest) =
                            if polyEq (pm, q) then (q, eq + e) :: rest
                            else (q, eq) :: ins rest
                    in
                      ins acc
                    end
                end
            in
              List.foldl merge [] (factorPoly mu)
            end

          fun trySplitElem (eUnit : 'k elt, x : 'k elt) : ('k elt * 'k elt) option * int =
            let
              val mu = minPolyWithUnit (zAlg, eUnit, x)
              val deg = PolyCtx.degree mu
            in
              if deg <= 1 then (NONE, deg)
              else
                case factorDistinct mu of
                  [] => (NONE, deg)
                | [_] => (NONE, deg)
                | (p1, e1) :: rest =>
                    let
                      val f1 = polyPow (p1, e1)
                      val f2 = List.foldl (fn ((pj, ej), acc) => PolyCtx.mul r (acc, polyPow (pj, ej)))
                                 (Vector.fromList [o1]) rest
                      val {v, ...} = PolyCtx.gcdExt ctx (f1, f2)
                      val eA = evalPolyWithUnit (zAlg, eUnit, PolyCtx.mul r (v, f2), x)
                      val eB = sub (zAlg, eUnit, eA)
                    in
                      if vecIsZero ctx eA orelse vecIsZero ctx eB then (NONE, deg)
                      else (SOME (eA, eB), deg)
                    end
            end

          fun splitSub (subSp : 'k VS.t, eUnit : 'k elt) : 'k elt list =
            let
              val sDim = VS.dimension subSp
            in
              if sDim <= 1 then [eUnit]
              else
                let
                  val bVecs = VS.basis subSp
                  fun recurse (e1, e2) =
                    let
                      val sp1 = VS.fromGenerators (ctx, d,
                        List.tabulate (sDim, fn i => mul (zAlg, Vector.sub (bVecs, i), e1)))
                      val sp2 = VS.fromGenerators (ctx, d,
                        List.tabulate (sDim, fn i => mul (zAlg, Vector.sub (bVecs, i), e2)))
                    in
                      splitSub (sp1, e1) @ splitSub (sp2, e2)
                    end

                  fun frobSplit (qPow : IntInf.int) : ('k elt * 'k elt) option =
                    let
                      val fMat = Vector.tabulate (sDim, fn i =>
                        let
                          val bi = Vector.sub (bVecs, i)
                          val diff = sub (zAlg, powPos (zAlg, bi, qPow), bi)
                        in
                          VS.coordinates (subSp, diff)
                        end)
                      val kMat = MatCtx.ker ctx fMat
                      val kDim = Vector.length kMat
                      fun go idx =
                        if idx >= kDim then NONE
                        else
                          let
                            val cand = VS.fromCoordinates (subSp, Vector.sub (kMat, idx))
                            val (spOpt, _) = trySplitElem (eUnit, cand)
                          in
                            case spOpt of
                              SOME pair => SOME pair
                            | NONE => go (idx + 1)
                          end
                    in
                      if kDim <= 1 then NONE else go 0
                    end
                in
                  case ffOpt of
                    SOME ffCtx =>
                      (* Exact Berlekamp Frobenius splitting: dim ker(z^q - z) = # of simple summands *)
                      (case frobSplit (#order ffCtx) of
                         SOME pair => recurse pair
                       | NONE => [eUnit])
                  | NONE =>
                      (* Deterministic growing-primitive-element splitter (exact in char 0, plus Frob fallback in char p) *)
                      let
                        (* Try all basis elements first, tracking highest-degree irreducible element w *)
                        fun scanBasis (i, bestW, bestDeg) =
                          if i >= sDim then (NONE, bestW, bestDeg)
                          else
                            let
                              val bi = Vector.sub (bVecs, i)
                              val (spOpt, dg) = trySplitElem (eUnit, bi)
                            in
                              case spOpt of
                                SOME pair => (SOME pair, bestW, bestDeg)
                              | NONE =>
                                  if dg > bestDeg then scanBasis (i + 1, bi, dg)
                                  else scanBasis (i + 1, bestW, bestDeg)
                            end
                        val (bRes, w0, deg0) = scanBasis (0, eUnit, 1)
                      in
                        case bRes of
                          SOME pair => recurse pair
                        | NONE =>
                            if deg0 = sDim then
                              (* K[w0] = subSp with irreducible minPoly => certified field! *)
                              [eUnit]
                            else
                              let
                                (* Grow K[w] by combining w with an element outside K[w] *)
                                fun spanPowers (w : 'k elt, degW : int) : 'k VS.t =
                                  let
                                    fun build (k, cur, acc) =
                                      if k >= degW then VS.fromGenerators (ctx, d, acc)
                                      else build (k + 1, mul (zAlg, cur, w), cur :: acc)
                                  in
                                    build (0, eUnit, [])
                                  end
                                fun grow (w : 'k elt, degW : int) : ('k elt * 'k elt) option =
                                  if degW >= sDim then NONE
                                  else
                                    let
                                      val kwSp = spanPowers (w, degW)
                                      fun findOutside i =
                                        if i >= sDim then NONE
                                        else
                                          let val bi = Vector.sub (bVecs, i) in
                                            if VS.member (kwSp, bi) then findOutside (i + 1)
                                            else SOME bi
                                          end
                                    in
                                      case findOutside 0 of
                                        NONE => NONE
                                      | SOME bOut =>
                                          let
                                            val maxC = sDim * sDim + 2
                                            fun tryC cInt =
                                              if cInt > maxC then NONE
                                              else
                                                let val cv = #fromInt r (IntInf.fromInt cInt) in
                                                  if #isZero r cv then NONE
                                                  else
                                                    let
                                                      val cand = add (zAlg, w, scale (zAlg, cv, bOut))
                                                      val (spOpt, dg) = trySplitElem (eUnit, cand)
                                                    in
                                                      case spOpt of
                                                        SOME pair => SOME pair
                                                      | NONE =>
                                                          if dg > degW then grow (cand, dg)
                                                          else tryC (cInt + 1)
                                                    end
                                                end
                                          in
                                            case tryC 1 of
                                              SOME pair => SOME pair
                                            | NONE =>
                                                let
                                                  val prod = mul (zAlg, w, bOut)
                                                  val (spOpt, dg) = trySplitElem (eUnit, prod)
                                                in
                                                  case spOpt of
                                                    SOME pair => SOME pair
                                                  | NONE =>
                                                      if dg > degW then grow (prod, dg)
                                                      else NONE
                                                end
                                          end
                                    end
                              in
                                case grow (w0, deg0) of
                                  SOME pair => recurse pair
                                | NONE =>
                                    let val p = #characteristic r in
                                      if IntInf.> (p, zeroI) then
                                        (case frobSplit p of
                                           SOME pair => recurse pair
                                         | NONE => [eUnit])
                                      else [eUnit]
                                    end
                              end
                      end
                end
            end
        in
          splitSub (VS.fullSpace (ctx, d), u0)
        end
    end

  fun liftOrthogonalIdempotents
      (alg : 'k t,
       qAlg : 'k t,
       proj : ('k elt, 'k elt) MathMap.hom,
       lift : 'k elt -> 'k elt,
       qIdemps : 'k elt list) : 'k elt list =
    case qIdemps of
      [] => []
    | [eb] =>
        (case #oneOpt alg of
           SOME u => [u]
         | NONE => [liftIdempotentNewton (alg, lift eb)])
    | _ =>
        let
          val ctx = #field alg
          val d = #dim alg
          val qDim = #dim qAlg
          val {basis = zBasis, ...} = center alg
          val zDim = Vector.length zBasis
          val zProjMat = Vector.tabulate (zDim, fn i =>
            MathMap.applyHom (proj, Vector.sub (zBasis, i)))
          fun tryCentralLift (eb : 'k elt) : 'k elt option =
            if zDim = 0 orelse qDim = 0 then NONE
            else
              case MatCtx.inverseImage ctx (zProjMat, Vector.fromList [eb]) of
                NONE => NONE
              | SOME sol =>
                  let
                    val c = Vector.sub (sol, 0)
                    val z0 = vecMatMul ctx (c, zBasis)
                  in
                    SOME (liftIdempotentNewton (alg, z0))
                  end
          val totalUnit =
            case #oneOpt alg of
              SOME u => u
            | NONE =>
                (case #oneOpt qAlg of
                   SOME uq => liftIdempotentNewton (alg, lift uq)
                 | NONE => zero alg)
          fun go ([], _, acc) = List.rev acc
            | go ([_], remUnit, acc) = List.rev (remUnit :: acc)
            | go (eb :: rest, remUnit, acc) =
                let
                  val eLifted =
                    case tryCentralLift eb of
                      SOME ez =>
                        let val cand = mul (alg, mul (alg, remUnit, ez), remUnit) in
                          if vecEqual ctx (mul (alg, cand, cand), cand) then cand
                          else liftIdempotentNewton (alg, cand)
                        end
                    | NONE =>
                        let val x0 = mul (alg, mul (alg, remUnit, lift eb), remUnit) in
                          liftIdempotentNewton (alg, x0)
                        end
                in
                  go (rest, sub (alg, remUnit, eLifted), eLifted :: acc)
                end
        in
          go (qIdemps, totalUnit, [])
        end

  fun factorPolyFinite (ffCtx : 'k RC.finite_field_ctx) (p : 'k PolyCtx.poly)
        : ('k PolyCtx.poly * int) list =
    #2 (PolyCtx.factorFiniteField ffCtx p)

  fun factorPolyRat (p : R.t PolyCtx.poly) : (R.t PolyCtx.poly * int) list =
    let
      val (_, facs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)
    in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) facs
    end

  fun centralPrimitiveIdempotentsCore
      (bdg : budget,
       ffOpt : 'k RC.finite_field_ctx option,
       factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
       alg : 'k t) : 'k elt list =
    let
      val radSp = jacobsonRadical bdg alg
      val {quot = qAlg, projection = proj, lift = lift} = quotientWithLift (alg, radSp)
    in
      if #dim qAlg = 0 then []
      else
        let
          val {centerAlg = zAlg, inclusion = zInc, ...} = center qAlg
          val zIdemps = splitCommSemisimple (ffOpt, factorPoly, zAlg)
          val qIdemps = List.map (fn e => MathMap.applyHom (zInc, e)) zIdemps
        in
          if VS.dimension radSp = 0 then qIdemps
          else liftOrthogonalIdempotents (alg, qAlg, proj, lift, qIdemps)
        end
    end

  fun centralPrimitiveIdempotents (bdg : budget)
      (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      (alg : 'k t) : 'k elt list =
    centralPrimitiveIdempotentsCore (bdg, NONE, factorPoly, alg)

  fun centralPrimitiveIdempotentsFinite (bdg : budget) (ffCtx : 'k RC.finite_field_ctx)
      (alg : 'k t) : 'k elt list =
    centralPrimitiveIdempotentsCore (bdg, SOME ffCtx, factorPolyFinite ffCtx, alg)

  fun centralPrimitiveIdempotentsRat (bdg : budget) (alg : R.t t) : R.t elt list =
    centralPrimitiveIdempotentsCore (bdg, NONE, factorPolyRat, alg)

  fun isSimple (bdg : budget) (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val r = #ring ctx
      val p = #characteristic r
    in
      if d = 0 orelse not (isSemisimple bdg alg) then false
      else
        let
          val {centerAlg = zAlg, ...} = center alg
          val zDim = #dim zAlg
        in
          if zDim = 1 then true
          else if zDim = 0 then false
          else
            (* A nonzero semisimple algebra is simple iff its center Z(A) is a field. *)
            let
              val uZ = Option.valOf (#oneOpt zAlg)
              fun allBasisUnits i =
                if i >= zDim then true
                else
                  case invOpt (zAlg, unitVec (ctx, zDim, i)) of
                    NONE => false
                  | SOME _ => allBasisUnits (i + 1)
              fun hasSmallScalarRoot (x : 'k elt) : bool =
                let
                  val mu = minPolyWithUnit (zAlg, uZ, x)
                  val deg = PolyCtx.degree mu
                in
                  if deg <= 1 then false
                  else
                    let
                      fun chk c =
                        if c > 32 then false
                        else
                          let val cv = #fromInt r (IntInf.fromInt c) in
                            if #isZero r (PolyCtx.eval r (mu, cv)) then true
                            else chk (c + 1)
                          end
                    in
                      chk ~32
                    end
                end
              fun noSmallRootBasis i =
                if i >= zDim then true
                else if hasSmallScalarRoot (unitVec (ctx, zDim, i)) then false
                else noSmallRootBasis (i + 1)
              fun noSplitPairs (i, j) =
                if i >= zDim then true
                else if j >= zDim then noSplitPairs (i + 1, i + 2)
                else
                  let
                    val ei = unitVec (ctx, zDim, i)
                    val ej = unitVec (ctx, zDim, j)
                    val s1 = add (zAlg, ei, ej)
                    val s2 = sub (zAlg, ei, ej)
                  in
                    Option.isSome (invOpt (zAlg, s1)) andalso
                    Option.isSome (invOpt (zAlg, s2)) andalso
                    not (hasSmallScalarRoot s1) andalso
                    noSplitPairs (i, j + 1)
                  end
            in
              if p = zeroI then
                allBasisUnits 0 andalso noSmallRootBasis 0 andalso noSplitPairs (0, 1)
              else
                let
                  val fMat = Vector.tabulate (zDim, fn i =>
                    let val bi = unitVec (ctx, zDim, i) in
                      sub (zAlg, powPos (zAlg, bi, p), bi)
                    end)
                  val kDim = Vector.length (MatCtx.ker ctx fMat)
                in
                  kDim <= 1 andalso allBasisUnits 0 andalso noSmallRootBasis 0 andalso noSplitPairs (0, 1)
                end
            end
        end
    end

  (* ---- Wedderburn-Malcev splitting (quadratic Hochschild lifting modulo J^2, J^4, ...) ---- *)

  fun isCenterSeparable (zAlg : 'k t) : bool =
    let
      val ctx = #field zAlg
      val d = #dim zAlg
    in
      if d = 0 orelse #characteristic (#ring ctx) = zeroI then true
      else
        let
          val traces = Vector.tabulate (d, fn i => trace (zAlg, unitVec (ctx, d, i)))
          val prods = #products zAlg
          val r = #ring ctx
          val gram = Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j =>
              let
                val pij = Vector.sub (Vector.sub (prods, i), j)
                fun sumK (k, acc) =
                  if k >= d then acc
                  else sumK (k + 1, #add r (acc, #mul r (Vector.sub (pij, k), Vector.sub (traces, k))))
              in
                sumK (0, #zero r)
              end))
        in
          not (#isZero r (MatCtx.det ctx gram))
        end
    end

  fun wedderburnMalcevLift
      (alg : 'k t,
       radSp : 'k VS.t,
       qAlg : 'k t,
       initPhi : 'k elt vector) : 'k elt vector option =
    let
      val ctx = #field alg
      val r = #ring ctx
      val z = #zero r
      val isZ = #isZero r
      val addK = #add r
      val subK = #sub r
      val s = #dim qAlg
      val qProds = #products qAlg

      fun liftStep (phi : 'k elt vector, curI : 'k VS.t) : 'k elt vector option =
        if VS.dimension curI = 0 then SOME phi
        else
          let
            val nextI = idealProdSpace (alg, curI, curI)
            val {quot = modSp, projection = projMod, lift = liftMod} = VS.quotient (curI, nextI)
            val m = VS.dimension modSp
          in
            if m = 0 then liftStep (phi, nextI)
            else
              let
                val uBasis = Vector.tabulate (m, fn t => liftMod (unitVec (ctx, m, t)))
                (* Precompute L_{i, t} = projMod(phi(e_i) * u_t) and R_{t, j} = projMod(u_t * phi(e_j)) *)
                val lTab = Vector.tabulate (s, fn i =>
                  let val phiI = Vector.sub (phi, i) in
                    Vector.tabulate (m, fn t =>
                      MathMap.applyHom (projMod, mul (alg, phiI, Vector.sub (uBasis, t))))
                  end)
                val rTab = Vector.tabulate (m, fn t =>
                  let val ut = Vector.sub (uBasis, t) in
                    Vector.tabulate (s, fn j =>
                      MathMap.applyHom (projMod, mul (alg, ut, Vector.sub (phi, j))))
                  end)
                val numVars = s * m
                val solver = newLinSolver (ctx, numVars)
                fun addPair (i, j) =
                  if i >= s then true
                  else if j >= s then addPair (i + 1, 0)
                  else
                    let
                      val qij = Vector.sub (Vector.sub (qProds, i), j)
                      (* phi(e_i * e_j) = sum_l q_{ij}^l phi(e_l) *)
                      fun sumPhi (l, acc) =
                        if l >= s then acc
                        else
                          let val ql = Vector.sub (qij, l) in
                            if isZ ql then sumPhi (l + 1, acc)
                            else sumPhi (l + 1, add (alg, acc, scale (alg, ql, Vector.sub (phi, l))))
                          end
                      val phiProd = sumPhi (0, zero alg)
                      val defect = sub (alg, mul (alg, Vector.sub (phi, i), Vector.sub (phi, j)), phiProd)
                      val negDefMod = vecNeg ctx (MathMap.applyHom (projMod, defect))
                      val liRow = Vector.sub (lTab, i)
                      fun addCoord c =
                        if c >= m then true
                        else
                          let
                            val eq = Array.array (numVars, z)
                            (* + sum_t (L_{i, t})_c * x_{j, t} + sum_t (R_{t, j})_c * x_{i, t} *)
                            fun fillT t =
                              if t >= m then ()
                              else
                                let
                                  val lv = Vector.sub (Vector.sub (liRow, t), c)
                                  val rv = Vector.sub (Vector.sub (Vector.sub (rTab, t), j), c)
                                in
                                  if not (isZ lv) then
                                    let val idx = j * m + t in
                                      Array.update (eq, idx, addK (Array.sub (eq, idx), lv))
                                    end
                                  else ();
                                  if not (isZ rv) then
                                    let val idx = i * m + t in
                                      Array.update (eq, idx, addK (Array.sub (eq, idx), rv))
                                    end
                                  else ();
                                  fillT (t + 1)
                                end
                            (* - sum_l q_{ij}^l * x_{l, c} *)
                            fun fillL l =
                              if l >= s then ()
                              else
                                let val ql = Vector.sub (qij, l) in
                                  if not (isZ ql) then
                                    let val idx = l * m + c in
                                      Array.update (eq, idx, subK (Array.sub (eq, idx), ql))
                                    end
                                  else ();
                                  fillL (l + 1)
                                end
                            val () = fillT 0
                            val () = fillL 0
                          in
                            if solverAddEq (solver, eq, Vector.sub (negDefMod, c)) then
                              addCoord (c + 1)
                            else false
                          end
                    in
                      if addCoord 0 then addPair (i, j + 1)
                      else false
                    end
              in
                if not (addPair (0, 0)) then NONE
                else
                  let
                    val sol = solverParticular solver
                    val phi' = Vector.tabulate (s, fn i =>
                      let
                        fun addCorr (t, acc) =
                          if t >= m then acc
                          else
                            let val xit = Vector.sub (sol, i * m + t) in
                              if isZ xit then addCorr (t + 1, acc)
                              else addCorr (t + 1, add (alg, acc, scale (alg, xit, Vector.sub (uBasis, t))))
                            end
                      in
                        addCorr (0, Vector.sub (phi, i))
                      end)
                  in
                    liftStep (phi', nextI)
                  end
              end
          end
    in
      liftStep (initPhi, radSp)
    end

  fun checkSplitMatrix
      (ffOpt : 'k RC.finite_field_ctx option,
       factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
       alg : 'k t,
       centerDim : int,
       deg : int) : bool =
    if deg <= 1 then true
    else if Option.isSome ffOpt then true
    else
      let
        val ctx = #field alg
        val d = #dim alg
        val u = Option.valOf (#oneOpt alg)
        val r = #ring ctx
        val o1 = #one r
        fun polyPow (p, e) =
          if e <= 0 then Vector.fromList [o1]
          else if e = 1 then p
          else PolyCtx.mul r (p, polyPow (p, e - 1))
        (* Try to find an idempotent e with dim(e A e) = centerDim (rank-1 idempotent) *)
        fun hasRank1FromElem x =
          let
            val mu = minPolyWithUnit (alg, u, x)
            val facs = factorPoly mu
            fun distinct ([], acc) = acc
              | distinct ((p, e) :: rest, acc) =
                  let val pm = PolyCtx.makeMonic ctx (PolyCtx.normalize r p) in
                    if PolyCtx.degree pm <= 0 then distinct (rest, acc)
                    else distinct (rest, (pm, e) :: acc)
                  end
            val fs = distinct (facs, [])
          in
            case fs of
              (p1, e1) :: (p2, e2) :: rest =>
                let
                  val f1 = polyPow (p1, e1)
                  val f2 = List.foldl (fn ((pj, ej), a) => PolyCtx.mul r (a, polyPow (pj, ej)))
                             (polyPow (p2, e2)) rest
                  val {v, ...} = PolyCtx.gcdExt ctx (f1, f2)
                  val eA = evalPolyWithUnit (alg, u, PolyCtx.mul r (v, f2), x)
                in
                  not (vecIsZero ctx eA) andalso not (vecEqual ctx (eA, u))
                end
            | _ => false
          end
        fun search i =
          if i >= d then false
          else if hasRank1FromElem (unitVec (ctx, d, i)) then true
          else search (i + 1)
      in
        search 0
      end

  fun wedderburnMalcevCore
      (bdg : budget,
       ffOpt : 'k RC.finite_field_ctx option,
       factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
       isRat : bool,
       ratSplitCheckOpt : ('k t * int * int -> bool) option,
       alg : 'k t) : 'k wedderburn_malcev =
    let
      val ctx = #field alg
      val d = #dim alg
      val radSp = jacobsonRadical bdg alg
      val {quot = qAlg, projection = proj, lift = lift} = quotientWithLift (alg, radSp)
      val qDim = #dim qAlg
    in
      if qDim = 0 then
        {
          radical = radSp,
          semisimpleQuotient = qAlg,
          splittingBasisOpt = SOME (Vector.fromList []),
          factors = [],
          isSeparable = true
        }
      else
        let
          val {centerAlg = zAlg, inclusion = zInc, ...} = center qAlg
          val zIdemps = splitCommSemisimple (ffOpt, factorPoly, zAlg)
          val qIdemps = List.map (fn e => MathMap.applyHom (zInc, e)) zIdemps
          val separable =
            Option.isSome ffOpt orelse isRat orelse isCenterSeparable zAlg
          val initPhi = Vector.tabulate (qDim, fn i => lift (unitVec (ctx, qDim, i)))
          val splitPhiOpt =
            if not separable then NONE
            else if VS.dimension radSp = 0 then SOME (idMat (ctx, d))
            else wedderburnMalcevLift (alg, radSp, qAlg, initPhi)
          val liftedIdemps =
            case splitPhiOpt of
              SOME phiMat =>
                List.map (fn eb => vecMatMul ctx (eb, phiMat)) qIdemps
            | NONE =>
                if VS.dimension radSp = 0 then qIdemps
                else liftOrthogonalIdempotents (alg, qAlg, proj, lift, qIdemps)
          fun buildFactor (eb : 'k elt, eLift : 'k elt) : 'k wedderburn_factor =
            let
              val rMat = rightMulMatrix (qAlg, eb)
              val compSp = VS.fromGenerators (ctx, qDim, Vector.foldr op:: [] rMat)
              val {subalg = compAlg, ...} = buildSubalg (qAlg, compSp)
              val {centerAlg = compZ, ...} = center compAlg
              val cDim = #dim compZ
              val fDim = #dim compAlg
              val deg = if cDim <= 0 then 0 else isqrtInt (fDim div cDim)
              val splitFlag =
                case ratSplitCheckOpt of
                  SOME chk => chk (compAlg, cDim, deg)
                | NONE => checkSplitMatrix (ffOpt, factorPoly, compAlg, cDim, deg)
              val projMap = MathMap.totalMap {
                domainName = "AssocAlgExt(dim=" ^ Int.toString d ^ ")",
                codomainName = "AssocAlgExt(dim=" ^ Int.toString fDim ^ ")",
                apply = fn x =>
                  let
                    val qx = MathMap.applyHom (proj, x)
                    val px = mul (qAlg, qx, eb)
                  in
                    VS.coordinates (compSp, px)
                  end,
                preimageOpt = SOME (fn y =>
                  if Vector.length y <> fDim then NONE
                  else
                    let val qy = VS.fromCoordinates (compSp, y) in
                      case splitPhiOpt of
                        SOME phiMat => SOME (vecMatMul ctx (qy, phiMat))
                      | NONE => SOME (lift qy)
                    end)
              }
              val compProj = MathMap.makeHom {
                kind = MathMap.AlgebraHom,
                map = projMap,
                isInjectiveOpt = SOME (fDim = d),
                isSurjectiveOpt = SOME true,
                kernelGensOpt = NONE,
                imageGensOpt = SOME (List.tabulate (fDim, fn i => unitVec (ctx, fDim, i)))
              }
            in
              {
                algebra = compAlg,
                projection = compProj,
                idempotent = eLift,
                centerDim = cDim,
                degree = deg,
                isSplitMatrix = splitFlag
              }
            end
          fun zipPair ([], _) = []
            | zipPair (_, []) = []
            | zipPair (a :: xs, b :: ys) = buildFactor (a, b) :: zipPair (xs, ys)
          val factors = zipPair (qIdemps, liftedIdemps)
        in
          {
            radical = radSp,
            semisimpleQuotient = qAlg,
            splittingBasisOpt = splitPhiOpt,
            factors = factors,
            isSeparable = separable
          }
        end
    end

  fun wedderburnMalcev (bdg : budget)
      (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      (alg : 'k t) : 'k wedderburn_malcev =
    wedderburnMalcevCore (bdg, NONE, factorPoly, false, NONE, alg)

  fun wedderburnMalcevFinite (bdg : budget) (ffCtx : 'k RC.finite_field_ctx)
      (alg : 'k t) : 'k wedderburn_malcev =
    wedderburnMalcevCore (bdg, SOME ffCtx, factorPolyFinite ffCtx, false, NONE, alg)

  fun wedderburnMalcevRat (bdg : budget) (alg : R.t t) : R.t wedderburn_malcev =
    let
      fun ratSplitCheck (compAlg : R.t t, cDim : int, deg : int) : bool =
        if deg <= 1 then true
        else if cDim = 1 andalso deg = 2 then
          (case toLegacyAssocOpt compAlg of
             SOME leg => not (AssocAlg.isDivision leg)
           | NONE => checkSplitMatrix (NONE, factorPolyRat, compAlg, cDim, deg))
        else
          checkSplitMatrix (NONE, factorPolyRat, compAlg, cDim, deg)
    in
      wedderburnMalcevCore (bdg, NONE, factorPolyRat, true, SOME ratSplitCheck, alg)
    end

  (* ---- Runtime context adapters ---- *)

  fun algebraCtx (alg : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    let
      val ctx = #field alg
      val r = #ring ctx
      val d = #dim alg
      val cmpK = #compare r
      val modCtx : ('k, 'k elt) RC.module_ctx = {
        name = "AssocAlgExt(" ^ #name r ^ ", dim=" ^ Int.toString d ^ ")",
        ring = r,
        zero = zero alg,
        isZero = fn v => (checkElt ("AssocAlgExt.algebraCtx.isZero", alg, v); vecIsZero ctx v),
        equal = fn (x, y) =>
          (checkElt ("AssocAlgExt.algebraCtx.equal", alg, x);
           checkElt ("AssocAlgExt.algebraCtx.equal", alg, y);
           vecEqual ctx (x, y)),
        compare = fn (x, y) =>
          let
            val () = checkElt ("AssocAlgExt.algebraCtx.compare", alg, x)
            val () = checkElt ("AssocAlgExt.algebraCtx.compare", alg, y)
            fun go i =
              if i >= d then EQUAL
              else
                case cmpK (Vector.sub (x, i), Vector.sub (y, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end,
        toString = fn x =>
          "[" ^ String.concatWith ", " (List.tabulate (Vector.length x, fn i =>
            #toString r (Vector.sub (x, i)))) ^ "]",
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
        isAssociative = true,
        isCommutative = isCommutative alg,
        dimOpt = SOME d
      }
    end

  fun ringCtx (alg : 'k t) : 'k elt RC.ring_ctx =
    case #oneOpt alg of
      NONE => E.raiseError (E.Domain, "AssocAlgExt.ringCtx", "algebra is not unital")
    | SOME u =>
        let
          val aCtx = algebraCtx alg
          val mCtx = #moduleCtx aCtx
          val r = #ring (#field alg)
        in
          {
            name = #name mCtx,
            isCommutative = #isCommutative aCtx,
            characteristic = #characteristic r,
            zero = #zero mCtx,
            one = u,
            isZero = #isZero mCtx,
            equal = #equal mCtx,
            compare = #compare mCtx,
            toString = #toString mCtx,
            add = #add mCtx,
            sub = #sub mCtx,
            neg = #neg mCtx,
            mul = #mul aCtx,
            fromInt = fn k => scale (alg, #fromInt r k, u),
            invOpt = fn x => invOpt (alg, x)
          }
        end

  (* ---- Z-orders and Ivanyos-Ronyai / Friedrichs Round-2 maximal orders ---- *)

  fun ratRowHnf (m : RatMat.t) : RatMat.t =
    let
      val (intM, den) = RatMat.clearDenom m
      val hFull = IntMat.hnf intM
      val r = IntMat.rows hFull
      val c = IntMat.cols hFull
      fun nonZeroRows (i, acc) =
        if i >= r then List.rev acc
        else
          let
            val row = Vector.tabulate (c, fn j => IntMat.sub (hFull, i, j))
            val isZ = Vector.all (fn x => x = zeroI) row
          in
            if isZ then nonZeroRows (i + 1, acc)
            else nonZeroRows (i + 1, Vector.map (fn x => R.make (x, den)) row :: acc)
          end
      val rows = nonZeroRows (0, [])
    in
      case rows of
        [] => RatMat.fromRows (Vector.fromList [])
      | _ => RatMat.fromRows (Vector.fromList rows)
    end

  fun ratStackRows (a : RatMat.t, b : RatMat.t) : RatMat.t =
    let
      val ra = RatMat.rows a
      val rb = RatMat.rows b
    in
      if ra = 0 then b
      else if rb = 0 then a
      else RatMat.fromRows (Vector.concat [RatMat.toRows a, RatMat.toRows b])
    end

  fun ratVecMatMul (v : R.t vector, m : RatMat.t) : R.t vector =
    let
      val rows = RatMat.rows m
      val cols = RatMat.cols m
      val out = Array.array (cols, R.zero)
      fun loopI i =
        if i >= rows then ()
        else
          let val vi = Vector.sub (v, i) in
            if R.isZero vi then loopI (i + 1)
            else
              let
                fun loopJ j =
                  if j >= cols then ()
                  else
                    let val mij = RatMat.sub (m, i, j) in
                      if not (R.isZero mij) then
                        Array.update (out, j, R.+ (Array.sub (out, j), R.* (vi, mij)))
                      else ();
                      loopJ (j + 1)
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

  fun isIntegralVec (v : R.t vector) : bool =
    Vector.all R.isInt v

  fun orderFromBasis (alg : R.t t, basisMat : RatMat.t) : z_order =
    let
      val d = #dim alg
      val () =
        if d <= 0 then
          E.raiseError (E.Domain, "AssocAlgExt.orderFromBasis",
            "order requires positive-dimensional algebra")
        else ()
      val () =
        if RatMat.rows basisMat <> d orelse RatMat.cols basisMat <> d then
          E.raiseError (E.DimensionMismatch, "AssocAlgExt.orderFromBasis",
            "order basis matrix must be " ^ Int.toString d ^ "x" ^ Int.toString d)
        else ()
      val u =
        case #oneOpt alg of
          SOME u1 => u1
        | NONE => E.raiseError (E.Domain, "AssocAlgExt.orderFromBasis",
                    "order requires a unital associative algebra")
      val bInv =
        case RatMat.invOpt basisMat of
          NONE => E.raiseError (E.Singular, "AssocAlgExt.orderFromBasis",
                    "order basis matrix is singular")
        | SOME inv => inv
      val () =
        if not (isIntegralVec (ratVecMatMul (u, bInv))) then
          E.raiseError (E.Domain, "AssocAlgExt.orderFromBasis",
            "algebra unit does not lie in Z-span of basis")
        else ()
      val rows = RatMat.toRows basisMat
      fun chkClosed (i, j) =
        if i >= d then true
        else if j >= d then chkClosed (i + 1, 0)
        else
          let
            val prod = mul (alg, Vector.sub (rows, i), Vector.sub (rows, j))
            val coords = ratVecMatMul (prod, bInv)
          in
            if isIntegralVec coords then chkClosed (i, j + 1) else false
          end
      val () =
        if not (chkClosed (0, 0)) then
          E.raiseError (E.Domain, "AssocAlgExt.orderFromBasis",
            "Z-lattice is not closed under multiplication")
        else ()
    in
      {ambient = alg, basis = basisMat, basisInv = bInv}
    end

  fun naturalOrder (alg : R.t t) : z_order =
    orderFromBasis (alg, RatMat.identity (#dim alg))

  fun orderAmbient (ord : z_order) : R.t t = #ambient ord
  fun orderBasis (ord : z_order) : RatMat.t = #basis ord

  fun orderDiscriminant (ord : z_order) : IntInf.int =
    let
      val alg = #ambient ord
      val d = #dim alg
      val rows = RatMat.toRows (#basis ord)
      val gram = RatMat.fromRows (Vector.tabulate (d, fn i =>
        let val wi = Vector.sub (rows, i) in
          Vector.tabulate (d, fn j =>
            trace (alg, mul (alg, wi, Vector.sub (rows, j))))
        end))
      val detQ = RatMat.det gram
    in
      if not (R.isInt detQ) then
        E.raiseError (E.Domain, "AssocAlgExt.orderDiscriminant",
          "internal error: non-integral order discriminant")
      else R.num detQ
    end

  fun reduceBatchHnf (d : int, gens : R.t vector list) : RatMat.t =
    let
      fun step ([], curOpt) =
            (case curOpt of
               NONE => RatMat.fromRows (Vector.fromList [])
             | SOME m => m)
        | step (xs, curOpt) =
            let
              fun takeN (0, ys, acc) = (List.rev acc, ys)
                | takeN (_, [], acc) = (List.rev acc, [])
                | takeN (k, y :: ys, acc) = takeN (k - 1, ys, y :: acc)
              val (chunk, rest) = takeN (Int.max (d, 16), xs, [])
              val chunkMat = RatMat.fromRows (Vector.fromList chunk)
              val combined =
                case curOpt of
                  NONE => chunkMat
                | SOME cur => ratStackRows (cur, chunkMat)
              val h = ratRowHnf combined
            in
              step (rest, if RatMat.rows h = 0 then NONE else SOME h)
            end
    in
      step (gens, NONE)
    end

  fun orderIdeal (ord : z_order, side : ideal_side, gens : R.t vector list) : z_ideal =
    let
      val alg = #ambient ord
      val d = #dim alg
      val () = List.app (fn g => checkElt ("AssocAlgExt.orderIdeal", alg, g)) gens
      val wRows = RatMat.toRows (#basis ord)
      val rawGens =
        case side of
          LeftIdeal =>
            List.foldl (fn (g, acc) =>
              let
                fun loop (i, a) =
                  if i >= d then a
                  else loop (i + 1, mul (alg, Vector.sub (wRows, i), g) :: a)
              in
                loop (0, acc)
              end) [] gens
        | RightIdeal =>
            List.foldl (fn (g, acc) =>
              let
                fun loop (i, a) =
                  if i >= d then a
                  else loop (i + 1, mul (alg, g, Vector.sub (wRows, i)) :: a)
              in
                loop (0, acc)
              end) [] gens
        | TwoSidedIdeal =>
            let
              val leftM =
                reduceBatchHnf (d,
                  List.foldl (fn (g, acc) =>
                    let
                      fun loop (i, a) =
                        if i >= d then a
                        else loop (i + 1, mul (alg, Vector.sub (wRows, i), g) :: a)
                    in
                      loop (0, acc)
                    end) [] gens)
              val lRows = if RatMat.rows leftM = 0 then Vector.fromList [] else RatMat.toRows leftM
              val rCount = Vector.length lRows
              fun loop (i, j, acc) =
                if i >= rCount then acc
                else if j >= d then loop (i + 1, 0, acc)
                else loop (i, j + 1, mul (alg, Vector.sub (lRows, i), Vector.sub (wRows, j)) :: acc)
            in
              loop (0, 0, [])
            end
      val hMat = reduceBatchHnf (d, rawGens)
      val () =
        if RatMat.rows hMat <> d then
          E.raiseError (E.Domain, "AssocAlgExt.orderIdeal",
            "ideal generators do not span a full-rank Z-lattice")
        else ()
    in
      {order = ord, side = side, basis = hMat}
    end

  fun idealBasis (id : z_ideal) : RatMat.t = #basis id

  fun idealNorm (id : z_ideal) : R.t =
    let
      val dId = RatMat.det (#basis id)
      val dOrd = RatMat.det (#basis (#order id))
    in
      R.abs (R./ (dId, dOrd))
    end

  fun idealMul (i1 : z_ideal, i2 : z_ideal) : z_ideal =
    let
      val () = checkSameAlg ("AssocAlgExt.idealMul", #ambient (#order i1), #ambient (#order i2))
      val alg = #ambient (#order i1)
      val d = #dim alg
      val r1 = RatMat.toRows (#basis i1)
      val r2 = RatMat.toRows (#basis i2)
      fun collect (i, j, acc) =
        if i >= d then acc
        else if j >= d then collect (i + 1, 0, acc)
        else collect (i, j + 1, mul (alg, Vector.sub (r1, i), Vector.sub (r2, j)) :: acc)
      val hMat = reduceBatchHnf (d, collect (0, 0, []))
      val () =
        if RatMat.rows hMat <> d then
          E.raiseError (E.Domain, "AssocAlgExt.idealMul", "product ideal is not full-rank")
        else ()
    in
      {order = #order i1, side = #side i1, basis = hMat}
    end

  fun idealAdd (i1 : z_ideal, i2 : z_ideal) : z_ideal =
    let
      val () = checkSameAlg ("AssocAlgExt.idealAdd", #ambient (#order i1), #ambient (#order i2))
      val hMat = ratRowHnf (ratStackRows (#basis i1, #basis i2))
    in
      {order = #order i1, side = #side i1, basis = hMat}
    end

  fun idealMeet (i1 : z_ideal, i2 : z_ideal) : z_ideal =
    let
      val () = checkSameAlg ("AssocAlgExt.idealMeet", #ambient (#order i1), #ambient (#order i2))
      val inv1 = Option.valOf (RatMat.invOpt (#basis i1))
      val inv2 = Option.valOf (RatMat.invOpt (#basis i2))
      val dual1 = RatMat.transpose inv1
      val dual2 = RatMat.transpose inv2
      val dualSum = ratRowHnf (ratStackRows (dual1, dual2))
      val meetBasis = ratRowHnf (RatMat.transpose (Option.valOf (RatMat.invOpt dualSum)))
    in
      {order = #order i1, side = #side i1, basis = meetBasis}
    end

  (* Computes multiplicator order {x in A : x * I <= I} (isLeft=true) or {x : I * x <= I} (isLeft=false)
     using incremental 2d x d integer HNF duality. *)
  fun multiplicatorOrderRaw (alg : R.t t, idealMat : RatMat.t, isLeft : bool) : z_order =
    let
      val d = #dim alg
      val bInv = Option.valOf (RatMat.invOpt idealMat)
      val rows = RatMat.toRows idealMat
      (* C_j = R_{b_j} * B_I^{-1} (left order) or L_{b_j} * B_I^{-1} (right order) *)
      val cMats = Vector.tabulate (d, fn j =>
        let
          val bj = Vector.sub (rows, j)
          val mulM = RatMat.fromRows (if isLeft then rightMulMatrix (alg, bj) else leftMulMatrix (alg, bj))
        in
          RatMat.mul (mulM, bInv)
        end)
      (* Common positive denominator D across all C_j *)
      val commonDen =
        Vector.foldl (fn (m, acc) =>
          let val (_, dj) = RatMat.clearDenom m in R.lcm (acc, dj) end) oneI cMats
      (* Incremental row-HNF of stacked (D * C_j)^T *)
      fun stackInt (a : IntMat.t, b : IntMat.t) : IntMat.t =
        IntMat.fromRows (Vector.concat [IntMat.toRows a, IntMat.toRows b])
      fun trimHnf (h : IntMat.t) : IntMat.t =
        let
          val r = IntMat.rows h
          val c = IntMat.cols h
          fun collect (i, acc) =
            if i >= r then List.rev acc
            else
              let val row = Vector.tabulate (c, fn j => IntMat.sub (h, i, j)) in
                if Vector.all (fn x => x = zeroI) row then collect (i + 1, acc)
                else collect (i + 1, row :: acc)
              end
        in
          IntMat.fromRows (Vector.fromList (collect (0, [])))
        end
      fun intBlockT j =
        let
          val cj = Vector.sub (cMats, j)
          val scaled = RatMat.scale (R.fromIntInf commonDen, cj)
          val intC = IntMat.tabulate (d, d, fn (p, q) => R.num (RatMat.sub (scaled, p, q)))
        in
          IntMat.transpose intC
        end
      fun foldBlocks (j, curH) =
        if j >= d then curH
        else foldBlocks (j + 1, trimHnf (IntMat.hnf (stackInt (curH, intBlockT j))))
      val hInt = foldBlocks (1, trimHnf (IntMat.hnf (intBlockT 0)))
      val hT = RatMat.fromIntMat (IntMat.transpose hInt)
      val hTInv = Option.valOf (RatMat.invOpt hT)
      val ordBasis = ratRowHnf (RatMat.scale (R.fromIntInf commonDen, hTInv))
      val ordInv = Option.valOf (RatMat.invOpt ordBasis)
    in
      {ambient = alg, basis = ordBasis, basisInv = ordInv}
    end

  fun leftOrder (id : z_ideal) : z_order =
    multiplicatorOrderRaw (#ambient (#order id), #basis id, true)

  fun rightOrder (id : z_ideal) : z_order =
    multiplicatorOrderRaw (#ambient (#order id), #basis id, false)

  fun mkFpFieldCtx (p : IntInf.int) : IntInf.int RC.field_ctx =
    let
      fun invMod a =
        let
          val x = modPos (a, p)
          val {g, u, ...} = FactorInt.gcdExt (x, p)
        in
          if g <> oneI then
            E.raiseError (E.DivByZero, "AssocAlgExt.Fp.inv", "non-invertible mod prime")
          else modPos (u, p)
        end
      val ring : IntInf.int RC.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => modPos (x, p) = zeroI,
        equal = fn (a, b) => modPos (IntInf.- (a, b), p) = zeroI,
        compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
        toString = IntInf.toString,
        add = fn (a, b) => modPos (IntInf.+ (a, b), p),
        sub = fn (a, b) => modPos (IntInf.- (a, b), p),
        neg = fn a => modPos (IntInf.~ a, p),
        mul = fn (a, b) => modPos (IntInf.* (a, b), p),
        fromInt = fn a => modPos (a, p),
        invOpt = fn a =>
          let val x = modPos (a, p) in
            if x = zeroI then NONE else SOME (invMod x)
          end
      }
    in
      {
        ring = ring,
        inv = invMod,
        divF = fn (a, b) => modPos (IntInf.* (a, invMod b), p),
        fromRational = fn q =>
          modPos (IntInf.* (modPos (R.num q, p), invMod (R.den q)), p)
      }
    end

  fun factorPolyFp (p : IntInf.int) (poly : IntInf.int PolyCtx.poly)
        : (IntInf.int PolyCtx.poly * int) list =
    let
      val (_, facs) = PolyCtx.factorModPrime (p, IntPoly.fromCoeffs poly)
    in
      List.map (fn (f, e) => (IntPoly.toCoeffs f, e)) facs
    end

  fun liftModPIdealToAmbient (ord : z_order, p : IntInf.int, modBasis : IntInf.int MatCtx.mat) : RatMat.t =
    let
      val d = #dim (#ambient ord)
      val k = Vector.length modBasis
      val pId = IntMat.scale (p, IntMat.identity d)
      val stacked =
        if k = 0 then pId
        else
          let
            val lifted = IntMat.fromRows (Vector.tabulate (k, fn i =>
              Vector.tabulate (d, fn j => modPos (Vector.sub (Vector.sub (modBasis, i), j), p))))
          in
            IntMat.fromRows (Vector.concat [IntMat.toRows lifted, IntMat.toRows pId])
          end
      val hFull = IntMat.hnf stacked
      val hD = IntMat.tabulate (d, d, fn (i, j) => IntMat.sub (hFull, i, j))
    in
      ratRowHnf (RatMat.mul (RatMat.fromIntMat hD, #basis ord))
    end

  fun pMaximalOrder (bdg : budget) (ord : z_order, p : IntInf.int) : z_order =
    let
      val () =
        if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
          E.raiseError (E.NotPrime, "AssocAlgExt.pMaximalOrder", "modulus must be prime")
        else ()
      val alg = #ambient ord
      val () =
        if not (isSemisimple bdg alg) then
          E.raiseError (E.Domain, "AssocAlgExt.pMaximalOrder",
            "ambient algebra must be semisimple")
        else ()
      val d = #dim alg
      val fpCtx = mkFpFieldCtx p
      val fFac = factorPolyFp p

      fun buildModP (curOrd : z_order) : IntInf.int t =
        let
          val wRows = RatMat.toRows (#basis curOrd)
          val bInv = #basisInv curOrd
          val prods = Vector.tabulate (d, fn i =>
            let val wi = Vector.sub (wRows, i) in
              Vector.tabulate (d, fn j =>
                let val coords = ratVecMatMul (mul (alg, wi, Vector.sub (wRows, j)), bInv) in
                  Vector.map (fn q => modPos (R.num q, p)) coords
                end)
            end)
        in
          makeUnchecked (fpCtx, d, prods)
        end

      fun strictlyLarger (cand : z_order, cur : z_order) : bool =
        R.< (R.abs (RatMat.det (#basis cand)), R.abs (RatMat.det (#basis cur)))

      fun round2 (curOrd : z_order) : z_order =
        let
          val oBar = buildModP curOrd
          val jBar = jacobsonRadical bdg oBar
          val ipMat = liftModPIdealToAmbient (curOrd, p, VS.basisMatrix jBar)
          val oLeft = multiplicatorOrderRaw (alg, ipMat, true)
        in
          if strictlyLarger (oLeft, curOrd) then round2 oLeft
          else
            let val oRight = multiplicatorOrderRaw (alg, ipMat, false) in
              if strictlyLarger (oRight, curOrd) then round2 oRight
              else
                (* curOrd is p-hereditary; check maximal two-sided ideals above p (Ivanyos-Ronyai / Friedrichs) *)
                let
                  val {quot = qBar, projection = projQ, ...} = quotientWithLift (oBar, jBar)
                  val qDim = #dim qBar
                in
                  if qDim <= 1 then curOrd
                  else
                    let
                      val {centerAlg = zBar, inclusion = zInc, ...} = center qBar
                      val zIdemps = splitCommSemisimple (NONE, fFac, zBar)
                      val qIdemps = List.map (fn e => MathMap.applyHom (zInc, e)) zIdemps
                    in
                      if List.length qIdemps <= 1 then curOrd
                      else
                        let
                          val projRows = Vector.tabulate (d, fn i =>
                            MathMap.applyHom (projQ, unitVec (fpCtx, d, i)))
                          fun tryMaxIdeals [] = curOrd
                            | tryMaxIdeals (eb :: rest) =
                                let
                                  (* K_r = {x in oBar : projQ(x) * eb = 0} *)
                                  val rEb = rightMulMatrix (qBar, eb)
                                  val compMat = MatCtx.mul (#ring fpCtx) (projRows, rEb)
                                  val kerMat = MatCtx.ker fpCtx compMat
                                  val mIdealMat = liftModPIdealToAmbient (curOrd, p, kerMat)
                                  val candL = multiplicatorOrderRaw (alg, mIdealMat, true)
                                in
                                  if strictlyLarger (candL, curOrd) then round2 candL
                                  else
                                    let val candR = multiplicatorOrderRaw (alg, mIdealMat, false) in
                                      if strictlyLarger (candR, curOrd) then round2 candR
                                      else tryMaxIdeals rest
                                    end
                                end
                        in
                          tryMaxIdeals qIdemps
                        end
                    end
                end
            end
        end
    in
      round2 ord
    end

  fun maximalOrder (bdg : budget) (ord : z_order) : z_order =
    let
      val alg = #ambient ord
      val () =
        if not (isSemisimple bdg alg) then
          E.raiseError (E.Domain, "AssocAlgExt.maximalOrder",
            "ambient algebra must be semisimple")
        else ()
      val disc = orderDiscriminant ord
      val {factors, ...} = FactorInt.factorInt (IntInf.abs disc)
      fun step (curOrd, []) = curOrd
        | step (curOrd, (p, e) :: rest) =
            if e < 2 then step (curOrd, rest)
            else step (pMaximalOrder bdg (curOrd, p), rest)
    in
      step (ord, factors)
    end

  fun isMaximalOrder (bdg : budget) (ord : z_order) : bool =
    if not (isSemisimple bdg (#ambient ord)) then false
    else
      let val maxOrd = maximalOrder bdg ord in
        orderDiscriminant maxOrd = orderDiscriminant ord
      end
end
