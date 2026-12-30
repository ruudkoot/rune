(* Lie algebras (`H110`) over arbitrary runtime fields `'k RingCtx.field_ctx`:
   structure-constant, matrix, classical, Chevalley, Cartan-type modular
   (`W`, `S`, `H`, `K`), and degree-bounded Hall/Shirshov finitely presented
   Lie algebras.

   Implements: LIE_ALG where type root_datum = RootDatum.t and type 'k gen_alg = 'k GenAlg.t *)
structure LieAlg :>
  LIE_ALG
    where type root_datum = RootDatum.t
    and type 'k gen_alg = 'k GenAlg.t =
struct
  structure RC = RingCtx
  structure E = MathError
  structure VS = VecSpace
  structure MM = MathMap

  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  type root_datum = RootDatum.t
  type 'k gen_alg = 'k GenAlg.t

  datatype cartan_type_kind =
      WittW
    | SpecialS
    | HamiltonianH
    | ContactK

  type 'k elt = 'k vector

  (* Sparse row representation: for each i, list of (j, [(k, c_ij^k)]) with nonzero entries. *)
  type 'k t = {
    field : 'k RC.field_ctx,
    dim : int,
    table : 'k vector vector vector,
    sparse : (int * (int * 'k) list) list vector,
    rootDatumOpt : RootDatum.t option
  }

  type 'k subalg_result = {
    subalg : 'k t,
    basis : 'k MatCtx.mat,
    inclusion : ('k elt, 'k elt) MM.hom
  }

  type 'k ideal = {
    alg : 'k t,
    space : 'k VS.t
  }

  type 'k quotient_result = {
    quot : 'k t,
    projection : ('k elt, 'k elt) MM.hom,
    lift : 'k elt -> 'k elt
  }

  datatype hall_tree =
      Gen of int
    | Bracket of hall_tree * hall_tree

  type 'k fp_lie_elt = ('k * hall_tree) list

  type 'k fp_lie = {
    field : 'k RC.field_ctx,
    vars : string vector,
    rels : 'k fp_lie_elt list
  }

  type 'k fp_truncation = {
    maxDegree : int,
    basis : hall_tree vector,
    gradedDims : int vector,
    lieAlgOpt : 'k t option
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  (* ---- Field, vector, and incremental linear-solver utilities ---- *)

  fun checkSameField (oper : string, c1 : 'k RC.field_ctx, c2 : 'k RC.field_ctx) : unit =
    let
      val r1 = #ring c1
      val r2 = #ring c2
    in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, oper,
          "Lie algebras over incompatible fields " ^ #name r1 ^ " and " ^ #name r2)
      else ()
    end

  fun checkSameAlg (oper : string, l1 : 'k t, l2 : 'k t) : unit =
    let
      val () = checkSameField (oper, #field l1, #field l2)
      val d1 = #dim l1
      val d2 = #dim l2
    in
      if d1 <> d2 then
        E.raiseError (E.RingMismatch, oper,
          "ideals belong to Lie algebras of different dimensions")
      else
        let
          val eqK = #equal (#ring (#field l1))
          val t1 = #table l1
          val t2 = #table l2
          fun chk (i, j, k) =
            if i >= d1 then true
            else if j >= d1 then chk (i + 1, 0, 0)
            else if k >= d1 then chk (i, j + 1, 0)
            else
              let
                val v1 = Vector.sub (Vector.sub (Vector.sub (t1, i), j), k)
                val v2 = Vector.sub (Vector.sub (Vector.sub (t2, i), j), k)
              in
                if eqK (v1, v2) then chk (i, j, k + 1) else false
              end
        in
          if chk (0, 0, 0) then ()
          else E.raiseError (E.RingMismatch, oper,
            "ideals belong to different Lie algebras")
        end
    end

  fun checkElt (oper : string, l : 'k t, x : 'k elt) : unit =
    if Vector.length x <> #dim l then
      E.raiseError (E.DimensionMismatch, oper,
        "element length " ^ Int.toString (Vector.length x) ^
        " does not match Lie algebra dimension " ^ Int.toString (#dim l))
    else ()

  fun zeroVec (ctx : 'k RC.field_ctx, n : int) : 'k vector =
    let val z = #zero (#ring ctx) in
      Vector.tabulate (n, fn _ => z)
    end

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

  fun vecToSparse (ctx : 'k RC.field_ctx, v : 'k vector) : (int * 'k) list =
    let
      val isZ = #isZero (#ring ctx)
      val n = Vector.length v
      fun lp (i, acc) =
        if i < 0 then acc
        else
          let val c = Vector.sub (v, i) in
            if isZ c then lp (i - 1, acc)
            else lp (i - 1, (i, c) :: acc)
          end
    in
      lp (n - 1, [])
    end

  fun buildSparseTable (ctx : 'k RC.field_ctx, table : 'k vector vector vector)
      : (int * (int * 'k) list) list vector =
    let
      val d = Vector.length table
    in
      Vector.tabulate (d, fn i =>
        let
          val row = Vector.sub (table, i)
          fun lp (j, acc) =
            if j < 0 then acc
            else
              let val sp = vecToSparse (ctx, Vector.sub (row, j)) in
                if List.null sp then lp (j - 1, acc)
                else lp (j - 1, (j, sp) :: acc)
              end
        in
          lp (d - 1, [])
        end)
    end

  (* Build shared-zero dense table and sparse table from a sparse bracket generator. *)
  fun buildFromSparse (ctx : 'k RC.field_ctx, d : int,
                       gen : int * int -> (int * 'k) list,
                       rdOpt : RootDatum.t option) : 'k t =
    let
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val isZ = #isZero r
      val zVec = zeroVec (ctx, d)
      val sparseArr = Array.array (d, [])
      val denseTable =
        Vector.tabulate (d, fn i =>
          let
            val rowSparse = Array.array (1, [])
            val rowVec =
              Vector.tabulate (d, fn j =>
                let
                  val raw = gen (i, j)
                in
                  if List.null raw then zVec
                  else
                    let
                      val acc = Array.array (d, z)
                      val () =
                        List.app (fn (k, c) =>
                          if not (isZ c) then
                            Array.update (acc, k, addK (Array.sub (acc, k), c))
                          else ()) raw
                      fun collect (k, sp) =
                        if k < 0 then sp
                        else
                          let val v = Array.sub (acc, k) in
                            if isZ v then collect (k - 1, sp)
                            else collect (k - 1, (k, v) :: sp)
                          end
                      val sp = collect (d - 1, [])
                    in
                      if List.null sp then zVec
                      else (
                        Array.update (rowSparse, 0, (j, sp) :: Array.sub (rowSparse, 0));
                        Array.vector acc
                      )
                    end
                end)
            val () = Array.update (sparseArr, i, List.rev (Array.sub (rowSparse, 0)))
          in
            rowVec
          end)
    in
      {
        field = ctx,
        dim = d,
        table = denseTable,
        sparse = Array.vector sparseArr,
        rootDatumOpt = rdOpt
      }
    end

  (* ---- Incremental Gaussian elimination solver (O(n^2) memory) ---- *)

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
                    val normRow =
                      Vector.tabulate (n, fn j =>
                        if j < col then #zero r
                        else if j = col then #one r
                        else mulK (invC, Array.sub (rowArr, j)))
                    val normRhs = mulK (invC, curRhs)
                    val () = Array.update (pivs, col, SOME (normRow, normRhs))
                  in
                    true
                  end
          end
    in
      reduce (0, rhsVal)
    end

  fun solverNullspace (s : 'k lin_solver) : 'k vector list =
    let
      val ctx = #ctx s
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val subK = #sub r
      val mulK = #mul r
      val isZ = #isZero r
      val n = #numVars s
      val pivs = #pivots s

      fun freeCols (j, acc) =
        if j < 0 then acc
        else
          case Array.sub (pivs, j) of
            NONE => freeCols (j - 1, j :: acc)
          | SOME _ => freeCols (j - 1, acc)

      fun mkVec (fCol : int) : 'k vector =
        let
          val v = Array.array (n, z)
          val () = Array.update (v, fCol, o1)
          fun backSub col =
            if col < 0 then ()
            else
              (case Array.sub (pivs, col) of
                 NONE => ()
               | SOME (pRow, _) =>
                   let
                     fun sumJ (j, acc) =
                       if j >= n then acc
                       else
                         let
                           val pj = Vector.sub (pRow, j)
                           val vj = Array.sub (v, j)
                         in
                           if isZ pj orelse isZ vj then sumJ (j + 1, acc)
                           else sumJ (j + 1, subK (acc, mulK (pj, vj)))
                         end
                   in
                     Array.update (v, col, sumJ (col + 1, z))
                   end;
               backSub (col - 1))
          val () = backSub (n - 1)
        in
          Array.vector v
        end
    in
      List.map mkVec (freeCols (n - 1, []))
    end

  (* Incremental subspace span tracker for spinning subalgebras/ideals without quadratic rebuilds. *)
  type 'k span_tracker = {
    ctx : 'k RC.field_ctx,
    deg : int,
    pivots : 'k vector option Array.array,
    basis : 'k vector list Array.array,
    count : int Array.array
  }

  fun newSpanTracker (ctx : 'k RC.field_ctx, deg : int) : 'k span_tracker =
    {
      ctx = ctx,
      deg = deg,
      pivots = Array.array (deg, NONE),
      basis = Array.array (1, []),
      count = Array.array (1, 0)
    }

  (* Attempts to add vector `v` to span. Returns `true` if `v` expanded the span. *)
  fun spanTryAdd (tr : 'k span_tracker, v : 'k vector) : bool =
    let
      val ctx = #ctx tr
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val n = #deg tr
      val pivs = #pivots tr
      val work = Array.tabulate (n, fn j => Vector.sub (v, j))

      fun reduce col =
        if col >= n then false
        else
          let val c = Array.sub (work, col) in
            if isZ c then reduce (col + 1)
            else
              case Array.sub (pivs, col) of
                SOME pRow =>
                  let
                    fun elim j =
                      if j >= n then ()
                      else
                        let val pj = Vector.sub (pRow, j) in
                          if not (isZ pj) then
                            Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                          else ();
                          elim (j + 1)
                        end
                    val () = elim col
                  in
                    reduce (col + 1)
                  end
              | NONE =>
                  let
                    val invC = invK c
                    val normRow =
                      Vector.tabulate (n, fn j =>
                        if j < col then #zero r
                        else if j = col then #one r
                        else mulK (invC, Array.sub (work, j)))
                    val () = Array.update (pivs, col, SOME normRow)
                    val () = Array.update (#basis tr, 0, v :: Array.sub (#basis tr, 0))
                    val () = Array.update (#count tr, 0, Array.sub (#count tr, 0) + 1)
                  in
                    true
                  end
          end
    in
      reduce 0
    end

  (* ---- Lie bracket, skew-symmetry, and Jacobi verification ---- *)

  fun bracketSparse (ctx : 'k RC.field_ctx, d : int,
                     sparse : (int * (int * 'k) list) list vector,
                     x : 'k elt, y : 'k elt) : 'k elt =
    let
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val out = Array.array (d, z)
      fun loopI i =
        if i >= d then ()
        else
          let val xi = Vector.sub (x, i) in
            if isZ xi then loopI (i + 1)
            else (
              List.app (fn (j, terms) =>
                let val yj = Vector.sub (y, j) in
                  if isZ yj then ()
                  else
                    let val xy = mulK (xi, yj) in
                      List.app (fn (k, c) =>
                        Array.update (out, k, addK (Array.sub (out, k), mulK (xy, c)))) terms
                    end
                end) (Vector.sub (sparse, i));
              loopI (i + 1)
            )
          end
      val () = loopI 0
    in
      Array.vector out
    end

  fun bracket (l : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val () = checkElt ("LieAlg.bracket", l, x)
      val () = checkElt ("LieAlg.bracket", l, y)
    in
      bracketSparse (#field l, #dim l, #sparse l, x, y)
    end

  fun validateTable (oper : string, bdg : budget,
                     ctx : 'k RC.field_ctx,
                     table : 'k vector vector vector) : (int * (int * 'k) list) list vector =
    let
      val d = Vector.length table
      val () = LieBudget.checkLieDim (bdg, oper, d)
      val r = #ring ctx
      val isZ = #isZero r
      val addK = #add r
      val mulK = #mul r
      val z = #zero r

      (* 1. Verify rectangular d x d x d *)
      fun chkShape i =
        if i >= d then ()
        else
          let val row = Vector.sub (table, i) in
            if Vector.length row <> d then
              E.raiseError (E.DimensionMismatch, oper, "structure constant table is not square")
            else
              let
                fun chkCol j =
                  if j >= d then ()
                  else if Vector.length (Vector.sub (row, j)) <> d then
                    E.raiseError (E.DimensionMismatch, oper,
                      "structure constant entry vector has wrong length")
                  else chkCol (j + 1)
              in
                chkCol 0;
                chkShape (i + 1)
              end
          end
      val () = chkShape 0

      (* 2. Verify skew-symmetry: [e_i, e_i] = 0 and [e_i, e_j] + [e_j, e_i] = 0 *)
      fun chkSkew i =
        if i >= d then ()
        else
          let
            val diag = Vector.sub (Vector.sub (table, i), i)
            val () =
              if not (vecIsZero ctx diag) then
                E.raiseError (E.Domain, oper,
                  "structure constant table violates alternating law [e_i, e_i] = 0")
              else ()
            fun chkPair j =
              if j >= d then ()
              else
                let
                  val vij = Vector.sub (Vector.sub (table, i), j)
                  val vji = Vector.sub (Vector.sub (table, j), i)
                  fun chkK k =
                    if k >= d then ()
                    else if isZ (addK (Vector.sub (vij, k), Vector.sub (vji, k))) then
                      chkK (k + 1)
                    else
                      E.raiseError (E.Domain, oper,
                        "structure constant table violates skew-symmetry [e_i, e_j] = -[e_j, e_i]")
                in
                  chkK 0;
                  chkPair (j + 1)
                end
          in
            chkPair (i + 1);
            chkSkew (i + 1)
          end
      val () = chkSkew 0

      val sparse = buildSparseTable (ctx, table)

      (* 3. Verify Jacobi identity on all 0 <= i < j < k < d using sparse lookups *)
      val jacAcc = Array.array (d, z)
      fun addBracketBasis (spVec : (int * 'k) list, m : int) : unit =
        List.app (fn (u, c) =>
          let
            val vum = Vector.sub (Vector.sub (table, u), m)
            fun addKLoop t =
              if t >= d then ()
              else
                let val vt = Vector.sub (vum, t) in
                  if not (isZ vt) then
                    Array.update (jacAcc, t, addK (Array.sub (jacAcc, t), mulK (c, vt)))
                  else ();
                  addKLoop (t + 1)
                end
          in
            if not (vecIsZero ctx vum) then addKLoop 0 else ()
          end) spVec

      (* Precompute sparse vectors per pair (i, j) for fast Jacobi check *)
      val spPair =
        Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j => vecToSparse (ctx, Vector.sub (Vector.sub (table, i), j))))

      fun chkJacobi (i, j, k) =
        if i >= d then ()
        else if j >= d then chkJacobi (i + 1, i + 2, i + 3)
        else if k >= d then chkJacobi (i, j + 1, j + 2)
        else
          let
            val sij = Vector.sub (Vector.sub (spPair, i), j)
            val sjk = Vector.sub (Vector.sub (spPair, j), k)
            val ski = Vector.sub (Vector.sub (spPair, k), i)
          in
            if List.null sij andalso List.null sjk andalso List.null ski then
              chkJacobi (i, j, k + 1)
            else
              let
                fun clear t = if t >= d then () else (Array.update (jacAcc, t, z); clear (t + 1))
                val () = clear 0
                val () = addBracketBasis (sij, k)
                val () = addBracketBasis (sjk, i)
                val () = addBracketBasis (ski, j)
                fun checkZero t =
                  if t >= d then true
                  else if isZ (Array.sub (jacAcc, t)) then checkZero (t + 1)
                  else false
              in
                if checkZero 0 then chkJacobi (i, j, k + 1)
                else E.raiseError (E.Domain, oper,
                  "structure constant table violates the Jacobi identity")
              end
          end
      val () = chkJacobi (0, 1, 2)
    in
      sparse
    end

  (* ---- Constructors ---- *)

  fun fromStructureConstants (bdg : budget)
      (ctx : 'k RC.field_ctx, table : 'k vector vector vector) : 'k t =
    let
      val sparse = validateTable ("LieAlg.fromStructureConstants", bdg, ctx, table)
    in
      {
        field = ctx,
        dim = Vector.length table,
        table = table,
        sparse = sparse,
        rootDatumOpt = NONE
      }
    end

  fun fromBasisBracket (bdg : budget)
      (ctx : 'k RC.field_ctx, d : int, bracketFn : int * int -> 'k vector) : 'k t =
    if d < 0 then
      E.raiseError (E.Domain, "LieAlg.fromBasisBracket", "Lie algebra dimension must be non-negative")
    else
      let
        val () = LieBudget.checkLieDim (bdg, "LieAlg.fromBasisBracket", d)
        val table =
          Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j => bracketFn (i, j)))
        val sparse = validateTable ("LieAlg.fromBasisBracket", bdg, ctx, table)
      in
        {
          field = ctx,
          dim = d,
          table = table,
          sparse = sparse,
          rootDatumOpt = NONE
        }
      end

  fun matFlatten (deg : int, m : 'k MatCtx.mat) : 'k vector =
    Vector.tabulate (deg * deg, fn idx =>
      Vector.sub (Vector.sub (m, idx div deg), idx mod deg))

  fun matUnflatten (deg : int, v : 'k vector) : 'k MatCtx.mat =
    Vector.tabulate (deg, fn i =>
      Vector.tabulate (deg, fn j => Vector.sub (v, i * deg + j)))

  fun matCommutator (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val r = #ring ctx in
      MatCtx.subMat r (MatCtx.mul r (a, b), MatCtx.mul r (b, a))
    end

  fun fromMatrixGenerators (bdg : budget)
      (ctx : 'k RC.field_ctx, deg : int, mats : 'k MatCtx.mat list) : 'k t =
    if deg < 0 then
      E.raiseError (E.Domain, "LieAlg.fromMatrixGenerators", "matrix degree must be non-negative")
    else if deg = 0 then
      {
        field = ctx,
        dim = 0,
        table = Vector.fromList [],
        sparse = Vector.fromList [],
        rootDatumOpt = NONE
      }
    else
      let
        val () =
          List.app (fn m =>
            if Vector.length m <> deg orelse
               Vector.exists (fn row => Vector.length row <> deg) m then
              E.raiseError (E.DimensionMismatch, "LieAlg.fromMatrixGenerators",
                "generator matrix must be square of size deg x deg")
            else ()) mats
        val deg2 = deg * deg
        val tracker = newSpanTracker (ctx, deg2)
        fun seed ([], q) = List.rev q
          | seed (m :: rest, q) =
              let val fv = matFlatten (deg, m) in
                if spanTryAdd (tracker, fv) then (
                  LieBudget.checkLieDim (bdg, "LieAlg.fromMatrixGenerators", Array.sub (#count tracker, 0));
                  seed (rest, m :: q)
                ) else seed (rest, q)
              end
        val initQueue = seed (mats, [])
        fun spin ([], basisMats) = List.rev basisMats
          | spin (m :: q, basisMats) =
              let
                val curBasis = m :: basisMats
                fun tryAll ([], newQ) = (newQ, curBasis)
                  | tryAll (b :: bs, newQ) =
                      let
                        val comm = matCommutator (ctx, m, b)
                        val fv = matFlatten (deg, comm)
                      in
                        if spanTryAdd (tracker, fv) then (
                          LieBudget.checkLieDim (bdg, "LieAlg.fromMatrixGenerators",
                            Array.sub (#count tracker, 0));
                          tryAll (bs, comm :: newQ)
                        ) else tryAll (bs, newQ)
                      end
                val (added, curBasis') = tryAll (curBasis, [])
              in
                spin (q @ List.rev added, curBasis')
              end
        val basisMats = spin (initQueue, [])
        val d = List.length basisMats
        val flatBasis = List.map (fn m => matFlatten (deg, m)) basisMats
        val space = VS.fromGenerators (ctx, deg2, flatBasis)
        val echelonVecs = VS.basis space
        val canonicalMats = Vector.map (fn v => matUnflatten (deg, v)) echelonVecs
        val () = LieBudget.checkLieDim (bdg, "LieAlg.fromMatrixGenerators", d)
        val table =
          Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j =>
              if i = j then zeroVec (ctx, d)
              else
                let
                  val comm = matCommutator (ctx, Vector.sub (canonicalMats, i),
                                                 Vector.sub (canonicalMats, j))
                in
                  VS.coordinates (space, matFlatten (deg, comm))
                end))
      in
        {
          field = ctx,
          dim = d,
          table = table,
          sparse = buildSparseTable (ctx, table),
          rootDatumOpt = NONE
        }
      end

  fun gl (bdg : budget) (ctx : 'k RC.field_ctx, n : int) : 'k t =
    if n <= 0 then
      E.raiseError (E.Domain, "LieAlg.gl", "degree n must be positive")
    else
      let
        val d = n * n
        val () = LieBudget.checkLieDim (bdg, "LieAlg.gl", d)
        val r = #ring ctx
        val o1 = #one r
        val m1 = #neg r o1
        fun gen (a, b) =
          if a = b then []
          else
            let
              val r1 = a div n
              val c1 = a mod n
              val r2 = b div n
              val c2 = b mod n
              val t1 = if c1 = r2 then [(r1 * n + c2, o1)] else []
              val t2 = if c2 = r1 then [(r2 * n + c1, m1)] else []
            in
              t1 @ t2
            end
      in
        buildFromSparse (ctx, d, gen, NONE)
      end

  fun sl (bdg : budget) (ctx : 'k RC.field_ctx, n : int) : 'k t =
    if n <= 0 then
      E.raiseError (E.Domain, "LieAlg.sl", "degree n must be positive")
    else
      let
        val d = n * n - 1
        val () = LieBudget.checkLieDim (bdg, "LieAlg.sl", d)
        val r = #ring ctx
        val o1 = #one r
        val m1 = #neg r o1
        val z = #zero r
        (* Basis:
           0 .. n*(n-1)-1: off-diagonal E_{i,j} (i <> j) in row-major order
           n*(n-1) .. n^2-2: diagonal H_k = E_{k,k} - E_{k+1,k+1} for k = 0..n-2 *)
        val numOff = n * (n - 1)
        val offPairs =
          let
            fun collect (i, j, acc) =
              if i >= n then Vector.fromList (List.rev acc)
              else if j >= n then collect (i + 1, 0, acc)
              else if i = j then collect (i, j + 1, acc)
              else collect (i, j + 1, (i, j) :: acc)
          in
            collect (0, 0, [])
          end
        fun offIdx (i, j) = i * (n - 1) + (if j < i then j else j - 1)
        fun diagDiffTerms (i, j) =
          if i = j then []
          else if i < j then
            List.tabulate (j - i, fn t => (numOff + i + t, o1))
          else
            List.tabulate (i - j, fn t => (numOff + j + t, m1))
        fun hAction (k, i, j) =
          let
            val c1 = if i = k then 1 else if i = k + 1 then ~1 else 0
            val c2 = if j = k then 1 else if j = k + 1 then ~1 else 0
            val diff = c1 - c2
          in
            if diff = 0 then z else #fromInt r (IntInf.fromInt diff)
          end
        fun gen (a, b) =
          if a = b then []
          else if a < numOff andalso b < numOff then
            let
              val (r1, c1) = Vector.sub (offPairs, a)
              val (r2, c2) = Vector.sub (offPairs, b)
            in
              if c1 = r2 andalso c2 = r1 then
                diagDiffTerms (r1, r2)
              else
                let
                  val t1 = if c1 = r2 then [(offIdx (r1, c2), o1)] else []
                  val t2 = if c2 = r1 then [(offIdx (r2, c1), m1)] else []
                in
                  t1 @ t2
                end
            end
          else if a >= numOff andalso b >= numOff then
            []
          else if a >= numOff then
            let
              val k = a - numOff
              val (i, j) = Vector.sub (offPairs, b)
              val coeff = hAction (k, i, j)
            in
              if #isZero r coeff then [] else [(b, coeff)]
            end
          else
            let
              val k = b - numOff
              val (i, j) = Vector.sub (offPairs, a)
              val coeff = #neg r (hAction (k, i, j))
            in
              if #isZero r coeff then [] else [(a, coeff)]
            end
      in
        buildFromSparse (ctx, d, gen, NONE)
      end

  (* Split orthogonal Lie algebra so_n(K) preserving the split anti-diagonal form J_{i, n-1-i} = 1.
     Basis: B_{i,j} = E_{i,j} - E_{n-1-j, n-1-i} for all 0 <= i, j < n with i + j < n - 1.
     Diagonal Cartan elements B_{i,i} = E_{i,i} - E_{n-1-i, n-1-i} are split over every field! *)
  fun so (bdg : budget) (ctx : 'k RC.field_ctx, n : int) : 'k t =
    if n <= 0 then
      E.raiseError (E.Domain, "LieAlg.so", "degree n must be positive")
    else
      let
        val d = (n * (n - 1)) div 2
        val () = LieBudget.checkLieDim (bdg, "LieAlg.so", d)
        val r = #ring ctx
        val o1 = #one r
        val m1 = #neg r o1
        val pairs =
          let
            fun collect (i, j, acc) =
              if i >= n then Vector.fromList (List.rev acc)
              else if j >= n then collect (i + 1, 0, acc)
              else if i + j < n - 1 then collect (i, j + 1, (i, j) :: acc)
              else collect (i, j + 1, acc)
          in
            collect (0, 0, [])
          end
        val idxMap = Array.array (n * n, ~1)
        val () =
          Vector.appi (fn (k, (i, j)) => Array.update (idxMap, i * n + j, k)) pairs
        fun emitEntry (row, col, coeff) =
          if row + col = n - 1 then []
          else if row + col < n - 1 then
            [(Array.sub (idxMap, row * n + col), coeff)]
          else
            []
        (* In a skew-J matrix M, M = sum_{i+j<n-1} M_{i,j} B_{i,j}. So we only need entries with i+j < n-1! *)
        fun gen (a, b) =
          if a = b then []
          else
            let
              val (i1, j1) = Vector.sub (pairs, a)
              val (i2, j2) = Vector.sub (pairs, b)
              val i1' = n - 1 - j1
              val j1' = n - 1 - i1
              val i2' = n - 1 - j2
              val j2' = n - 1 - i2
              (* [E_{i1,j1} - E_{i1',j1'}, E_{i2,j2} - E_{i2',j2'}]
                 = (E_{i1,j1} - E_{i1',j1'})(E_{i2,j2} - E_{i2',j2'})
                 - (E_{i2,j2} - E_{i2',j2'})(E_{i1,j1} - E_{i1',j1'}) *)
              fun prodTerm (rA, cA, rB, cB, sgn) =
                if cA = rB then emitEntry (rA, cB, sgn) else []
            in
              prodTerm (i1, j1, i2, j2, o1)
              @ prodTerm (i1, j1, i2', j2', m1)
              @ prodTerm (i1', j1', i2, j2, m1)
              @ prodTerm (i1', j1', i2', j2', o1)
              @ prodTerm (i2, j2, i1, j1, m1)
              @ prodTerm (i2, j2, i1', j1', o1)
              @ prodTerm (i2', j2', i1, j1, o1)
              @ prodTerm (i2', j2', i1', j1', m1)
            end
      in
        buildFromSparse (ctx, d, gen, NONE)
      end

  (* Split symplectic Lie algebra sp_{2n}(K) preserving Omega = [[0, I_n], [-I_n, 0]].
     Matrix X = [[A, B], [C, -A^T]] with B = B^T, C = C^T.
     Dimension n*(2n + 1) = n^2 + n(n+1)/2 + n(n+1)/2. *)
  fun sp (bdg : budget) (ctx : 'k RC.field_ctx, twoN : int) : 'k t =
    if twoN <= 0 orelse twoN mod 2 <> 0 then
      E.raiseError (E.Domain, "LieAlg.sp", "symplectic degree must be a positive even integer")
    else
      let
        val n = twoN div 2
        val d = n * (2 * n + 1)
        val () = LieBudget.checkLieDim (bdg, "LieAlg.sp", d)
        val r = #ring ctx
        val o1 = #one r
        val m1 = #neg r o1
        val n2 = n * n
        val symCnt = (n * (n + 1)) div 2

        (* Basis layout:
           0 .. n^2 - 1: A_{i,j} = E_{i,j} - E_{n+j, n+i}
           n^2 .. n^2 + symCnt - 1: B_{i,j} (i <= j): E_{i,n+i} if i=j else E_{i,n+j} + E_{j,n+i}
           n^2 + symCnt .. d - 1: C_{i,j} (i <= j): E_{n+i,i} if i=j else E_{n+i,j} + E_{n+j,i} *)
        val symPairs =
          let
            fun collect (i, j, acc) =
              if i >= n then Vector.fromList (List.rev acc)
              else if j >= n then collect (i + 1, i + 1, acc)
              else collect (i, j + 1, (i, j) :: acc)
          in
            collect (0, 0, [])
          end
        val symIdxArr = Array.array (n * n, 0)
        val () =
          Vector.appi (fn (k, (i, j)) => (
            Array.update (symIdxArr, i * n + j, k);
            Array.update (symIdxArr, j * n + i, k)
          )) symPairs

        fun basisEntries (idx : int) : (int * int * 'k) list =
          if idx < n2 then
            let val i = idx div n val j = idx mod n in
              [(i, j, o1), (n + j, n + i, m1)]
            end
          else if idx < n2 + symCnt then
            let val (i, j) = Vector.sub (symPairs, idx - n2) in
              if i = j then [(i, n + i, o1)]
              else [(i, n + j, o1), (j, n + i, o1)]
            end
          else
            let val (i, j) = Vector.sub (symPairs, idx - n2 - symCnt) in
              if i = j then [(n + i, i, o1)]
              else [(n + i, j, o1), (n + j, i, o1)]
            end

        (* For X in sp_{2n}, extract coordinate from matrix entry (row, col):
           - row < n, col < n: A-block coord (row*n + col)
           - row < n, col >= n: B-block coord (only count row <= col - n!)
           - row >= n, col < n: C-block coord (only count row - n <= col!)
           - row >= n, col >= n: -A^T block (redundant, ignore) *)
        fun emitEntry (row, col, c) =
          if row < n andalso col < n then [(row * n + col, c)]
          else if row < n andalso col >= n then
            let val c0 = col - n in
              if row <= c0 then [(n2 + Array.sub (symIdxArr, row * n + c0), c)]
              else []
            end
          else if row >= n andalso col < n then
            let val r0 = row - n in
              if r0 <= col then [(n2 + symCnt + Array.sub (symIdxArr, r0 * n + col), c)]
              else []
            end
          else []

        val mulK = #mul r
        val negK = #neg r
        fun gen (a, b) =
          if a = b then []
          else
            let
              val ea = basisEntries a
              val eb = basisEntries b
              fun foldPairs (xs, ys, flip, acc) =
                List.foldl (fn ((r1, c1, v1), acc1) =>
                  List.foldl (fn ((r2, c2, v2), acc2) =>
                    if c1 = r2 then
                      let
                        val prod = mulK (v1, v2)
                        val coeff = if flip then negK prod else prod
                      in
                        emitEntry (r1, c2, coeff) @ acc2
                      end
                    else acc2) acc1 ys) acc xs
            in
              foldPairs (ea, eb, false, foldPairs (eb, ea, true, []))
            end
      in
        buildFromSparse (ctx, d, gen, NONE)
      end

  fun abelian (ctx : 'k RC.field_ctx, d : int) : 'k t =
    if d < 0 then
      E.raiseError (E.Domain, "LieAlg.abelian", "dimension must be non-negative")
    else
      let
        val zVec = zeroVec (ctx, d)
        val table = Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => zVec))
        val sparse = Vector.tabulate (d, fn _ => [])
      in
        {
          field = ctx,
          dim = d,
          table = table,
          sparse = sparse,
          rootDatumOpt = NONE
        }
      end

  fun heisenberg (ctx : 'k RC.field_ctx, n : int) : 'k t =
    if n < 1 then
      E.raiseError (E.Domain, "LieAlg.heisenberg", "parameter n must be >= 1")
    else
      let
        val d = 2 * n + 1
        val r = #ring ctx
        val o1 = #one r
        val m1 = #neg r o1
        val zIdx = 2 * n
        fun gen (i, j) =
          if i < n andalso j = i + n then [(zIdx, o1)]
          else if j < n andalso i = j + n then [(zIdx, m1)]
          else []
      in
        buildFromSparse (ctx, d, gen, NONE)
      end

  (* Split Chevalley simple/reductive Lie algebra from RootDatum `rd`.
     Triangular PBW-ready basis ordering of dimension `2*N + d`:
       0 .. N - 1         : negative root vectors `f_0, ..., f_{N-1}` (root indices `N .. 2N - 1`)
       N .. N + d - 1     : Cartan basis `h_0, ..., h_{d-1}` (standard basis of `Y (x) K`)
       N + d .. 2N + d - 1: positive root vectors `e_0, ..., e_{N-1}` (root indices `0 .. N - 1`) *)
  fun chevalley (bdg : budget) (ctx : 'k RC.field_ctx, rd : RootDatum.t) : 'k t =
    if not (RootDatum.isSplit rd) then
      E.raiseError (E.Domain, "LieAlg.chevalley", "Chevalley Lie algebra requires a split root datum")
    else if not (RootDatum.isReduced rd) then
      E.raiseError (E.Domain, "LieAlg.chevalley", "Chevalley Lie algebra requires a reduced root datum")
    else
      let
        val nPos = RootDatum.numPosRoots rd
        val hDim = RootDatum.dimension rd
        val totalDim = 2 * nPos + hDim
        val () = LieBudget.checkLieDim (bdg, "LieAlg.chevalley", totalDim)
        val r = #ring ctx
        val fromInt = #fromInt r
        val isZ = #isZero r
        val rs = RootDatum.rootSystem rd
        val roots = RootDatum.roots rd
        val coroots = RootDatum.coroots rd

        fun basisToRootOpt (idx : int) : int option =
          if idx < nPos then SOME (nPos + idx)
          else if idx >= nPos + hDim then SOME (idx - nPos - hDim)
          else NONE

        fun rootToBasis (rIdx : int) : int =
          if rIdx < nPos then nPos + hDim + rIdx
          else rIdx - nPos

        fun gen (i : int, j : int) : (int * 'k) list =
          if i = j then []
          else
            case (basisToRootOpt i, basisToRootOpt j) of
              (NONE, NONE) => [] (* [h_a, h_b] = 0 *)
            | (NONE, SOME rj) =>
                (* [h_k, x_beta] = beta_k * x_beta *)
                let
                  val k = i - nPos
                  val c = fromInt (Vector.sub (Vector.sub (roots, rj), k))
                in
                  if isZ c then [] else [(j, c)]
                end
            | (SOME ri, NONE) =>
                (* [x_alpha, h_k] = -alpha_k * x_alpha *)
                let
                  val k = j - nPos
                  val c = fromInt (IntInf.~ (Vector.sub (Vector.sub (roots, ri), k)))
                in
                  if isZ c then [] else [(i, c)]
                end
            | (SOME ri, SOME rj) =>
                if rj = RootSys.negateRootIndex (rs, ri) then
                  (* [e_alpha, e_{-alpha}] = +h_{alpha^v}, [e_{-alpha}, e_alpha] = -h_{alpha^v}
                     Note: coroots[ri] is alpha^v if ri < nPos and -alpha^v if ri >= nPos! *)
                  let
                    val cr = Vector.sub (coroots, ri)
                    fun collect (k, acc) =
                      if k < 0 then acc
                      else
                        let val c = fromInt (Vector.sub (cr, k)) in
                          if isZ c then collect (k - 1, acc)
                          else collect (k - 1, (nPos + k, c) :: acc)
                        end
                  in
                    collect (hDim - 1, [])
                  end
                else
                  (case RootSys.sumRootIndex (rs, ri, rj) of
                     NONE => []
                   | SOME rk =>
                       let val c = fromInt (RootDatum.lieConstantN (rd, ri, rj)) in
                         if isZ c then [] else [(rootToBasis rk, c)]
                       end)
      in
        buildFromSparse (ctx, totalDim, gen, SOME rd)
      end

  fun simpleByName (bdg : budget) (ctx : 'k RC.field_ctx, name : string) : 'k t =
    let
      val rd = RootDatum.fromName bdg (name, RootDatum.SC)
    in
      chevalley bdg (ctx, rd)
    end

  (* ---- Cartan-type modular Lie algebras W(m; n), S(m; n), H(2r; n), K(2r+1; n) ---- *)

  (* Exact binomial coefficient C(n, k) mod p via Lucas's theorem. *)
  fun binomModP (p : int, n : int, k : int) : int =
    if k < 0 orelse k > n then 0
    else
      let
        fun smallBinom (a, b) =
          if b > a then 0
          else if b = 0 orelse b = a then 1
          else
            let
              val b' = if b > a - b then a - b else b
              fun lp (i, num, den) =
                if i >= b' then (num div den) mod p
                else lp (i + 1, num * (a - i), den * (i + 1))
            in
              lp (0, 1, 1)
            end
        fun lucas (a, b, acc) =
          if acc = 0 then 0
          else if a = 0 andalso b = 0 then acc
          else
            let
              val da = a mod p
              val db = b mod p
            in
              if db > da then 0
              else lucas (a div p, b div p, (acc * smallBinom (da, db)) mod p)
            end
      in
        lucas (n, k, 1)
      end

  fun intPowBounded (base : int, exp : int, limit : int) : int option =
    let
      fun lp (e, acc) =
        if e <= 0 then SOME acc
        else if acc > limit div base then NONE
        else lp (e - 1, acc * base)
    in
      lp (exp, 1)
    end

  fun cartanTypeModular (bdg : budget)
      (ctx : 'k RC.field_ctx, kind : cartan_type_kind, heights : int vector) : 'k t =
    let
      val r = #ring ctx
      val pInf = #characteristic r
      val () =
        if pInf = z0 then
          E.raiseError (E.Unsupported, "LieAlg.cartanTypeModular",
            "Cartan-type modular Lie algebras require prime characteristic p > 0")
        else ()
      val m = Vector.length heights
      val () =
        if m < 1 orelse Vector.exists (fn h => h < 1) heights then
          E.raiseError (E.Domain, "LieAlg.cartanTypeModular",
            "heights vector must be non-empty with all entries >= 1")
        else ()
      val () =
        case kind of
          WittW => ()
        | SpecialS =>
            if m < 3 then
              E.raiseError (E.Domain, "LieAlg.cartanTypeModular",
                "Special Lie algebra S(m; n) requires m >= 3")
            else ()
        | HamiltonianH =>
            if m < 2 orelse m mod 2 <> 0 then
              E.raiseError (E.Domain, "LieAlg.cartanTypeModular",
                "Hamiltonian Lie algebra H(2r; n) requires even m >= 2")
            else ()
        | ContactK =>
            if m < 3 orelse m mod 2 = 0 then
              E.raiseError (E.Domain, "LieAlg.cartanTypeModular",
                "Contact Lie algebra K(2r + 1; n) requires odd m >= 3")
            else ()
      val maxDim = #maxLieDim bdg
      val pLimit = maxDim + 4
      val () =
        if IntInf.> (pInf, IntInf.fromInt pLimit) then
          E.raiseError (E.Budget, "LieAlg.cartanTypeModular",
            "characteristic exceeds Lie algebra dimension budget")
        else ()
      val p = IntInf.toInt pInf

      (* Compute q_i = p^{heights[i]} and total divided-power algebra dimension D = prod q_i *)
      val qVec =
        Vector.tabulate (m, fn i =>
          case intPowBounded (p, Vector.sub (heights, i), maxDim + 2) of
            SOME q => q
          | NONE => E.raiseError (E.Budget, "LieAlg.cartanTypeModular",
              "divided-power dimension exceeds maxLieDim budget"))
      val bigD =
        Vector.foldl (fn (q, acc) =>
          if acc > (maxDim + 2) div q then
            E.raiseError (E.Budget, "LieAlg.cartanTypeModular",
              "divided-power dimension exceeds maxLieDim budget")
          else acc * q) 1 qVec

      (* Mixed-radix encoding for multi-indices a in prod [0, q_i - 1] *)
      val strides =
        let
          fun lp (i, st, acc) =
            if i < 0 then Vector.fromList acc
            else lp (i - 1, st * Vector.sub (qVec, i), st :: acc)
        in
          lp (m - 1, 1, [])
        end
      val decodeTable =
        Vector.tabulate (bigD, fn idx =>
          Vector.tabulate (m, fn i => (idx div Vector.sub (strides, i)) mod Vector.sub (qVec, i)))

      fun encodeOpt (v : int vector) : int option =
        let
          fun lp (i, acc) =
            if i >= m then SOME acc
            else
              let
                val ai = Vector.sub (v, i)
                val qi = Vector.sub (qVec, i)
              in
                if ai < 0 orelse ai >= qi then NONE
                else lp (i + 1, acc + ai * Vector.sub (strides, i))
              end
        in
          lp (0, 0)
        end

      (* Divided-power product x^(a) * x^(b) = C(a+b, a) * x^(a+b) mod p *)
      fun dpMul (a : int vector, b : int vector) : (int * int) option =
        let
          fun lp (i, coeff, idxAcc) =
            if i >= m then
              if coeff = 0 then NONE else SOME (idxAcc, coeff)
            else
              let
                val ai = Vector.sub (a, i)
                val bi = Vector.sub (b, i)
                val qi = Vector.sub (qVec, i)
                val s = ai + bi
              in
                if s >= qi then NONE
                else
                  let val bc = binomModP (p, s, ai) in
                    if bc = 0 then NONE
                    else lp (i + 1, (coeff * bc) mod p, idxAcc + s * Vector.sub (strides, i))
                  end
              end
        in
          lp (0, 1, 0)
        end

      (* Partial derivative d_k(x^(a)) *)
      fun dpDeriv (a : int vector, k : int) : int vector option =
        if Vector.sub (a, k) = 0 then NONE
        else SOME (Vector.tabulate (m, fn i => if i = k then Vector.sub (a, i) - 1 else Vector.sub (a, i)))

      val fromInt = #fromInt r
      val isZ = #isZero r
      fun fromModP (c : int) : 'k =
        let val c' = ((c mod p) + p) mod p in
          fromInt (IntInf.fromInt c')
        end

      (* Bracket in W(m; n): [x^(a) d_i, x^(b) d_j] as list of ((cIdx, dir), coeffModP) *)
      fun wittBracketRaw (aIdx : int, i : int, bIdx : int, j : int) : ((int * int) * int) list =
        let
          val a = Vector.sub (decodeTable, aIdx)
          val b = Vector.sub (decodeTable, bIdx)
          val t1 =
            case dpDeriv (b, i) of
              NONE => []
            | SOME db =>
                (case dpMul (a, db) of
                   NONE => []
                 | SOME (cIdx, c) => [((cIdx, j), c)])
          val t2 =
            case dpDeriv (a, j) of
              NONE => []
            | SOME da =>
                (case dpMul (b, da) of
                   NONE => []
                 | SOME (cIdx, c) => [((cIdx, i), (p - c) mod p)])
        in
          t1 @ t2
        end
    in
      case kind of
        WittW =>
          let
            val totalDim = m * bigD
            val () = LieBudget.checkLieDim (bdg, "LieAlg.cartanTypeModular", totalDim)
            fun gen (u, v) =
              if u = v then []
              else
                let
                  val raw = wittBracketRaw (u div m, u mod m, v div m, v mod m)
                in
                  List.map (fn ((cIdx, dir), c) => (cIdx * m + dir, fromModP c)) raw
                end
          in
            buildFromSparse (ctx, totalDim, gen, NONE)
          end
      | SpecialS =>
          (* S(m; n) = ker(div : W(m; n) -> A(m; n)), dim = (m - 1) * bigD + 1.
             Exact basis:
             1. x^(a) d_i with a_i = 0
             2. For each target c in A(m; n) with |I(c)| >= 2 (I(c) = {i : c_i < q_i - 1}),
                let i0 = min I(c): basis vectors x^(c + e_i) d_i - x^(c + e_{i0}) d_{i0} for i in I(c) \ {i0}.
             Coordinate extraction from any v in ker(div) is O(1):
             every basis element owns a unique (a, i) coordinate that appears in NO other basis element! *)
          let
            val totalDim = (m - 1) * bigD + 1
            val () = LieBudget.checkLieDim (bdg, "LieAlg.cartanTypeModular", totalDim)
            val wDim = m * bigD
            val ownerMap = Array.array (wDim, ~1)
            val basisTermsRev = Array.array (1, [])
            val nextId = Array.array (1, 0)
            fun addBasis (terms : ((int * int) * int) list, ownA : int, ownI : int) =
              let
                val id = Array.sub (nextId, 0)
                val () = Array.update (nextId, 0, id + 1)
                val () = Array.update (ownerMap, ownA * m + ownI, id)
                val () = Array.update (basisTermsRev, 0, terms :: Array.sub (basisTermsRev, 0))
              in
                ()
              end
            (* Type 1: a_i = 0 *)
            fun loopZero (aIdx, i) =
              if aIdx >= bigD then ()
              else if i >= m then loopZero (aIdx + 1, 0)
              else (
                if Vector.sub (Vector.sub (decodeTable, aIdx), i) = 0 then
                  addBasis ([((aIdx, i), 1)], aIdx, i)
                else ();
                loopZero (aIdx, i + 1)
              )
            val () = loopZero (0, 0)
            (* Type 2: pairs for each target c *)
            fun loopDiv cIdx =
              if cIdx >= bigD then ()
              else
                let
                  val c = Vector.sub (decodeTable, cIdx)
                  fun collectI (i, acc) =
                    if i < 0 then acc
                    else if Vector.sub (c, i) < Vector.sub (qVec, i) - 1 then
                      collectI (i - 1, i :: acc)
                    else collectI (i - 1, acc)
                  val validIs = collectI (m - 1, [])
                in
                  (case validIs of
                     i0 :: rest =>
                       let
                         val a0 = cIdx + Vector.sub (strides, i0)
                       in
                         List.app (fn i =>
                           let val ai = cIdx + Vector.sub (strides, i) in
                             addBasis ([((ai, i), 1), ((a0, i0), p - 1)], ai, i)
                           end) rest
                       end
                   | [] => ());
                  loopDiv (cIdx + 1)
                end
            val () = loopDiv 0
            val basisVec = Vector.fromList (List.rev (Array.sub (basisTermsRev, 0)))
            fun gen (u, v) =
              if u = v then []
              else
                let
                  val tu = Vector.sub (basisVec, u)
                  val tv = Vector.sub (basisVec, v)
                  fun combine acc =
                    List.foldl (fn (((aIdx, i), cu), acc1) =>
                      List.foldl (fn (((bIdx, j), cv), acc2) =>
                        let
                          val cProd = (cu * cv) mod p
                          val raw = wittBracketRaw (aIdx, i, bIdx, j)
                        in
                          List.foldl (fn (((cIdx, dir), cw), acc3) =>
                            let val bId = Array.sub (ownerMap, cIdx * m + dir) in
                              if bId < 0 then acc3
                              else
                                let val coeff = (cProd * cw) mod p in
                                  if coeff = 0 then acc3
                                  else (bId, fromModP coeff) :: acc3
                                end
                            end) acc2 raw
                        end) acc1 tv) acc tu
                in
                  combine []
                end
          in
            buildFromSparse (ctx, totalDim, gen, NONE)
          end
      | HamiltonianH =>
          (* H(2r; n) = im(D_H) ~= A(2r; n) / K*1 with Poisson bracket {f, g}.
             Dimension = bigD - 1, basis indexed by aIdx = 1 .. bigD - 1. *)
          let
            val rHalf = m div 2
            val totalDim = bigD - 1
            val () = LieBudget.checkLieDim (bdg, "LieAlg.cartanTypeModular", totalDim)
            fun gen (u, v) =
              if u = v then []
              else
                let
                  val a = Vector.sub (decodeTable, u + 1)
                  val b = Vector.sub (decodeTable, v + 1)
                  fun loopI (i, acc) =
                    if i >= rHalf then acc
                    else
                      let
                        val acc1 =
                          case (dpDeriv (a, i), dpDeriv (b, i + rHalf)) of
                            (SOME da, SOME db) =>
                              (case dpMul (da, db) of
                                 SOME (cIdx, c) =>
                                   if cIdx > 0 then (cIdx - 1, fromModP c) :: acc else acc
                               | NONE => acc)
                          | _ => acc
                        val acc2 =
                          case (dpDeriv (a, i + rHalf), dpDeriv (b, i)) of
                            (SOME da, SOME db) =>
                              (case dpMul (da, db) of
                                 SOME (cIdx, c) =>
                                   if cIdx > 0 then (cIdx - 1, fromModP (p - c)) :: acc1 else acc1
                               | NONE => acc1)
                          | _ => acc1
                      in
                        loopI (i + 1, acc2)
                      end
                in
                  loopI (0, [])
                end
          in
            buildFromSparse (ctx, totalDim, gen, NONE)
          end
      | ContactK =>
          (* K(2r + 1; n) on A(2r + 1; n) of dimension bigD with contact bracket
             <f, g> = Delta(f) d_z(g) - Delta(g) d_z(f) + {f, g}_H
             where Delta(x^(a)) = (2 - sum_{j<2r} a_j) x^(a) and z = x_{2r}. *)
          let
            val rHalf = m div 2
            val zVar = m - 1
            val totalDim = bigD
            val () = LieBudget.checkLieDim (bdg, "LieAlg.cartanTypeModular", totalDim)
            fun deltaCoeff (a : int vector) : int =
              let
                fun sumJ (j, acc) =
                  if j >= 2 * rHalf then acc
                  else sumJ (j + 1, acc + Vector.sub (a, j))
                val raw = 2 - sumJ (0, 0)
              in
                ((raw mod p) + p) mod p
              end
            fun gen (u, v) =
              if u = v then []
              else
                let
                  val a = Vector.sub (decodeTable, u)
                  val b = Vector.sub (decodeTable, v)
                  val daVal = deltaCoeff a
                  val dbVal = deltaCoeff b
                  val acc0 =
                    if daVal = 0 then []
                    else
                      case dpDeriv (b, zVar) of
                        NONE => []
                      | SOME dbz =>
                          (case dpMul (a, dbz) of
                             NONE => []
                           | SOME (cIdx, c) =>
                               let val cc = (daVal * c) mod p in
                                 if cc = 0 then [] else [(cIdx, fromModP cc)]
                               end)
                  val acc1 =
                    if dbVal = 0 then acc0
                    else
                      case dpDeriv (a, zVar) of
                        NONE => acc0
                      | SOME daz =>
                          (case dpMul (b, daz) of
                             NONE => acc0
                           | SOME (cIdx, c) =>
                               let val cc = (dbVal * c) mod p in
                                 if cc = 0 then acc0 else (cIdx, fromModP (p - cc)) :: acc0
                               end)
                  fun loopI (i, acc) =
                    if i >= rHalf then acc
                    else
                      let
                        val a1 =
                          case (dpDeriv (a, i), dpDeriv (b, i + rHalf)) of
                            (SOME da, SOME db) =>
                              (case dpMul (da, db) of
                                 SOME (cIdx, c) => (cIdx, fromModP c) :: acc
                               | NONE => acc)
                          | _ => acc
                        val a2 =
                          case (dpDeriv (a, i + rHalf), dpDeriv (b, i)) of
                            (SOME da, SOME db) =>
                              (case dpMul (da, db) of
                                 SOME (cIdx, c) => (cIdx, fromModP (p - c)) :: a1
                               | NONE => a1)
                          | _ => a1
                      in
                        loopI (i + 1, a2)
                      end
                  val raw = loopI (0, acc1)
                in
                  List.filter (fn (_, c) => not (isZ c)) raw
                end
          in
            buildFromSparse (ctx, totalDim, gen, NONE)
          end
    end

  fun directSum (l1 : 'k t, l2 : 'k t) : 'k t =
    let
      val () = checkSameField ("LieAlg.directSum", #field l1, #field l2)
      val ctx = #field l1
      val d1 = #dim l1
      val d2 = #dim l2
      val d = d1 + d2
      val sp1 = #sparse l1
      val sp2 = #sparse l2
      fun findIn (j, []) = []
        | findIn (j, (k, ts) :: rest) = if k = j then ts else findIn (j, rest)
      fun gen (i, j) =
        if i < d1 andalso j < d1 then
          findIn (j, Vector.sub (sp1, i))
        else if i >= d1 andalso j >= d1 then
          List.map (fn (k, c) => (k + d1, c)) (findIn (j - d1, Vector.sub (sp2, i - d1)))
        else []
    in
      buildFromSparse (ctx, d, gen, NONE)
    end

  fun toGenAlg (l : 'k t) : 'k GenAlg.t =
    let
      val d = #dim l
      val defB = NcalgBudget.default
      val gBdg : GenAlg.budget = {
        math = #math defB,
        maxAlgDim = Int.max (d, #maxAlgDim defB),
        maxGbDegree = #maxGbDegree defB,
        maxGbPolys = #maxGbPolys defB,
        maxGbOverlaps = #maxGbOverlaps defB,
        maxResolutionDeg = #maxResolutionDeg defB,
        maxCliffordDim = #maxCliffordDim defB,
        maxGroupOrder = #maxGroupOrder defB
      }
    in
      GenAlg.fromBasisProducts gBdg (#field l, #table l)
    end

  fun fromGenAlgOpt (alg : 'k GenAlg.t) : 'k t option =
    if not (GenAlg.isLie alg) then NONE
    else
      let
        val ctx = GenAlg.field alg
        val d = GenAlg.dim alg
        val tbl = GenAlg.basisProducts alg
      in
        SOME {
          field = ctx,
          dim = d,
          table = tbl,
          sparse = buildSparseTable (ctx, tbl),
          rootDatumOpt = NONE
        }
      end

  (* ---- Inspection and element arithmetic ---- *)

  fun field (l : 'k t) : 'k RC.field_ctx = #field l
  fun dim (l : 'k t) : int = #dim l

  fun basis (l : 'k t) : 'k elt vector =
    let val d = #dim l in
      Vector.tabulate (d, fn i => basisVec (#field l, d, i))
    end

  fun structureConstants (l : 'k t) : 'k vector vector vector = #table l
  fun rootDatumOpt (l : 'k t) : RootDatum.t option = #rootDatumOpt l
  fun zero (l : 'k t) : 'k elt = zeroVec (#field l, #dim l)

  fun equal (l : 'k t, x : 'k elt, y : 'k elt) : bool =
    let
      val () = checkElt ("LieAlg.equal", l, x)
      val () = checkElt ("LieAlg.equal", l, y)
    in
      vecEqual (#field l) (x, y)
    end

  fun add (l : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val () = checkElt ("LieAlg.add", l, x)
      val () = checkElt ("LieAlg.add", l, y)
    in
      vecAdd (#field l) (x, y)
    end

  fun sub (l : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val () = checkElt ("LieAlg.sub", l, x)
      val () = checkElt ("LieAlg.sub", l, y)
    in
      vecSub (#field l) (x, y)
    end

  fun neg (l : 'k t, x : 'k elt) : 'k elt =
    let val () = checkElt ("LieAlg.neg", l, x) in
      vecNeg (#field l) x
    end

  fun scale (l : 'k t, c : 'k, x : 'k elt) : 'k elt =
    let val () = checkElt ("LieAlg.scale", l, x) in
      vecScale (#field l) (c, x)
    end

  (* Right-action adjoint matrix ad_x with row i = [e_i, x], so v * ad_x = [v, x]. *)
  fun adjointMatrix (l : 'k t, x : 'k elt) : 'k MatCtx.mat =
    let
      val () = checkElt ("LieAlg.adjointMatrix", l, x)
      val ctx = #field l
      val d = #dim l
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val sp = #sparse l
    in
      Vector.tabulate (d, fn i =>
        let
          val row = Array.array (d, z)
          val () =
            List.app (fn (j, terms) =>
              let val xj = Vector.sub (x, j) in
                if isZ xj then ()
                else
                  List.app (fn (k, c) =>
                    Array.update (row, k, addK (Array.sub (row, k), mulK (c, xj)))) terms
              end) (Vector.sub (sp, i))
        in
          Array.vector row
        end)
    end

  fun toString (l : 'k t, x : 'k elt) : string =
    let
      val () = checkElt ("LieAlg.toString", l, x)
      val r = #ring (#field l)
      val isZ = #isZero r
      val eqK = #equal r
      val o1 = #one r
      val m1 = #neg r o1
      val strK = #toString r
      val d = #dim l
      fun collect (i, acc) =
        if i >= d then List.rev acc
        else
          let val c = Vector.sub (x, i) in
            if isZ c then collect (i + 1, acc)
            else
              let
                val bName = "e" ^ Int.toString i
                val term =
                  if eqK (c, o1) then bName
                  else if eqK (c, m1) then "-" ^ bName
                  else "(" ^ strK c ^ ")*" ^ bName
              in
                collect (i + 1, term :: acc)
              end
          end
    in
      case collect (0, []) of
        [] => "0"
      | ts => String.concatWith " + " ts
    end

  fun algebraCtx (l : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    let
      val ctx = #field l
      val r = #ring ctx
      val d = #dim l
      val cmpK = #compare r
      fun cmpVec (u, v) =
        let
          fun lp i =
            if i >= d then EQUAL
            else
              case cmpK (Vector.sub (u, i), Vector.sub (v, i)) of
                EQUAL => lp (i + 1)
              | ord => ord
        in
          lp 0
        end
      val isAb = Vector.all List.null (#sparse l)
      val isComm = isAb orelse #characteristic r = IntInf.fromInt 2
      (* A Lie algebra is associative iff [L, [L, L]] = 0 *)
      val isAssoc =
        if isAb then true
        else
          let
            val sp = #sparse l
            fun chkI i =
              if i >= d then true
              else
                List.all (fn (_, terms) =>
                  List.all (fn (k, _) => List.null (Vector.sub (sp, k))) terms)
                  (Vector.sub (sp, i))
                andalso chkI (i + 1)
          in
            chkI 0
          end
      val modCtx : ('k, 'k elt) RC.module_ctx = {
        name = "Lie(" ^ Int.toString d ^ ", " ^ #name r ^ ")",
        ring = r,
        zero = zero l,
        isZero = vecIsZero ctx,
        equal = fn (u, v) => equal (l, u, v),
        compare = cmpVec,
        toString = fn v => toString (l, v),
        add = fn (u, v) => add (l, u, v),
        sub = fn (u, v) => sub (l, u, v),
        neg = fn u => neg (l, u),
        scale = fn (c, u) => scale (l, c, u),
        isFree = true,
        rankOpt = SOME d
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = NONE,
        mul = fn (u, v) => bracket (l, u, v),
        isAssociative = isAssoc,
        isCommutative = isComm,
        dimOpt = SOME d
      }
    end

  (* ---- Subalgebras, ideals, quotients, centralizers, normalizers, derivations ---- *)

  fun buildSubalgFromSpace (l : 'k t, space : 'k VS.t) : 'k subalg_result =
    let
      val ctx = #field l
      val k = VS.dimension space
      val d = #dim l
      val bVecs = VS.basis space
      val bMat = VS.basisMatrix space
      val subTable =
        Vector.tabulate (k, fn i =>
          Vector.tabulate (k, fn j =>
            if i = j then zeroVec (ctx, k)
            else
              let val br = bracket (l, Vector.sub (bVecs, i), Vector.sub (bVecs, j)) in
                VS.coordinates (space, br)
              end))
      val subAlg : 'k t = {
        field = ctx,
        dim = k,
        table = subTable,
        sparse = buildSparseTable (ctx, subTable),
        rootDatumOpt = NONE
      }
      val inclMap = MM.totalMap {
        domainName = "SubLie(" ^ Int.toString k ^ ")",
        codomainName = "Lie(" ^ Int.toString d ^ ")",
        apply = fn c => VS.fromCoordinates (space, c),
        preimageOpt = SOME (fn x => VS.coordinatesOpt (space, x))
      }
      val inclHom = MM.makeHom {
        kind = MM.AlgebraHom,
        map = inclMap,
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME (k = d),
        kernelGensOpt = SOME [],
        imageGensOpt = SOME (Vector.foldr op:: [] bVecs)
      }
    in
      {
        subalg = subAlg,
        basis = bMat,
        inclusion = inclHom
      }
    end

  fun subalgebra (bdg : budget) (l : 'k t, gens : 'k elt list) : 'k subalg_result =
    let
      val () = List.app (fn g => checkElt ("LieAlg.subalgebra", l, g)) gens
      val ctx = #field l
      val d = #dim l
      val () = LieBudget.checkLieDim (bdg, "LieAlg.subalgebra", d)
      val tracker = newSpanTracker (ctx, d)
      fun seed ([], q) = List.rev q
        | seed (g :: gs, q) =
            if spanTryAdd (tracker, g) then seed (gs, g :: q)
            else seed (gs, q)
      val q0 = seed (gens, [])
      fun spin ([], basisList) = basisList
        | spin (v :: q, basisList) =
            let
              val cur = v :: basisList
              fun tryAll ([], added) = added
                | tryAll (b :: bs, added) =
                    let val br = bracket (l, v, b) in
                      if spanTryAdd (tracker, br) then tryAll (bs, br :: added)
                      else tryAll (bs, added)
                    end
              val added = tryAll (cur, [])
            in
              spin (q @ List.rev added, cur)
            end
      val spun = spin (q0, [])
      val space = VS.fromGenerators (ctx, d, spun)
    in
      buildSubalgFromSpace (l, space)
    end

  fun ideal (bdg : budget) (l : 'k t, gens : 'k elt list) : 'k ideal =
    let
      val () = List.app (fn g => checkElt ("LieAlg.ideal", l, g)) gens
      val ctx = #field l
      val d = #dim l
      val () = LieBudget.checkLieDim (bdg, "LieAlg.ideal", d)
      val tracker = newSpanTracker (ctx, d)
      val lBasis = basis l
      fun seed ([], q) = List.rev q
        | seed (g :: gs, q) =
            if spanTryAdd (tracker, g) then seed (gs, g :: q)
            else seed (gs, q)
      val q0 = seed (gens, [])
      fun spin ([], acc) = acc
        | spin (v :: q, acc) =
            let
              fun tryBasis (i, added) =
                if i >= d then added
                else
                  let val br = bracket (l, Vector.sub (lBasis, i), v) in
                    if spanTryAdd (tracker, br) then tryBasis (i + 1, br :: added)
                    else tryBasis (i + 1, added)
                  end
              val added = tryBasis (0, [])
            in
              spin (q @ List.rev added, v :: acc)
            end
      val spun = spin (q0, [])
    in
      {alg = l, space = VS.fromGenerators (ctx, d, spun)}
    end

  fun idealDim (id : 'k ideal) : int = VS.dimension (#space id)
  fun idealBasis (id : 'k ideal) : 'k MatCtx.mat = VS.basisMatrix (#space id)
  fun idealSpace (id : 'k ideal) : 'k VS.t = #space id

  fun idealMember (id : 'k ideal, x : 'k elt) : bool =
    let val () = checkElt ("LieAlg.idealMember", #alg id, x) in
      VS.member (#space id, x)
    end

  fun idealSum (i1 : 'k ideal, i2 : 'k ideal) : 'k ideal =
    let
      val () = checkSameAlg ("LieAlg.idealSum", #alg i1, #alg i2)
    in
      {alg = #alg i1, space = VS.sum (#space i1, #space i2)}
    end

  fun idealMeet (i1 : 'k ideal, i2 : 'k ideal) : 'k ideal =
    let
      val () = checkSameAlg ("LieAlg.idealMeet", #alg i1, #alg i2)
    in
      {alg = #alg i1, space = VS.meet (#space i1, #space i2)}
    end

  fun idealBracket (bdg : budget) (i1 : 'k ideal, i2 : 'k ideal) : 'k ideal =
    let
      val () = checkSameAlg ("LieAlg.idealBracket", #alg i1, #alg i2)
      val l = #alg i1
      val ctx = #field l
      val d = #dim l
      val () = LieBudget.checkLieDim (bdg, "LieAlg.idealBracket", d)
      val b1 = VS.basis (#space i1)
      val b2 = VS.basis (#space i2)
      val n1 = Vector.length b1
      val n2 = Vector.length b2
      val tracker = newSpanTracker (ctx, d)
      fun collect (u, v) =
        if Array.sub (#count tracker, 0) >= d orelse u >= n1 then ()
        else if v >= n2 then collect (u + 1, 0)
        else (
          let val br = bracket (l, Vector.sub (b1, u), Vector.sub (b2, v)) in
            if not (vecIsZero ctx br) then ignore (spanTryAdd (tracker, br)) else ()
          end;
          collect (u, v + 1)
        )
      val () = collect (0, 0)
    in
      (* By Jacobi, span([I1, I2]) is already a Lie ideal of L. *)
      {alg = l, space = VS.fromGenerators (ctx, d, List.rev (Array.sub (#basis tracker, 0)))}
    end

  fun quotient (l : 'k t, id : 'k ideal) : 'k quotient_result =
    let
      val () = checkSameAlg ("LieAlg.quotient", l, #alg id)
      val ctx = #field l
      val d = #dim l
      val full = VS.fullSpace (ctx, d)
      val qRes = VS.quotient (full, #space id)
      val qDim = VS.dimension (#quot qRes)
      val projFn = fn x => MM.applyHom (#projection qRes, x)
      val liftFn = #lift qRes
      val liftedBasis = Vector.tabulate (qDim, fn i => liftFn (basisVec (ctx, qDim, i)))
      val qTable =
        Vector.tabulate (qDim, fn i =>
          Vector.tabulate (qDim, fn j =>
            if i = j then zeroVec (ctx, qDim)
            else projFn (bracket (l, Vector.sub (liftedBasis, i), Vector.sub (liftedBasis, j)))))
      val qAlg : 'k t = {
        field = ctx,
        dim = qDim,
        table = qTable,
        sparse = buildSparseTable (ctx, qTable),
        rootDatumOpt = NONE
      }
      val projMap = MM.totalMap {
        domainName = "Lie(" ^ Int.toString d ^ ")",
        codomainName = "QuoLie(" ^ Int.toString qDim ^ ")",
        apply = fn x => (checkElt ("LieAlg.quotient.projection", l, x); projFn x),
        preimageOpt = SOME (fn y =>
          if Vector.length y <> qDim then NONE else SOME (liftFn y))
      }
      val projHom = MM.makeHom {
        kind = MM.AlgebraHom,
        map = projMap,
        isInjectiveOpt = SOME (idealDim id = 0),
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME (Vector.foldr op:: [] (VS.basis (#space id))),
        imageGensOpt = SOME (Vector.foldr op:: [] (basis qAlg))
      }
    in
      {
        quot = qAlg,
        projection = projHom,
        lift = fn y =>
          if Vector.length y <> qDim then
            E.raiseError (E.DimensionMismatch, "LieAlg.quotient.lift",
              "quotient element length mismatch")
          else liftFn y
      }
    end

  fun center (l : 'k t) : 'k ideal =
    let
      val ctx = #field l
      val d = #dim l
      val r = #ring ctx
      val z = #zero r
      val isZ = #isZero r
      val solver = newLinSolver (ctx, d)
      val tbl = #table l
      (* For each j, k: sum_i x_i * [e_i, e_j]_k = 0 *)
      fun addForJK (j, k) =
        if j >= d then ()
        else if k >= d then addForJK (j + 1, 0)
        else
          let
            val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (tbl, i), j), k))
            val nonZero =
              let
                fun chk i = if i >= d then false else if not (isZ (Array.sub (row, i))) then true else chk (i + 1)
              in
                chk 0
              end
            val _ = if nonZero then solverAddEq (solver, row, z) else true
          in
            addForJK (j, k + 1)
          end
      val () = addForJK (0, 0)
      val kerVecs = solverNullspace solver
    in
      {alg = l, space = VS.fromGenerators (ctx, d, kerVecs)}
    end

  fun centralizer (l : 'k t, sub : 'k VS.t) : 'k subalg_result =
    let
      val ctx = #field l
      val () = checkSameField ("LieAlg.centralizer", ctx, VS.field sub)
      val d = #dim l
      val () =
        if VS.degree sub <> d then
          E.raiseError (E.DimensionMismatch, "LieAlg.centralizer",
            "subspace ambient degree does not match Lie algebra dimension")
        else ()
      val r = #ring ctx
      val z = #zero r
      val isZ = #isZero r
      val subBasis = VS.basis sub
      val s = Vector.length subBasis
      val solver = newLinSolver (ctx, d)
      fun addForSub m =
        if m >= s then ()
        else
          let
            val bm = Vector.sub (subBasis, m)
            val adM = adjointMatrix (l, bm)
            (* x * adM = [x, bm] = 0: column k of adM gives equation sum_i x_i * adM[i, k] = 0 *)
            fun addCol k =
              if k >= d then ()
              else
                let
                  val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (adM, i), k))
                  val nonZero =
                    let
                      fun chk i = if i >= d then false else if not (isZ (Array.sub (row, i))) then true else chk (i + 1)
                    in
                      chk 0
                    end
                  val _ = if nonZero then solverAddEq (solver, row, z) else true
                in
                  addCol (k + 1)
                end
          in
            addCol 0;
            addForSub (m + 1)
          end
      val () = addForSub 0
      val space = VS.fromGenerators (ctx, d, solverNullspace solver)
    in
      buildSubalgFromSpace (l, space)
    end

  fun normalizer (l : 'k t, sub : 'k VS.t) : 'k subalg_result =
    let
      val ctx = #field l
      val () = checkSameField ("LieAlg.normalizer", ctx, VS.field sub)
      val d = #dim l
      val () =
        if VS.degree sub <> d then
          E.raiseError (E.DimensionMismatch, "LieAlg.normalizer",
            "subspace ambient degree does not match Lie algebra dimension")
        else ()
      val s = VS.dimension sub
    in
      if s = 0 orelse s = d then
        buildSubalgFromSpace (l, VS.fullSpace (ctx, d))
      else
        let
          val r = #ring ctx
          val z = #zero r
          val addK = #add r
          val mulK = #mul r
          val isZ = #isZero r
          val subBasis = VS.basis sub
          (* Annihilator functionals of sub: right kernel of basisMatrix(sub), stored as column vectors. *)
          val annCols = MatCtx.rightKer ctx (VS.basisMatrix sub)
          val numAnn = if Vector.length annCols = 0 then 0 else Vector.length (Vector.sub (annCols, 0))
          val solver = newLinSolver (ctx, d)
          fun addForSub m =
            if m >= s then ()
            else
              let
                val adM = adjointMatrix (l, Vector.sub (subBasis, m))
                (* For each annihilator phi_t: ([x, bm], phi_t) = sum_i x_i * (sum_k adM[i,k] * ann[k,t]) = 0 *)
                fun addAnn t =
                  if t >= numAnn then ()
                  else
                    let
                      val row =
                        Array.tabulate (d, fn i =>
                          let
                            val adRow = Vector.sub (adM, i)
                            fun dot (k, acc) =
                              if k >= d then acc
                              else
                                let
                                  val a = Vector.sub (adRow, k)
                                  val b = Vector.sub (Vector.sub (annCols, k), t)
                                in
                                  if isZ a orelse isZ b then dot (k + 1, acc)
                                  else dot (k + 1, addK (acc, mulK (a, b)))
                                end
                          in
                            dot (0, z)
                          end)
                      val nonZero =
                        let
                          fun chk i = if i >= d then false else if not (isZ (Array.sub (row, i))) then true else chk (i + 1)
                        in
                          chk 0
                        end
                      val _ = if nonZero then solverAddEq (solver, row, z) else true
                    in
                      addAnn (t + 1)
                    end
              in
                addAnn 0;
                addForSub (m + 1)
              end
          val () = addForSub 0
          val space = VS.fromGenerators (ctx, d, solverNullspace solver)
        in
          buildSubalgFromSpace (l, space)
        end
    end

  (* Derivations D in End(L) (row action: ([x, y]) D = [x D, y] + [x, y D]). *)
  fun derivations (l : 'k t) : 'k MatCtx.mat list =
    let
      val ctx = #field l
      val d = #dim l
    in
      if d = 0 then []
      else
        let
          val r = #ring ctx
          val z = #zero r
          val addK = #add r
          val subK = #sub r
          val isZ = #isZero r
          val tbl = #table l
          val nVars = d * d
          val solver = newLinSolver (ctx, nVars)
          val rowBuf = Array.array (nVars, z)
          fun clearBuf u = if u >= nVars then () else (Array.update (rowBuf, u, z); clearBuf (u + 1))

          (* For 0 <= i < j < d and 0 <= k < d:
             sum_m c_{i,j}^m D_{m,k} - sum_m D_{i,m} c_{m,j}^k - sum_m D_{j,m} c_{i,m}^k = 0 *)
          fun loopIJK (i, j, k) =
            if i >= d then ()
            else if j >= d then loopIJK (i + 1, i + 2, 0)
            else if k >= d then loopIJK (i, j + 1, 0)
            else
              let
                val () = clearBuf 0
                val cij = Vector.sub (Vector.sub (tbl, i), j)
                fun addTerms m =
                  if m >= d then ()
                  else
                    let
                      val c1 = Vector.sub (cij, m)
                      val () =
                        if not (isZ c1) then
                          let val idx = m * d + k in
                            Array.update (rowBuf, idx, addK (Array.sub (rowBuf, idx), c1))
                          end
                        else ()
                      val c2 = Vector.sub (Vector.sub (Vector.sub (tbl, m), j), k)
                      val () =
                        if not (isZ c2) then
                          let val idx = i * d + m in
                            Array.update (rowBuf, idx, subK (Array.sub (rowBuf, idx), c2))
                          end
                        else ()
                      val c3 = Vector.sub (Vector.sub (Vector.sub (tbl, i), m), k)
                      val () =
                        if not (isZ c3) then
                          let val idx = j * d + m in
                            Array.update (rowBuf, idx, subK (Array.sub (rowBuf, idx), c3))
                          end
                        else ()
                    in
                      addTerms (m + 1)
                    end
                val () = addTerms 0
                val nonZero =
                  let
                    fun chk u = if u >= nVars then false else if not (isZ (Array.sub (rowBuf, u))) then true else chk (u + 1)
                  in
                    chk 0
                  end
                val _ =
                  if nonZero then
                    solverAddEq (solver, Array.tabulate (nVars, fn u => Array.sub (rowBuf, u)), z)
                  else true
              in
                loopIJK (i, j, k + 1)
              end
          val () = loopIJK (0, 1, 0)
        in
          List.map (fn v => matUnflatten (d, v)) (solverNullspace solver)
        end
    end

  (* ---- Finitely presented Lie algebras (Marshall Hall / Shirshov basis) ---- *)

  fun treeDeg (Gen _) : int = 1
    | treeDeg (Bracket (u, v)) = treeDeg u + treeDeg v

  fun cmpHall (a : hall_tree, b : hall_tree) : order =
    case Int.compare (treeDeg a, treeDeg b) of
      EQUAL =>
        (case (a, b) of
           (Gen i, Gen j) => Int.compare (i, j)
         | (Gen _, Bracket _) => LESS
         | (Bracket _, Gen _) => GREATER
         | (Bracket (u1, v1), Bracket (u2, v2)) =>
             (case cmpHall (u1, u2) of
                EQUAL => cmpHall (v1, v2)
              | ord => ord))
    | ord => ord

  fun isHallPair (u : hall_tree, v : hall_tree) : bool =
    cmpHall (u, v) = LESS andalso
    (case v of
       Gen _ => true
     | Bracket (w, _) => cmpHall (w, u) <> GREATER)

  fun validateTree (oper : string, numGens : int, t : hall_tree) : unit =
    case t of
      Gen i =>
        if i < 0 orelse i >= numGens then
          E.raiseError (E.Domain, oper,
            "generator index " ^ Int.toString i ^ " out of range 0.." ^ Int.toString (numGens - 1))
        else ()
    | Bracket (u, v) => (validateTree (oper, numGens, u); validateTree (oper, numGens, v))

  (* Merge two sorted Hall linear combinations. *)
  fun fpCombine (ctx : 'k RC.field_ctx) (xs : 'k fp_lie_elt, ys : 'k fp_lie_elt) : 'k fp_lie_elt =
    let
      val r = #ring ctx
      val addK = #add r
      val isZ = #isZero r
      fun merge ([], bs) = bs
        | merge (a, []) = a
        | merge ((c1, t1) :: a, (c2, t2) :: b) =
            (case cmpHall (t1, t2) of
               LESS => (c1, t1) :: merge (a, (c2, t2) :: b)
             | GREATER => (c2, t2) :: merge ((c1, t1) :: a, b)
             | EQUAL =>
                 let val s = addK (c1, c2) in
                   if isZ s then merge (a, b)
                   else (s, t1) :: merge (a, b)
                 end)
    in
      merge (xs, ys)
    end

  fun fpScale (ctx : 'k RC.field_ctx) (c : 'k, xs : 'k fp_lie_elt) : 'k fp_lie_elt =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val mulK = #mul r
    in
      if isZ c then []
      else List.map (fn (a, t) => (mulK (c, a), t)) xs
    end

  (* Expand bracket [a, b] of two Hall trees into a canonical sorted combination of Hall trees. *)
  fun expandHallBracket (ctx : 'k RC.field_ctx) (a : hall_tree, b : hall_tree) : 'k fp_lie_elt =
    let
      val r = #ring ctx
      val o1 = #one r
      val m1 = #neg r o1
    in
      case cmpHall (a, b) of
        EQUAL => []
      | GREATER => fpScale ctx (m1, expandHallBracket ctx (b, a))
      | LESS =>
          if isHallPair (a, b) then [(o1, Bracket (a, b))]
          else
            (case b of
               Gen _ => [(o1, Bracket (a, b))]
             | Bracket (w, z) =>
                 (* [a, [w, z]] = [[a, w], z] + [w, [a, z]] *)
                 let
                   val aw = expandHallBracket ctx (a, w)
                   val t1 =
                     List.foldl (fn ((c, t), acc) =>
                       fpCombine ctx (acc, fpScale ctx (c, expandHallBracket ctx (t, z)))) [] aw
                   val az = expandHallBracket ctx (a, z)
                   val t2 =
                     List.foldl (fn ((c, t), acc) =>
                       fpCombine ctx (acc, fpScale ctx (c, expandHallBracket ctx (w, t)))) [] az
                 in
                   fpCombine ctx (t1, t2)
                 end)
    end

  fun normalizeHallTree (ctx : 'k RC.field_ctx) (t : hall_tree) : 'k fp_lie_elt =
    case t of
      Gen i => [(#one (#ring ctx), Gen i)]
    | Bracket (u, v) =>
        let
          val nu = normalizeHallTree ctx u
          val nv = normalizeHallTree ctx v
        in
          List.foldl (fn ((c1, t1), acc1) =>
            List.foldl (fn ((c2, t2), acc2) =>
              let val c = #mul (#ring ctx) (c1, c2) in
                fpCombine ctx (acc2, fpScale ctx (c, expandHallBracket ctx (t1, t2)))
              end) acc1 nv) [] nu
        end

  fun normalizeFpElt (ctx : 'k RC.field_ctx) (elt : 'k fp_lie_elt) : 'k fp_lie_elt =
    List.foldl (fn ((c, t), acc) =>
      if #isZero (#ring ctx) c then acc
      else fpCombine ctx (acc, fpScale ctx (c, normalizeHallTree ctx t))) [] elt

  fun freeLie (ctx : 'k RC.field_ctx, vars : string vector) : 'k fp_lie =
    if Vector.length vars = 0 then
      E.raiseError (E.Domain, "LieAlg.freeLie", "generator list must be non-empty")
    else
      {field = ctx, vars = vars, rels = []}

  fun fpLie (ctx : 'k RC.field_ctx, vars : string vector, rels : 'k fp_lie_elt list) : 'k fp_lie =
    let
      val m = Vector.length vars
      val () =
        if m = 0 then
          E.raiseError (E.Domain, "LieAlg.fpLie", "generator list must be non-empty")
        else ()
      val () =
        List.app (fn rel =>
          List.app (fn (_, t) => validateTree ("LieAlg.fpLie", m, t)) rel) rels
    in
      {field = ctx, vars = vars, rels = rels}
    end

  fun hallBasis (bdg : budget) (numGens : int, maxDeg : int) : hall_tree list =
    if numGens < 1 orelse maxDeg < 0 then
      E.raiseError (E.Domain, "LieAlg.hallBasis", "numGens must be >= 1 and maxDeg >= 0")
    else if maxDeg = 0 then []
    else
      let
        val () = LieBudget.checkPbwDegree (bdg, "LieAlg.hallBasis", maxDeg)
        val maxTrees = #maxLieDim bdg
        val byDeg = Array.array (maxDeg + 1, [])
        val total = Array.array (1, 0)
        val deg1 = List.tabulate (numGens, fn i => Gen i)
        val () =
          if numGens > maxTrees then
            E.raiseError (E.Budget, "LieAlg.hallBasis", "Hall basis exceeds maxLieDim budget")
          else (
            Array.update (byDeg, 1, deg1);
            Array.update (total, 0, numGens)
          )
        fun buildDeg d =
          if d > maxDeg then ()
          else
            let
              fun collectPairs (du, acc) =
                if du > d div 2 then acc
                else
                  let
                    val dv = d - du
                    val us = Array.sub (byDeg, du)
                    val vs = Array.sub (byDeg, dv)
                    val acc' =
                      List.foldl (fn (u, a1) =>
                        List.foldl (fn (v, a2) =>
                          if isHallPair (u, v) then (
                            let val n = Array.sub (total, 0) + 1 in
                              if n > maxTrees then
                                E.raiseError (E.Budget, "LieAlg.hallBasis",
                                  "Hall basis size exceeds maxLieDim budget")
                              else (
                                Array.update (total, 0, n);
                                Bracket (u, v) :: a2
                              )
                            end
                          ) else a2) a1 vs) acc us
                  in
                    collectPairs (du + 1, acc')
                  end
              val degD = ListSort.sort cmpHall (collectPairs (1, []))
              val () = Array.update (byDeg, d, degD)
            in
              buildDeg (d + 1)
            end
        val () = buildDeg 2
        fun gather (d, acc) =
          if d > maxDeg then acc
          else gather (d + 1, acc @ Array.sub (byDeg, d))
      in
        gather (1, [])
      end

  fun fpTruncate (bdg : budget) (fp : 'k fp_lie, maxDeg : int)
      : ('k fp_truncation, 'k fp_truncation) E.decision =
    if maxDeg < 0 then
      E.raiseError (E.Domain, "LieAlg.fpTruncate", "maxDegree must be non-negative")
    else if maxDeg = 0 then
      E.Decided {
        maxDegree = 0,
        basis = Vector.fromList [],
        gradedDims = Vector.fromList [],
        lieAlgOpt = NONE
      }
    else
      let
        val () = LieBudget.checkPbwDegree (bdg, "LieAlg.fpTruncate", maxDeg)
        val ctx = #field fp
        val r = #ring ctx
        val z = #zero r
        val o1 = #one r
        val addK = #add r
        val subK = #sub r
        val mulK = #mul r
        val invK = #inv ctx
        val isZ = #isZero r
        val numGens = Vector.length (#vars fp)
        val capDim = #maxLieDim bdg

        (* Generate Hall trees degree by degree, stopping gracefully if free Lie basis overflows budget. *)
        val byDeg = Array.array (maxDeg + 1, [])
        fun genFree (d, countSoFar) =
          if d > maxDeg then (maxDeg, countSoFar, true)
          else if d = 1 then
            if numGens > capDim then (0, 0, false)
            else (
              Array.update (byDeg, 1, List.tabulate (numGens, fn i => Gen i));
              genFree (2, numGens)
            )
          else
            let
              fun collectPairs (du, cnt, acc, ok) =
                if not ok orelse du > d div 2 then (cnt, acc, ok)
                else
                  let
                    val dv = d - du
                    val us = Array.sub (byDeg, du)
                    val vs = Array.sub (byDeg, dv)
                    fun loopU ([], c, a, flag) = (c, a, flag)
                      | loopU (u :: uRest, c, a, flag) =
                          if not flag then (c, a, false)
                          else
                            let
                              fun loopV ([], c1, a1) = (c1, a1, true)
                                | loopV (v :: vRest, c1, a1) =
                                    if isHallPair (u, v) then
                                      if c1 + 1 > capDim then (c1, a1, false)
                                      else loopV (vRest, c1 + 1, Bracket (u, v) :: a1)
                                    else loopV (vRest, c1, a1)
                              val (c2, a2, flag2) = loopV (vs, c, a)
                            in
                              loopU (uRest, c2, a2, flag2)
                            end
                    val (cnt', acc', ok') = loopU (us, cnt, acc, true)
                  in
                    collectPairs (du + 1, cnt', acc', ok')
                  end
              val (cnt', rawD, ok') = collectPairs (1, countSoFar, [], true)
            in
              if not ok' then (d - 1, countSoFar, false)
              else (
                Array.update (byDeg, d, ListSort.sort cmpHall rawD);
                genFree (d + 1, cnt')
              )
            end
        val (reachedDeg, numTrees, completeFree) = genFree (1, 0)

        (* Assemble trees in ascending Hall order [0..numTrees-1]. *)
        val allTreesList =
          let
            fun gather (d, acc) =
              if d > reachedDeg then acc
              else gather (d + 1, acc @ Array.sub (byDeg, d))
          in
            gather (1, [])
          end
        val allTrees = Vector.fromList allTreesList

        (* Binary search in sorted allTrees *)
        fun findTreeIdx (t : hall_tree) : int option =
          let
            fun bs (lo, hi) =
              if lo > hi then NONE
              else
                let val mid = (lo + hi) div 2 in
                  case cmpHall (t, Vector.sub (allTrees, mid)) of
                    EQUAL => SOME mid
                  | LESS => bs (lo, mid - 1)
                  | GREATER => bs (mid + 1, hi)
                end
          in
            bs (0, numTrees - 1)
          end

        fun eltMaxDeg (elt : 'k fp_lie_elt) : int =
          List.foldl (fn ((_, t), m) => Int.max (treeDeg t, m)) 0 elt

        (* Normalize all input relations. *)
        val normRels = List.map (normalizeFpElt ctx) (#rels fp)
        val allRelsFit = List.all (fn rel => eltMaxDeg rel <= reachedDeg) normRels

        (* Reverse-order RREF ideal representation:
           Column c in 0..numTrees-1 corresponds to Hall tree index `revIdx(c) = numTrees - 1 - c`,
           so highest-degree trees are eliminated FIRST in terms of lower-degree surviving trees! *)
        val pivRows : 'k vector option Array.array = Array.array (numTrees, NONE)

        fun eltToRevVec (elt : 'k fp_lie_elt) : 'k Array.array =
          let
            val arr = Array.array (numTrees, z)
            val () =
              List.app (fn (c, t) =>
                case findTreeIdx t of
                  SOME idx =>
                    let val col = numTrees - 1 - idx in
                      Array.update (arr, col, addK (Array.sub (arr, col), c))
                    end
                | NONE => ()) elt
          in
            arr
          end

        fun revVecToElt (v : 'k vector) : 'k fp_lie_elt =
          let
            fun lp (col, acc) =
              if col >= numTrees then acc
              else
                let val c = Vector.sub (v, col) in
                  if isZ c then lp (col + 1, acc)
                  else lp (col + 1, (c, Vector.sub (allTrees, numTrees - 1 - col)) :: acc)
                end
          in
            lp (0, [])
          end

        (* Add a relation vector to the reverse-order RREF; returns SOME reducedRow if new pivot added. *)
        fun addIdealVec (arr : 'k Array.array) : 'k vector option =
          let
            fun reduce col =
              if col >= numTrees then NONE
              else
                let val c = Array.sub (arr, col) in
                  if isZ c then reduce (col + 1)
                  else
                    case Array.sub (pivRows, col) of
                      SOME pRow =>
                        let
                          fun elim j =
                            if j >= numTrees then ()
                            else
                              let val pj = Vector.sub (pRow, j) in
                                if not (isZ pj) then
                                  Array.update (arr, j, subK (Array.sub (arr, j), mulK (c, pj)))
                                else ();
                                elim (j + 1)
                              end
                          val () = elim col
                        in
                          reduce (col + 1)
                        end
                    | NONE =>
                        let
                          val invC = invK c
                          val normRow =
                            Vector.tabulate (numTrees, fn j =>
                              if j < col then z
                              else if j = col then o1
                              else mulK (invC, Array.sub (arr, j)))
                          val () = Array.update (pivRows, col, SOME normRow)
                        in
                          SOME normRow
                        end
                end
          in
            reduce 0
          end

        (* Seed with input relations of max degree <= reachedDeg and spin ideal via [h, v] with deg(h)+deg(v) <= reachedDeg. *)
        val initQueue =
          List.foldl (fn (rel, q) =>
            if List.null rel orelse eltMaxDeg rel > reachedDeg then q
            else
              case addIdealVec (eltToRevVec rel) of
                SOME row => revVecToElt row :: q
              | NONE => q) [] normRels

        fun spinIdeal [] = ()
          | spinIdeal (rel :: q) =
              let
                val dRel = eltMaxDeg rel
                val maxH = reachedDeg - dRel
                fun tryTrees (idx, added) =
                  if idx >= numTrees then added
                  else
                    let val h = Vector.sub (allTrees, idx) in
                      if treeDeg h > maxH then added
                      else
                        let
                          val br =
                            List.foldl (fn ((c, t), acc) =>
                              fpCombine ctx (acc, fpScale ctx (c, expandHallBracket ctx (h, t)))) [] rel
                        in
                          if List.null br then tryTrees (idx + 1, added)
                          else
                            case addIdealVec (eltToRevVec br) of
                              SOME row => tryTrees (idx + 1, revVecToElt row :: added)
                            | NONE => tryTrees (idx + 1, added)
                        end
                    end
                val added = if maxH >= 1 then tryTrees (0, []) else []
              in
                spinIdeal (q @ List.rev added)
              end
        val () = spinIdeal (List.rev initQueue)

        (* Back-substitute pivRows to full RREF so non-pivot coordinates are directly read off! *)
        val rrefPivs : 'k vector option Array.array =
          Array.tabulate (numTrees, fn i => Array.sub (pivRows, i))
        fun backElim col =
          if col < 0 then ()
          else (
            case Array.sub (rrefPivs, col) of
              NONE => ()
            | SOME row =>
                let
                  val work = Array.tabulate (numTrees, fn j => Vector.sub (row, j))
                  fun elimRight j =
                    if j >= numTrees then ()
                    else
                      let val c = Array.sub (work, j) in
                        if isZ c then elimRight (j + 1)
                        else
                          (case Array.sub (rrefPivs, j) of
                             NONE => elimRight (j + 1)
                           | SOME pRow =>
                               let
                                 fun subLoop k =
                                   if k >= numTrees then ()
                                   else
                                     let val pk = Vector.sub (pRow, k) in
                                       if not (isZ pk) then
                                         Array.update (work, k, subK (Array.sub (work, k), mulK (c, pk)))
                                       else ();
                                       subLoop (k + 1)
                                     end
                               in
                                 subLoop j;
                                 elimRight (j + 1)
                               end)
                      end
                  val () = elimRight (col + 1)
                in
                  Array.update (rrefPivs, col, SOME (Array.vector work))
                end;
            backElim (col - 1)
          )
        val () = backElim (numTrees - 1)

        (* Surviving basis trees in ascending Hall order (non-pivot columns). *)
        val survCols =
          let
            fun collect (idx, acc) =
              if idx >= numTrees then List.rev acc
              else
                let val col = numTrees - 1 - idx in
                  case Array.sub (rrefPivs, col) of
                    NONE => collect (idx + 1, idx :: acc)
                  | SOME _ => collect (idx + 1, acc)
                end
          in
            collect (0, [])
          end
        val survVec = Vector.fromList survCols
        val survTrees = Vector.map (fn idx => Vector.sub (allTrees, idx)) survVec
        val qDim = Vector.length survTrees

        (* Map tree index -> surviving basis index (or ~1 if eliminated). *)
        val treeToSurv = Array.array (numTrees, ~1)
        val () = Vector.appi (fn (bIdx, tIdx) => Array.update (treeToSurv, tIdx, bIdx)) survVec

        (* Reduce any fp_lie_elt (of max degree <= reachedDeg) into coordinates in survTrees. *)
        fun reduceToCoords (elt : 'k fp_lie_elt) : 'k vector =
          let
            val out = Array.array (qDim, z)
            val () =
              List.app (fn (c, t) =>
                case findTreeIdx t of
                  NONE => ()
                | SOME tIdx =>
                    let val col = numTrees - 1 - tIdx in
                      case Array.sub (rrefPivs, col) of
                        NONE =>
                          let val bIdx = Array.sub (treeToSurv, tIdx) in
                            Array.update (out, bIdx, addK (Array.sub (out, bIdx), c))
                          end
                      | SOME pRow =>
                          (* Tree tIdx = - sum_{j > col} pRow[j] * tree(numTrees - 1 - j) *)
                          Vector.appi (fn (bIdx, sIdx) =>
                            let
                              val sCol = numTrees - 1 - sIdx
                              val coeff = Vector.sub (pRow, sCol)
                            in
                              if not (isZ coeff) then
                                Array.update (out, bIdx, subK (Array.sub (out, bIdx), mulK (c, coeff)))
                              else ()
                            end) survVec
                    end) elt
          in
            Array.vector out
          end

        val gradedDims =
          let
            val counts = Array.array (reachedDeg, 0)
            val () =
              Vector.app (fn t =>
                let val d = treeDeg t - 1 in
                  Array.update (counts, d, Array.sub (counts, d) + 1)
                end) survTrees
          in
            Array.vector counts
          end

        (* Check if finite-dimensional quotient has stabilized:
           completeFree, allRelsFit, and top degree has 0 surviving basis vectors (so every [g_i, b] has degree <= reachedDeg). *)
        val topDim = if reachedDeg >= 1 then Vector.sub (gradedDims, reachedDeg - 1) else 0
        val lieAlgOpt : 'k t option =
          if completeFree andalso allRelsFit andalso topDim = 0 andalso qDim <= capDim then
            let
              (* Compute left-adjoint action L_{g_i}(b_j) = [g_i, b_j] on surviving basis B. *)
              val genAct : 'k vector vector vector =
                Vector.tabulate (numGens, fn g =>
                  Vector.tabulate (qDim, fn j =>
                    let
                      val bj = Vector.sub (survTrees, j)
                      val br = expandHallBracket ctx (Gen g, bj)
                    in
                      reduceToCoords br
                    end))
              fun applyGen (g : int, v : 'k vector) : 'k vector =
                let
                  val acts = Vector.sub (genAct, g)
                  val out = Array.array (qDim, z)
                  fun lp j =
                    if j >= qDim then ()
                    else
                      let val vj = Vector.sub (v, j) in
                        if isZ vj then lp (j + 1)
                        else
                          let val img = Vector.sub (acts, j) in
                            Vector.appi (fn (k, c) =>
                              if not (isZ c) then
                                Array.update (out, k, addK (Array.sub (out, k), mulK (vj, c)))
                              else ()) img;
                            lp (j + 1)
                          end
                      end
                  val () = lp 0
                in
                  Array.vector out
                end
              (* Recursively apply ad_t (left bracket [t, v]) using Jacobi:
                 [[u, w], v] = [u, [w, v]] - [w, [u, v]]. *)
              fun applyTree (Gen g, v) = applyGen (g, v)
                | applyTree (Bracket (u, w), v) =
                    vecSub ctx (applyTree (u, applyTree (w, v)),
                                applyTree (w, applyTree (u, v)))
              val tbl =
                Vector.tabulate (qDim, fn i =>
                  let val ti = Vector.sub (survTrees, i) in
                    Vector.tabulate (qDim, fn j =>
                      if i = j then zeroVec (ctx, qDim)
                      else applyTree (ti, basisVec (ctx, qDim, j)))
                  end)
            in
              (SOME (fromStructureConstants bdg (ctx, tbl))
               handle E.Error _ => NONE)
            end
          else NONE

        val trunc : 'k fp_truncation = {
          maxDegree = reachedDeg,
          basis = survTrees,
          gradedDims = gradedDims,
          lieAlgOpt = lieAlgOpt
        }
      in
        if completeFree then E.Decided trunc
        else
          E.Undetermined {
            reason = "free Hall basis exceeded maxLieDim budget at degree " ^ Int.toString (reachedDeg + 1),
            partial = trunc
          }
      end
end
