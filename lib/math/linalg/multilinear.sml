(* Brooksbank-Wilson multilinear maps and tensor spaces `V_1 x ... x V_v -> V_0`
   over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H63`).

   Implements: MULTILINEAR *)
structure Multilinear :> MULTILINEAR =
struct
  structure E = MathError
  structure RC = RingCtx

  type 'a tensor = {
    ctx : 'a RC.field_ctx,
    domains : int vector,         (* #[d_1, ..., d_v], v >= 1 *)
    codomain : int,               (* d_0 >= 0 *)
    strides : int vector,         (* row-major stride of domain slot a in flat coeffs *)
    coeffs : 'a vector            (* length = (prod d_a) * d_0 *)
  }

  type 'a op_algebra = {
    dim : int,
    basis : 'a MatCtx.mat vector list
  }

  type 'a pair_algebra = {
    dim : int,
    basis : ('a MatCtx.mat * 'a MatCtx.mat) list
  }

  type 'a adjoint_algebra = {
    dim : int,
    basis : ('a MatCtx.mat * 'a MatCtx.mat) list,
    mul : ('a MatCtx.mat * 'a MatCtx.mat) * ('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat,
    isStarAlgebra : bool,
    involutionOpt : (('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat) option
  }

  type 'a decomp_result = {
    summands : 'a tensor list,
    idempotents : 'a MatCtx.mat vector list,
    isotopism : 'a MatCtx.mat vector
  }

  type 'a orth_decomp_result = {
    blocks : 'a tensor list,
    subspaces : ('a VecSpace.t * 'a VecSpace.t) list,
    idempotents : ('a MatCtx.mat * 'a MatCtx.mat) list
  }

  (* ---- Internal helpers ---- *)

  fun checkSameField (oper : string, c1 : 'a RC.field_ctx, c2 : 'a RC.field_ctx) : unit =
    let val r1 = #ring c1 val r2 = #ring c2 in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, oper, "tensors over incompatible fields")
      else ()
    end

  fun computeStrides (doms : int vector, cod : int) : int vector * IntInf.int =
    let
      val v = Vector.length doms
      val arr = Array.array (v, 0)
      fun loop (i, cur : IntInf.int) =
        if i < 0 then cur
        else
          let
            val d = Vector.sub (doms, i)
            val () =
              if IntInf.> (cur, IntInf.fromInt (#maxDataBytes MathBudget.default)) then
                E.raiseError (E.Budget, "Multilinear", "tensor size exceeds budget")
              else ()
            val () = Array.update (arr, i, IntInf.toInt cur)
          in
            loop (i - 1, IntInf.* (cur, IntInf.fromInt d))
          end
      val total = loop (v - 1, IntInf.fromInt cod)
    in
      (Array.vector arr, total)
    end

  fun flatIndex (t : 'a tensor, idxs : int vector, k : int) : int =
    let
      val v = Vector.length (#domains t)
      val strides = #strides t
      fun loop (a, acc) =
        if a >= v then acc + k
        else loop (a + 1, acc + Vector.sub (idxs, a) * Vector.sub (strides, a))
    in
      loop (0, 0)
    end

  fun getEntry (t : 'a tensor, idxs : int vector, k : int) : 'a =
    Vector.sub (#coeffs t, flatIndex (t, idxs, k))

  (* Iterate over all multi-indices (i_1, ..., i_v) with 0 <= i_a < d_a *)
  fun forEachMultiIndex (doms : int vector, f : int vector -> unit) : unit =
    let
      val v = Vector.length doms
      val cur = Array.array (v, 0)
      fun recSlot a =
        if a >= v then f (Array.vector cur)
        else
          let
            val d = Vector.sub (doms, a)
            fun loop i =
              if i >= d then ()
              else (Array.update (cur, a, i); recSlot (a + 1); loop (i + 1))
          in
            loop 0
          end
    in
      recSlot 0
    end

  fun idMat (ctx : 'a RC.field_ctx) (n : int) : 'a MatCtx.mat =
    let val r = #ring ctx in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then #one r else #zero r))
    end

  fun zeroMat (ctx : 'a RC.field_ctx) (rows : int, cols : int) : 'a MatCtx.mat =
    if rows = 0 then Vector.fromList []
    else
      let val zRow = Vector.tabulate (cols, fn _ => #zero (#ring ctx)) in
        Vector.tabulate (rows, fn _ => zRow)
      end

  fun matMulChecked (ctx : 'a RC.field_ctx) (r1 : int, c1 : int, c2 : int, a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat =
    if r1 = 0 then Vector.fromList []
    else if c1 = 0 orelse c2 = 0 then zeroMat ctx (r1, c2)
    else MatCtx.mul (#ring ctx) (a, b)

  fun matAddChecked (ctx : 'a RC.field_ctx) (rows : int, cols : int, a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat =
    if rows = 0 then Vector.fromList []
    else if cols = 0 then a
    else MatCtx.add (#ring ctx) (a, b)

  fun matSubChecked (ctx : 'a RC.field_ctx) (rows : int, cols : int, a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat =
    if rows = 0 then Vector.fromList []
    else if cols = 0 then a
    else MatCtx.subMat (#ring ctx) (a, b)

  fun matScaleChecked (ctx : 'a RC.field_ctx) (c : 'a, a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let val mulF = #mul (#ring ctx) in
      Vector.map (Vector.map (fn x => mulF (c, x))) a
    end

  fun matEqualChecked (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val eq = #equal (#ring ctx)
      val r = Vector.length a
      fun checkI i =
        if i >= r then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val c = Vector.length ra
            fun checkJ j =
              if j >= c then true
              else if eq (Vector.sub (ra, j), Vector.sub (rb, j)) then checkJ (j + 1)
              else false
          in
            c = Vector.length rb andalso checkJ 0 andalso checkI (i + 1)
          end
    in
      r = Vector.length b andalso checkI 0
    end

  (* Incremental O(N^2) homogeneous linear system solver:
     addEq feeds a sparse/dense equation row (length N) into pivot table;
     solveNullspace returns a list of basis vectors x in K^N with eq . x = 0 for all fed eqs. *)
  fun makeLinearSolver (ctx : 'a RC.field_ctx) (nVars : int) : {
    addRow : 'a array -> unit,
    nullspace : unit -> 'a vector list
  } =
    let
      val r = #ring ctx
      val pivots : 'a array option array = Array.array (nVars, NONE)
      fun addRow (row : 'a array) : unit =
        let
          fun loop col =
            if col >= nVars then ()
            else
              let val v = Array.sub (row, col) in
                if #isZero r v then loop (col + 1)
                else
                  case Array.sub (pivots, col) of
                    SOME pRow =>
                      let
                        fun subCols j =
                          if j >= nVars then ()
                          else
                            (Array.update (row, j,
                               #sub r (Array.sub (row, j), #mul r (v, Array.sub (pRow, j))));
                             subCols (j + 1))
                      in
                        subCols col;
                        loop (col + 1)
                      end
                  | NONE =>
                      let
                        val invV = #inv ctx v
                        fun scaleCols j =
                          if j >= nVars then ()
                          else (Array.update (row, j, #mul r (Array.sub (row, j), invV)); scaleCols (j + 1))
                        val copy = Array.tabulate (nVars, fn j => Array.sub (row, j))
                        val () = scaleCols col
                        (* Store normalized copy *)
                        fun copyNorm j =
                          if j >= nVars then ()
                          else (Array.update (copy, j, Array.sub (row, j)); copyNorm (j + 1))
                        val () = copyNorm 0
                      in
                        Array.update (pivots, col, SOME copy)
                      end
              end
        in
          loop 0
        end
      fun nullspace () : 'a vector list =
        if nVars = 0 then []
        else
          let
            (* Back-substitute pivot rows to RREF *)
            fun backSub col =
              if col < 0 then ()
              else
                (case Array.sub (pivots, col) of
                   NONE => ()
                 | SOME pRow =>
                     let
                       fun elimAbove k =
                         if k >= col then ()
                         else
                           (case Array.sub (pivots, k) of
                              NONE => ()
                            | SOME aRow =>
                                let val f = Array.sub (aRow, col) in
                                  if #isZero r f then ()
                                  else
                                    let
                                      fun upd j =
                                        if j >= nVars then ()
                                        else
                                          (Array.update (aRow, j,
                                             #sub r (Array.sub (aRow, j), #mul r (f, Array.sub (pRow, j))));
                                           upd (j + 1))
                                    in
                                      upd col
                                    end
                                end;
                            elimAbove (k + 1))
                     in
                       elimAbove 0
                     end;
                 backSub (col - 1))
            val () = backSub (nVars - 1)
            fun collectFree (j, acc) =
              if j >= nVars then List.rev acc
              else
                case Array.sub (pivots, j) of
                  SOME _ => collectFree (j + 1, acc)
                | NONE => collectFree (j + 1, j :: acc)
            val freeCols = collectFree (0, [])
          in
            List.map (fn fCol =>
              let
                val v = Array.array (nVars, #zero r)
                val () = Array.update (v, fCol, #one r)
                fun fillPiv pCol =
                  if pCol >= nVars then ()
                  else
                    (case Array.sub (pivots, pCol) of
                       NONE => ()
                     | SOME pRow => Array.update (v, pCol, #neg r (Array.sub (pRow, fCol)));
                     fillPiv (pCol + 1))
                val () = fillPiv 0
              in
                Array.vector v
              end) freeCols
          end
    in
      {addRow = addRow, nullspace = nullspace}
    end

  (* ---- Construction and inspection ---- *)

  fun fromStructureConstants (ctx : 'a RC.field_ctx, {domains, codomain, coeffs}) : 'a tensor =
    if List.null domains then
      E.raiseError (E.Domain, "Multilinear.fromStructureConstants", "domains list must be non-empty")
    else if codomain < 0 orelse List.exists (fn d => d < 0) domains then
      E.raiseError (E.Domain, "Multilinear.fromStructureConstants", "slot dimensions must be >= 0")
    else
      let
        val domVec = Vector.fromList domains
        val (strides, totalInf) = computeStrides (domVec, codomain)
      in
        if IntInf.fromInt (Vector.length coeffs) <> totalInf then
          E.raiseError (E.DimensionMismatch, "Multilinear.fromStructureConstants",
            "coeffs length does not match product of slot dimensions")
        else
          {ctx = ctx, domains = domVec, codomain = codomain, strides = strides, coeffs = coeffs}
      end

  fun fromTabulate (ctx : 'a RC.field_ctx, domains : int list, codomain : int, f : int list -> 'a vector) : 'a tensor =
    if List.null domains then
      E.raiseError (E.Domain, "Multilinear.fromTabulate", "domains list must be non-empty")
    else if codomain < 0 orelse List.exists (fn d => d < 0) domains then
      E.raiseError (E.Domain, "Multilinear.fromTabulate", "slot dimensions must be >= 0")
    else
      let
        val domVec = Vector.fromList domains
        val (strides, totalInf) = computeStrides (domVec, codomain)
        val total = IntInf.toInt totalInf
        val arr = Array.array (total, #zero (#ring ctx))
        val () = forEachMultiIndex (domVec, fn idxs =>
          let
            val idxList = List.tabulate (Vector.length idxs, fn i => Vector.sub (idxs, i))
            val outVec = f idxList
          in
            if Vector.length outVec <> codomain then
              E.raiseError (E.DimensionMismatch, "Multilinear.fromTabulate", "tabulated vector length differs from codomain")
            else
              let
                fun baseOffset (a, acc) =
                  if a >= Vector.length domVec then acc
                  else baseOffset (a + 1, acc + Vector.sub (idxs, a) * Vector.sub (strides, a))
                val off = baseOffset (0, 0)
                fun writeK k =
                  if k >= codomain then ()
                  else (Array.update (arr, off + k, Vector.sub (outVec, k)); writeK (k + 1))
              in
                writeK 0
              end
          end)
      in
        {ctx = ctx, domains = domVec, codomain = codomain, strides = strides, coeffs = Array.vector arr}
      end

  fun fromBilinearForms (ctx : 'a RC.field_ctx, forms : 'a MatCtx.mat list) : 'a tensor =
    case forms of
      [] => E.raiseError (E.Domain, "Multilinear.fromBilinearForms", "forms list must be non-empty")
    | f0 :: rest =>
        let
          val d1 = Vector.length f0
          val d2 = if d1 = 0 then 0 else Vector.length (Vector.sub (f0, 0))
          val () = List.app (fn m =>
            if Vector.length m <> d1 orelse
               (d1 > 0 andalso not (Vector.all (fn row => Vector.length row = d2) m)) then
              E.raiseError (E.DimensionMismatch, "Multilinear.fromBilinearForms", "form matrix dimensions differ")
            else ()) (f0 :: rest)
          val d0 = List.length forms
          val fVec = Vector.fromList forms
        in
          fromTabulate (ctx, [d1, d2], d0, fn idxs =>
            case idxs of
              [i, j] => Vector.tabulate (d0, fn k => Vector.sub (Vector.sub (Vector.sub (fVec, k), i), j))
            | _ => Vector.fromList [])
        end

  fun fromAlgebraTable (ctx : 'a RC.field_ctx, dim : int, mulBasis : int * int -> 'a vector) : 'a tensor =
    fromTabulate (ctx, [dim, dim], dim, fn idxs =>
      case idxs of
        [i, j] => mulBasis (i, j)
      | _ => Vector.fromList [])

  fun field (t : 'a tensor) : 'a RC.field_ctx = #ctx t
  fun valence (t : 'a tensor) : int = 1 + Vector.length (#domains t)
  fun codomainDim (t : 'a tensor) : int = #codomain t
  fun domainDims (t : 'a tensor) : int vector = #domains t
  fun structureConstants (t : 'a tensor) : 'a vector = #coeffs t

  fun frame (t : 'a tensor) : 'a VecSpace.t vector =
    let
      val ctx = #ctx t
      val v = Vector.length (#domains t)
    in
      Vector.tabulate (v + 1, fn slot =>
        if slot = 0 then VecSpace.fullSpace (ctx, #codomain t)
        else VecSpace.fullSpace (ctx, Vector.sub (#domains t, slot - 1)))
    end

  fun equal (s : 'a tensor, t : 'a tensor) : bool =
    let
      val () = checkSameField ("Multilinear.equal", #ctx s, #ctx t)
      val eq = #equal (#ring (#ctx s))
      val ds = #domains s
      val dt = #domains t
      val cs = #coeffs s
      val ct = #coeffs t
      fun eqIntVec (a, b) =
        Vector.length a = Vector.length b andalso
        let
          fun go i =
            if i >= Vector.length a then true
            else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
        in
          go 0
        end
      fun eqCoeffs i =
        if i >= Vector.length cs then true
        else eq (Vector.sub (cs, i), Vector.sub (ct, i)) andalso eqCoeffs (i + 1)
    in
      #codomain s = #codomain t andalso eqIntVec (ds, dt) andalso
      Vector.length cs = Vector.length ct andalso eqCoeffs 0
    end

  (* ---- Evaluation, system of forms, slice, contraction, direct sum ---- *)

  fun eval (t : 'a tensor, vecs : 'a vector list) : 'a vector =
    let
      val doms = #domains t
      val v = Vector.length doms
      val d0 = #codomain t
      val r = #ring (#ctx t)
    in
      if List.length vecs <> v then
        E.raiseError (E.DimensionMismatch, "Multilinear.eval", "wrong number of input vectors")
      else
        let
          val uVec = Vector.fromList vecs
          val () = Vector.appi (fn (a, u) =>
            if Vector.length u <> Vector.sub (doms, a) then
              E.raiseError (E.DimensionMismatch, "Multilinear.eval", "input vector length mismatch")
            else ()) uVec
          val acc = Array.array (d0, #zero r)
          val () = forEachMultiIndex (doms, fn idxs =>
            let
              fun prodWeight (a, w) =
                if a >= v then w
                else
                  let val ua = Vector.sub (Vector.sub (uVec, a), Vector.sub (idxs, a)) in
                    if #isZero r ua then #zero r
                    else prodWeight (a + 1, #mul r (w, ua))
                  end
              val w = prodWeight (0, #one r)
            in
              if #isZero r w then ()
              else
                let
                  val off = flatIndex (t, idxs, 0)
                  fun addK k =
                    if k >= d0 then ()
                    else
                      (Array.update (acc, k, #add r (Array.sub (acc, k), #mul r (w, Vector.sub (#coeffs t, off + k))));
                       addK (k + 1))
                in
                  addK 0
                end
            end)
        in
          Array.vector acc
        end
    end

  fun systemOfForms (t : 'a tensor) : 'a MatCtx.mat list =
    if valence t <> 3 then
      E.raiseError (E.Domain, "Multilinear.systemOfForms", "systemOfForms requires a valence-3 bilinear tensor")
    else
      let
        val d1 = Vector.sub (#domains t, 0)
        val d2 = Vector.sub (#domains t, 1)
        val d0 = #codomain t
      in
        List.tabulate (d0, fn k =>
          if d1 = 0 then Vector.fromList []
          else
            Vector.tabulate (d1, fn i =>
              Vector.tabulate (d2, fn j =>
                getEntry (t, Vector.fromList [i, j], k))))
      end

  fun slice (t : 'a tensor, slot : int, idx : int) : 'a tensor =
    let
      val v = Vector.length (#domains t)
      val d0 = #codomain t
    in
      if slot < 0 orelse slot > v then
        E.raiseError (E.Domain, "Multilinear.slice", "slot index out of range")
      else if slot = 0 then
        if idx < 0 orelse idx >= d0 then
          E.raiseError (E.Domain, "Multilinear.slice", "codomain coordinate out of range")
        else
          let
            val domList = List.tabulate (v, fn i => Vector.sub (#domains t, i))
          in
            fromTabulate (#ctx t, domList, 1, fn idxs =>
              Vector.fromList [getEntry (t, Vector.fromList idxs, idx)])
          end
      else if v <= 1 then
        E.raiseError (E.Domain, "Multilinear.slice", "cannot slice the sole domain slot of a valence-2 tensor")
      else
        let
          val slot0 = slot - 1
          val dSlot = Vector.sub (#domains t, slot0)
        in
          if idx < 0 orelse idx >= dSlot then
            E.raiseError (E.Domain, "Multilinear.slice", "basis index out of range for slot")
          else
            let
              fun dropSlot (a, acc) =
                if a >= v then List.rev acc
                else if a = slot0 then dropSlot (a + 1, acc)
                else dropSlot (a + 1, Vector.sub (#domains t, a) :: acc)
              val newDoms = dropSlot (0, [])
              fun insertIdx (xs, pos) =
                if pos = 0 then idx :: xs
                else
                  case xs of
                    [] => [idx]
                  | y :: ys => y :: insertIdx (ys, pos - 1)
            in
              fromTabulate (#ctx t, newDoms, d0, fn subIdxs =>
                let val full = Vector.fromList (insertIdx (subIdxs, slot0)) in
                  Vector.tabulate (d0, fn k => getEntry (t, full, k))
                end)
            end
        end
    end

  fun contraction (t : 'a tensor, slot : int, vec : 'a vector) : 'a tensor =
    let
      val ctx = #ctx t
      val r = #ring ctx
      val v = Vector.length (#domains t)
      val d0 = #codomain t
    in
      if slot < 0 orelse slot > v then
        E.raiseError (E.Domain, "Multilinear.contraction", "slot index out of range")
      else if slot = 0 then
        if Vector.length vec <> d0 then
          E.raiseError (E.DimensionMismatch, "Multilinear.contraction", "covector length differs from codomain dim")
        else
          let
            val domList = List.tabulate (v, fn i => Vector.sub (#domains t, i))
          in
            fromTabulate (ctx, domList, 1, fn idxs =>
              let
                val idxV = Vector.fromList idxs
                fun dot (k, acc) =
                  if k >= d0 then acc
                  else dot (k + 1, #add r (acc, #mul r (Vector.sub (vec, k), getEntry (t, idxV, k))))
              in
                Vector.fromList [dot (0, #zero r)]
              end)
          end
      else if v <= 1 then
        E.raiseError (E.Domain, "Multilinear.contraction", "cannot contract the sole domain slot")
      else
        let
          val slot0 = slot - 1
          val dSlot = Vector.sub (#domains t, slot0)
        in
          if Vector.length vec <> dSlot then
            E.raiseError (E.DimensionMismatch, "Multilinear.contraction", "vector length differs from slot dimension")
          else
            let
              fun dropSlot (a, acc) =
                if a >= v then List.rev acc
                else if a = slot0 then dropSlot (a + 1, acc)
                else dropSlot (a + 1, Vector.sub (#domains t, a) :: acc)
              val newDoms = dropSlot (0, [])
              fun insertAt (xs, pos, x) =
                if pos = 0 then x :: xs
                else
                  case xs of
                    [] => [x]
                  | y :: ys => y :: insertAt (ys, pos - 1, x)
            in
              fromTabulate (ctx, newDoms, d0, fn subIdxs =>
                Vector.tabulate (d0, fn k =>
                  let
                    fun sumI (i, acc) =
                      if i >= dSlot then acc
                      else
                        let val ci = Vector.sub (vec, i) in
                          if #isZero r ci then sumI (i + 1, acc)
                          else
                            let val full = Vector.fromList (insertAt (subIdxs, slot0, i)) in
                              sumI (i + 1, #add r (acc, #mul r (ci, getEntry (t, full, k))))
                            end
                        end
                  in
                    sumI (0, #zero r)
                  end))
            end
        end
    end

  fun directSum (ts : 'a tensor list) : 'a tensor =
    case ts of
      [] => E.raiseError (E.Domain, "Multilinear.directSum", "tensor list must be non-empty")
    | [t] => t
    | t0 :: rest =>
        let
          val ctx = #ctx t0
          val r = #ring ctx
          val v = Vector.length (#domains t0)
          val () = List.app (fn ti =>
            (checkSameField ("Multilinear.directSum", ctx, #ctx ti);
             if Vector.length (#domains ti) <> v then
               E.raiseError (E.DimensionMismatch, "Multilinear.directSum", "tensor valences differ")
             else ())) rest
          val totDoms = List.tabulate (v, fn a =>
            List.foldl (fn (ti, acc) => acc + Vector.sub (#domains ti, a)) 0 ts)
          val totCod = List.foldl (fn (ti, acc) => acc + #codomain ti) 0 ts
          val domVec = Vector.fromList totDoms
          val (strides, totalInf) = computeStrides (domVec, totCod)
          val arr = Array.array (IntInf.toInt totalInf, #zero r)
          fun copyAll ([], _, _) = ()
            | copyAll (ti :: more, domOffs : int vector, codOff : int) =
                let
                  val d0i = #codomain ti
                  val () = forEachMultiIndex (#domains ti, fn idxs =>
                    let
                      fun baseOff (a, acc) =
                        if a >= v then acc
                        else baseOff (a + 1, acc + (Vector.sub (domOffs, a) + Vector.sub (idxs, a)) * Vector.sub (strides, a))
                      val dstOff = baseOff (0, 0) + codOff
                      val srcOff = flatIndex (ti, idxs, 0)
                      fun cp k =
                        if k >= d0i then ()
                        else (Array.update (arr, dstOff + k, Vector.sub (#coeffs ti, srcOff + k)); cp (k + 1))
                    in
                      cp 0
                    end)
                  val nextOffs = Vector.tabulate (v, fn a =>
                    Vector.sub (domOffs, a) + Vector.sub (#domains ti, a))
                in
                  copyAll (more, nextOffs, codOff + d0i)
                end
          val () = copyAll (ts, Vector.tabulate (v, fn _ => 0), 0)
        in
          {ctx = ctx, domains = domVec, codomain = totCod, strides = strides, coeffs = Array.vector arr}
        end

  fun applyIsotopism (t : 'a tensor, mats : 'a MatCtx.mat vector) : 'a tensor =
    let
      val ctx = #ctx t
      val r = #ring ctx
      val v = Vector.length (#domains t)
      val d0 = #codomain t
    in
      if Vector.length mats <> v + 1 then
        E.raiseError (E.DimensionMismatch, "Multilinear.applyIsotopism", "expected valence matrices #[H_0, ..., H_v]")
      else
        let
          val h0 = Vector.sub (mats, 0)
          val () =
            if Vector.length h0 <> d0 orelse (d0 > 0 andalso not (Vector.all (fn row => Vector.length row = d0) h0)) then
              E.raiseError (E.DimensionMismatch, "Multilinear.applyIsotopism", "H_0 shape mismatch")
            else ()
          val h0Inv =
            if d0 = 0 then Vector.fromList []
            else
              case MatCtx.invOpt ctx h0 of
                SOME invM => invM
              | NONE => E.raiseError (E.Singular, "Multilinear.applyIsotopism", "H_0 must be invertible")
          val domList = List.tabulate (v, fn a =>
            let
              val ha = Vector.sub (mats, a + 1)
              val da = Vector.sub (#domains t, a)
              val () =
                if Vector.length ha <> da orelse (da > 0 andalso not (Vector.all (fn row => Vector.length row = da) ha)) then
                  E.raiseError (E.DimensionMismatch, "Multilinear.applyIsotopism", "H_a shape mismatch")
                else ()
            in
              da
            end)
          fun vecMat (u, m, cols) =
            Vector.tabulate (cols, fn j =>
              let
                fun dot (i, acc) =
                  if i >= Vector.length u then acc
                  else dot (i + 1, #add r (acc, #mul r (Vector.sub (u, i), Vector.sub (Vector.sub (m, i), j))))
              in
                dot (0, #zero r)
              end)
        in
          fromTabulate (ctx, domList, d0, fn idxs =>
            let
              val mappedInputs = List.tabulate (v, fn a =>
                Vector.sub (Vector.sub (mats, a + 1), List.nth (idxs, a)))
              val y = eval (t, mappedInputs)
            in
              if d0 = 0 then Vector.fromList [] else vecMat (y, h0Inv, d0)
            end)
        end
    end

  (* ---- Radicals and symmetry predicates ---- *)

  fun radical (t : 'a tensor, slot : int) : 'a VecSpace.t =
    let
      val ctx = #ctx t
      val v = Vector.length (#domains t)
      val d0 = #codomain t
    in
      if slot < 1 orelse slot > v then
        E.raiseError (E.Domain, "Multilinear.radical", "domain slot index must be in 1..v")
      else
        let
          val slot0 = slot - 1
          val dSlot = Vector.sub (#domains t, slot0)
        in
          if dSlot = 0 then VecSpace.zeroSpace (ctx, 0)
          else if d0 = 0 then VecSpace.fullSpace (ctx, dSlot)
          else
            let
              val solver = makeLinearSolver ctx dSlot
              val r = #ring ctx
              val otherDoms = Vector.tabulate (v, fn a => if a = slot0 then 1 else Vector.sub (#domains t, a))
              val () = forEachMultiIndex (otherDoms, fn baseIdx =>
                let
                  fun loopK k =
                    if k >= d0 then ()
                    else
                      let
                        val eqRow = Array.tabulate (dSlot, fn i =>
                          let
                            val full = Vector.tabulate (v, fn a => if a = slot0 then i else Vector.sub (baseIdx, a))
                          in
                            getEntry (t, full, k)
                          end)
                      in
                        #addRow solver eqRow;
                        loopK (k + 1)
                      end
                in
                  loopK 0
                end)
              val kerBasis = #nullspace solver ()
            in
              VecSpace.fromGenerators (ctx, dSlot, kerBasis)
            end
        end
    end

  fun radicals (t : 'a tensor) : 'a VecSpace.t list =
    List.tabulate (Vector.length (#domains t), fn a => radical (t, a + 1))

  fun image (t : 'a tensor) : 'a VecSpace.t =
    let
      val ctx = #ctx t
      val d0 = #codomain t
    in
      if d0 = 0 then VecSpace.zeroSpace (ctx, 0)
      else
        let
          val doms = #domains t
          val v = Vector.length doms
          fun collect (a, prefixRev, acc) =
            if a >= v then
              let
                val idxV = Vector.fromList (List.rev prefixRev)
                val outV = Vector.tabulate (d0, fn k => getEntry (t, idxV, k))
              in
                if Vector.all (#isZero (#ring ctx)) outV then acc else outV :: acc
              end
            else
              let
                val da = Vector.sub (doms, a)
                fun loop (i, curAcc) =
                  if i >= da then curAcc
                  else loop (i + 1, collect (a + 1, i :: prefixRev, curAcc))
              in
                loop (0, acc)
              end
        in
          VecSpace.fromGenerators (ctx, d0, collect (0, [], []))
        end
    end

  fun isNondegenerate (t : 'a tensor) : bool =
    List.all (fn rad => VecSpace.dimension rad = 0) (radicals t)

  fun allDomainsEqual (doms : int vector) : bool =
    let
      val v = Vector.length doms
      val d = Vector.sub (doms, 0)
      fun check a =
        if a >= v then true
        else Vector.sub (doms, a) = d andalso check (a + 1)
    in
      check 1
    end

  fun isAlternating (t : 'a tensor) : bool =
    let
      val doms = #domains t
      val v = Vector.length doms
      val d0 = #codomain t
      val r = #ring (#ctx t)
    in
      if v < 2 orelse not (allDomainsEqual doms) then false
      else
        let
          exception NotAlt
          val () = forEachMultiIndex (doms, fn idxs =>
            let
              (* Check repeated indices -> must be 0 *)
              fun hasDup i =
                if i >= v then false
                else
                  let
                    val xi = Vector.sub (idxs, i)
                    fun scan j =
                      if j >= v then false
                      else if Vector.sub (idxs, j) = xi then true
                      else scan (j + 1)
                  in
                    scan (i + 1) orelse hasDup (i + 1)
                  end
            in
              if hasDup 0 then
                let
                  fun checkZ k =
                    if k >= d0 then ()
                    else if not (#isZero r (getEntry (t, idxs, k))) then raise NotAlt
                    else checkZ (k + 1)
                in
                  checkZ 0
                end
              else
                (* Check adjacent swaps negate *)
                let
                  fun checkSwap a =
                    if a >= v - 1 then ()
                    else
                      let
                        val swapped = Vector.tabulate (v, fn b =>
                          if b = a then Vector.sub (idxs, a + 1)
                          else if b = a + 1 then Vector.sub (idxs, a)
                          else Vector.sub (idxs, b))
                        fun checkK k =
                          if k >= d0 then ()
                          else
                            let
                              val x = getEntry (t, idxs, k)
                              val y = getEntry (t, swapped, k)
                            in
                              if not (#equal r (x, #neg r y)) then raise NotAlt
                              else checkK (k + 1)
                            end
                      in
                        checkK 0;
                        checkSwap (a + 1)
                      end
                in
                  checkSwap 0
                end
            end)
        in
          true
        end
        handle NotAlt => false
    end

  fun isSymmetric (t : 'a tensor) : bool =
    let
      val doms = #domains t
      val v = Vector.length doms
      val d0 = #codomain t
      val r = #ring (#ctx t)
    in
      if v < 2 orelse not (allDomainsEqual doms) then false
      else
        let
          exception NotSym
          val () = forEachMultiIndex (doms, fn idxs =>
            let
              fun checkSwap a =
                if a >= v - 1 then ()
                else
                  let
                    val swapped = Vector.tabulate (v, fn b =>
                      if b = a then Vector.sub (idxs, a + 1)
                      else if b = a + 1 then Vector.sub (idxs, a)
                      else Vector.sub (idxs, b))
                    fun checkK k =
                      if k >= d0 then ()
                      else
                        if not (#equal r (getEntry (t, idxs, k), getEntry (t, swapped, k))) then raise NotSym
                        else checkK (k + 1)
                  in
                    checkK 0;
                    checkSwap (a + 1)
                  end
            in
              checkSwap 0
            end)
        in
          true
        end
        handle NotSym => false
    end

  (* ---- Linear-system operator algebras ---- *)

  fun unpackSlotMatrices (slotDims : int vector, offsets : int vector, vec : 'a vector) : 'a MatCtx.mat vector =
    Vector.tabulate (Vector.length slotDims, fn s =>
      let
        val d = Vector.sub (slotDims, s)
        val off = Vector.sub (offsets, s)
      in
        if d = 0 then Vector.fromList []
        else
          Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j => Vector.sub (vec, off + i * d + j)))
      end)

  fun slotLayout (t : 'a tensor) : int vector * int vector * int =
    let
      val v = Vector.length (#domains t)
      val dims = Vector.tabulate (v + 1, fn s =>
        if s = 0 then #codomain t else Vector.sub (#domains t, s - 1))
      val offs = Array.array (v + 1, 0)
      fun fill (s, acc) =
        if s > v then acc
        else
          let val d = Vector.sub (dims, s) in
            Array.update (offs, s, acc);
            fill (s + 1, acc + d * d)
          end
      val total = fill (0, 0)
    in
      (dims, Array.vector offs, total)
    end

  fun derivations (t : 'a tensor) : 'a op_algebra =
    let
      val ctx = #ctx t
      val r = #ring ctx
      val v = Vector.length (#domains t)
      val d0 = #codomain t
      val (dims, offs, nVars) = slotLayout t
      val solver = makeLinearSolver ctx nVars
      val () = forEachMultiIndex (#domains t, fn idxs =>
        let
          fun loopK k =
            if k >= d0 then ()
            else
              let
                val eq = Array.array (nVars, #zero r)
                (* + sum_{a=1..v} sum_j (D_a)_{i_a, j} * T[i_1, ..., j, ..., i_v; k] *)
                fun addSlot a =
                  if a >= v then ()
                  else
                    let
                      val da = Vector.sub (#domains t, a)
                      val ia = Vector.sub (idxs, a)
                      val offA = Vector.sub (offs, a + 1)
                      fun loopJ j =
                        if j >= da then ()
                        else
                          let
                            val repl = Vector.tabulate (v, fn b => if b = a then j else Vector.sub (idxs, b))
                            val coeff = getEntry (t, repl, k)
                            val varIdx = offA + ia * da + j
                          in
                            Array.update (eq, varIdx, #add r (Array.sub (eq, varIdx), coeff));
                            loopJ (j + 1)
                          end
                    in
                      loopJ 0;
                      addSlot (a + 1)
                    end
                val () = addSlot 0
                (* - sum_m T[i_1, ..., i_v; m] * (D_0)_{m, k} *)
                val off0 = Vector.sub (offs, 0)
                fun subCod m =
                  if m >= d0 then ()
                  else
                    let
                      val coeff = getEntry (t, idxs, m)
                      val varIdx = off0 + m * d0 + k
                    in
                      Array.update (eq, varIdx, #sub r (Array.sub (eq, varIdx), coeff));
                      subCod (m + 1)
                    end
                val () = subCod 0
                val () = #addRow solver eq
              in
                loopK (k + 1)
              end
        in
          loopK 0
        end)
      val solVecs = #nullspace solver ()
      val basis = List.map (fn vec => unpackSlotMatrices (dims, offs, vec)) solVecs
    in
      {dim = List.length basis, basis = basis}
    end

  fun algebraDerivations (t : 'a tensor) : 'a MatCtx.mat list =
    let
      val ctx = #ctx t
      val r = #ring ctx
      val v = Vector.length (#domains t)
      val d = #codomain t
    in
      if not (Vector.all (fn da => da = d) (#domains t)) then
        E.raiseError (E.Domain, "Multilinear.algebraDerivations", "all slot dimensions must be equal")
      else if d = 0 then []
      else
        let
          val nVars = d * d
          val solver = makeLinearSolver ctx nVars
          val () = forEachMultiIndex (#domains t, fn idxs =>
            let
              fun loopK k =
                if k >= d then ()
                else
                  let
                    val eq = Array.array (nVars, #zero r)
                    fun addSlot a =
                      if a >= v then ()
                      else
                        let
                          val ia = Vector.sub (idxs, a)
                          fun loopJ j =
                            if j >= d then ()
                            else
                              let
                                val repl = Vector.tabulate (v, fn b => if b = a then j else Vector.sub (idxs, b))
                                val coeff = getEntry (t, repl, k)
                                val varIdx = ia * d + j
                              in
                                Array.update (eq, varIdx, #add r (Array.sub (eq, varIdx), coeff));
                                loopJ (j + 1)
                              end
                        in
                          loopJ 0;
                          addSlot (a + 1)
                        end
                    val () = addSlot 0
                    fun subCod m =
                      if m >= d then ()
                      else
                        let
                          val coeff = getEntry (t, idxs, m)
                          val varIdx = m * d + k
                        in
                          Array.update (eq, varIdx, #sub r (Array.sub (eq, varIdx), coeff));
                          subCod (m + 1)
                        end
                    val () = subCod 0
                    val () = #addRow solver eq
                  in
                    loopK (k + 1)
                  end
            in
              loopK 0
            end)
          val solVecs = #nullspace solver ()
        in
          List.map (fn vec =>
            Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => Vector.sub (vec, i * d + j)))) solVecs
        end
    end

  fun centroid (t : 'a tensor) : 'a op_algebra =
    let
      val ctx = #ctx t
      val r = #ring ctx
      val v = Vector.length (#domains t)
      val d0 = #codomain t
      val (dims, offs, nVars) = slotLayout t
      val solver = makeLinearSolver ctx nVars
      val off0 = Vector.sub (offs, 0)
      val () = forEachMultiIndex (#domains t, fn idxs =>
        let
          fun loopSlot a =
            if a >= v then ()
            else
              let
                val da = Vector.sub (#domains t, a)
                val ia = Vector.sub (idxs, a)
                val offA = Vector.sub (offs, a + 1)
                fun loopK k =
                  if k >= d0 then ()
                  else
                    let
                      val eq = Array.array (nVars, #zero r)
                      fun addJ j =
                        if j >= da then ()
                        else
                          let
                            val repl = Vector.tabulate (v, fn b => if b = a then j else Vector.sub (idxs, b))
                            val coeff = getEntry (t, repl, k)
                            val varIdx = offA + ia * da + j
                          in
                            Array.update (eq, varIdx, #add r (Array.sub (eq, varIdx), coeff));
                            addJ (j + 1)
                          end
                      val () = addJ 0
                      fun subM m =
                        if m >= d0 then ()
                        else
                          let
                            val coeff = getEntry (t, idxs, m)
                            val varIdx = off0 + m * d0 + k
                          in
                            Array.update (eq, varIdx, #sub r (Array.sub (eq, varIdx), coeff));
                            subM (m + 1)
                          end
                      val () = subM 0
                      val () = #addRow solver eq
                    in
                      loopK (k + 1)
                    end
              in
                loopK 0;
                loopSlot (a + 1)
              end
        in
          loopSlot 0
        end)
      val solVecs = #nullspace solver ()
      val basis = List.map (fn vec => unpackSlotMatrices (dims, offs, vec)) solVecs
    in
      {dim = List.length basis, basis = basis}
    end

  fun unpackPair (dA : int, dB : int, vec : 'a vector) : 'a MatCtx.mat * 'a MatCtx.mat =
    let
      val mA =
        if dA = 0 then Vector.fromList []
        else Vector.tabulate (dA, fn i => Vector.tabulate (dA, fn j => Vector.sub (vec, i * dA + j)))
      val off = dA * dA
      val mB =
        if dB = 0 then Vector.fromList []
        else Vector.tabulate (dB, fn i => Vector.tabulate (dB, fn j => Vector.sub (vec, off + i * dB + j)))
    in
      (mA, mB)
    end

  fun leftNucleus (t : 'a tensor) : 'a pair_algebra =
    if valence t <> 3 then
      E.raiseError (E.Domain, "Multilinear.leftNucleus", "leftNucleus requires valence 3")
    else
      let
        val ctx = #ctx t
        val r = #ring ctx
        val d1 = Vector.sub (#domains t, 0)
        val d2 = Vector.sub (#domains t, 1)
        val d0 = #codomain t
        val nVars = d1 * d1 + d0 * d0
        val offZ = d1 * d1
        val solver = makeLinearSolver ctx nVars
        val () = forEachMultiIndex (#domains t, fn idxs =>
          let
            val i = Vector.sub (idxs, 0)
            val j = Vector.sub (idxs, 1)
            fun loopK k =
              if k >= d0 then ()
              else
                let
                  val eq = Array.array (nVars, #zero r)
                  fun addP p =
                    if p >= d1 then ()
                    else
                      let
                        val coeff = getEntry (t, Vector.fromList [p, j], k)
                        val vi = i * d1 + p
                      in
                        Array.update (eq, vi, #add r (Array.sub (eq, vi), coeff));
                        addP (p + 1)
                      end
                  fun subM m =
                    if m >= d0 then ()
                    else
                      let
                        val coeff = getEntry (t, idxs, m)
                        val vi = offZ + m * d0 + k
                      in
                        Array.update (eq, vi, #sub r (Array.sub (eq, vi), coeff));
                        subM (m + 1)
                      end
                in
                  addP 0;
                  subM 0;
                  #addRow solver eq;
                  loopK (k + 1)
                end
          in
            loopK 0
          end)
        val basis = List.map (fn vec => unpackPair (d1, d0, vec)) (#nullspace solver ())
      in
        {dim = List.length basis, basis = basis}
      end

  fun rightNucleus (t : 'a tensor) : 'a pair_algebra =
    if valence t <> 3 then
      E.raiseError (E.Domain, "Multilinear.rightNucleus", "rightNucleus requires valence 3")
    else
      let
        val ctx = #ctx t
        val r = #ring ctx
        val d1 = Vector.sub (#domains t, 0)
        val d2 = Vector.sub (#domains t, 1)
        val d0 = #codomain t
        val nVars = d2 * d2 + d0 * d0
        val offZ = d2 * d2
        val solver = makeLinearSolver ctx nVars
        val () = forEachMultiIndex (#domains t, fn idxs =>
          let
            val i = Vector.sub (idxs, 0)
            val j = Vector.sub (idxs, 1)
            fun loopK k =
              if k >= d0 then ()
              else
                let
                  val eq = Array.array (nVars, #zero r)
                  fun addQ q =
                    if q >= d2 then ()
                    else
                      let
                        val coeff = getEntry (t, Vector.fromList [i, q], k)
                        val vi = j * d2 + q
                      in
                        Array.update (eq, vi, #add r (Array.sub (eq, vi), coeff));
                        addQ (q + 1)
                      end
                  fun subM m =
                    if m >= d0 then ()
                    else
                      let
                        val coeff = getEntry (t, idxs, m)
                        val vi = offZ + m * d0 + k
                      in
                        Array.update (eq, vi, #sub r (Array.sub (eq, vi), coeff));
                        subM (m + 1)
                      end
                in
                  addQ 0;
                  subM 0;
                  #addRow solver eq;
                  loopK (k + 1)
                end
          in
            loopK 0
          end)
        val basis = List.map (fn vec => unpackPair (d2, d0, vec)) (#nullspace solver ())
      in
        {dim = List.length basis, basis = basis}
      end

  fun midNucleus (t : 'a tensor) : 'a pair_algebra =
    if valence t <> 3 then
      E.raiseError (E.Domain, "Multilinear.midNucleus", "midNucleus requires valence 3")
    else
      let
        val ctx = #ctx t
        val r = #ring ctx
        val d1 = Vector.sub (#domains t, 0)
        val d2 = Vector.sub (#domains t, 1)
        val d0 = #codomain t
        val nVars = d1 * d1 + d2 * d2
        val offY = d1 * d1
        val solver = makeLinearSolver ctx nVars
        val () = forEachMultiIndex (#domains t, fn idxs =>
          let
            val i = Vector.sub (idxs, 0)
            val j = Vector.sub (idxs, 1)
            fun loopK k =
              if k >= d0 then ()
              else
                let
                  val eq = Array.array (nVars, #zero r)
                  fun addP p =
                    if p >= d1 then ()
                    else
                      let
                        val coeff = getEntry (t, Vector.fromList [p, j], k)
                        val vi = i * d1 + p
                      in
                        Array.update (eq, vi, #add r (Array.sub (eq, vi), coeff));
                        addP (p + 1)
                      end
                  fun subQ q =
                    if q >= d2 then ()
                    else
                      let
                        val coeff = getEntry (t, Vector.fromList [i, q], k)
                        val vi = offY + j * d2 + q
                      in
                        Array.update (eq, vi, #sub r (Array.sub (eq, vi), coeff));
                        subQ (q + 1)
                      end
                in
                  addP 0;
                  subQ 0;
                  #addRow solver eq;
                  loopK (k + 1)
                end
          in
            loopK 0
          end)
        val basis = List.map (fn vec => unpackPair (d1, d2, vec)) (#nullspace solver ())
      in
        {dim = List.length basis, basis = basis}
      end

  fun adjointAlgebra (t : 'a tensor) : 'a adjoint_algebra =
    if valence t <> 3 then
      E.raiseError (E.Domain, "Multilinear.adjointAlgebra", "adjointAlgebra requires valence 3")
    else
      let
        val ctx = #ctx t
        val d1 = Vector.sub (#domains t, 0)
        val d2 = Vector.sub (#domains t, 1)
        val {dim, basis} = midNucleus t
        val star = isSymmetric t orelse isAlternating t
        fun mulPair ((x1, y1), (x2, y2)) =
          (matMulChecked ctx (d1, d1, d1, x1, x2),
           matMulChecked ctx (d2, d2, d2, y2, y1))
        val invOpt = if star then SOME (fn (x, y) => (y, x)) else NONE
      in
        {dim = dim, basis = basis, mul = mulPair, isStarAlgebra = star, involutionOpt = invOpt}
      end

  (* ---- Homotopism and isotopism checks ---- *)

  fun homotopismCheck (s : 'a tensor, t : 'a tensor, hs : 'a MatCtx.mat vector) : bool =
    let
      val ctx = #ctx s
      val r = #ring ctx
      val v = Vector.length (#domains s)
    in
      #characteristic r = #characteristic (#ring (#ctx t)) andalso
      #name r = #name (#ring (#ctx t)) andalso
      Vector.length (#domains t) = v andalso
      Vector.length hs = v + 1 andalso
      let
        val h0 = Vector.sub (hs, 0)
        val sCod = #codomain s
        val tCod = #codomain t
        fun hasShape (rows, cols, m) =
          if rows = 0 then Vector.length m = 0
          else Vector.length m = rows andalso Vector.all (fn row => Vector.length row = cols) m
        fun checkAllShapes a =
          if a > v then true
          else
            let
              val rDim = if a = 0 then sCod else Vector.sub (#domains s, a - 1)
              val cDim = if a = 0 then tCod else Vector.sub (#domains t, a - 1)
            in
              hasShape (rDim, cDim, Vector.sub (hs, a)) andalso checkAllShapes (a + 1)
            end
      in
        if not (checkAllShapes 0) then false
        else
          let
            exception FailHom
            val () = forEachMultiIndex (#domains s, fn idxs =>
              let
                val inputsT = List.tabulate (v, fn a =>
                  Vector.sub (Vector.sub (hs, a + 1), Vector.sub (idxs, a)))
                val lhs = eval (t, inputsT)
                val sVal = Vector.tabulate (sCod, fn k => getEntry (s, idxs, k))
                val rhs =
                  Vector.tabulate (tCod, fn j =>
                    let
                      fun dot (m, acc) =
                        if m >= sCod then acc
                        else dot (m + 1, #add r (acc, #mul r (Vector.sub (sVal, m), Vector.sub (Vector.sub (h0, m), j))))
                    in
                      dot (0, #zero r)
                    end)
                fun eqVec k =
                  if k >= tCod then ()
                  else if not (#equal r (Vector.sub (lhs, k), Vector.sub (rhs, k))) then raise FailHom
                  else eqVec (k + 1)
              in
                eqVec 0
              end)
          in
            true
          end
          handle FailHom => false
      end
    end

  fun isotopismCheck (s : 'a tensor, t : 'a tensor, hs : 'a MatCtx.mat vector) : bool =
    if not (homotopismCheck (s, t, hs)) then false
    else
      let
        val ctx = #ctx s
        val r = #ring ctx
        val v = Vector.length (#domains s)
        fun checkInv a =
          if a > v then true
          else
            let
              val sDim = if a = 0 then #codomain s else Vector.sub (#domains s, a - 1)
              val tDim = if a = 0 then #codomain t else Vector.sub (#domains t, a - 1)
            in
              sDim = tDim andalso
              (sDim = 0 orelse not (#isZero r (MatCtx.det ctx (Vector.sub (hs, a))))) andalso
              checkInv (a + 1)
            end
      in
        checkInv 0
      end

  (* ---- Commutative finite-dimensional algebra splitting engine (idempotents) ---- *)

  (* Generic tuple-of-matrices algebra: elements are vectors of matrices with shapes `dims`
     and custom component multiplication `mulElem`. *)
  fun flattenTuple (dims : int vector, tup : 'a MatCtx.mat vector) : 'a vector =
    let
      val k = Vector.length dims
      fun collect (s, acc) =
        if s >= k then Vector.fromList (List.rev acc)
        else
          let
            val d = Vector.sub (dims, s)
            val m = Vector.sub (tup, s)
            fun loopI (i, a1) =
              if i >= d then a1
              else
                let
                  val row = Vector.sub (m, i)
                  fun loopJ (j, a2) =
                    if j >= d then a2
                    else loopJ (j + 1, Vector.sub (row, j) :: a2)
                in
                  loopI (i + 1, loopJ (0, a1))
                end
          in
            collect (s + 1, loopI (0, acc))
          end
    in
      collect (0, [])
    end

  fun unflattenTuple (dims : int vector, vec : 'a vector) : 'a MatCtx.mat vector =
    let
      val k = Vector.length dims
      val offs = Array.array (k, 0)
      fun fill (s, acc) =
        if s >= k then ()
        else
          let val d = Vector.sub (dims, s) in
            Array.update (offs, s, acc);
            fill (s + 1, acc + d * d)
          end
      val () = fill (0, 0)
    in
      Vector.tabulate (k, fn s =>
        let
          val d = Vector.sub (dims, s)
          val off = Array.sub (offs, s)
        in
          if d = 0 then Vector.fromList []
          else Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => Vector.sub (vec, off + i * d + j)))
        end)
    end

  fun addTuple (ctx : 'a RC.field_ctx, dims : int vector) (a : 'a MatCtx.mat vector, b : 'a MatCtx.mat vector) =
    Vector.tabulate (Vector.length dims, fn s =>
      let val d = Vector.sub (dims, s) in matAddChecked ctx (d, d, Vector.sub (a, s), Vector.sub (b, s)) end)

  fun subTuple (ctx : 'a RC.field_ctx, dims : int vector) (a : 'a MatCtx.mat vector, b : 'a MatCtx.mat vector) =
    Vector.tabulate (Vector.length dims, fn s =>
      let val d = Vector.sub (dims, s) in matSubChecked ctx (d, d, Vector.sub (a, s), Vector.sub (b, s)) end)

  fun scaleTuple (ctx : 'a RC.field_ctx) (c : 'a, a : 'a MatCtx.mat vector) =
    Vector.map (fn m => matScaleChecked ctx (c, m)) a

  fun zeroTuple (ctx : 'a RC.field_ctx, dims : int vector) =
    Vector.tabulate (Vector.length dims, fn s =>
      let val d = Vector.sub (dims, s) in zeroMat ctx (d, d) end)

  fun idTuple (ctx : 'a RC.field_ctx, dims : int vector) =
    Vector.tabulate (Vector.length dims, fn s => idMat ctx (Vector.sub (dims, s)))

  fun isZeroTuple (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat vector) : bool =
    Vector.all (Vector.all (Vector.all (#isZero (#ring ctx)))) a

  (* Extract center Z(A) of an associative algebra given basis `algBasis` *)
  fun computeCenter (ctx : 'a RC.field_ctx, dims : int vector,
                     mulElem : 'a MatCtx.mat vector * 'a MatCtx.mat vector -> 'a MatCtx.mat vector,
                     algBasis : 'a MatCtx.mat vector list) : 'a MatCtx.mat vector list =
    let
      val r = #ring ctx
      val m = List.length algBasis
    in
      if m <= 1 then algBasis
      else
        let
          val bArr = Vector.fromList algBasis
          val totFlat = Vector.foldl (fn (d, acc) => acc + d * d) 0 dims
          val solver = makeLinearSolver ctx m
          fun loopJ j =
            if j >= m then ()
            else
              let
                val bj = Vector.sub (bArr, j)
                val comms = Vector.tabulate (m, fn i =>
                  let val bi = Vector.sub (bArr, i) in
                    flattenTuple (dims, subTuple (ctx, dims) (mulElem (bi, bj), mulElem (bj, bi)))
                  end)
                fun addFlat f =
                  if f >= totFlat then ()
                  else
                    let
                      val eq = Array.tabulate (m, fn i => Vector.sub (Vector.sub (comms, i), f))
                    in
                      #addRow solver eq;
                      addFlat (f + 1)
                    end
              in
                addFlat 0;
                loopJ (j + 1)
              end
          val () = loopJ 0
          val kerVecs = #nullspace solver ()
        in
          List.map (fn cVec =>
            let
              fun combine (i, acc) =
                if i >= m then acc
                else
                  let val ci = Vector.sub (cVec, i) in
                    if #isZero r ci then combine (i + 1, acc)
                    else combine (i + 1, addTuple (ctx, dims) (acc, scaleTuple ctx (ci, Vector.sub (bArr, i))))
                  end
            in
              combine (0, zeroTuple (ctx, dims))
            end) kerVecs
        end
    end

  (* Split a commutative unital subalgebra (given basis + its unit idempotent eUnit)
     into primitive orthogonal idempotents using factorPoly (and Berlekamp Frobenius when ffOpt = SOME). *)
  fun splitCommAlgebra
      (ctx : 'a RC.field_ctx,
       ffOpt : 'a RC.finite_field_ctx option,
       factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list,
       dims : int vector,
       mulElem : 'a MatCtx.mat vector * 'a MatCtx.mat vector -> 'a MatCtx.mat vector,
       initBasis : 'a MatCtx.mat vector list,
       initUnit : 'a MatCtx.mat vector) : 'a MatCtx.mat vector list =
    let
      val r = #ring ctx
      val totFlat = Vector.foldl (fn (d, acc) => acc + d * d) 0 dims

      fun evalPolyElem (p : 'a PolyCtx.poly, x : 'a MatCtx.mat vector, unitE : 'a MatCtx.mat vector) =
        let val deg = PolyCtx.degree p in
          if deg < 0 then zeroTuple (ctx, dims)
          else
            let
              val init = scaleTuple ctx (Vector.sub (p, deg), unitE)
              fun horner (k, acc) =
                if k < 0 then acc
                else
                  let
                    val ax = mulElem (acc, x)
                    val term = scaleTuple ctx (Vector.sub (p, k), unitE)
                  in
                    horner (k - 1, addTuple (ctx, dims) (ax, term))
                  end
            in
              horner (deg - 1, init)
            end
        end

      fun powElem (x : 'a MatCtx.mat vector, e : IntInf.int, unitE : 'a MatCtx.mat vector) =
        let
          val zeroI = IntInf.fromInt 0
          val oneI = IntInf.fromInt 1
          fun go (base, exp, acc) =
            if exp = zeroI then acc
            else
              let
                val acc' = if IntInf.andb (exp, oneI) <> zeroI then mulElem (acc, base) else acc
                val base' = mulElem (base, base)
                val exp' = IntInf.~>> (exp, 0w1)
              in
                go (base', exp', acc')
              end
        in
          go (x, e, unitE)
        end

      fun polyPow (p : 'a PolyCtx.poly, e : int) : 'a PolyCtx.poly =
        if e <= 0 then Vector.fromList [#one r]
        else if e = 1 then p
        else PolyCtx.mul r (p, polyPow (p, e - 1))

      (* Given a subalgebra basis `subBasis` and its identity `eUnit`, build its VecSpace and try to split via x *)
      fun trySplitWithElem (sp : 'a VecSpace.t, basisVec : 'a MatCtx.mat vector vector,
                            eUnit : 'a MatCtx.mat vector, x : 'a MatCtx.mat vector)
          : ('a MatCtx.mat vector * 'a MatCtx.mat vector) option =
        let
          val d = VecSpace.dimension sp
          (* Left multiplication matrix L_x on sp *)
          val lMat = Vector.tabulate (d, fn i =>
            VecSpace.coordinates (sp, flattenTuple (dims, mulElem (Vector.sub (basisVec, i), x))))
          val mu = MatCtx.minPoly ctx lMat
        in
          if PolyCtx.degree mu <= 1 then NONE
          else
            let
              val rawFactors = factorPoly mu
              (* Group distinct irreducible factors *)
              fun normalizeMonic p =
                let
                  val p0 = PolyCtx.normalize r p
                  val dp = PolyCtx.degree p0
                in
                  if dp < 0 then p0
                  else
                    let val invL = #inv ctx (Vector.sub (p0, dp)) in
                      Vector.map (fn c => #mul r (c, invL)) p0
                    end
                end
              fun polyEq (a, b) =
                Vector.length a = Vector.length b andalso
                let
                  fun go i =
                    if i >= Vector.length a then true
                    else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
                in
                  go 0
                end
              fun mergeFac ((p, e), acc) =
                let val pm = normalizeMonic p in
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
              val grouped = List.foldl mergeFac [] rawFactors
            in
              case grouped of
                [] => NONE
              | [_] => NONE
              | (p1, e1) :: rest =>
                  let
                    val f1 = polyPow (p1, e1)
                    val f2 = List.foldl (fn ((pj, ej), acc) => PolyCtx.mul r (acc, polyPow (pj, ej)))
                               (Vector.fromList [#one r]) rest
                    val {v, ...} = PolyCtx.gcdExt ctx (f1, f2)
                    (* u * f1 + v * f2 = 1 => eA = v(x) * f2(x), eB = eUnit - eA *)
                    val eA = evalPolyElem (PolyCtx.mul r (v, f2), x, eUnit)
                    val eB = subTuple (ctx, dims) (eUnit, eA)
                  in
                    if isZeroTuple ctx eA orelse isZeroTuple ctx eB then NONE
                    else SOME (eA, eB)
                  end
            end
        end

      fun splitSub (subBasis : 'a MatCtx.mat vector list, eUnit : 'a MatCtx.mat vector) : 'a MatCtx.mat vector list =
        let
          val flatRows = List.map (fn b => flattenTuple (dims, b)) subBasis
          val sp = VecSpace.fromGenerators (ctx, totFlat, flatRows)
          val d = VecSpace.dimension sp
        in
          if d <= 1 then [eUnit]
          else
            let
              val basisVec = Vector.tabulate (d, fn i => unflattenTuple (dims, Vector.sub (VecSpace.basis sp, i)))
              fun recursePair (e1, e2) =
                let
                  val b1 = List.tabulate (d, fn i => mulElem (Vector.sub (basisVec, i), e1))
                  val b2 = List.tabulate (d, fn i => mulElem (Vector.sub (basisVec, i), e2))
                in
                  splitSub (b1, e1) @ splitSub (b2, e2)
                end
            in
              case ffOpt of
                SOME ffCtx =>
                  (* Berlekamp Frobenius splitting: ker(x |-> x^q - x) has dim = exact number of primitive idempotents! *)
                  let
                    val q = #order ffCtx
                    val frobDiffMat = Vector.tabulate (d, fn i =>
                      let
                        val bi = Vector.sub (basisVec, i)
                        val biQ = powElem (bi, q, eUnit)
                        val diff = subTuple (ctx, dims) (biQ, bi)
                      in
                        VecSpace.coordinates (sp, flattenTuple (dims, diff))
                      end)
                    val kMat = MatCtx.ker ctx frobDiffMat
                    val kDim = Vector.length kMat
                  in
                    if kDim <= 1 then [eUnit]
                    else
                      (* Pick any element of ker(x^q - x) not in K * eUnit and split! *)
                      let
                        fun findNonScalar idx =
                          if idx >= kDim then NONE
                          else
                            let
                              val cRow = Vector.sub (kMat, idx)
                              val elem = unflattenTuple (dims, VecSpace.fromCoordinates (sp, cRow))
                            in
                              case trySplitWithElem (sp, basisVec, eUnit, elem) of
                                SOME pair => SOME pair
                              | NONE => findNonScalar (idx + 1)
                            end
                      in
                        case findNonScalar 0 of
                          SOME pair => recursePair pair
                        | NONE => [eUnit]
                      end
                  end
              | NONE =>
                  (* General / characteristic-0 deterministic splitting: try b_i, b_i + c*b_j (c=1..d+1), b_i*b_j *)
                  let
                    fun tryBasis i =
                      if i >= d then NONE
                      else
                        case trySplitWithElem (sp, basisVec, eUnit, Vector.sub (basisVec, i)) of
                          SOME pair => SOME pair
                        | NONE => tryBasis (i + 1)
                    fun tryComb (i, j, cInt) =
                      if i >= d then NONE
                      else if j >= d then tryComb (i + 1, i + 2, 1)
                      else if cInt > d + 1 then tryComb (i, j + 1, 1)
                      else
                        let
                          val cVal = #fromInt r (IntInf.fromInt cInt)
                        in
                          if #isZero r cVal then tryComb (i, j, cInt + 1)
                          else
                            let
                              val cand = addTuple (ctx, dims)
                                (Vector.sub (basisVec, i), scaleTuple ctx (cVal, Vector.sub (basisVec, j)))
                            in
                              case trySplitWithElem (sp, basisVec, eUnit, cand) of
                                SOME pair => SOME pair
                              | NONE => tryComb (i, j, cInt + 1)
                            end
                        end
                    fun tryProd (i, j) =
                      if i >= d then NONE
                      else if j >= d then tryProd (i + 1, i + 1)
                      else
                        let val cand = mulElem (Vector.sub (basisVec, i), Vector.sub (basisVec, j)) in
                          case trySplitWithElem (sp, basisVec, eUnit, cand) of
                            SOME pair => SOME pair
                          | NONE => tryProd (i, j + 1)
                        end
                  in
                    case tryBasis 0 of
                      SOME pair => recursePair pair
                    | NONE =>
                        (case tryComb (0, 1, 1) of
                           SOME pair => recursePair pair
                         | NONE =>
                             (case tryProd (0, 0) of
                                SOME pair => recursePair pair
                              | NONE => [eUnit]))
                  end
            end
        end
    in
      splitSub (initBasis, initUnit)
    end

  (* ---- Central Decomposition via Z(Cent(t)) ---- *)

  fun centralDecompInternal
      (ffOpt : 'a RC.finite_field_ctx option,
       factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list,
       t : 'a tensor) : 'a decomp_result =
    let
      val ctx = #ctx t
      val v = Vector.length (#domains t)
      val (dims, _, _) = slotLayout t
      val cent = centroid t
      fun mulCent (a, b) =
        Vector.tabulate (v + 1, fn s =>
          let val d = Vector.sub (dims, s) in
            matMulChecked ctx (d, d, d, Vector.sub (a, s), Vector.sub (b, s))
          end)
      val zBasis = computeCenter (ctx, dims, mulCent, #basis cent)
      val idAll = idTuple (ctx, dims)
      val idemps =
        if List.null zBasis then [idAll]
        else splitCommAlgebra (ctx, ffOpt, factorPoly, dims, mulCent, zBasis, idAll)
      (* For each idempotent e_r and slot s, extract subspace im(E_{r, s}) *)
      val slotBasesPerIdemp : 'a VecSpace.t vector list =
        List.map (fn e =>
          Vector.tabulate (v + 1, fn s =>
            let
              val d = Vector.sub (dims, s)
              val es = Vector.sub (e, s)
              val rows = List.tabulate (d, fn i => Vector.sub (es, i))
            in
              VecSpace.fromGenerators (ctx, d, rows)
            end)) idemps
      (* Build summand tensors t_r *)
      val summands = List.map (fn slotSps =>
        let
          val sp0 = Vector.sub (slotSps, 0)
          val d0r = VecSpace.dimension sp0
          val domList = List.tabulate (v, fn a => VecSpace.dimension (Vector.sub (slotSps, a + 1)))
        in
          fromTabulate (ctx, domList, d0r, fn idxs =>
            let
              val inputs = List.tabulate (v, fn a =>
                Vector.sub (VecSpace.basis (Vector.sub (slotSps, a + 1)), List.nth (idxs, a)))
              val y = eval (t, inputs)
            in
              VecSpace.coordinates (sp0, y)
            end)
        end) slotBasesPerIdemp
      (* Build isotopism change-of-basis matrices P_s = stack of basis(im(E_{r, s})) *)
      val isoMats = Vector.tabulate (v + 1, fn s =>
        let
          val allRows = List.concat (List.map (fn slotSps =>
            let
              val sp = Vector.sub (slotSps, s)
              val b = VecSpace.basis sp
            in
              List.tabulate (Vector.length b, fn i => Vector.sub (b, i))
            end) slotBasesPerIdemp)
        in
          Vector.fromList allRows
        end)
    in
      {summands = summands, idempotents = idemps, isotopism = isoMats}
    end

  fun centralDecomposition (factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list) (t : 'a tensor) : 'a decomp_result =
    centralDecompInternal (NONE, factorPoly, t)

  fun ratFactorPoly (p : Rational.t PolyCtx.poly) : (Rational.t PolyCtx.poly * int) list =
    let
      val rp = RatPoly.fromCoeffs p
    in
      if RatPoly.degree rp <= 0 then []
      else
        let val (_, facs) = PolyFactor.factorRatPoly rp in
          List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) facs
        end
    end

  fun centralDecompositionRat (t : Rational.t tensor) : Rational.t decomp_result =
    centralDecompInternal (NONE, ratFactorPoly, t)

  fun centralDecompositionFinite (ffCtx : 'a RC.finite_field_ctx) (t : 'a tensor) : 'a decomp_result =
    centralDecompInternal (SOME ffCtx, fn p => #2 (PolyCtx.factorFiniteField ffCtx p), t)

  (* ---- Orthogonal Domain Decomposition via Z(Adj(t)) / Z(Adj(t))^+ ---- *)

  fun orthDecompInternal
      (ffOpt : 'a RC.finite_field_ctx option,
       factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list,
       t : 'a tensor) : 'a orth_decomp_result =
    if valence t <> 3 then
      E.raiseError (E.Domain, "Multilinear.orthogonalDecomposition", "orthogonalDecomposition requires valence 3")
    else
      let
        val ctx = #ctx t
        val d1 = Vector.sub (#domains t, 0)
        val d2 = Vector.sub (#domains t, 1)
        val d0 = #codomain t
        val adj = adjointAlgebra t
        val dims = Vector.fromList [d1, d2]
        fun mulAdj (a, b) =
          let
            val (x1, y1) = (Vector.sub (a, 0), Vector.sub (a, 1))
            val (x2, y2) = (Vector.sub (b, 0), Vector.sub (b, 1))
          in
            Vector.fromList [matMulChecked ctx (d1, d1, d1, x1, x2),
                             matMulChecked ctx (d2, d2, d2, y2, y1)]
          end
        val adjTupBasis = List.map (fn (x, y) => Vector.fromList [x, y]) (#basis adj)
        val zCenter0 = computeCenter (ctx, dims, mulAdj, adjTupBasis)
        (* If reflexive (star algebra), restrict to self-adjoint center Z(Adj(t))^+ = {(X, X)} *)
        val zCenter =
          if not (#isStarAlgebra adj) then zCenter0
          else
            let
              val r = #ring ctx
              val m = List.length zCenter0
            in
              if m = 0 then []
              else
                let
                  val zArr = Vector.fromList zCenter0
                  val solver = makeLinearSolver ctx m
                  (* Constraint: sum c_i (X_i - Y_i) = 0 *)
                  fun loopI i =
                    if i >= d1 then ()
                    else
                      let
                        fun loopJ j =
                          if j >= d1 then ()
                          else
                            let
                              val eq = Array.tabulate (m, fn k =>
                                let
                                  val tup = Vector.sub (zArr, k)
                                  val xij = Vector.sub (Vector.sub (Vector.sub (tup, 0), i), j)
                                  val yij = Vector.sub (Vector.sub (Vector.sub (tup, 1), i), j)
                                in
                                  #sub r (xij, yij)
                                end)
                            in
                              #addRow solver eq;
                              loopJ (j + 1)
                            end
                      in
                        loopJ 0;
                        loopI (i + 1)
                      end
                  val () = loopI 0
                  val kerVecs = #nullspace solver ()
                in
                  List.map (fn cVec =>
                    let
                      fun comb (k, acc) =
                        if k >= m then acc
                        else
                          let val ck = Vector.sub (cVec, k) in
                            if #isZero r ck then comb (k + 1, acc)
                            else comb (k + 1, addTuple (ctx, dims) (acc, scaleTuple ctx (ck, Vector.sub (zArr, k))))
                          end
                    in
                      comb (0, zeroTuple (ctx, dims))
                    end) kerVecs
                end
            end
        val idAll = idTuple (ctx, dims)
        val idempTups =
          if List.null zCenter then [idAll]
          else splitCommAlgebra (ctx, ffOpt, factorPoly, dims, mulAdj, zCenter, idAll)
        val idempPairs = List.map (fn tup => (Vector.sub (tup, 0), Vector.sub (tup, 1))) idempTups
        val subspaces = List.map (fn (ex, ey) =>
          let
            val rowsU = List.tabulate (d1, fn i => Vector.sub (ex, i))
            val rowsW = List.tabulate (d2, fn i => Vector.sub (ey, i))
          in
            (VecSpace.fromGenerators (ctx, d1, rowsU),
             VecSpace.fromGenerators (ctx, d2, rowsW))
          end) idempPairs
        val blocks = List.map (fn (uSp, wSp) =>
          let
            val du = VecSpace.dimension uSp
            val dw = VecSpace.dimension wSp
            val bu = VecSpace.basis uSp
            val bw = VecSpace.basis wSp
          in
            fromTabulate (ctx, [du, dw], d0, fn idxs =>
              case idxs of
                [i, j] => eval (t, [Vector.sub (bu, i), Vector.sub (bw, j)])
              | _ => Vector.fromList [])
          end) subspaces
      in
        {blocks = blocks, subspaces = subspaces, idempotents = idempPairs}
      end

  fun orthogonalDecomposition (factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      (t : 'a tensor) : 'a orth_decomp_result =
    orthDecompInternal (NONE, factorPoly, t)

  fun orthogonalDecompositionRat (t : Rational.t tensor) : Rational.t orth_decomp_result =
    orthDecompInternal (NONE, ratFactorPoly, t)

  fun orthogonalDecompositionFinite (ffCtx : 'a RC.finite_field_ctx) (t : 'a tensor) : 'a orth_decomp_result =
    orthDecompInternal (SOME ffCtx, fn p => #2 (PolyCtx.factorFiniteField ffCtx p), t)
end
