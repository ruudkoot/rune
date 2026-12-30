(* Right row-action modules over finite-dimensional algebras and group algebras
   (`H99`), represented by action matrices `[M_1, ..., M_r]` (`v |-> v * M_i`).

   Supports cyclic and subspace spinning via `SpinBasis`, submodules, quotients,
   basis change, direct sums, contragredient duals, tensor, exterior, and
   symmetric powers, restriction by words, induction from right coset
   transversals, exact `Hom` spaces (`AHom`/`GHom`) via `SparseExactCore`,
   and endomorphism algebras `End_A(M)`.

   Pure SML '97 with zero primitives, zero FFI, zero top-level open, and zero
   module-level mutable state.

   Implements: MOD_ALG *)

structure ModAlg :> MOD_ALG =
struct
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

  type 'k t = {
    field : 'k RingCtx.field_ctx,
    dim : int,
    gens : 'k MatCtx.mat list,
    isGroup : bool
  }

  type 'k subspace = {
    basis : 'k MatCtx.mat,
    pivots : int vector,
    dim : int,
    ambientDim : int
  }

  type 'k module_action = {
    dim : int,
    gens : 'k MatCtx.mat list
  }

  type 'k mod_hom = {
    domain : 'k t,
    codomain : 'k t,
    matrix : 'k MatCtx.mat
  }

  type 'k hom_space = {
    domain : 'k t,
    codomain : 'k t,
    dim : int,
    basis : 'k MatCtx.mat list,
    toHom : 'k vector -> 'k mod_hom
  }

  type 'k endo_ring = {
    module : 'k t,
    dim : int,
    basis : 'k MatCtx.mat list,
    mulTables : 'k MatCtx.mat vector
  }

  (* ---- Internal vector and matrix helpers ---- *)

  fun matDims (m : 'k MatCtx.mat) : int * int =
    let val r = Vector.length m in
      if r = 0 then (0, 0)
      else (r, Vector.length (Vector.sub (m, 0)))
    end

  fun zeroVec (r : 'k RingCtx.ring_ctx) (n : int) : 'k vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun unitVec (r : 'k RingCtx.ring_ctx) (n : int, idx : int) : 'k vector =
    Vector.tabulate (n, fn i => if i = idx then #one r else #zero r)

  fun zeroMat (r : 'k RingCtx.ring_ctx) (rows : int, cols : int) : 'k MatCtx.mat =
    if rows = 0 then Vector.fromList []
    else
      let val z = zeroVec r cols in
        Vector.tabulate (rows, fn _ => z)
      end

  fun idMat (r : 'k RingCtx.ring_ctx) (n : int) : 'k MatCtx.mat =
    Vector.tabulate (n, fn i => unitVec r (n, i))

  fun scaleMat (r : 'k RingCtx.ring_ctx) (c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun matAdd (r : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val rows = Vector.length a in
      if rows = 0 then Vector.fromList []
      else MatCtx.add r (a, b)
    end

  fun matMul (r : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val ra = Vector.length a
      val rb = Vector.length b
    in
      if ra = 0 then Vector.fromList []
      else if rb = 0 then
        (* ra x 0 times 0 x cb -> cannot infer cb without cols; caller handles 0-dim *)
        Vector.tabulate (ra, fn _ => Vector.fromList [])
      else
        let val cb = Vector.length (Vector.sub (b, 0)) in
          if cb = 0 then Vector.tabulate (ra, fn _ => Vector.fromList [])
          else MatCtx.mul r (a, b)
        end
    end

  fun matEqual (r : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let val ra = Vector.length a in
      ra = Vector.length b andalso
      let
        fun loopR i =
          if i >= ra then true
          else
            let
              val rowA = Vector.sub (a, i)
              val rowB = Vector.sub (b, i)
              val ca = Vector.length rowA
            in
              ca = Vector.length rowB andalso
              let
                fun loopC j =
                  if j >= ca then true
                  else #equal r (Vector.sub (rowA, j), Vector.sub (rowB, j)) andalso loopC (j + 1)
              in
                loopC 0 andalso loopR (i + 1)
              end
            end
      in
        loopR 0
      end
    end

  fun vecMatMul (r : 'k RingCtx.ring_ctx) (v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val n = Vector.length v
      val rm = Vector.length m
    in
      if n = 0 orelse rm = 0 then Vector.fromList []
      else
        let
          val cm = Vector.length (Vector.sub (m, 0))
          val acc = Array.array (cm, #zero r)
          fun addRow i =
            if i >= n then ()
            else
              let val vi = Vector.sub (v, i) in
                if #isZero r vi then addRow (i + 1)
                else
                  let
                    val row = Vector.sub (m, i)
                    fun addCol j =
                      if j >= cm then ()
                      else
                        (Array.update (acc, j,
                           #add r (Array.sub (acc, j), #mul r (vi, Vector.sub (row, j))));
                         addCol (j + 1))
                  in
                    addCol 0;
                    addRow (i + 1)
                  end
              end
          val () = addRow 0
        in
          Array.vector acc
        end
    end

  fun validateSquareMat (oper : string, d : int, m : 'k MatCtx.mat) : unit =
    let val r = Vector.length m in
      if d = 0 then
        if r = 0 then ()
        else MathError.raiseError (MathError.DimensionMismatch, oper, "expected 0x0 matrix")
      else if r <> d then
        MathError.raiseError
          (MathError.DimensionMismatch, oper,
           "expected " ^ Int.toString d ^ " rows, got " ^ Int.toString r)
      else
        let
          fun checkRows i =
            if i >= r then ()
            else
              let val c = Vector.length (Vector.sub (m, i)) in
                if c <> d then
                  MathError.raiseError
                    (MathError.DimensionMismatch, oper,
                     "expected " ^ Int.toString d ^ " columns, got " ^ Int.toString c)
                else checkRows (i + 1)
              end
        in
          checkRows 0
        end
    end

  fun validateRectMat (oper : string, expectedR : int, expectedC : int, m : 'k MatCtx.mat) : unit =
    let val r = Vector.length m in
      if expectedR = 0 then
        if r = 0 then ()
        else MathError.raiseError (MathError.DimensionMismatch, oper, "expected 0 rows")
      else if r <> expectedR then
        MathError.raiseError
          (MathError.DimensionMismatch, oper,
           "expected " ^ Int.toString expectedR ^ " rows, got " ^ Int.toString r)
      else
        let
          fun checkRows i =
            if i >= r then ()
            else
              let val c = Vector.length (Vector.sub (m, i)) in
                if c <> expectedC then
                  MathError.raiseError
                    (MathError.DimensionMismatch, oper,
                     "expected " ^ Int.toString expectedC ^ " columns, got " ^ Int.toString c)
                else checkRows (i + 1)
              end
        in
          checkRows 0
        end
    end

  fun checkSameField (oper : string, f1 : 'k RingCtx.field_ctx, f2 : 'k RingCtx.field_ctx) : unit =
    let
      val r1 = #ring f1
      val r2 = #ring f2
    in
      if #characteristic r1 <> #characteristic r2 then
        MathError.raiseError
          (MathError.RingMismatch, oper,
           "field characteristics differ ("
           ^ IntInf.toString (#characteristic r1) ^ " vs "
           ^ IntInf.toString (#characteristic r2) ^ ")")
      else ()
    end

  fun nonPivotColumns (d : int, pivs : int vector) : int vector =
    let
      val isPiv = Array.array (d, false)
      val () = Vector.app (fn p => Array.update (isPiv, p, true)) pivs
      fun collect (j, acc) =
        if j < 0 then Vector.fromList acc
        else if Array.sub (isPiv, j) then collect (j - 1, acc)
        else collect (j - 1, j :: acc)
    in
      collect (d - 1, [])
    end

  fun rrefSubspace (fctx : 'k RingCtx.field_ctx) (ambientDim : int, rows : 'k MatCtx.mat) : 'k subspace =
    if ambientDim = 0 orelse Vector.length rows = 0 then
      {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = ambientDim}
    else
      let
        val {echelon, pivots, rank, ...} = MatCtx.echelonForm fctx rows
        val basis = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
      in
        {basis = basis, pivots = pivots, dim = rank, ambientDim = ambientDim}
      end

  fun rowInSubspace (fctx : 'k RingCtx.field_ctx) (sub : 'k subspace, w : 'k vector) : bool =
    let
      val r = #ring fctx
      val d = #ambientDim sub
      val k = #dim sub
      val pivs = #pivots sub
      val basis = #basis sub
      val recon = Array.array (d, #zero r)
      fun accum j =
        if j >= k then ()
        else
          let val cj = Vector.sub (w, Vector.sub (pivs, j)) in
            if #isZero r cj then accum (j + 1)
            else
              let
                val brow = Vector.sub (basis, j)
                fun addC c =
                  if c >= d then ()
                  else
                    (Array.update (recon, c,
                       #add r (Array.sub (recon, c), #mul r (cj, Vector.sub (brow, c))));
                     addC (c + 1))
              in
                addC 0;
                accum (j + 1)
              end
          end
      val () = accum 0
      fun check c =
        if c >= d then true
        else #equal r (Array.sub (recon, c), Vector.sub (w, c)) andalso check (c + 1)
    in
      check 0
    end

  fun checkDimBudget (bdg : budget, oper : string, dimVal : IntInf.int) : int =
    let
      val maxAlg = IntInf.fromInt (#maxAlgDim bdg)
      val maxMat = IntInf.fromInt (#maxMatrixDim (#math bdg))
      val lim = IntInf.min (maxAlg, maxMat)
    in
      if IntInf.> (dimVal, lim) then
        MathError.raiseError
          (MathError.Budget, oper,
           "module dimension " ^ IntInf.toString dimVal
           ^ " exceeds budget " ^ IntInf.toString lim)
      else
        IntInf.toInt dimVal
    end

  (* ---- Construction and inspection ---- *)

  fun fromActionMatrices (ctx : 'k RingCtx.field_ctx, d : int, mats : 'k MatCtx.mat list) : 'k t =
    let
      val () =
        if d < 0 then
          MathError.raiseError (MathError.Domain, "ModAlg.fromActionMatrices", "dimension must be >= 0")
        else ()
      val () = List.app (fn m => validateSquareMat ("ModAlg.fromActionMatrices", d, m)) mats
    in
      {field = ctx, dim = d, gens = mats, isGroup = false}
    end

  fun fromGroupActionMatrices (ctx : 'k RingCtx.field_ctx, d : int, mats : 'k MatCtx.mat list) : 'k t =
    let
      val () =
        if d < 0 then
          MathError.raiseError (MathError.Domain, "ModAlg.fromGroupActionMatrices", "dimension must be >= 0")
        else ()
      fun checkGen m =
        let val () = validateSquareMat ("ModAlg.fromGroupActionMatrices", d, m) in
          if d = 0 then ()
          else
            case MatCtx.invOpt ctx m of
              SOME _ => ()
            | NONE =>
                MathError.raiseError
                  (MathError.Singular, "ModAlg.fromGroupActionMatrices",
                   "group action generator matrix is singular")
        end
      val () = List.app checkGen mats
    in
      {field = ctx, dim = d, gens = mats, isGroup = true}
    end

  fun trivialModule (ctx : 'k RingCtx.field_ctx, ng : int) : 'k t =
    if ng < 0 then
      MathError.raiseError (MathError.Domain, "ModAlg.trivialModule", "generator count must be >= 0")
    else
      let val oneM = idMat (#ring ctx) 1 in
        {field = ctx, dim = 1, gens = List.tabulate (ng, fn _ => oneM), isGroup = true}
      end

  fun regularModule (ctx : 'k RingCtx.field_ctx, rightMulTables : 'k MatCtx.mat vector) : 'k t =
    let
      val d = Vector.length rightMulTables
      val mats = Vector.foldr op:: [] rightMulTables
      val () = List.app (fn m => validateSquareMat ("ModAlg.regularModule", d, m)) mats
    in
      {field = ctx, dim = d, gens = mats, isGroup = false}
    end

  fun permToMatrix (r : 'k RingCtx.ring_ctx) (deg : int, p : Perm.t) : 'k MatCtx.mat =
    if deg = 0 then Vector.fromList []
    else
      Vector.tabulate (deg, fn i =>
        let val img = Perm.apply (p, i + 1) - 1 in
          unitVec r (deg, img)
        end)

  fun permutationModule (ctx : 'k RingCtx.field_ctx, deg : int, perms : Perm.t list) : 'k t =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "ModAlg.permutationModule", "degree must be >= 0")
        else ()
      val r = #ring ctx
      fun buildOne p =
        if Perm.degree p <> deg then
          MathError.raiseError
            (MathError.DimensionMismatch, "ModAlg.permutationModule",
             "permutation degree " ^ Int.toString (Perm.degree p)
             ^ " does not match " ^ Int.toString deg)
        else
          permToMatrix r (deg, p)
    in
      {field = ctx, dim = deg, gens = List.map buildOne perms, isGroup = true}
    end

  fun fromSpinAction (ctx : 'k RingCtx.field_ctx, act : 'k module_action) : 'k t =
    fromActionMatrices (ctx, #dim act, #gens act)

  fun toSpinAction (m : 'k t) : 'k module_action =
    {dim = #dim m, gens = #gens m}

  fun field (m : 'k t) : 'k RingCtx.field_ctx = #field m
  fun dim (m : 'k t) : int = #dim m
  fun numGens (m : 'k t) : int = List.length (#gens m)
  fun actionMatrices (m : 'k t) : 'k MatCtx.mat list = #gens m
  fun isGroupModule (m : 'k t) : bool = #isGroup m

  fun actRow (m : 'k t, v : 'k vector, genIdx : int) : 'k vector =
    let
      val d = #dim m
      val ng = List.length (#gens m)
    in
      if Vector.length v <> d then
        MathError.raiseError
          (MathError.DimensionMismatch, "ModAlg.actRow",
           "vector length " ^ Int.toString (Vector.length v)
           ^ " does not match module dim " ^ Int.toString d)
      else if genIdx < 0 orelse genIdx >= ng then
        MathError.raiseError
          (MathError.Domain, "ModAlg.actRow",
           "generator index " ^ Int.toString genIdx ^ " out of range")
      else if d = 0 then
        Vector.fromList []
      else
        vecMatMul (#ring (#field m)) (v, List.nth (#gens m, genIdx))
    end

  fun isSubmodule (m : 'k t, rows : 'k MatCtx.mat) : bool =
    let
      val d = #dim m
      val fctx = #field m
      val r = #ring fctx
      val numRows = Vector.length rows
      val () =
        let
          fun checkW i =
            if i >= numRows then ()
            else if Vector.length (Vector.sub (rows, i)) <> d then
              MathError.raiseError
                (MathError.DimensionMismatch, "ModAlg.isSubmodule",
                 "row width does not match module dimension")
            else checkW (i + 1)
        in
          checkW 0
        end
    in
      if numRows = 0 orelse d = 0 then true
      else
        let
          val sub = rrefSubspace fctx (d, rows)
          val basis = #basis sub
          val k = #dim sub
        in
          if k = 0 orelse k = d then true
          else
            List.all
              (fn g =>
                let
                  fun checkRow i =
                    if i >= k then true
                    else
                      rowInSubspace fctx (sub, vecMatMul r (Vector.sub (basis, i), g))
                      andalso checkRow (i + 1)
                in
                  checkRow 0
                end)
              (#gens m)
        end
    end

  (* ---- Submodules, spinning, quotients, and basis change ---- *)

  fun spinVector (m : 'k t, v : 'k vector) : 'k subspace =
    SpinBasis.spinVector (#field m) (toSpinAction m, v)

  fun spinSubspace (m : 'k t, rows : 'k MatCtx.mat) : 'k subspace =
    SpinBasis.spinSubspace (#field m) (toSpinAction m, rows)

  fun submodule (m : 'k t, sub : 'k subspace) : {subMod : 'k t, inclusion : 'k mod_hom} =
    let
      val fctx = #field m
      val subAct = SpinBasis.restrictToSubspace fctx (toSpinAction m, sub)
      val subMod : 'k t = {
        field = fctx,
        dim = #dim subAct,
        gens = #gens subAct,
        isGroup = #isGroup m
      }
      val inclusion : 'k mod_hom = {
        domain = subMod,
        codomain = m,
        matrix = #basis sub
      }
    in
      {subMod = subMod, inclusion = inclusion}
    end

  fun quotient (m : 'k t, sub : 'k subspace) : {quot : 'k t, projection : 'k mod_hom} =
    let
      val fctx = #field m
      val r = #ring fctx
      val d = #dim m
      val quotAct = SpinBasis.quotientBySubspace fctx (toSpinAction m, sub)
      val q = #dim quotAct
      val quotMod : 'k t = {
        field = fctx,
        dim = q,
        gens = #gens quotAct,
        isGroup = #isGroup m
      }
      val pivs = #pivots sub
      val basis = #basis sub
      val k = #dim sub
      val nonPivs = nonPivotColumns (d, pivs)
      (* Map each ambient column index 0..d-1 to either pivot row index or non-pivot index *)
      val pivRowOf = Array.array (d, ~1)
      val () =
        let
          fun fill i =
            if i >= k then ()
            else (Array.update (pivRowOf, Vector.sub (pivs, i), i); fill (i + 1))
        in
          fill 0
        end
      val nonPivIdxOf = Array.array (d, ~1)
      val () =
        let
          fun fill j =
            if j >= q then ()
            else (Array.update (nonPivIdxOf, Vector.sub (nonPivs, j), j); fill (j + 1))
        in
          fill 0
        end
      (* Projection matrix P (d x q):
         - For non-pivot row r = nonPivs[c], P[r] = e_c.
         - For pivot row r = pivs[p], e_r = -sum_c basis[p, nonPivs[c]] * e_c (mod sub). *)
      val projMat : 'k MatCtx.mat =
        if d = 0 then Vector.fromList []
        else
          Vector.tabulate (d, fn rowIdx =>
            let val pRow = Array.sub (pivRowOf, rowIdx) in
              if pRow >= 0 then
                let val brow = Vector.sub (basis, pRow) in
                  Vector.tabulate (q, fn c => #neg r (Vector.sub (brow, Vector.sub (nonPivs, c))))
                end
              else
                let val cIdx = Array.sub (nonPivIdxOf, rowIdx) in
                  unitVec r (q, cIdx)
                end
            end)
      val projection : 'k mod_hom = {
        domain = m,
        codomain = quotMod,
        matrix = projMat
      }
    in
      {quot = quotMod, projection = projection}
    end

  fun subspaceSum (m : 'k t, s1 : 'k subspace, s2 : 'k subspace) : 'k subspace =
    let
      val d = #dim m
      val () =
        if #ambientDim s1 <> d orelse #ambientDim s2 <> d then
          MathError.raiseError
            (MathError.DimensionMismatch, "ModAlg.subspaceSum",
             "subspace ambient dimension does not match module dimension")
        else ()
      val k1 = #dim s1
      val k2 = #dim s2
      val combined =
        Vector.tabulate (k1 + k2, fn i =>
          if i < k1 then Vector.sub (#basis s1, i)
          else Vector.sub (#basis s2, i - k1))
    in
      rrefSubspace (#field m) (d, combined)
    end

  fun subspaceMeet (m : 'k t, s1 : 'k subspace, s2 : 'k subspace) : 'k subspace =
    let
      val d = #dim m
      val () =
        if #ambientDim s1 <> d orelse #ambientDim s2 <> d then
          MathError.raiseError
            (MathError.DimensionMismatch, "ModAlg.subspaceMeet",
             "subspace ambient dimension does not match module dimension")
        else ()
    in
      if #dim s1 = 0 orelse #dim s2 = 0 then
        {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = d}
      else
        let val inter = MatCtx.intersect (#field m) (#basis s1, #basis s2) in
          rrefSubspace (#field m) (d, inter)
        end
    end

  fun changeBasis (m : 'k t, p : 'k MatCtx.mat) : 'k t =
    let
      val act' = SpinBasis.changeBasis (#field m) (toSpinAction m, p)
    in
      {field = #field m, dim = #dim act', gens = #gens act', isGroup = #isGroup m}
    end

  (* ---- Direct sum, dual, tensor, exterior, symmetric, restriction, induction ---- *)

  fun blockDiagMat (r : 'k RingCtx.ring_ctx) (dims : int list, mats : 'k MatCtx.mat list) : 'k MatCtx.mat =
    let
      val totalD = List.foldl op+ 0 dims
    in
      if totalD = 0 then Vector.fromList []
      else
        let
          val grid = Array.tabulate (totalD, fn _ => Array.array (totalD, #zero r))
          fun place ([], [], _) = ()
            | place (d :: ds, m :: ms, off) =
                let
                  fun copyR i =
                    if i >= d then ()
                    else
                      let
                        val srcRow = Vector.sub (m, i)
                        val dstRow = Array.sub (grid, off + i)
                        fun copyC j =
                          if j >= d then ()
                          else (Array.update (dstRow, off + j, Vector.sub (srcRow, j)); copyC (j + 1))
                      in
                        copyC 0;
                        copyR (i + 1)
                      end
                  val () = copyR 0
                in
                  place (ds, ms, off + d)
                end
            | place _ = ()
          val () = place (dims, mats, 0)
        in
          Vector.tabulate (totalD, fn i => Array.vector (Array.sub (grid, i)))
        end
    end

  fun directSum (mods : 'k t list)
      : {module : 'k t, embeddings : 'k mod_hom list, projections : 'k mod_hom list} =
    case mods of
      [] => MathError.raiseError (MathError.Domain, "ModAlg.directSum", "directSum requires at least one module")
    | m0 :: rest =>
        let
          val fctx = #field m0
          val r = #ring fctx
          val ng = List.length (#gens m0)
          val () =
            List.app
              (fn m =>
                (checkSameField ("ModAlg.directSum", fctx, #field m);
                 if List.length (#gens m) <> ng then
                   MathError.raiseError
                     (MathError.Domain, "ModAlg.directSum",
                      "generator counts differ across summands")
                 else ()))
              rest
          val dims = List.map #dim mods
          val totalD = List.foldl op+ 0 dims
          val genVecs = List.map (fn m => Vector.fromList (#gens m)) mods
          val sumGens =
            List.tabulate (ng, fn gi =>
              blockDiagMat r (dims, List.map (fn gv => Vector.sub (gv, gi)) genVecs))
          val sumMod : 'k t = {
            field = fctx,
            dim = totalD,
            gens = sumGens,
            isGroup = List.all #isGroup mods
          }
          fun buildMaps ([], _, embRev, projRev) = (List.rev embRev, List.rev projRev)
            | buildMaps (m :: ms, off, embRev, projRev) =
                let
                  val dk = #dim m
                  val embMat =
                    if dk = 0 then Vector.fromList []
                    else Vector.tabulate (dk, fn i => unitVec r (totalD, off + i))
                  val projMat =
                    if totalD = 0 then Vector.fromList []
                    else
                      Vector.tabulate (totalD, fn i =>
                        if i >= off andalso i < off + dk then unitVec r (dk, i - off)
                        else zeroVec r dk)
                  val emb = {domain = m, codomain = sumMod, matrix = embMat}
                  val proj = {domain = sumMod, codomain = m, matrix = projMat}
                in
                  buildMaps (ms, off + dk, emb :: embRev, proj :: projRev)
                end
          val (embs, projs) = buildMaps (mods, 0, [], [])
        in
          {module = sumMod, embeddings = embs, projections = projs}
        end

  fun dual (m : 'k t) : 'k t =
    let
      val act' =
        if #isGroup m then SpinBasis.dualAction (#field m) (toSpinAction m)
        else SpinBasis.transposeAction (toSpinAction m)
    in
      {field = #field m, dim = #dim act', gens = #gens act', isGroup = #isGroup m}
    end

  fun transposeModule (m : 'k t) : 'k t =
    let val act' = SpinBasis.transposeAction (toSpinAction m) in
      {field = #field m, dim = #dim act', gens = #gens act', isGroup = false}
    end

  fun tensorProduct (m1 : 'k t, m2 : 'k t) : 'k t =
    let
      val fctx = #field m1
      val r = #ring fctx
      val () = checkSameField ("ModAlg.tensorProduct", fctx, #field m2)
      val ng1 = List.length (#gens m1)
      val ng2 = List.length (#gens m2)
      val () =
        if ng1 <> ng2 then
          MathError.raiseError
            (MathError.Domain, "ModAlg.tensorProduct",
             "generator counts differ (" ^ Int.toString ng1 ^ " vs " ^ Int.toString ng2 ^ ")")
        else ()
      val d = #dim m1 * #dim m2
      fun kronPair (a, b) =
        if d = 0 then Vector.fromList []
        else MatCtx.kronecker r (a, b)
      val gens = ListPair.map kronPair (#gens m1, #gens m2)
    in
      {field = fctx, dim = d, gens = gens, isGroup = #isGroup m1 andalso #isGroup m2}
    end

  (* Strictly increasing k-tuples from {0, ..., n - 1} in lex order *)
  fun strictTuples (n : int, k : int) : int vector vector =
    let
      fun go (start, rem, accRev, out) =
        if rem = 0 then Vector.fromList (List.rev accRev) :: out
        else if n - start < rem then out
        else
          let
            val out1 = go (start + 1, rem, accRev, out)
          in
            go (start + 1, rem - 1, start :: accRev, out1)
          end
    in
      Vector.fromList (go (0, k, [], []))
    end

  fun subMinorDet (fctx : 'k RingCtx.field_ctx)
      (m : 'k MatCtx.mat, rows : int vector, cols : int vector) : 'k =
    let
      val r = #ring fctx
      val k = Vector.length rows
    in
      if k = 0 then #one r
      else if k = 1 then
        Vector.sub (Vector.sub (m, Vector.sub (rows, 0)), Vector.sub (cols, 0))
      else if k = 2 then
        let
          val r0 = Vector.sub (m, Vector.sub (rows, 0))
          val r1 = Vector.sub (m, Vector.sub (rows, 1))
          val c0 = Vector.sub (cols, 0)
          val c1 = Vector.sub (cols, 1)
        in
          #sub r (#mul r (Vector.sub (r0, c0), Vector.sub (r1, c1)),
                  #mul r (Vector.sub (r0, c1), Vector.sub (r1, c0)))
        end
      else
        let
          val subM =
            Vector.tabulate (k, fn i =>
              let val row = Vector.sub (m, Vector.sub (rows, i)) in
                Vector.tabulate (k, fn j => Vector.sub (row, Vector.sub (cols, j)))
              end)
        in
          MatCtx.det fctx subM
        end
    end

  fun exteriorPower (bdg : budget) (m : 'k t, k : int) : 'k t =
    let
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "ModAlg.exteriorPower", "power k must be >= 0")
        else ()
      val fctx = #field m
      val r = #ring fctx
      val n = #dim m
      val ng = List.length (#gens m)
    in
      if k = 0 then
        {field = fctx, dim = 1, gens = List.tabulate (ng, fn _ => idMat r 1), isGroup = #isGroup m}
      else if k > n then
        {field = fctx, dim = 0, gens = List.tabulate (ng, fn _ => Vector.fromList []), isGroup = #isGroup m}
      else if k = 1 then
        m
      else
        let
          val outDimInf = Comb.binomial (IntInf.fromInt n, k)
          val outDim = checkDimBudget (bdg, "ModAlg.exteriorPower", outDimInf)
          val tuples = strictTuples (n, k)
          fun compoundMat mat =
            Vector.tabulate (outDim, fn i =>
              let val rTup = Vector.sub (tuples, i) in
                Vector.tabulate (outDim, fn j =>
                  subMinorDet fctx (mat, rTup, Vector.sub (tuples, j)))
              end)
        in
          {field = fctx, dim = outDim, gens = List.map compoundMat (#gens m), isGroup = #isGroup m}
        end
    end

  (* Weakly increasing k-tuples from {0, ..., n - 1} in lex order *)
  fun weakTuples (n : int, k : int) : int vector vector =
    let
      fun go (start, rem, accRev, out) =
        if rem = 0 then Vector.fromList (List.rev accRev) :: out
        else if start >= n then out
        else
          let
            val out1 = go (start + 1, rem, accRev, out)
          in
            go (start, rem - 1, start :: accRev, out1)
          end
    in
      Vector.fromList (go (0, k, [], []))
    end

  fun compareIntVec (a : int vector, b : int vector) : order =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then EQUAL
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | c => c
    in
      go 0
    end

  structure IntVecOrdMap = OrdMapFn (type ord_key = int vector val compare = compareIntVec)

  fun symmetricPower (bdg : budget) (m : 'k t, k : int) : 'k t =
    let
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "ModAlg.symmetricPower", "power k must be >= 0")
        else ()
      val fctx = #field m
      val r = #ring fctx
      val n = #dim m
      val ng = List.length (#gens m)
    in
      if k = 0 then
        {field = fctx, dim = 1, gens = List.tabulate (ng, fn _ => idMat r 1), isGroup = #isGroup m}
      else if n = 0 then
        {field = fctx, dim = 0, gens = List.tabulate (ng, fn _ => Vector.fromList []), isGroup = #isGroup m}
      else if k = 1 then
        m
      else
        let
          val outDimInf = Comb.binomial (IntInf.fromInt (n + k - 1), k)
          val outDim = checkDimBudget (bdg, "ModAlg.symmetricPower", outDimInf)
          (* Basis indexed by weakly increasing k-tuples; represent monomials by exponent vectors of length n *)
          val tuples = weakTuples (n, k)
          fun tupleToExp (tup : int vector) : int vector =
            let
              val arr = Array.array (n, 0)
              val () = Vector.app (fn idx => Array.update (arr, idx, Array.sub (arr, idx) + 1)) tup
            in
              Array.vector arr
            end
          val expIndexMap =
            let
              fun build (i, mp) =
                if i >= outDim then mp
                else build (i + 1, IntVecOrdMap.insert (mp, tupleToExp (Vector.sub (tuples, i)), i))
            in
              build (0, IntVecOrdMap.empty)
            end
          (* Multiply homogeneous polynomial map (exp -> coeff) by linear form row[0..n-1] *)
          fun mulLinearForm (poly : 'k IntVecOrdMap.map, linRow : 'k vector) : 'k IntVecOrdMap.map =
            IntVecOrdMap.foldli
              (fn (expVec, coeff, acc0) =>
                let
                  fun addVar (j, acc) =
                    if j >= n then acc
                    else
                      let val cj = Vector.sub (linRow, j) in
                        if #isZero r cj then addVar (j + 1, acc)
                        else
                          let
                            val newExp = Vector.tabulate (n, fn t =>
                              if t = j then Vector.sub (expVec, t) + 1 else Vector.sub (expVec, t))
                            val prod = #mul r (coeff, cj)
                            val updated =
                              case IntVecOrdMap.find (acc, newExp) of
                                NONE => prod
                              | SOME old => #add r (old, prod)
                            val acc' =
                              if #isZero r updated then
                                IntVecOrdMap.remove (acc, newExp)
                              else
                                IntVecOrdMap.insert (acc, newExp, updated)
                          in
                            addVar (j + 1, acc')
                          end
                      end
                in
                  addVar (0, acc0)
                end)
              IntVecOrdMap.empty
              poly
          val zeroExp = Vector.tabulate (n, fn _ => 0)
          val onePoly = IntVecOrdMap.insert (IntVecOrdMap.empty, zeroExp, #one r)
          fun symMat (mat : 'k MatCtx.mat) : 'k MatCtx.mat =
            Vector.tabulate (outDim, fn i =>
              let
                val tup = Vector.sub (tuples, i)
                fun mulFactors (t, poly) =
                  if t >= k then poly
                  else mulFactors (t + 1, mulLinearForm (poly, Vector.sub (mat, Vector.sub (tup, t))))
                val finalPoly = mulFactors (0, onePoly)
                val outRow = Array.array (outDim, #zero r)
                val () =
                  IntVecOrdMap.appi
                    (fn (expV, c) =>
                      case IntVecOrdMap.find (expIndexMap, expV) of
                        SOME colIdx => Array.update (outRow, colIdx, c)
                      | NONE => ())
                    finalPoly
              in
                Array.vector outRow
              end)
        in
          {field = fctx, dim = outDim, gens = List.map symMat (#gens m), isGroup = #isGroup m}
        end
    end

  fun restrictByWords (m : 'k t, words : int list list) : 'k t =
    let
      val () =
        if not (#isGroup m) then
          MathError.raiseError
            (MathError.Domain, "ModAlg.restrictByWords",
             "restrictByWords requires a group module")
        else ()
      val fctx = #field m
      val r = #ring fctx
      val d = #dim m
      val gensVec = Vector.fromList (#gens m)
      val ng = Vector.length gensVec
      val invVec =
        Vector.tabulate (ng, fn i =>
          if d = 0 then Vector.fromList []
          else
            case MatCtx.invOpt fctx (Vector.sub (gensVec, i)) of
              SOME invM => invM
            | NONE =>
                MathError.raiseError
                  (MathError.Singular, "ModAlg.restrictByWords",
                   "group generator matrix is singular"))
      fun evalWord (w : int list) : 'k MatCtx.mat =
        if d = 0 then Vector.fromList []
        else
          let
            fun step (lit, acc) =
              if lit = 0 then
                MathError.raiseError
                  (MathError.Domain, "ModAlg.restrictByWords",
                   "word generator index 0 is invalid (expected signed 1-based index)")
              else
                let val idx = Int.abs lit - 1 in
                  if idx < 0 orelse idx >= ng then
                    MathError.raiseError
                      (MathError.Domain, "ModAlg.restrictByWords",
                       "word generator index " ^ Int.toString lit ^ " out of range")
                  else
                    let val factor = if lit > 0 then Vector.sub (gensVec, idx) else Vector.sub (invVec, idx) in
                      MatCtx.mul r (acc, factor)
                    end
                end
          in
            List.foldl step (idMat r d) w
          end
    in
      {field = fctx, dim = d, gens = List.map evalWord words, isGroup = true}
    end

  fun induce (bdg : budget) (gCtx : 'g RingCtx.group_ctx)
      {subMod : 'k t,
       evalSub : 'g -> 'k MatCtx.mat,
       inSub : 'g -> bool,
       groupGens : 'g list,
       cosetReps : 'g vector} : 'k t =
    let
      val fctx = #field subMod
      val r = #ring fctx
      val d = #dim subMod
      val m = Vector.length cosetReps
      val () =
        if m <= 0 then
          MathError.raiseError (MathError.Domain, "ModAlg.induce", "cosetReps must be non-empty")
        else ()
      val totalD = checkDimBudget (bdg, "ModAlg.induce", IntInf.* (IntInf.fromInt m, IntInf.fromInt d))
      val invReps = Vector.map (#inv gCtx) cosetReps
      fun buildGenMat (g : 'g) : 'k MatCtx.mat =
        if totalD = 0 then Vector.fromList []
        else
          let
            val grid = Array.tabulate (totalD, fn _ => Array.array (totalD, #zero r))
            fun fillBlockRow a =
              if a >= m then ()
              else
                let
                  val tag = #mul gCtx (Vector.sub (cosetReps, a), g)
                  fun findTarget (b, foundOpt) =
                    if b >= m then foundOpt
                    else
                      let val h = #mul gCtx (tag, Vector.sub (invReps, b)) in
                        if inSub h then
                          case foundOpt of
                            NONE => findTarget (b + 1, SOME (b, h))
                          | SOME _ =>
                              MathError.raiseError
                                (MathError.Domain, "ModAlg.induce",
                                 "cosetReps are not pairwise distinct right coset representatives")
                        else findTarget (b + 1, foundOpt)
                      end
                in
                  case findTarget (0, NONE) of
                    NONE =>
                      MathError.raiseError
                        (MathError.Domain, "ModAlg.induce",
                         "cosetReps do not form a complete right transversal for subgroup")
                  | SOME (b, h) =>
                      let
                        val hMat = evalSub h
                        val () = validateSquareMat ("ModAlg.induce", d, hMat)
                        val rowOff = a * d
                        val colOff = b * d
                        fun copyR i =
                          if i >= d then ()
                          else
                            let
                              val srcRow = Vector.sub (hMat, i)
                              val dstRow = Array.sub (grid, rowOff + i)
                              fun copyC j =
                                if j >= d then ()
                                else (Array.update (dstRow, colOff + j, Vector.sub (srcRow, j)); copyC (j + 1))
                            in
                              copyC 0;
                              copyR (i + 1)
                            end
                        val () = copyR 0
                      in
                        fillBlockRow (a + 1)
                      end
                end
            val () = fillBlockRow 0
          in
            Vector.tabulate (totalD, fn i => Array.vector (Array.sub (grid, i)))
          end
      val indGens = List.map buildGenMat groupGens
    in
      {field = fctx, dim = totalD, gens = indGens, isGroup = #isGroup subMod}
    end

  (* ---- Homomorphisms, kernels, images, Hom space, and Endomorphism ring ---- *)

  fun isModuleHom (m1 : 'k t, m2 : 'k t, mat : 'k MatCtx.mat) : bool =
    let
      val d1 = #dim m1
      val d2 = #dim m2
      val ng1 = List.length (#gens m1)
      val ng2 = List.length (#gens m2)
      val r = #ring (#field m1)
    in
      #characteristic r = #characteristic (#ring (#field m2)) andalso
      ng1 = ng2 andalso
      (if d1 = 0 then Vector.length mat = 0
       else
         Vector.length mat = d1 andalso
         Vector.all (fn row => Vector.length row = d2) mat) andalso
      (if d1 = 0 orelse d2 = 0 then true
       else
         ListPair.all
           (fn (g1, g2) => matEqual r (MatCtx.mul r (g1, mat), MatCtx.mul r (mat, g2)))
           (#gens m1, #gens m2))
    end

  fun composeHom (f : 'k mod_hom, g : 'k mod_hom) : 'k mod_hom =
    let
      val mid1 = #codomain f
      val mid2 = #domain g
      val () = checkSameField ("ModAlg.composeHom", #field mid1, #field mid2)
      val () =
        if #dim mid1 <> #dim mid2 orelse List.length (#gens mid1) <> List.length (#gens mid2) then
          MathError.raiseError
            (MathError.DimensionMismatch, "ModAlg.composeHom",
             "codomain of first hom does not match domain of second hom")
        else ()
      val r = #ring (#field (#domain f))
      val d1 = #dim (#domain f)
      val d2 = #dim mid1
      val d3 = #dim (#codomain g)
      val compMat =
        if d1 = 0 then Vector.fromList []
        else if d2 = 0 then zeroMat r (d1, d3)
        else if d3 = 0 then Vector.tabulate (d1, fn _ => Vector.fromList [])
        else MatCtx.mul r (#matrix f, #matrix g)
    in
      {domain = #domain f, codomain = #codomain g, matrix = compMat}
    end

  fun kernelOfHom (f : 'k mod_hom) : 'k subspace =
    let
      val dom = #domain f
      val cod = #codomain f
      val d1 = #dim dom
      val d2 = #dim cod
      val fctx = #field dom
      val r = #ring fctx
    in
      if d1 = 0 then
        {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = 0}
      else if d2 = 0 then
        {basis = idMat r d1, pivots = Vector.tabulate (d1, fn i => i), dim = d1, ambientDim = d1}
      else
        rrefSubspace fctx (d1, MatCtx.ker fctx (#matrix f))
    end

  fun imageOfHom (f : 'k mod_hom) : 'k subspace =
    let
      val dom = #domain f
      val cod = #codomain f
      val d1 = #dim dom
      val d2 = #dim cod
      val fctx = #field cod
    in
      if d1 = 0 orelse d2 = 0 then
        {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = d2}
      else
        rrefSubspace fctx (d2, MatCtx.image fctx (#matrix f))
    end

  fun homSpace (bdg : budget) (m1 : 'k t, m2 : 'k t) : 'k hom_space =
    let
      val fctx = #field m1
      val r = #ring fctx
      val () = checkSameField ("ModAlg.homSpace", fctx, #field m2)
      val ng1 = List.length (#gens m1)
      val ng2 = List.length (#gens m2)
      val () =
        if ng1 <> ng2 then
          MathError.raiseError
            (MathError.Domain, "ModAlg.homSpace",
             "generator counts differ (" ^ Int.toString ng1 ^ " vs " ^ Int.toString ng2 ^ ")")
        else ()
      val d1 = #dim m1
      val d2 = #dim m2
      val numVars = d1 * d2
      val maxVars = #maxAlgDim bdg * #maxAlgDim bdg
      val () =
        if numVars > Int.max (maxVars, 4096) then
          MathError.raiseError
            (MathError.Budget, "ModAlg.homSpace",
             "Hom system variables " ^ Int.toString numVars ^ " exceed budget")
        else ()
      fun makeToHom (basisList : 'k MatCtx.mat list) : 'k vector -> 'k mod_hom =
        let
          val bVec = Vector.fromList basisList
          val bLen = Vector.length bVec
        in
          fn coeffs =>
            if Vector.length coeffs <> bLen then
              MathError.raiseError
                (MathError.DimensionMismatch, "ModAlg.homSpace.toHom",
                 "coordinate vector length does not match Hom dimension")
            else
              let
                fun sumMats (i, acc) =
                  if i >= bLen then acc
                  else
                    let val ci = Vector.sub (coeffs, i) in
                      if #isZero r ci then sumMats (i + 1, acc)
                      else sumMats (i + 1, matAdd r (acc, scaleMat r (ci, Vector.sub (bVec, i))))
                    end
                val mat = sumMats (0, zeroMat r (d1, d2))
              in
                {domain = m1, codomain = m2, matrix = mat}
              end
        end
    in
      if d1 = 0 orelse d2 = 0 then
        {domain = m1, codomain = m2, dim = 0, basis = [], toHom = makeToHom []}
      else if ng1 = 0 then
        let
          val basis =
            List.tabulate (numVars, fn idx =>
              let
                val a = idx div d2
                val b = idx mod d2
              in
                Vector.tabulate (d1, fn i =>
                  if i = a then unitVec r (d2, b) else zeroVec r d2)
              end)
        in
          {domain = m1, codomain = m2, dim = numVars, basis = basis, toHom = makeToHom basis}
        end
      else
        let
          (* Linear system for M_g * X - X * N_g = 0 on unknowns x_{a, b} at column a * d2 + b.
             Equation (g, p, q) at row g * (d1 * d2) + p * d2 + q:
               sum_k M_g[p, k] * x_{k, q} - sum_l N_g[l, q] * x_{p, l} = 0 *)
          val numRows = ng1 * numVars
          fun collectTrips ([], [], _, acc) = acc
            | collectTrips (gMat :: gs1, hMat :: gs2, gIdx, acc0) =
                let
                  val rowBase = gIdx * numVars
                  fun loopP (p, acc1) =
                    if p >= d1 then acc1
                    else
                      let
                        val mRow = Vector.sub (gMat, p)
                        fun loopQ (q, acc2) =
                          if q >= d2 then acc2
                          else
                            let
                              val eqRow = rowBase + p * d2 + q
                              fun addM (k, acc3) =
                                if k >= d1 then acc3
                                else
                                  let val mpk = Vector.sub (mRow, k) in
                                    if #isZero r mpk then addM (k + 1, acc3)
                                    else addM (k + 1, (eqRow, k * d2 + q, mpk) :: acc3)
                                  end
                              fun addN (l, acc4) =
                                if l >= d2 then acc4
                                else
                                  let val nlq = Vector.sub (Vector.sub (hMat, l), q) in
                                    if #isZero r nlq then addN (l + 1, acc4)
                                    else addN (l + 1, (eqRow, p * d2 + l, #neg r nlq) :: acc4)
                                  end
                            in
                              loopQ (q + 1, addN (0, addM (0, acc2)))
                            end
                      in
                        loopP (p + 1, loopQ (0, acc1))
                      end
                in
                  collectTrips (gs1, gs2, gIdx + 1, loopP (0, acc0))
                end
            | collectTrips _ = []
          val trips = collectTrips (#gens m1, #gens m2, 0, [])
          val csr = SparseExactCore.fromTriplets r {rows = numRows, cols = numVars, entries = trips}
          val sparseBdg : SparseExactCore.budget = {
            maxNnz = Int.max (#maxNnz SparseExactCore.defaultBudget, numRows * (d1 + d2) * 4 + 1024),
            maxFillFactor = #maxFillFactor SparseExactCore.defaultBudget,
            maxIters = Int.max (#maxIters SparseExactCore.defaultBudget, #maxIters (#math bdg))
          }
          val nullVecs = SparseExactCore.rightNullspace sparseBdg fctx csr
          fun vecToMat (v : 'k vector) : 'k MatCtx.mat =
            Vector.tabulate (d1, fn i =>
              Vector.tabulate (d2, fn j => Vector.sub (v, i * d2 + j)))
          val basis = List.map vecToMat nullVecs
        in
          {domain = m1, codomain = m2, dim = List.length basis, basis = basis, toHom = makeToHom basis}
        end
    end

  fun endomorphismRing (bdg : budget) (m : 'k t) : 'k endo_ring =
    let
      val fctx = #field m
      val r = #ring fctx
      val d = #dim m
      val hs = homSpace bdg (m, m)
      val e = #dim hs
      val basis = #basis hs
    in
      if e = 0 then
        {module = m, dim = 0, basis = [], mulTables = Vector.fromList []}
      else
        let
          val bVec = Vector.fromList basis
          val dd = d * d
          fun flattenMat (mat : 'k MatCtx.mat) : 'k vector =
            Vector.tabulate (dd, fn idx =>
              Vector.sub (Vector.sub (mat, idx div d), idx mod d))
          val flatRows = Vector.tabulate (e, fn k => flattenMat (Vector.sub (bVec, k)))
          val {pivots, ...} = MatCtx.echelonForm fctx flatRows
          (* Extract invertible e x e submatrix at pivot columns of flatRows *)
          val pivSub =
            Vector.tabulate (e, fn k =>
              let val row = Vector.sub (flatRows, k) in
                Vector.tabulate (e, fn t => Vector.sub (row, Vector.sub (pivots, t)))
              end)
          val pivInv =
            case MatCtx.invOpt fctx pivSub of
              SOME invM => invM
            | NONE =>
                MathError.raiseError
                  (MathError.Singular, "ModAlg.endomorphismRing",
                   "internal endomorphism basis matrix singular")
          fun coordsOf (mat : 'k MatCtx.mat) : 'k vector =
            let
              val proj = Vector.tabulate (e, fn t =>
                let val idx = Vector.sub (pivots, t) in
                  Vector.sub (Vector.sub (mat, idx div d), idx mod d)
                end)
            in
              vecMatMul r (proj, pivInv)
            end
          (* Right multiplication table R_j: row i is coords of B_i * B_j *)
          val mulTables =
            Vector.tabulate (e, fn j =>
              let val bj = Vector.sub (bVec, j) in
                Vector.tabulate (e, fn i =>
                  coordsOf (MatCtx.mul r (Vector.sub (bVec, i), bj)))
              end)
        in
          {module = m, dim = e, basis = basis, mulTables = mulTables}
        end
    end
end
