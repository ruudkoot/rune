(* Finite-field row-module spin, Holt-Rees Norton irreducibility splitting,
   composition series, module isomorphism, endomorphism algebras, and classical
   invariant form detection over `RingCtx.field_ctx` and `RingCtx.finite_field_ctx`.

   Implements: SPIN_BASIS *)
structure SpinBasis :> SPIN_BASIS =
struct
  type budget = GroupBudget.t

  type 'a subspace = {
    basis : 'a MatCtx.mat,
    pivots : int vector,
    dim : int,
    ambientDim : int
  }

  type 'a module_action = {
    dim : int,
    gens : 'a MatCtx.mat list
  }

  datatype 'a split_result =
      Irreducible
    | ProperSubmodule of 'a subspace

  datatype form_kind =
      SymplecticForm
    | UnitaryForm
    | OrthogonalPlus
    | OrthogonalMinus
    | OrthogonalZero

  type 'a comp_factor = {
    action : 'a module_action,
    mult : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Core vector and matrix helpers ---- *)

  fun matDims (m : 'a MatCtx.mat) : int * int =
    let val r = Vector.length m in
      if r = 0 then (0, 0)
      else (r, Vector.length (Vector.sub (m, 0)))
    end

  fun zeroVec (r : 'a RingCtx.ring_ctx) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun unitVec (r : 'a RingCtx.ring_ctx) (n : int, idx : int) : 'a vector =
    Vector.tabulate (n, fn i => if i = idx then #one r else #zero r)

  fun zeroMat (r : 'a RingCtx.ring_ctx) (m : int, n : int) : 'a MatCtx.mat =
    let val z = zeroVec r n in
      Vector.tabulate (m, fn _ => z)
    end

  fun idMat (r : 'a RingCtx.ring_ctx) (n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i => unitVec r (n, i))

  fun scaleMat (r : 'a RingCtx.ring_ctx) (c : 'a, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun isZeroMat (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    Vector.all (fn row => Vector.all (#isZero r) row) m

  fun matEqual (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let val ra = Vector.length a in
      ra = Vector.length b andalso
      let
        fun goR i =
          if i >= ra then true
          else
            let
              val rowA = Vector.sub (a, i)
              val rowB = Vector.sub (b, i)
              val ca = Vector.length rowA
            in
              ca = Vector.length rowB andalso
              let
                fun goC j =
                  if j >= ca then true
                  else #equal r (Vector.sub (rowA, j), Vector.sub (rowB, j)) andalso goC (j + 1)
              in
                goC 0 andalso goR (i + 1)
              end
            end
      in
        goR 0
      end
    end

  fun vecEqual (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : bool =
    let val n = Vector.length u in
      n = Vector.length v andalso
      let
        fun go i =
          if i >= n then true
          else #equal r (Vector.sub (u, i), Vector.sub (v, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun vecMatMul (r : 'a RingCtx.ring_ctx) (v : 'a vector, m : 'a MatCtx.mat) : 'a vector =
    let
      val n = Vector.length v
      val rm = Vector.length m
    in
      if rm = 0 then Vector.fromList []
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
                        (Array.update (acc, j, #add r (Array.sub (acc, j), #mul r (vi, Vector.sub (row, j))));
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

  fun validateAction (oper : string, act : 'a module_action) : unit =
    let
      val d = #dim act
      val () =
        if d < 0 then
          MathError.raiseError (MathError.Domain, oper, "module dimension must be >= 0")
        else ()
      fun checkGen m =
        let val (r, c) = matDims m in
          if d = 0 then
            if r = 0 then ()
            else MathError.raiseError (MathError.DimensionMismatch, oper, "expected 0x0 matrix")
          else if r <> d orelse c <> d then
            MathError.raiseError
              (MathError.DimensionMismatch, oper,
               "generator matrix dimensions " ^ Int.toString r ^ "x" ^ Int.toString c
               ^ " do not match module dim " ^ Int.toString d)
          else ()
        end
    in
      List.app checkGen (#gens act)
    end

  (* ---- Incremental row-echelon builder ---- *)

  fun rrefFromPivotArray (fctx : 'a RingCtx.field_ctx)
      (d : int, pivArr : ('a vector option) array) : 'a subspace =
    let
      val r = #ring fctx
      (* Collect pivot indices in ascending order *)
      fun collectPivs (j, acc) =
        if j < 0 then acc
        else
          case Array.sub (pivArr, j) of
            NONE => collectPivs (j - 1, acc)
          | SOME _ => collectPivs (j - 1, j :: acc)
      val pivList = collectPivs (d - 1, [])
      val k = List.length pivList
      val pivVec = Vector.fromList pivList
      val rows = Array.tabulate (k, fn idx =>
        case Array.sub (pivArr, Vector.sub (pivVec, idx)) of
          SOME row => Array.tabulate (d, fn c => Vector.sub (row, c))
        | NONE => Array.array (d, #zero r))
      (* Back-substitute upwards so every pivot column has 0 above its pivot *)
      fun backSub i =
        if i < 0 then ()
        else
          let
            val pivCol = Vector.sub (pivVec, i)
            val pivRow = Array.sub (rows, i)
            fun clearAbove up =
              if up < 0 then ()
              else
                let
                  val upRow = Array.sub (rows, up)
                  val factor = Array.sub (upRow, pivCol)
                in
                  if not (#isZero r factor) then
                    let
                      fun subCols c =
                        if c >= d then ()
                        else
                          (Array.update (upRow, c,
                             #sub r (Array.sub (upRow, c), #mul r (factor, Array.sub (pivRow, c))));
                           subCols (c + 1))
                    in
                      subCols pivCol
                    end
                  else ();
                  clearAbove (up - 1)
                end
          in
            clearAbove (i - 1);
            backSub (i - 1)
          end
      val () = backSub (k - 1)
      val basis = Vector.tabulate (k, fn i => Array.vector (Array.sub (rows, i)))
    in
      {basis = basis, pivots = pivVec, dim = k, ambientDim = d}
    end

  (* Reduce `v` against `pivArr`; if nonzero residual remains, normalize and insert it.
     Returns `SOME normalizedRow` iff `v` increased the dimension. *)
  fun siftAndInsert (fctx : 'a RingCtx.field_ctx)
      (d : int, pivArr : ('a vector option) array, v : 'a vector) : 'a vector option =
    let
      val r = #ring fctx
      val work = Array.tabulate (d, fn j => Vector.sub (v, j))
      fun reduce j =
        if j >= d then ~1
        else
          let val wj = Array.sub (work, j) in
            if #isZero r wj then reduce (j + 1)
            else
              case Array.sub (pivArr, j) of
                NONE => j
              | SOME pRow =>
                  let
                    fun subCol c =
                      if c >= d then ()
                      else
                        (Array.update (work, c,
                           #sub r (Array.sub (work, c), #mul r (wj, Vector.sub (pRow, c))));
                         subCol (c + 1))
                  in
                    subCol j;
                    reduce (j + 1)
                  end
          end
      val pCol = reduce 0
    in
      if pCol < 0 then NONE
      else
        let
          val invLead = #inv fctx (Array.sub (work, pCol))
          fun scaleCol c =
            if c >= d then ()
            else
              (Array.update (work, c, #mul r (invLead, Array.sub (work, c)));
               scaleCol (c + 1))
          val () = scaleCol pCol
          val normVec = Array.vector work
          val () = Array.update (pivArr, pCol, SOME normVec)
        in
          SOME normVec
        end
    end

  fun subspaceFromRows (fctx : 'a RingCtx.field_ctx) (d : int, rows : 'a MatCtx.mat) : 'a subspace =
    let
      val pivArr : ('a vector option) array = Array.array (d, NONE)
      val m = Vector.length rows
      fun insertAll i =
        if i >= m then ()
        else
          (ignore (siftAndInsert fctx (d, pivArr, Vector.sub (rows, i)));
           insertAll (i + 1))
      val () = insertAll 0
    in
      rrefFromPivotArray fctx (d, pivArr)
    end

  (* ---- Subspace spinning and basis change ---- *)

  fun spinSeeds (fctx : 'a RingCtx.field_ctx) (act : 'a module_action, seeds : 'a vector list) : 'a subspace =
    let
      val d = #dim act
      val r = #ring fctx
      val pivArr : ('a vector option) array = Array.array (d, NONE)
      fun seedAll ([], q, dim) = (q, dim)
        | seedAll (v :: vs, q, dim) =
            if dim >= d then (q, dim)
            else
              case siftAndInsert fctx (d, pivArr, v) of
                NONE => seedAll (vs, q, dim)
              | SOME nv => seedAll (vs, nv :: q, dim + 1)
      val (initQ, initDim) = seedAll (seeds, [], 0)
      val gens = #gens act
      fun bfs (front, back, dim) =
        if dim >= d then ()
        else
          case (front, back) of
            ([], []) => ()
          | ([], _) => bfs (List.rev back, [], dim)
          | (u :: rest, _) =>
              let
                fun applyGens ([], bk, dm) = bfs (rest, bk, dm)
                  | applyGens (g :: gs, bk, dm) =
                      if dm >= d then ()
                      else
                        let val w = vecMatMul r (u, g) in
                          case siftAndInsert fctx (d, pivArr, w) of
                            NONE => applyGens (gs, bk, dm)
                          | SOME nw => applyGens (gs, nw :: bk, dm + 1)
                        end
              in
                applyGens (gens, back, dim)
              end
      val () = bfs (List.rev initQ, [], initDim)
    in
      rrefFromPivotArray fctx (d, pivArr)
    end

  fun spinVector (fctx : 'a RingCtx.field_ctx) (act : 'a module_action, v : 'a vector) : 'a subspace =
    let
      val () = validateAction ("SpinBasis.spinVector", act)
    in
      if Vector.length v <> #dim act then
        MathError.raiseError
          (MathError.DimensionMismatch, "SpinBasis.spinVector",
           "vector length " ^ Int.toString (Vector.length v)
           ^ " does not match module dim " ^ Int.toString (#dim act))
      else
        spinSeeds fctx (act, [v])
    end

  fun spinSubspace (fctx : 'a RingCtx.field_ctx) (act : 'a module_action, rows : 'a MatCtx.mat) : 'a subspace =
    let
      val () = validateAction ("SpinBasis.spinSubspace", act)
      val d = #dim act
      val m = Vector.length rows
      fun collect (i, acc) =
        if i >= m then List.rev acc
        else
          let val row = Vector.sub (rows, i) in
            if Vector.length row <> d then
              MathError.raiseError
                (MathError.DimensionMismatch, "SpinBasis.spinSubspace",
                 "row width " ^ Int.toString (Vector.length row)
                 ^ " does not match module dim " ^ Int.toString d)
            else collect (i + 1, row :: acc)
          end
    in
      spinSeeds fctx (act, collect (0, []))
    end

  fun transposeAction (act : 'a module_action) : 'a module_action =
    let
      val () = validateAction ("SpinBasis.transposeAction", act)
    in
      {dim = #dim act, gens = List.map MatCtx.transpose (#gens act)}
    end

  fun dualAction (fctx : 'a RingCtx.field_ctx) (act : 'a module_action) : 'a module_action =
    let
      val () = validateAction ("SpinBasis.dualAction", act)
      fun invertTrans g =
        if #dim act = 0 then g
        else
          case MatCtx.invOpt fctx g of
            NONE =>
              MathError.raiseError
                (MathError.Singular, "SpinBasis.dualAction",
                 "generator matrix is singular")
          | SOME gInv => MatCtx.transpose gInv
    in
      {dim = #dim act, gens = List.map invertTrans (#gens act)}
    end

  fun checkInvarianceAndCoords (fctx : 'a RingCtx.field_ctx)
      (oper : string, sub : 'a subspace, w : 'a vector) : 'a vector =
    let
      val r = #ring fctx
      val k = #dim sub
      val d = #ambientDim sub
      val pivs = #pivots sub
      val basis = #basis sub
      val coords = Vector.tabulate (k, fn j => Vector.sub (w, Vector.sub (pivs, j)))
      val recon = Array.array (d, #zero r)
      fun accum j =
        if j >= k then ()
        else
          let val cj = Vector.sub (coords, j) in
            if #isZero r cj then accum (j + 1)
            else
              let
                val brow = Vector.sub (basis, j)
                fun addC c =
                  if c >= d then ()
                  else
                    (Array.update (recon, c, #add r (Array.sub (recon, c), #mul r (cj, Vector.sub (brow, c))));
                     addC (c + 1))
              in
                addC 0;
                accum (j + 1)
              end
          end
      val () = accum 0
      fun verify c =
        if c >= d then ()
        else if not (#equal r (Array.sub (recon, c), Vector.sub (w, c))) then
          MathError.raiseError
            (MathError.Domain, oper, "subspace is not invariant under module action")
        else verify (c + 1)
      val () = verify 0
    in
      coords
    end

  fun restrictToSubspace (fctx : 'a RingCtx.field_ctx)
      (act : 'a module_action, sub : 'a subspace) : 'a module_action =
    let
      val () = validateAction ("SpinBasis.restrictToSubspace", act)
      val () =
        if #ambientDim sub <> #dim act then
          MathError.raiseError
            (MathError.DimensionMismatch, "SpinBasis.restrictToSubspace",
             "subspace ambient dimension does not match module dimension")
        else ()
      val r = #ring fctx
      val k = #dim sub
      val basis = #basis sub
      fun restrictGen g =
        if k = 0 then Vector.fromList []
        else
          Vector.tabulate (k, fn i =>
            let val w = vecMatMul r (Vector.sub (basis, i), g) in
              checkInvarianceAndCoords fctx ("SpinBasis.restrictToSubspace", sub, w)
            end)
    in
      {dim = k, gens = List.map restrictGen (#gens act)}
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

  fun quotientBySubspace (fctx : 'a RingCtx.field_ctx)
      (act : 'a module_action, sub : 'a subspace) : 'a module_action =
    let
      val () = validateAction ("SpinBasis.quotientBySubspace", act)
      val () =
        if #ambientDim sub <> #dim act then
          MathError.raiseError
            (MathError.DimensionMismatch, "SpinBasis.quotientBySubspace",
             "subspace ambient dimension does not match module dimension")
        else ()
      val r = #ring fctx
      val d = #dim act
      val k = #dim sub
      val basis = #basis sub
      val pivs = #pivots sub
      (* Verify sub is invariant under all generators *)
      val () =
        List.app
          (fn g =>
            Vector.app
              (fn brow => ignore (checkInvarianceAndCoords fctx ("SpinBasis.quotientBySubspace", sub, vecMatMul r (brow, g))))
              basis)
          (#gens act)
      val nonPivs = nonPivotColumns (d, pivs)
      val q = Vector.length nonPivs
      fun quotGen g =
        if q = 0 then Vector.fromList []
        else
          Vector.tabulate (q, fn i =>
            let
              val colIdx = Vector.sub (nonPivs, i)
              val w0 = Vector.sub (g, colIdx)
              val work = Array.tabulate (d, fn c => Vector.sub (w0, c))
              fun reduceBasis j =
                if j >= k then ()
                else
                  let
                    val pCol = Vector.sub (pivs, j)
                    val coeff = Array.sub (work, pCol)
                  in
                    if not (#isZero r coeff) then
                      let
                        val brow = Vector.sub (basis, j)
                        fun subCol c =
                          if c >= d then ()
                          else
                            (Array.update (work, c, #sub r (Array.sub (work, c), #mul r (coeff, Vector.sub (brow, c))));
                             subCol (c + 1))
                      in
                        subCol 0
                      end
                    else ();
                    reduceBasis (j + 1)
                  end
              val () = reduceBasis 0
            in
              Vector.tabulate (q, fn j => Array.sub (work, Vector.sub (nonPivs, j)))
            end)
    in
      {dim = q, gens = List.map quotGen (#gens act)}
    end

  fun changeBasis (fctx : 'a RingCtx.field_ctx)
      (act : 'a module_action, basis : 'a MatCtx.mat) : 'a module_action =
    let
      val () = validateAction ("SpinBasis.changeBasis", act)
      val d = #dim act
      val (rb, cb) = matDims basis
      val () =
        if d = 0 then
          if rb = 0 then ()
          else MathError.raiseError (MathError.DimensionMismatch, "SpinBasis.changeBasis", "expected 0x0 basis")
        else if rb <> d orelse cb <> d then
          MathError.raiseError (MathError.DimensionMismatch, "SpinBasis.changeBasis", "basis dimension mismatch")
        else ()
    in
      if d = 0 then act
      else
        case MatCtx.invOpt fctx basis of
          NONE => MathError.raiseError (MathError.Singular, "SpinBasis.changeBasis", "basis matrix is singular")
        | SOME bInv =>
            let val r = #ring fctx in
              {dim = d, gens = List.map (fn g => MatCtx.mul r (MatCtx.mul r (basis, g), bInv)) (#gens act)}
            end
    end

  (* ---- Polynomial evaluation on matrices ---- *)

  fun evalPolyMat (fctx : 'a RingCtx.field_ctx)
      (poly : 'a PolyCtx.poly, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring fctx
      val (d, _) = matDims m
      val deg = PolyCtx.degree poly
    in
      if deg < 0 then zeroMat r (d, d)
      else
        let
          val idM = idMat r d
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = Vector.sub (poly, i)
                val acc' = MatCtx.add r (MatCtx.mul r (acc, m), scaleMat r (ci, idM))
              in
                horner (i - 1, acc')
              end
        in
          horner (deg - 1, scaleMat r (Vector.sub (poly, deg), idM))
        end
    end

  (* ---- Exact Hom_{K[G]}(act1, act2) via minimal cyclic spanning tree ---- *)

  datatype tree_step =
      Root of int
    | Edge of int * int  (* parentBasisIdx, genIdx *)

  (* Build a minimal cyclic generating basis B (d x d invertible) of `act` with spanning tree. *)
  fun buildSpanningTree (fctx : 'a RingCtx.field_ctx) (act : 'a module_action)
      : {basis : 'a MatCtx.mat, tree : tree_step vector, numRoots : int, rootVecs : 'a vector vector} =
    let
      val d = #dim act
      val r = #ring fctx
      val gensVec = Vector.fromList (#gens act)
      val ng = Vector.length gensVec
      val pivArr : ('a vector option) array = Array.array (d, NONE)
      val basisRows : 'a vector array = Array.array (d, zeroVec r d)
      val treeArr : tree_step array = Array.array (d, Root 0)
      fun spinAll (coord : int, numBasis : int, numRoots : int, rootsRev : 'a vector list) =
        if numBasis >= d orelse coord >= d then
          {basis = Array.vector basisRows,
           tree = Array.vector treeArr,
           numRoots = numRoots,
           rootVecs = Vector.fromList (List.rev rootsRev)}
        else
          let val e = unitVec r (d, coord) in
            case siftAndInsert fctx (d, pivArr, e) of
              NONE => spinAll (coord + 1, numBasis, numRoots, rootsRev)
            | SOME _ =>
                let
                  val () = Array.update (basisRows, numBasis, e)
                  val () = Array.update (treeArr, numBasis, Root numRoots)
                  fun bfs (head : int, tail : int) : int =
                    if head >= tail orelse tail >= d then tail
                    else
                      let
                        val u = Array.sub (basisRows, head)
                        fun tryGen (gi, curTail) =
                          if gi >= ng orelse curTail >= d then curTail
                          else
                            let val w = vecMatMul r (u, Vector.sub (gensVec, gi)) in
                              case siftAndInsert fctx (d, pivArr, w) of
                                NONE => tryGen (gi + 1, curTail)
                              | SOME _ =>
                                  (Array.update (basisRows, curTail, w);
                                   Array.update (treeArr, curTail, Edge (head, gi));
                                   tryGen (gi + 1, curTail + 1))
                            end
                        val tail' = tryGen (0, tail)
                      in
                        bfs (head + 1, tail')
                      end
                  val numBasis' = bfs (numBasis, numBasis + 1)
                in
                  spinAll (coord + 1, numBasis', numRoots + 1, e :: rootsRev)
                end
          end
    in
      spinAll (0, 0, 0, [])
    end

  (* Compute a K-basis of Hom_{K[G]}(act1, act2), returning matrices Q satisfying g_i * Q = Q * h_i. *)
  fun homSpaceBasis (fctx : 'a RingCtx.field_ctx)
      (act1 : 'a module_action, act2 : 'a module_action) : 'a MatCtx.mat list =
    let
      val d1 = #dim act1
      val d2 = #dim act2
      val r = #ring fctx
    in
      if d1 = 0 orelse d2 = 0 then []
      else
        let
          val {basis = B, tree, numRoots, ...} = buildSpanningTree fctx act1
          val bInv =
            case MatCtx.invOpt fctx B of
              SOME invB => invB
            | NONE => MathError.raiseError (MathError.Singular, "SpinBasis.homSpaceBasis", "internal basis singular")
          val gens1 = Vector.fromList (#gens act1)
          val gens2 = Vector.fromList (#gens act2)
          val ng = Vector.length gens1
          (* Action of act1 in basis B: C_j = B * g_j * B^-1 *)
          val cMats = Vector.tabulate (ng, fn j =>
            MatCtx.mul r (MatCtx.mul r (B, Vector.sub (gens1, j)), bInv))
          val numVars = numRoots * d2
          (* For each variable t = rootIdx * d2 + colIdx, spin unit image along tree in act2 *)
          fun spinTree (rootIdx : int, colIdx : int) : 'a MatCtx.mat =
            let
              val rows = Array.array (d1, zeroVec r d2)
              fun fill i =
                if i >= d1 then ()
                else
                  let
                    val v =
                      case Vector.sub (tree, i) of
                        Root rk => if rk = rootIdx then unitVec r (d2, colIdx) else zeroVec r d2
                      | Edge (par, gi) => vecMatMul r (Array.sub (rows, par), Vector.sub (gens2, gi))
                  in
                    Array.update (rows, i, v);
                    fill (i + 1)
                  end
              val () = fill 0
            in
              Array.vector rows
            end
          val tMats = Vector.tabulate (numVars, fn t => spinTree (t div d2, t mod d2))
          (* Incremental RREF of linear constraints on numVars unknowns:
             for every generator j, row i, col c: (C_j * T_t - T_t * h_j)[i, c] = 0 *)
          val eqPivs : ('a vector option) array = Array.array (numVars, NONE)
          fun addConstraintsForGen (j, curRank) =
            if j >= ng orelse curRank >= numVars then curRank
            else
              let
                val cj = Vector.sub (cMats, j)
                val hj = Vector.sub (gens2, j)
                (* Precompute D_t = C_j * T_t - T_t * h_j for each t *)
                val dMats = Vector.tabulate (numVars, fn t =>
                  let val tt = Vector.sub (tMats, t) in
                    MatCtx.subMat r (MatCtx.mul r (cj, tt), MatCtx.mul r (tt, hj))
                  end)
                fun loopR (i, rk) =
                  if i >= d1 orelse rk >= numVars then rk
                  else
                    let
                      fun loopC (c, rk2) =
                        if c >= d2 orelse rk2 >= numVars then rk2
                        else
                          let
                            val eqRow = Vector.tabulate (numVars, fn t =>
                              Vector.sub (Vector.sub (Vector.sub (dMats, t), i), c))
                          in
                            case siftAndInsert fctx (numVars, eqPivs, eqRow) of
                              NONE => loopC (c + 1, rk2)
                            | SOME _ => loopC (c + 1, rk2 + 1)
                          end
                    in
                      loopR (i + 1, loopC (0, rk))
                    end
              in
                addConstraintsForGen (j + 1, loopR (0, curRank))
              end
          val eqRank = addConstraintsForGen (0, 0)
        in
          if eqRank >= numVars then []
          else
            let
              val eqSub = rrefFromPivotArray fctx (numVars, eqPivs)
              val eqBasis = #basis eqSub
              val eqPivVec = #pivots eqSub
              val freeCols = nonPivotColumns (numVars, eqPivVec)
              val nullDim = Vector.length freeCols
              fun buildSol solIdx =
                let
                  val freeCol = Vector.sub (freeCols, solIdx)
                  val coeffs = Array.array (numVars, #zero r)
                  val () = Array.update (coeffs, freeCol, #one r)
                  fun fillPiv pIdx =
                    if pIdx >= eqRank then ()
                    else
                      let
                        val pCol = Vector.sub (eqPivVec, pIdx)
                        val v = Vector.sub (Vector.sub (eqBasis, pIdx), freeCol)
                      in
                        Array.update (coeffs, pCol, #neg r v);
                        fillPiv (pIdx + 1)
                      end
                  val () = fillPiv 0
                  (* Sum coeffs[t] * T_t *)
                  fun sumT (t, acc) =
                    if t >= numVars then acc
                    else
                      let val ct = Array.sub (coeffs, t) in
                        if #isZero r ct then sumT (t + 1, acc)
                        else sumT (t + 1, MatCtx.add r (acc, scaleMat r (ct, Vector.sub (tMats, t))))
                      end
                  val tSum = sumT (0, zeroMat r (d1, d2))
                in
                  MatCtx.mul r (bInv, tSum)
                end
            in
              List.tabulate (nullDim, buildSol)
            end
        end
    end

  fun endoAlgebraBasis (_ : budget) (ffCtx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, act : 'a module_action) : 'a MatCtx.mat list * Random.gen =
    let
      val () = validateAction ("SpinBasis.endoAlgebraBasis", act)
    in
      (homSpaceBasis (#field ffCtx) (act, act), rng)
    end

  (* ---- Holt-Rees Norton Irreducibility Test ---- *)

  fun randomFieldElem (ffCtx : 'a RingCtx.finite_field_ctx) (rng : Random.gen) : 'a * Random.gen =
    case #randomOpt (RingCtx.finiteFieldCaps ffCtx) of
      SOME draw => draw rng
    | NONE => (#one (#ring (#field ffCtx)), rng)

  fun randomNonZeroFieldElem (ffCtx : 'a RingCtx.finite_field_ctx) (rng : Random.gen) : 'a * Random.gen =
    let
      val r = #ring (#field ffCtx)
      fun loop g =
        let val (x, g') = randomFieldElem ffCtx g in
          if #isZero r x then loop g' else (x, g')
        end
    in
      loop rng
    end

  fun nortonTest (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (rng : Random.gen, act : 'a module_action)
      : 'a split_result MathError.verified * Random.gen =
    let
      val () = validateAction ("SpinBasis.nortonTest", act)
      val d = #dim act
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d <= 1 then
        ({value = Irreducible, provenance = MathError.Proven}, rng)
      else if List.null (#gens act) then
        let val sub = spinVector fctx (act, unitVec r (d, 0)) in
          ({value = ProperSubmodule sub, provenance = MathError.Proven}, rng)
        end
      else
        let
          val actT = transposeAction act
          val idM = idMat r d
          fun tryMatrix (m : 'a MatCtx.mat) : 'a split_result option =
            let
              val cp = MatCtx.charPoly fctx m
              val (_, facs0) = PolyCtx.factorFiniteField ffCtx cp
              (* Sort irreducible factors by (multiplicity, degree) ascending *)
              val facs =
                ListSort.sort
                  (fn ((p1, m1), (p2, m2)) =>
                    case Int.compare (m1, m2) of
                      EQUAL => Int.compare (PolyCtx.degree p1, PolyCtx.degree p2)
                    | c => c)
                  facs0
              fun tryFactors [] = NONE
                | tryFactors ((p, _) :: rest) =
                    let
                      val degP = PolyCtx.degree p
                      val pMat = evalPolyMat fctx (p, m)
                      val kerP = MatCtx.ker fctx pMat
                      val nullDim = Vector.length kerP
                    in
                      if nullDim = 0 then tryFactors rest
                      else
                        let
                          val v0 = Vector.sub (kerP, 0)
                          val s = spinVector fctx (act, v0)
                        in
                          if #dim s > 0 andalso #dim s < d then
                            SOME (ProperSubmodule s)
                          else
                            let
                              val kerPT = MatCtx.ker fctx (MatCtx.transpose pMat)
                            in
                              if Vector.length kerPT = 0 then tryFactors rest
                              else
                                let
                                  val w0 = Vector.sub (kerPT, 0)
                                  val sT = spinVector fctx (actT, w0)
                                in
                                  if #dim sT > 0 andalso #dim sT < d then
                                    let
                                      val perpRows = MatCtx.ker fctx (MatCtx.transpose (#basis sT))
                                      val sPerp = subspaceFromRows fctx (d, perpRows)
                                    in
                                      SOME (ProperSubmodule sPerp)
                                    end
                                  else if nullDim = degP then
                                    (* Holt-Rees Norton theorem: dim ker(p(M)) = deg(p) and
                                       both v0 and w0 are cyclic => unconditionally irreducible! *)
                                    SOME Irreducible
                                  else
                                    tryFactors rest
                                end
                            end
                        end
                    end
            in
              tryFactors facs
            end

          (* Phase 1: Try individual generators first *)
          fun tryList [] = NONE
            | tryList (m :: ms) =
                case tryMatrix m of
                  SOME res => SOME res
                | NONE => tryList ms
        in
          case tryList (#gens act) of
            SOME res => ({value = res, provenance = MathError.Proven}, rng)
          | NONE =>
              let
                (* Phase 2: Holt-Rees randomized algebra element search *)
                val gensVec = Vector.fromList (#gens act)
                val ng = Vector.length gensVec
                val poolSize = Int.max (6, ng + 2)
                val pool = Array.tabulate (poolSize, fn i =>
                  if i < ng then Vector.sub (gensVec, i)
                  else if i = ng then idM
                  else MatCtx.mul r (Vector.sub (gensVec, i mod ng), Vector.sub (gensVec, (i + 1) mod ng)))
                val maxRandTrials =
                  case mode of
                    MathError.MonteCarlo _ => Int.min (40, #maxIters (#math bdg))
                  | MathError.LasVegas => Int.min (30, #maxIters (#math bdg))
                fun randLoop (0, g) = (NONE, g)
                  | randLoop (k, g) =
                      let
                        val (i1, g1) = Random.int (0, poolSize - 1) g
                        val (i2, g2) = Random.int (0, poolSize - 1) g1
                        val (i3, g3) = Random.int (0, poolSize - 1) g2
                        val (c1, g4) = randomNonZeroFieldElem ffCtx g3
                        val (c2, g5) = randomFieldElem ffCtx g4
                        val (c3, g6) = randomFieldElem ffCtx g5
                        val prod12 = MatCtx.mul r (Array.sub (pool, i1), Array.sub (pool, i2))
                        val cand0 = MatCtx.add r (scaleMat r (c1, prod12), scaleMat r (c2, Array.sub (pool, i3)))
                        val cand = MatCtx.add r (cand0, scaleMat r (c3, idM))
                        val (slot, g7) = Random.int (0, poolSize - 1) g6
                        val () = Array.update (pool, slot, cand)
                      in
                        case tryMatrix cand of
                          SOME res => (SOME res, g7)
                        | NONE => randLoop (k - 1, g7)
                      end
                val (randRes, rng1) = randLoop (maxRandTrials, rng)
              in
                case randRes of
                  SOME res => ({value = res, provenance = MathError.Proven}, rng1)
                | NONE =>
                    (case mode of
                       MathError.MonteCarlo _ =>
                         ({value = Irreducible, provenance = MathError.Probable}, rng1)
                     | MathError.LasVegas =>
                         (* Phase 3: Endomorphism algebra split (handles W (+) W and tiny-field edge cases!) *)
                         let
                           val endoBasis = homSpaceBasis fctx (act, act)
                           val endoDim = List.length endoBasis
                           fun splitViaEndo (m : 'a MatCtx.mat) : 'a subspace option =
                             let
                               val cp = MatCtx.charPoly fctx m
                               val (_, facs) = PolyCtx.factorFiniteField ffCtx cp
                               fun tryF [] = NONE
                                 | tryF ((p, _) :: rest) =
                                     let
                                       val kRows = MatCtx.ker fctx (evalPolyMat fctx (p, m))
                                       val sub = subspaceFromRows fctx (d, kRows)
                                     in
                                       if #dim sub > 0 andalso #dim sub < d then SOME sub
                                       else tryF rest
                                     end
                             in
                               tryF facs
                             end
                           fun scanEndos [] = NONE
                             | scanEndos (e :: es) =
                                 case splitViaEndo e of
                                   SOME sub => SOME sub
                                 | NONE => scanEndos es
                         in
                           case scanEndos endoBasis of
                             SOME sub => ({value = ProperSubmodule sub, provenance = MathError.Proven}, rng1)
                           | NONE =>
                               (* Also try pairwise products/sums of endoBasis in case endoBasis has non-commuting units *)
                               let
                                 val endoVec = Vector.fromList endoBasis
                                 fun tryEndoCombos (0, g) = (NONE, g)
                                   | tryEndoCombos (k, g) =
                                       if endoDim <= 1 then (NONE, g)
                                       else
                                         let
                                           fun buildCombo (i, acc, gr) =
                                             if i >= endoDim then (acc, gr)
                                             else
                                               let val (c, gr') = randomFieldElem ffCtx gr in
                                                 buildCombo (i + 1, MatCtx.add r (acc, scaleMat r (c, Vector.sub (endoVec, i))), gr')
                                               end
                                           val (eMat, g') = buildCombo (0, zeroMat r (d, d), g)
                                         in
                                           case splitViaEndo eMat of
                                             SOME sub => (SOME sub, g')
                                           | NONE => tryEndoCombos (k - 1, g')
                                         end
                                 val (eSubOpt, rng2) = tryEndoCombos (24, rng1)
                               in
                                 case eSubOpt of
                                   SOME sub => ({value = ProperSubmodule sub, provenance = MathError.Proven}, rng2)
                                 | NONE =>
                                     (* Continue Holt-Rees algebra trials until certified *)
                                     let val (res2, rng3) = randLoop (Int.min (200, #maxIters (#math bdg)), rng2) in
                                       case res2 of
                                         SOME res => ({value = res, provenance = MathError.Proven}, rng3)
                                       | NONE => ({value = Irreducible, provenance = MathError.Probable}, rng3)
                                     end
                               end
                         end)
              end
        end
    end

  fun isIrreducible (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (rng : Random.gen, act : 'a module_action)
      : bool MathError.verified * Random.gen =
    let
      val ({value, provenance}, rng') = nortonTest bdg ffCtx mode (rng, act)
      val b = case value of Irreducible => true | ProperSubmodule _ => false
    in
      ({value = b, provenance = provenance}, rng')
    end

  fun isAbsolutelyIrreducible (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, act : 'a module_action)
      : {isAbsIrred : bool, fieldDeg : int, endoGenOpt : 'a MatCtx.mat option} * Random.gen =
    let
      val () = validateAction ("SpinBasis.isAbsolutelyIrreducible", act)
      val d = #dim act
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d <= 1 then
        ({isAbsIrred = true, fieldDeg = 1, endoGenOpt = NONE}, rng)
      else
        let
          val ({value = splitRes, ...}, rng1) = nortonTest bdg ffCtx MathError.LasVegas (rng, act)
        in
          case splitRes of
            ProperSubmodule _ =>
              ({isAbsIrred = false, fieldDeg = 1, endoGenOpt = NONE}, rng1)
          | Irreducible =>
              let
                val endoBasis = homSpaceBasis fctx (act, act)
                val e = List.length endoBasis
              in
                if e <= 1 then
                  ({isAbsIrred = true, fieldDeg = 1, endoGenOpt = NONE}, rng1)
                else
                  let
                    fun hasFullMinPoly m =
                      PolyCtx.degree (MatCtx.minPoly fctx m) = e
                    fun findInBasis [] = NONE
                      | findInBasis (m :: ms) =
                          if hasFullMinPoly m then SOME m else findInBasis ms
                  in
                    case findInBasis endoBasis of
                      SOME genM =>
                        ({isAbsIrred = false, fieldDeg = e, endoGenOpt = SOME genM}, rng1)
                    | NONE =>
                        let
                          val endoVec = Vector.fromList endoBasis
                          fun search (0, g) = (NONE, g)
                            | search (k, g) =
                                let
                                  fun combine (i, acc, gr) =
                                    if i >= e then (acc, gr)
                                    else
                                      let val (c, gr') = randomFieldElem ffCtx gr in
                                        combine (i + 1, MatCtx.add r (acc, scaleMat r (c, Vector.sub (endoVec, i))), gr')
                                      end
                                  val (cand, g') = combine (0, zeroMat r (d, d), g)
                                in
                                  if hasFullMinPoly cand then (SOME cand, g')
                                  else search (k - 1, g')
                                end
                          val (genOpt, rng2) = search (64, rng1)
                        in
                          ({isAbsIrred = false, fieldDeg = e, endoGenOpt = genOpt}, rng2)
                        end
                  end
              end
        end
    end

  fun compositionSeries (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, act : 'a module_action)
      : {basis : 'a MatCtx.mat, factors : 'a module_action list} * Random.gen =
    let
      val () = validateAction ("SpinBasis.compositionSeries", act)
      val fctx = #field ffCtx
      val r = #ring fctx
      fun go (curAct : 'a module_action, g : Random.gen)
          : {basis : 'a MatCtx.mat, factors : 'a module_action list} * Random.gen =
        let val d = #dim curAct in
          if d = 0 then ({basis = Vector.fromList [], factors = []}, g)
          else if d = 1 then ({basis = idMat r 1, factors = [curAct]}, g)
          else
            let val ({value = splitRes, ...}, g1) = nortonTest bdg ffCtx MathError.LasVegas (g, curAct) in
              case splitRes of
                Irreducible => ({basis = idMat r d, factors = [curAct]}, g1)
              | ProperSubmodule sub =>
                  let
                    val k = #dim sub
                    val nonPivs = nonPivotColumns (d, #pivots sub)
                    val q = Vector.length nonPivs
                    val subBasis = #basis sub
                    val mMat =
                      Vector.tabulate (d, fn i =>
                        if i < k then Vector.sub (subBasis, i)
                        else unitVec r (d, Vector.sub (nonPivs, i - k)))
                    val subAct = restrictToSubspace fctx (curAct, sub)
                    val quotAct = quotientBySubspace fctx (curAct, sub)
                    val ({basis = p1, factors = f1}, g2) = go (subAct, g1)
                    val ({basis = p2, factors = f2}, g3) = go (quotAct, g2)
                    val diagP = MatCtx.directSum r [p1, p2]
                    val combined =
                      if q = 0 then p1
                      else MatCtx.mul r (diagP, mMat)
                  in
                    ({basis = combined, factors = f1 @ f2}, g3)
                  end
            end
        end
    in
      go (act, rng)
    end

  fun areIsomorphic (_ : budget) (ffCtx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, act1 : 'a module_action, act2 : 'a module_action)
      : 'a MatCtx.mat option * Random.gen =
    let
      val () = validateAction ("SpinBasis.areIsomorphic", act1)
      val () = validateAction ("SpinBasis.areIsomorphic", act2)
      val d = #dim act1
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d <> #dim act2 orelse List.length (#gens act1) <> List.length (#gens act2) then
        (NONE, rng)
      else if d = 0 then
        (SOME (Vector.fromList []), rng)
      else
        let
          (* homSpaceBasis finds Q with g_i * Q = Q * h_i; we need P = Q^-1 so P * g_i = h_i * P *)
          val hBasis = homSpaceBasis fctx (act1, act2)
          val k = List.length hBasis
          fun tryInvert q =
            case MatCtx.invOpt fctx q of
              NONE => NONE
            | SOME p => SOME p
          fun scanBasis [] = NONE
            | scanBasis (q :: qs) =
                case tryInvert q of
                  SOME p => SOME p
                | NONE => scanBasis qs
        in
          if k = 0 then (NONE, rng)
          else
            case scanBasis hBasis of
              SOME p => (SOME p, rng)
            | NONE =>
                let
                  val hVec = Vector.fromList hBasis
                  fun search (0, g) = (NONE, g)
                    | search (trials, g) =
                        let
                          fun combine (i, acc, gr) =
                            if i >= k then (acc, gr)
                            else
                              let val (c, gr') = randomFieldElem ffCtx gr in
                                combine (i + 1, MatCtx.add r (acc, scaleMat r (c, Vector.sub (hVec, i))), gr')
                              end
                          val (cand, g') = combine (0, zeroMat r (d, d), g)
                        in
                          case tryInvert cand of
                            SOME p => (SOME p, g')
                          | NONE => search (trials - 1, g')
                        end
                in
                  search (64, rng)
                end
        end
    end

  fun compositionFactors (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, act : 'a module_action)
      : 'a comp_factor list * Random.gen =
    let
      val ({factors, ...}, rng1) = compositionSeries bdg ffCtx (rng, act)
      fun insertFactor (f : 'a module_action, groups : 'a comp_factor list, g : Random.gen)
          : 'a comp_factor list * Random.gen =
        case groups of
          [] => ([{action = f, mult = 1}], g)
        | ({action = rep, mult} :: rest) =>
            if #dim rep <> #dim f then
              let val (rest', g') = insertFactor (f, rest, g) in
                ({action = rep, mult = mult} :: rest', g')
              end
            else
              let val (isoOpt, g') = areIsomorphic bdg ffCtx (g, rep, f) in
                case isoOpt of
                  SOME _ => ({action = rep, mult = mult + 1} :: rest, g')
                | NONE =>
                    let val (rest', g'') = insertFactor (f, rest, g') in
                      ({action = rep, mult = mult} :: rest', g'')
                    end
              end
      fun foldAll ([], acc, g) = (acc, g)
        | foldAll (f :: fs, acc, g) =
            let val (acc', g') = insertFactor (f, acc, g) in
              foldAll (fs, acc', g')
            end
    in
      foldAll (factors, [], rng1)
    end

  (* ---- Classical invariant forms (`ClassicalForms`) ---- *)

  fun mapMat (f : 'a -> 'a) (m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (fn row => Vector.map f row) m

  fun preservesBilinear (r : 'a RingCtx.ring_ctx) (gens : 'a MatCtx.mat list, form : 'a MatCtx.mat) : bool =
    List.all
      (fn g => matEqual r (MatCtx.mul r (MatCtx.mul r (g, form), MatCtx.transpose g), form))
      gens

  fun preservesHermitian (r : 'a RingCtx.ring_ctx) (sigma : 'a -> 'a)
      (gens : 'a MatCtx.mat list, form : 'a MatCtx.mat) : bool =
    List.all
      (fn g => matEqual r (MatCtx.mul r (MatCtx.mul r (g, form), MatCtx.transpose (mapMat sigma g)), form))
      gens

  fun isAlternating (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    let val d = Vector.length m in
      let
        fun checkI i =
          if i >= d then true
          else
            #isZero r (Vector.sub (Vector.sub (m, i), i)) andalso
            let
              fun checkJ j =
                if j >= d then true
                else
                  #equal r (Vector.sub (Vector.sub (m, i), j),
                            #neg r (Vector.sub (Vector.sub (m, j), i)))
                  andalso checkJ (j + 1)
            in
              checkJ (i + 1) andalso checkI (i + 1)
            end
      in
        checkI 0
      end
    end

  fun isSymmetric (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    matEqual r (m, MatCtx.transpose m)

  fun isHermitian (r : 'a RingCtx.ring_ctx) (sigma : 'a -> 'a) (m : 'a MatCtx.mat) : bool =
    matEqual r (MatCtx.transpose m, mapMat sigma m)

  fun orthTypeToFormKind (ot : PolarSpace.orth_type) : form_kind =
    case ot of
      PolarSpace.Plus => OrthogonalPlus
    | PolarSpace.Minus => OrthogonalMinus
    | PolarSpace.Zero => OrthogonalZero

  (* In char 2, given alternating invariant bilinear form F, solve for diagonal c
     such that A = strictUpper(F) + diag(c) is preserved quadratically by all gens. *)
  fun findChar2QuadraticForm (ffCtx : 'a RingCtx.finite_field_ctx)
      (act : 'a module_action, fMat : 'a MatCtx.mat) : 'a MatCtx.mat option =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val d = #dim act
      val a0 =
        Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j =>
            if i < j then Vector.sub (Vector.sub (fMat, i), j) else #zero r))
      (* Equations on c_0, ..., c_{d-1}:
         For each g in gens, each i in 0..d-1:
           sum_j g_{ij}^2 * c_j - c_i = -(g * a0 * g^T)_{ii} = (g * a0 * g^T)_{ii} (char 2). *)
      val eqList =
        List.foldl
          (fn (g, acc) =>
            let val prod = MatCtx.mul r (MatCtx.mul r (g, a0), MatCtx.transpose g) in
              let
                fun addRows (i, rows) =
                  if i >= d then rows
                  else
                    let
                      val rowG = Vector.sub (g, i)
                      val lhs =
                        Vector.tabulate (d, fn j =>
                          let
                            val gij = Vector.sub (rowG, j)
                            val sq = #mul r (gij, gij)
                          in
                            if i = j then #sub r (sq, #one r) else sq
                          end)
                      val rhs = Vector.sub (Vector.sub (prod, i), i)
                    in
                      addRows (i + 1, (lhs, rhs) :: rows)
                    end
              in
                addRows (0, acc)
              end
            end)
          []
          (#gens act)
      val numEqs = List.length eqList
    in
      if numEqs = 0 then SOME a0
      else
        (* Solve A_eq * c = b_eq via rectangular row-system c^T * A_eq^T = b_eq^T *)
        let
          val eqVec = Vector.fromList eqList
          val aMat = Vector.tabulate (numEqs, fn i => #1 (Vector.sub (eqVec, i)))
          val bRow = Vector.fromList [Vector.tabulate (numEqs, fn i => #2 (Vector.sub (eqVec, i)))]
        in
          case MatCtx.inverseImage fctx (MatCtx.transpose aMat, bRow) of
            NONE => NONE
          | SOME cRowMat =>
              let
                val cRow = Vector.sub (cRowMat, 0)
                val aQuad =
                  Vector.tabulate (d, fn i =>
                    Vector.tabulate (d, fn j =>
                      if i = j then Vector.sub (cRow, i)
                      else Vector.sub (Vector.sub (a0, i), j)))
              in
                SOME aQuad
              end
        end
    end

  fun invariantForm (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, act : 'a module_action)
      : {kind : form_kind, form : 'a MatCtx.mat} option * Random.gen =
    let
      val () = validateAction ("SpinBasis.invariantForm", act)
      val d = #dim act
      val fctx = #field ffCtx
      val r = #ring fctx
      val isChar2 = #prime ffCtx = twoI
      val gens = #gens act
      (* All generators must be invertible to preserve a non-degenerate form *)
      val allInv = List.all (fn g => Option.isSome (MatCtx.invOpt fctx g)) gens
    in
      if d = 0 orelse not allInv then (NONE, rng)
      else
        let
          val dualAct = dualAction fctx act
          (* homSpaceBasis(act, dualAct) finds F such that g * F = F * (g^-1)^T <=> g * F * g^T = F *)
          val bilBasis = homSpaceBasis fctx (act, dualAct)
          fun findNonDeg (cands : 'a MatCtx.mat list) : 'a MatCtx.mat option =
            case cands of
              [] => NONE
            | m :: ms =>
                if not (isZeroMat r m) andalso Option.isSome (MatCtx.invOpt fctx m) then SOME m
                else findNonDeg ms
          (* Try bilinear form first *)
          val symCands = List.map (fn f => MatCtx.add r (f, MatCtx.transpose f)) bilBasis
          val skewCands = List.map (fn f => MatCtx.subMat r (f, MatCtx.transpose f)) bilBasis
          fun tryBilinear () : {kind : form_kind, form : 'a MatCtx.mat} option =
            if isChar2 then
              (* In char 2, check alternating forms first (try quadratic refinement, else symplectic) *)
              let
                val altCands =
                  List.filter (isAlternating r) (bilBasis @ symCands)
              in
                case findNonDeg altCands of
                  SOME fAlt =>
                    (case findChar2QuadraticForm ffCtx (act, fAlt) of
                       SOME qMat =>
                         let
                           val ps = PolarSpace.orthogonalQuadFinite (ffCtx, qMat)
                         in
                           if not (PolarSpace.isSingular ps) then
                             SOME {kind = orthTypeToFormKind (PolarSpace.formType ps), form = qMat}
                           else
                             SOME {kind = SymplecticForm, form = fAlt}
                         end
                     | NONE => SOME {kind = SymplecticForm, form = fAlt})
                | NONE =>
                    (* Odd dim in char 2: check symmetric or quadratic directly *)
                    (case findNonDeg (List.filter (isSymmetric r) bilBasis) of
                       SOME fSym =>
                         if d = 1 then
                           SOME {kind = OrthogonalZero, form = fSym}
                         else NONE
                     | NONE => NONE)
              end
            else
              (* Odd characteristic: check symplectic (skew-symmetric) and orthogonal (symmetric) *)
              case findNonDeg (List.filter (isAlternating r) (bilBasis @ skewCands)) of
                SOME fSkew =>
                  if preservesBilinear r (gens, fSkew) then
                    SOME {kind = SymplecticForm, form = fSkew}
                  else NONE
              | NONE =>
                  (case findNonDeg (List.filter (isSymmetric r) (bilBasis @ symCands)) of
                     SOME fSym =>
                       if preservesBilinear r (gens, fSym) then
                         let
                           val ps = PolarSpace.orthogonalSymFinite (ffCtx, fSym)
                         in
                           SOME {kind = orthTypeToFormKind (PolarSpace.formType ps), form = fSym}
                         end
                       else NONE
                   | NONE => NONE)
          fun tryUnitary () : {kind : form_kind, form : 'a MatCtx.mat} option =
            if #degree ffCtx mod 2 <> 0 then NONE
            else
              let
                val halfDeg = #degree ffCtx div 2
                fun sigma x = #frobenius ffCtx (x, halfDeg)
                val twistedDual : 'a module_action = {
                  dim = d,
                  gens = List.map (mapMat sigma) (#gens dualAct)
                }
                val sesqBasis = homSpaceBasis fctx (act, twistedDual)
                val w = #primRoot ffCtx
                val alpha = #sub r (w, sigma w)
                fun makeHermitianCandidates [] = []
                  | makeHermitianCandidates (h :: hs) =
                      let
                        val hAdj = MatCtx.transpose (mapMat sigma h)
                        val hPlus = MatCtx.add r (h, hAdj)
                        val hMinus =
                          if #isZero r alpha then hPlus
                          else scaleMat r (alpha, MatCtx.subMat r (h, hAdj))
                      in
                        h :: hPlus :: hMinus :: makeHermitianCandidates hs
                      end
                val hermCands =
                  List.filter
                    (fn h => isHermitian r sigma h andalso preservesHermitian r sigma (gens, h))
                    (makeHermitianCandidates sesqBasis)
              in
                case findNonDeg hermCands of
                  SOME h => SOME {kind = UnitaryForm, form = h}
                | NONE => NONE
              end
        in
          case tryBilinear () of
            SOME res => (SOME res, rng)
          | NONE => (tryUnitary (), rng)
        end
    end
end
