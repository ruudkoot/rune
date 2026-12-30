(* Structure-constant algebras (`H89`) over arbitrary runtime fields
   `'k RingCtx.field_ctx` with dense or sparse multiplication tables.

   Implements: STRUCT_CONST_ALG where type 'k gen_alg = 'k GenAlg.t *)

structure StructConstAlg :> STRUCT_CONST_ALG where type 'k gen_alg = 'k GenAlg.t =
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

  type 'k gen_alg = 'k GenAlg.t

  datatype rep_kind =
      DenseTable
    | SparseTable

  type 'k sparse_entry = int * int * int * 'k

  type 'k elt = 'k vector

  datatype 'k storage =
      DenseStore of 'k vector vector vector
    | SparseStore of (int * int * 'k) list vector  (* indexed by i -> sorted (j, k, c) *)

  type 'k t = {
    field : 'k RC.field_ctx,
    dim : int,
    store : 'k storage,
    oneOpt : 'k elt option
  }

  type 'k peirce_decomp = {
    idempotent : 'k elt,
    a00 : 'k VS.t,
    a01 : 'k VS.t,
    a10 : 'k VS.t,
    a11 : 'k VS.t,
    isComplete : bool
  }

  (* ---- Internal utilities ---- *)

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

  (* Incremental linear solver for identity discovery and centroid *)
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

  fun solverParticular (s : 'k lin_solver) : 'k vector =
    let
      val r = #ring (#ctx s)
      val z = #zero r
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val n = #numVars s
      val pivs = #pivots s
      val sol = Array.array (n, z)
      fun back col =
        if col < 0 then ()
        else
          (case Array.sub (pivs, col) of
             NONE => ()
           | SOME (row, rhs) =>
               let
                 fun subLoop (j, acc) =
                   if j >= n then acc
                   else
                     let val c = Vector.sub (row, j) in
                       if isZ c then subLoop (j + 1, acc)
                       else subLoop (j + 1, subK (acc, mulK (c, Array.sub (sol, j))))
                     end
               in
                 Array.update (sol, col, subLoop (col + 1, rhs))
               end;
           back (col - 1))
      val () = back (n - 1)
    in
      Array.vector sol
    end

  (* ---- Storage operations ---- *)

  fun mulStore (ctx : 'k RC.field_ctx, d : int, store : 'k storage, x : 'k elt, y : 'k elt) : 'k elt =
    if d = 0 then Vector.fromList []
    else
      let
        val r = #ring ctx
        val z = #zero r
        val isZ = #isZero r
        val addK = #add r
        val mulK = #mul r
        val out = Array.array (d, z)
      in
        case store of
          DenseStore tab =>
            let
              fun loopI i =
                if i >= d then ()
                else
                  let val xi = Vector.sub (x, i) in
                    if isZ xi then loopI (i + 1)
                    else
                      let
                        val ti = Vector.sub (tab, i)
                        fun loopJ j =
                          if j >= d then ()
                          else
                            let val yj = Vector.sub (y, j) in
                              if isZ yj then loopJ (j + 1)
                              else
                                let
                                  val c = mulK (xi, yj)
                                  val tij = Vector.sub (ti, j)
                                  fun loopK k =
                                    if k >= d then ()
                                    else
                                      let val v = Vector.sub (tij, k) in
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
        | SparseStore byI =>
            let
              fun loopI i =
                if i >= d then ()
                else
                  let val xi = Vector.sub (x, i) in
                    if isZ xi then loopI (i + 1)
                    else
                      let
                        fun walk [] = ()
                          | walk ((j, k, c) :: rest) =
                              let val yj = Vector.sub (y, j) in
                                if not (isZ yj) then
                                  Array.update (out, k,
                                    addK (Array.sub (out, k), mulK (mulK (xi, yj), c)))
                                else ();
                                walk rest
                              end
                      in
                        walk (Vector.sub (byI, i));
                        loopI (i + 1)
                      end
                  end
              val () = loopI 0
            in
              Array.vector out
            end
      end

  fun basisProdStore (ctx : 'k RC.field_ctx, d : int, store : 'k storage, i : int, j : int) : 'k elt =
    case store of
      DenseStore tab => Vector.sub (Vector.sub (tab, i), j)
    | SparseStore byI =>
        let
          val r = #ring ctx
          val out = Array.array (d, #zero r)
          fun walk [] = ()
            | walk ((jj, k, c) :: rest) =
                if jj = j then
                  (Array.update (out, k, #add r (Array.sub (out, k), c)); walk rest)
                else if jj > j then ()
                else walk rest
          val () = walk (Vector.sub (byI, i))
        in
          Array.vector out
        end

  fun findOneStore (ctx : 'k RC.field_ctx, d : int, store : 'k storage) : 'k elt option =
    if d = 0 then SOME (Vector.fromList [])
    else
      let
        val r = #ring ctx
        val z = #zero r
        val o1 = #one r
        val solver = newLinSolver (ctx, d)
        fun addLeft j =
          if j >= d then true
          else
            let
              val rows = Vector.tabulate (d, fn i => basisProdStore (ctx, d, store, i, j))
              fun addK k =
                if k >= d then true
                else
                  let
                    val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (rows, i), k))
                    val rhs = if j = k then o1 else z
                  in
                    if solverAddEq (solver, eq, rhs) then addK (k + 1) else false
                  end
            in
              if addK 0 then addLeft (j + 1) else false
            end
        fun addRight j =
          if j >= d then true
          else
            let
              val rows = Vector.tabulate (d, fn i => basisProdStore (ctx, d, store, j, i))
              fun addK k =
                if k >= d then true
                else
                  let
                    val eq = Array.tabulate (d, fn i => Vector.sub (Vector.sub (rows, i), k))
                    val rhs = if j = k then o1 else z
                  in
                    if solverAddEq (solver, eq, rhs) then addK (k + 1) else false
                  end
            in
              if addK 0 then addRight (j + 1) else false
            end
      in
        if addLeft 0 andalso addRight 0 then SOME (solverParticular solver)
        else NONE
      end

  fun sortSparseEntries (xs : 'k sparse_entry list) : 'k sparse_entry list =
    let
      fun cmp ((i1, j1, k1, _), (i2, j2, k2, _)) =
        case Int.compare (i1, i2) of
          EQUAL =>
            (case Int.compare (j1, j2) of
               EQUAL => Int.compare (k1, k2)
             | o2 => o2)
        | o1 => o1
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

  fun combineSortedSparse (ctx : 'k RC.field_ctx, xs : 'k sparse_entry list) : 'k sparse_entry list =
    let
      val r = #ring ctx
      val addK = #add r
      val isZ = #isZero r
      fun go ([], acc) = List.rev acc
        | go ((i, j, k, c) :: rest, acc) =
            let
              fun gather (sumC, (i', j', k', c') :: t) =
                    if i' = i andalso j' = j andalso k' = k then
                      gather (addK (sumC, c'), t)
                    else (sumC, (i', j', k', c') :: t)
                | gather (sumC, []) = (sumC, [])
              val (tot, rem) = gather (c, rest)
            in
              if isZ tot then go (rem, acc)
              else go (rem, (i, j, k, tot) :: acc)
            end
    in
      go (xs, [])
    end

  (* ---- Construction and inspection ---- *)

  fun fromDense (bdg : budget) (ctx : 'k RC.field_ctx, table : 'k vector vector vector) : 'k t =
    let
      val d = Vector.length table
      val () = NcalgBudget.checkAlgDim (bdg, "StructConstAlg.fromDense", d)
      val () =
        Vector.app (fn row =>
          if Vector.length row <> d then
            E.raiseError (E.DimensionMismatch, "StructConstAlg.fromDense",
              "multiplication table row length mismatch")
          else
            Vector.app (fn cell =>
              if Vector.length cell <> d then
                E.raiseError (E.DimensionMismatch, "StructConstAlg.fromDense",
                  "multiplication table vector length mismatch")
              else ()) row) table
      val store = DenseStore table
    in
      {
        field = ctx,
        dim = d,
        store = store,
        oneOpt = findOneStore (ctx, d, store)
      }
    end

  fun fromSparse (bdg : budget) (ctx : 'k RC.field_ctx, d : int, entries : 'k sparse_entry list) : 'k t =
    let
      val () =
        if d < 0 then
          E.raiseError (E.Domain, "StructConstAlg.fromSparse", "dimension must be >= 0")
        else ()
      val () = NcalgBudget.checkAlgDim (bdg, "StructConstAlg.fromSparse", d)
      val () =
        List.app (fn (i, j, k, _) =>
          if i < 0 orelse i >= d orelse j < 0 orelse j >= d orelse k < 0 orelse k >= d then
            E.raiseError (E.Domain, "StructConstAlg.fromSparse",
              "sparse structure constant index out of range")
          else ()) entries
      val canonical = combineSortedSparse (ctx, sortSparseEntries entries)
      val buckets = Array.array (d, [])
      val () =
        List.app (fn (i, j, k, c) =>
          Array.update (buckets, i, (j, k, c) :: Array.sub (buckets, i))) canonical
      val byI = Vector.tabulate (d, fn i => List.rev (Array.sub (buckets, i)))
      val store = SparseStore byI
    in
      {
        field = ctx,
        dim = d,
        store = store,
        oneOpt = findOneStore (ctx, d, store)
      }
    end

  fun fromTabulate (bdg : budget)
        (ctx : 'k RC.field_ctx, d : int, mulBasis : int * int -> 'k vector) : 'k t =
    let
      val () =
        if d < 0 then
          E.raiseError (E.Domain, "StructConstAlg.fromTabulate", "dimension must be >= 0")
        else ()
      val () = NcalgBudget.checkAlgDim (bdg, "StructConstAlg.fromTabulate", d)
      val tab = Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j =>
          let val v = mulBasis (i, j) in
            if Vector.length v <> d then
              E.raiseError (E.DimensionMismatch, "StructConstAlg.fromTabulate",
                "mulBasis vector length mismatch")
            else v
          end))
      val store = DenseStore tab
    in
      {
        field = ctx,
        dim = d,
        store = store,
        oneOpt = findOneStore (ctx, d, store)
      }
    end

  fun fromGenAlg (alg : 'k GenAlg.t) : 'k t =
    {
      field = GenAlg.field alg,
      dim = GenAlg.dim alg,
      store = DenseStore (GenAlg.basisProducts alg),
      oneOpt = GenAlg.oneOpt alg
    }

  fun toDenseTable (alg : 'k t) : 'k vector vector vector =
    case #store alg of
      DenseStore tab => tab
    | SparseStore _ =>
        let
          val d = #dim alg
          val ctx = #field alg
        in
          Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j => basisProdStore (ctx, d, #store alg, i, j)))
        end

  fun toGenAlg (alg : 'k t) : 'k GenAlg.t =
    let
      val d = #dim alg
      val bdg : budget = {
        math = #math NcalgBudget.default,
        maxAlgDim = Int.max (d, #maxAlgDim NcalgBudget.default),
        maxGbDegree = #maxGbDegree NcalgBudget.default,
        maxGbPolys = #maxGbPolys NcalgBudget.default,
        maxGbOverlaps = #maxGbOverlaps NcalgBudget.default,
        maxResolutionDeg = #maxResolutionDeg NcalgBudget.default,
        maxCliffordDim = #maxCliffordDim NcalgBudget.default,
        maxGroupOrder = #maxGroupOrder NcalgBudget.default
      }
    in
      GenAlg.fromBasisProducts bdg (#field alg, toDenseTable alg)
    end

  fun field (alg : 'k t) : 'k RC.field_ctx = #field alg
  fun dim (alg : 'k t) : int = #dim alg

  fun repKind (alg : 'k t) : rep_kind =
    case #store alg of
      DenseStore _ => DenseTable
    | SparseStore _ => SparseTable

  fun toSparseEntries (alg : 'k t) : 'k sparse_entry list =
    let
      val d = #dim alg
      val isZ = #isZero (#ring (#field alg))
    in
      case #store alg of
        SparseStore byI =>
          let
            fun collectI (i, acc) =
              if i < 0 then acc
              else
                let
                  val row = Vector.sub (byI, i)
                  val acc' = List.foldr (fn ((j, k, c), a) => (i, j, k, c) :: a) acc row
                in
                  collectI (i - 1, acc')
                end
          in
            collectI (d - 1, [])
          end
      | DenseStore tab =>
          let
            fun collect (i, j, k, acc) =
              if i < 0 then acc
              else if j < 0 then collect (i - 1, d - 1, d - 1, acc)
              else if k < 0 then collect (i, j - 1, d - 1, acc)
              else
                let val c = Vector.sub (Vector.sub (Vector.sub (tab, i), j), k) in
                  if isZ c then collect (i, j, k - 1, acc)
                  else collect (i, j, k - 1, (i, j, k, c) :: acc)
                end
          in
            if d = 0 then [] else collect (d - 1, d - 1, d - 1, [])
          end
    end

  fun zero (alg : 'k t) : 'k elt = zeroVec (#field alg, #dim alg)
  fun oneOpt (alg : 'k t) : 'k elt option = #oneOpt alg

  fun basisElt (alg : 'k t, i : int) : 'k elt =
    if i < 0 orelse i >= #dim alg then
      E.raiseError (E.Domain, "StructConstAlg.basisElt", "basis index out of range")
    else
      unitVec (#field alg, #dim alg, i)

  (* ---- Arithmetic and regular polynomials ---- *)

  fun add (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("StructConstAlg.add", alg, x);
     checkElt ("StructConstAlg.add", alg, y);
     vecAdd (#field alg) (x, y))

  fun sub (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("StructConstAlg.sub", alg, x);
     checkElt ("StructConstAlg.sub", alg, y);
     vecSub (#field alg) (x, y))

  fun neg (alg : 'k t, x : 'k elt) : 'k elt =
    (checkElt ("StructConstAlg.neg", alg, x);
     vecNeg (#field alg) x)

  fun scale (alg : 'k t, c : 'k, x : 'k elt) : 'k elt =
    (checkElt ("StructConstAlg.scale", alg, x);
     vecScale (#field alg) (c, x))

  fun mul (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    (checkElt ("StructConstAlg.mul", alg, x);
     checkElt ("StructConstAlg.mul", alg, y);
     mulStore (#field alg, #dim alg, #store alg, x, y))

  fun isAssociative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val st = #store alg
      fun chk (i, j, k) =
        if i >= d then true
        else if j >= d then chk (i + 1, 0, 0)
        else if k >= d then chk (i, j + 1, 0)
        else
          let
            val eij = basisProdStore (ctx, d, st, i, j)
            val ejk = basisProdStore (ctx, d, st, j, k)
            val lhs = mulStore (ctx, d, st, eij, unitVec (ctx, d, k))
            val rhs = mulStore (ctx, d, st, unitVec (ctx, d, i), ejk)
          in
            if vecEqual ctx (lhs, rhs) then chk (i, j, k + 1)
            else false
          end
    in
      chk (0, 0, 0)
    end

  fun pow (alg : 'k t, x : 'k elt, n : int) : 'k elt =
    let
      val () = checkElt ("StructConstAlg.pow", alg, x)
    in
      if n < 0 then
        E.raiseError (E.Domain, "StructConstAlg.pow", "exponent must be >= 0")
      else if n = 0 then
        (case #oneOpt alg of
           SOME u => u
         | NONE => E.raiseError (E.Domain, "StructConstAlg.pow",
                     "zero power undefined in non-unital algebra"))
      else if n = 1 then x
      else if n > 16 andalso isAssociative alg then
        let
          fun go (base, k, accOpt) =
            if k = 0 then Option.valOf accOpt
            else
              let
                val acc' =
                  if k mod 2 = 1 then
                    (case accOpt of
                       NONE => SOME base
                     | SOME a => SOME (mul (alg, a, base)))
                  else accOpt
              in
                if k = 1 then Option.valOf acc'
                else go (mul (alg, base, base), k div 2, acc')
              end
        in
          go (x, n, NONE)
        end
      else
        (* Right-associated power x * (x * ... * x) *)
        let
          fun rightPow (k, acc) =
            if k <= 1 then acc
            else rightPow (k - 1, mul (alg, x, acc))
        in
          rightPow (n, x)
        end
    end

  fun leftMulMatrix (alg : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("StructConstAlg.leftMulMatrix", alg, x)
      val d = #dim alg
      val ctx = #field alg
      val st = #store alg
    in
      Vector.tabulate (d, fn j => mulStore (ctx, d, st, x, unitVec (ctx, d, j)))
    end

  fun rightMulMatrix (alg : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("StructConstAlg.rightMulMatrix", alg, x)
      val d = #dim alg
      val ctx = #field alg
      val st = #store alg
    in
      Vector.tabulate (d, fn i => mulStore (ctx, d, st, unitVec (ctx, d, i), x))
    end

  fun traceForm (alg : 'k t) : 'k MatCtx.mat =
    let
      val d = #dim alg
      val ctx = #field alg
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val rMats = Vector.tabulate (d, fn i => rightMulMatrix (alg, unitVec (ctx, d, i)))
      fun trProd (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k =
        let
          fun loopP (p, acc) =
            if p >= d then acc
            else
              let
                val rowA = Vector.sub (a, p)
                fun loopQ (q, acc2) =
                  if q >= d then acc2
                  else
                    let val apq = Vector.sub (rowA, q) in
                      if isZ apq then loopQ (q + 1, acc2)
                      else
                        let val bqp = Vector.sub (Vector.sub (b, q), p) in
                          if isZ bqp then loopQ (q + 1, acc2)
                          else loopQ (q + 1, addK (acc2, mulK (apq, bqp)))
                        end
                    end
              in
                loopP (p + 1, loopQ (0, acc))
              end
        in
          loopP (0, z)
        end
    in
      Vector.tabulate (d, fn i =>
        let val ri = Vector.sub (rMats, i) in
          Vector.tabulate (d, fn j => trProd (ri, Vector.sub (rMats, j)))
        end)
    end

  fun charPoly (alg : 'k t, x : 'k elt) : 'k PolyCtx.poly =
    let
      val () = checkElt ("StructConstAlg.charPoly", alg, x)
      val ctx = #field alg
    in
      if #dim alg = 0 then Vector.fromList [#one (#ring ctx)]
      else MatCtx.charPoly ctx (rightMulMatrix (alg, x))
    end

  fun minPoly (alg : 'k t, x : 'k elt) : 'k PolyCtx.poly =
    let
      val () = checkElt ("StructConstAlg.minPoly", alg, x)
      val ctx = #field alg
    in
      if #dim alg = 0 then Vector.fromList [#one (#ring ctx)]
      else MatCtx.minPoly ctx (rightMulMatrix (alg, x))
    end

  (* ---- Structural checks ---- *)

  fun isCommutative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val st = #store alg
      fun chk (i, j) =
        if i >= d then true
        else if j >= d then chk (i + 1, i + 2)
        else if vecEqual ctx (basisProdStore (ctx, d, st, i, j),
                              basisProdStore (ctx, d, st, j, i)) then
          chk (i, j + 1)
        else false
    in
      chk (0, 1)
    end

  fun isAnticommutative (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val st = #store alg
      fun chkDiag i =
        if i >= d then true
        else if vecIsZero ctx (basisProdStore (ctx, d, st, i, i)) then chkDiag (i + 1)
        else false
      fun chkOff (i, j) =
        if i >= d then true
        else if j >= d then chkOff (i + 1, i + 2)
        else if vecIsZero ctx (vecAdd ctx (basisProdStore (ctx, d, st, i, j),
                                           basisProdStore (ctx, d, st, j, i))) then
          chkOff (i, j + 1)
        else false
    in
      chkDiag 0 andalso chkOff (0, 1)
    end

  fun isLie (alg : 'k t) : bool = GenAlg.isLie (toGenAlg alg)
  fun isJordan (alg : 'k t) : bool = GenAlg.isJordan (toGenAlg alg)
  fun isAlternative (alg : 'k t) : bool = GenAlg.isAlternative (toGenAlg alg)
  fun isUnital (alg : 'k t) : bool = Option.isSome (#oneOpt alg)

  (* Albert-Schafer criterion: A is nilpotent iff V_{k+1} = A * V_k + V_k * A reaches 0 *)
  fun isNilpotent (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      val bs = Vector.tabulate (d, fn i => unitVec (ctx, d, i))
      fun step (curSp : 'k VS.t) : bool =
        let val curDim = VS.dimension curSp in
          if curDim = 0 then true
          else
            let
              val curB = VS.basis curSp
              fun collect (i, j, acc) =
                if i >= d then acc
                else if j >= curDim then collect (i + 1, 0, acc)
                else
                  let
                    val ei = Vector.sub (bs, i)
                    val vj = Vector.sub (curB, j)
                    val acc1 = mul (alg, ei, vj) :: acc
                    val acc2 = mul (alg, vj, ei) :: acc1
                  in
                    collect (i, j + 1, acc2)
                  end
              val nextSp = VS.fromGenerators (ctx, d, collect (0, 0, []))
            in
              if VS.dimension nextSp = curDim then false
              else step nextSp
            end
        end
    in
      step (VS.fullSpace (ctx, d))
    end

  fun isSolvable (alg : 'k t) : bool =
    let
      val d = #dim alg
      val ctx = #field alg
      fun step (curSp : 'k VS.t) : bool =
        let val curDim = VS.dimension curSp in
          if curDim = 0 then true
          else
            let
              val curB = VS.basis curSp
              fun collect (i, j, acc) =
                if i >= curDim then acc
                else if j >= curDim then collect (i + 1, 0, acc)
                else
                  collect (i, j + 1, mul (alg, Vector.sub (curB, i), Vector.sub (curB, j)) :: acc)
              val nextSp = VS.fromGenerators (ctx, d, collect (0, 0, []))
            in
              if VS.dimension nextSp = curDim then false
              else step nextSp
            end
        end
    in
      step (VS.fullSpace (ctx, d))
    end

  (* ---- Basis change, Peirce decomposition, direct-sum splitting, homomorphisms ---- *)

  fun changeBasis (alg : 'k t, basisMat : 'k MatCtx.mat) : 'k t =
    let
      val d = #dim alg
      val ctx = #field alg
      val rows = Vector.length basisMat
      val () =
        if rows <> d orelse Vector.exists (fn r => Vector.length r <> d) basisMat then
          E.raiseError (E.DimensionMismatch, "StructConstAlg.changeBasis",
            "basis matrix must be " ^ Int.toString d ^ "x" ^ Int.toString d)
        else ()
    in
      if d = 0 then alg
      else
        case MatCtx.invOpt ctx basisMat of
          NONE => E.raiseError (E.Singular, "StructConstAlg.changeBasis",
                    "basis matrix is singular")
        | SOME pInv =>
            let
              val newTab = Vector.tabulate (d, fn i =>
                let val fi = Vector.sub (basisMat, i) in
                  Vector.tabulate (d, fn j =>
                    vecMatMul ctx (mul (alg, fi, Vector.sub (basisMat, j)), pInv))
                end)
              val newOne = Option.map (fn u => vecMatMul ctx (u, pInv)) (#oneOpt alg)
            in
              {field = ctx, dim = d, store = DenseStore newTab, oneOpt = newOne}
            end
    end

  fun peirceDecomposition (alg : 'k t, e : 'k elt) : 'k peirce_decomp =
    let
      val () = checkElt ("StructConstAlg.peirceDecomposition", alg, e)
      val ctx = #field alg
      val d = #dim alg
      val () =
        if not (vecEqual ctx (mul (alg, e, e), e)) then
          E.raiseError (E.Domain, "StructConstAlg.peirceDecomposition",
            "element is not an idempotent (e * e <> e)")
        else ()
    in
      if d = 0 then
        let val zSp = VS.zeroSpace (ctx, 0) in
          {idempotent = e, a00 = zSp, a01 = zSp, a10 = zSp, a11 = zSp, isComplete = true}
        end
      else
        let
          val r = #ring ctx
          val lMat = leftMulMatrix (alg, e)
          val rMat = rightMulMatrix (alg, e)
          val idD = idMat (ctx, d)
          val lMinusI = MatCtx.subMat r (lMat, idD)
          val rMinusI = MatCtx.subMat r (rMat, idD)
          fun kerSpace m =
            let
              val km = MatCtx.ker ctx m
              val rows = Vector.foldr op:: [] km
            in
              VS.fromGenerators (ctx, d, rows)
            end
          val l0 = kerSpace lMat
          val l1 = kerSpace lMinusI
          val r0 = kerSpace rMat
          val r1 = kerSpace rMinusI
          val a00 = VS.meet (l0, r0)
          val a01 = VS.meet (l0, r1)
          val a10 = VS.meet (l1, r0)
          val a11 = VS.meet (l1, r1)
          val tot = VS.dimension a00 + VS.dimension a01 + VS.dimension a10 + VS.dimension a11
        in
          {
            idempotent = e,
            a00 = a00,
            a01 = a01,
            a10 = a10,
            a11 = a11,
            isComplete = (tot = d)
          }
        end
    end

  fun directSum (a1 : 'k t, a2 : 'k t) : 'k t =
    fromGenAlg (GenAlg.directSum (toGenAlg a1, toGenAlg a2))

  (* Split a commutative unital subalgebra of M_d(K) via minimal polynomials & factorPoly *)
  fun splitCommMatrices
      (ctx : 'k RC.field_ctx,
       factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list,
       d : int,
       initBasis : 'k MatCtx.mat list,
       initUnit : 'k MatCtx.mat) : 'k MatCtx.mat list =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val isZ = #isZero r
      val mulK = #mul r
      val eqK = #equal r

      fun flattenM (m : 'k MatCtx.mat) : 'k vector =
        Vector.tabulate (d * d, fn idx => Vector.sub (Vector.sub (m, idx div d), idx mod d))

      fun unflattenM (v : 'k vector) : 'k MatCtx.mat =
        Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => Vector.sub (v, i * d + j)))

      fun zeroM () = Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => z))
      fun isZeroM m = Vector.all (Vector.all isZ) m
      fun scaleM (c, m) = Vector.map (Vector.map (fn x => mulK (c, x))) m

      fun evalPolyM (p : 'k PolyCtx.poly, x : 'k MatCtx.mat, unitM : 'k MatCtx.mat) : 'k MatCtx.mat =
        let val deg = PolyCtx.degree p in
          if deg < 0 then zeroM ()
          else
            let
              val init = scaleM (Vector.sub (p, deg), unitM)
              fun horner (k, acc) =
                if k < 0 then acc
                else
                  let
                    val ax = MatCtx.mul r (acc, x)
                    val term = scaleM (Vector.sub (p, k), unitM)
                  in
                    horner (k - 1, MatCtx.add r (ax, term))
                  end
            in
              horner (deg - 1, init)
            end
        end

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

      fun trySplit (sp : 'k VS.t, basisVec : 'k MatCtx.mat vector,
                    eUnit : 'k MatCtx.mat, x : 'k MatCtx.mat)
          : ('k MatCtx.mat * 'k MatCtx.mat) option =
        let
          val sDim = VS.dimension sp
          val rMat = Vector.tabulate (sDim, fn i =>
            VS.coordinates (sp, flattenM (MatCtx.mul r (Vector.sub (basisVec, i), x))))
          val mu = MatCtx.minPoly ctx rMat
        in
          if PolyCtx.degree mu <= 1 then NONE
          else
            let
              val raw = factorPoly mu
              fun mergeFac ((p, e), acc) =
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
              val grouped = List.foldl mergeFac [] raw
            in
              case grouped of
                [] => NONE
              | [_] => NONE
              | (p1, e1) :: rest =>
                  let
                    val f1 = polyPow (p1, e1)
                    val f2 = List.foldl (fn ((pj, ej), acc) => PolyCtx.mul r (acc, polyPow (pj, ej)))
                               (Vector.fromList [o1]) rest
                    val {v, ...} = PolyCtx.gcdExt ctx (f1, f2)
                    val eA = evalPolyM (PolyCtx.mul r (v, f2), x, eUnit)
                    val eB = MatCtx.subMat r (eUnit, eA)
                  in
                    if isZeroM eA orelse isZeroM eB then NONE
                    else SOME (eA, eB)
                  end
            end
        end

      fun powM (x : 'k MatCtx.mat, e : IntInf.int, unitM : 'k MatCtx.mat) : 'k MatCtx.mat =
        let
          val zI = IntInf.fromInt 0
          val oI = IntInf.fromInt 1
          fun go (base, exp, acc) =
            if exp = zI then acc
            else
              let
                val acc' = if IntInf.andb (exp, oI) <> zI then MatCtx.mul r (acc, base) else acc
                val base' = MatCtx.mul r (base, base)
              in
                go (base', IntInf.~>> (exp, 0w1), acc')
              end
        in
          go (x, e, unitM)
        end

      fun splitSub (subBasis : 'k MatCtx.mat list, eUnit : 'k MatCtx.mat) : 'k MatCtx.mat list =
        let
          val sp = VS.fromGenerators (ctx, d * d, List.map flattenM subBasis)
          val sDim = VS.dimension sp
        in
          if sDim <= 1 then [eUnit]
          else
            let
              val bVec = Vector.tabulate (sDim, fn i => unflattenM (Vector.sub (VS.basis sp, i)))
              fun recurse (e1, e2) =
                let
                  val b1 = List.tabulate (sDim, fn i => MatCtx.mul r (Vector.sub (bVec, i), e1))
                  val b2 = List.tabulate (sDim, fn i => MatCtx.mul r (Vector.sub (bVec, i), e2))
                in
                  splitSub (b1, e1) @ splitSub (b2, e2)
                end
              fun tryBasis i =
                if i >= sDim then NONE
                else
                  case trySplit (sp, bVec, eUnit, Vector.sub (bVec, i)) of
                    SOME pair => SOME pair
                  | NONE => tryBasis (i + 1)
              fun tryComb (i, j, cInt) =
                if i >= sDim then NONE
                else if j >= sDim then tryComb (i + 1, i + 2, 1)
                else if cInt > sDim + 2 then tryComb (i, j + 1, 1)
                else
                  let val cv = #fromInt r (IntInf.fromInt cInt) in
                    if isZ cv then tryComb (i, j, cInt + 1)
                    else
                      let
                        val cand = MatCtx.add r (Vector.sub (bVec, i), scaleM (cv, Vector.sub (bVec, j)))
                      in
                        case trySplit (sp, bVec, eUnit, cand) of
                          SOME pair => SOME pair
                        | NONE => tryComb (i, j, cInt + 1)
                      end
                  end
              fun tryProd (i, j) =
                if i >= sDim then NONE
                else if j >= sDim then tryProd (i + 1, i + 1)
                else
                  case trySplit (sp, bVec, eUnit, MatCtx.mul r (Vector.sub (bVec, i), Vector.sub (bVec, j))) of
                    SOME pair => SOME pair
                  | NONE => tryProd (i, j + 1)
              fun tryFrobP () =
                let val p = #characteristic r in
                  if IntInf.<= (p, IntInf.fromInt 0) then NONE
                  else
                    let
                      val fMat = Vector.tabulate (sDim, fn i =>
                        let
                          val bi = Vector.sub (bVec, i)
                          val diff = MatCtx.subMat r (powM (bi, p, eUnit), bi)
                        in
                          VS.coordinates (sp, flattenM diff)
                        end)
                      val kMat = MatCtx.ker ctx fMat
                      val kDim = Vector.length kMat
                      fun go idx =
                        if idx >= kDim then NONE
                        else
                          let val cand = unflattenM (VS.fromCoordinates (sp, Vector.sub (kMat, idx))) in
                            case trySplit (sp, bVec, eUnit, cand) of
                              SOME pair => SOME pair
                            | NONE => go (idx + 1)
                          end
                    in
                      go 0
                    end
                end
            in
              case tryBasis 0 of
                SOME pair => recurse pair
              | NONE =>
                  (case tryFrobP () of
                     SOME pair => recurse pair
                   | NONE =>
                       (case tryComb (0, 1, 1) of
                          SOME pair => recurse pair
                        | NONE =>
                            (case tryProd (0, 0) of
                               SOME pair => recurse pair
                             | NONE => [eUnit])))
            end
        end
    in
      splitSub (initBasis, initUnit)
    end

  fun directSumDecomposition
      (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      (alg : 'k t) : {summands : 'k t list, basisMatrices : 'k MatCtx.mat list} =
    let
      val ctx = #field alg
      val d = #dim alg
      val r = #ring ctx
    in
      if d = 0 then {summands = [], basisMatrices = []}
      else
        let
          val gAlg = toGenAlg alg
          val zBasisMats =
            case #oneOpt alg of
              SOME _ =>
                let
                  val {basis = zMat, ...} = GenAlg.center gAlg
                in
                  List.tabulate (Vector.length zMat, fn i =>
                    rightMulMatrix (alg, Vector.sub (zMat, i)))
                end
            | NONE =>
                let
                  val centMats = GenAlg.centroid gAlg
                  val m = List.length centMats
                in
                  if m <= 1 then centMats
                  else
                    let
                      val cArr = Vector.fromList centMats
                      val solver = newLinSolver (ctx, m)
                      val z = #zero r
                      fun loopJ j =
                        if j >= m then ()
                        else
                          let
                            val cj = Vector.sub (cArr, j)
                            val comms = Vector.tabulate (m, fn i =>
                              let val ci = Vector.sub (cArr, i) in
                                MatCtx.subMat r (MatCtx.mul r (ci, cj), MatCtx.mul r (cj, ci))
                              end)
                            fun addEntry (p, q) =
                              if p >= d then ()
                              else if q >= d then addEntry (p + 1, 0)
                              else
                                let
                                  val eq = Array.tabulate (m, fn i =>
                                    Vector.sub (Vector.sub (Vector.sub (comms, i), p), q))
                                  val _ = solverAddEq (solver, eq, z)
                                in
                                  addEntry (p, q + 1)
                                end
                          in
                            addEntry (0, 0);
                            loopJ (j + 1)
                          end
                      val () = loopJ 0
                      val pivs = #pivots solver
                      (* Extract nullspace of commutative equations *)
                      val freeCols =
                        let
                          fun go (col, acc) =
                            if col < 0 then acc
                            else
                              case Array.sub (pivs, col) of
                                SOME _ => go (col - 1, acc)
                              | NONE => go (col - 1, col :: acc)
                        in
                          go (m - 1, [])
                        end
                      val zeroM = Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => z))
                      fun scaleM (c, mat) = Vector.map (Vector.map (fn x => #mul r (c, x))) mat
                      fun backSolveFree f =
                        let
                          val sol = Array.array (m, z)
                          val () = Array.update (sol, f, #one r)
                          fun back col =
                            if col < 0 then ()
                            else
                              (case Array.sub (pivs, col) of
                                 NONE => ()
                               | SOME (row, _) =>
                                   let
                                     fun subLoop (q, acc) =
                                       if q >= m then acc
                                       else
                                         let val rq = Vector.sub (row, q) in
                                           if #isZero r rq then subLoop (q + 1, acc)
                                           else subLoop (q + 1, #sub r (acc, #mul r (rq, Array.sub (sol, q))))
                                         end
                                   in
                                     Array.update (sol, col, subLoop (col + 1, z))
                                   end;
                               back (col - 1))
                          val () = back (m - 1)
                          fun combine (i, acc) =
                            if i >= m then acc
                            else
                              let val si = Array.sub (sol, i) in
                                if #isZero r si then combine (i + 1, acc)
                                else combine (i + 1, MatCtx.add r (acc, scaleM (si, Vector.sub (cArr, i))))
                              end
                        in
                          combine (0, zeroM)
                        end
                    in
                      List.map backSolveFree freeCols
                    end
                end
          val idD = idMat (ctx, d)
          val idemps =
            if List.null zBasisMats then [idD]
            else splitCommMatrices (ctx, factorPoly, d, zBasisMats, idD)
          fun buildSummand (pMat : 'k MatCtx.mat) : ('k t * 'k MatCtx.mat) option =
            let
              val rows = Vector.foldr op:: [] pMat
              val sp = VS.fromGenerators (ctx, d, rows)
              val k = VS.dimension sp
            in
              if k = 0 then NONE
              else
                let
                  val bVecs = VS.basis sp
                  val bMat = VS.basisMatrix sp
                  val subTab = Vector.tabulate (k, fn i =>
                    let val bi = Vector.sub (bVecs, i) in
                      Vector.tabulate (k, fn j =>
                        VS.coordinates (sp, mul (alg, bi, Vector.sub (bVecs, j))))
                    end)
                  val st = DenseStore subTab
                  val subAlg = {
                    field = ctx,
                    dim = k,
                    store = st,
                    oneOpt = findOneStore (ctx, k, st)
                  }
                in
                  SOME (subAlg, bMat)
                end
            end
          val pairs = List.mapPartial buildSummand idemps
        in
          {summands = List.map #1 pairs, basisMatrices = List.map #2 pairs}
        end
    end

  fun isAlgebraHom (src : 'k t, dst : 'k t, mat : 'k MatCtx.mat) : bool =
    let
      val () = checkSameField ("StructConstAlg.isAlgebraHom", #field src, #field dst)
      val ctx = #field src
      val d1 = #dim src
      val d2 = #dim dst
    in
      if Vector.length mat <> d1 orelse
         Vector.exists (fn row => Vector.length row <> d2) mat then
        false
      else
        let
          val st1 = #store src
          fun chk (i, j) =
            if i >= d1 then true
            else if j >= d1 then chk (i + 1, 0)
            else
              let
                val lhs = vecMatMul ctx (basisProdStore (ctx, d1, st1, i, j), mat)
                val rhs = mul (dst, Vector.sub (mat, i), Vector.sub (mat, j))
              in
                if vecEqual ctx (lhs, rhs) then chk (i, j + 1)
                else false
              end
        in
          chk (0, 0)
        end
    end

  fun homFromImages (src : 'k t, dst : 'k t, images : 'k elt list) : ('k elt, 'k elt) MathMap.hom =
    let
      val () = checkSameField ("StructConstAlg.homFromImages", #field src, #field dst)
      val ctx = #field src
      val d1 = #dim src
      val d2 = #dim dst
      val () =
        if List.length images <> d1 then
          E.raiseError (E.DimensionMismatch, "StructConstAlg.homFromImages",
            "number of images does not match source algebra dimension")
        else ()
      val () =
        List.app (fn img =>
          if Vector.length img <> d2 then
            E.raiseError (E.DimensionMismatch, "StructConstAlg.homFromImages",
              "image vector length does not match codomain algebra dimension")
          else ()) images
      val mat = Vector.fromList images
      val () =
        if not (isAlgebraHom (src, dst, mat)) then
          E.raiseError (E.Domain, "StructConstAlg.homFromImages",
            "images do not define an algebra homomorphism")
        else ()
      val (kerGens, imgGens, isInj, isSurj) =
        if d1 = 0 then ([], [], true, d2 = 0)
        else if d2 = 0 then
          (List.tabulate (d1, fn i => unitVec (ctx, d1, i)), [], false, true)
        else
          let
            val kMat = MatCtx.ker ctx mat
            val iMat = MatCtx.image ctx mat
            val kDim = Vector.length kMat
            val iDim = Vector.length iMat
          in
            (Vector.foldr op:: [] kMat,
             Vector.foldr op:: [] iMat,
             kDim = 0,
             iDim = d2)
          end
      val preOpt =
        SOME (fn y =>
          if Vector.length y <> d2 then NONE
          else if d1 = 0 then
            if vecIsZero ctx y then SOME (Vector.fromList []) else NONE
          else if d2 = 0 then
            SOME (zeroVec (ctx, d1))
          else
            case MatCtx.inverseImage ctx (mat, Vector.fromList [y]) of
              NONE => NONE
            | SOME sol => SOME (Vector.sub (sol, 0)))
      val m = MathMap.totalMap {
        domainName = "StructConstAlg(dim=" ^ Int.toString d1 ^ ")",
        codomainName = "StructConstAlg(dim=" ^ Int.toString d2 ^ ")",
        apply = fn x =>
          (checkElt ("StructConstAlg.homFromImages.apply", src, x);
           if d1 = 0 then zeroVec (ctx, d2) else vecMatMul ctx (x, mat)),
        preimageOpt = preOpt
      }
    in
      MathMap.makeHom {
        kind = MathMap.AlgebraHom,
        map = m,
        isInjectiveOpt = SOME isInj,
        isSurjectiveOpt = SOME isSurj,
        kernelGensOpt = SOME kerGens,
        imageGensOpt = SOME imgGens
      }
    end

  fun algebraCtx (alg : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    GenAlg.algebraCtx (toGenAlg alg)
end
