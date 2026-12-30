(* Differential fields `(K(t), delta)` and non-commutative Ore / differential
   operator rings `K[D]`, providing Euclidean left/right division, GCRD/GCLD,
   LCLM/LCRM, formal Lagrange adjoints, symmetric and exterior powers,
   Abramov rational solutions, van Hoeij / Bronstein hyperexponential solutions,
   Beke exterior-power & Plucker factorization, and Turrittin-Levelt / Frobenius
   formal local solutions over `AlgClosure` with pure immutable state.

   Implements: DIFF_RING *)

structure DiffRing :> DIFF_RING =
struct
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  type 'a diff_field = {
    field : 'a RingCtx.field_ctx,
    deriv : 'a -> 'a
  }

  (* Ascending coefficients `[a_0, a_1, ..., a_n]` with nonzero `a_n`; empty vector = zero *)
  type 'a diff_op = 'a vector

  type 'a formal_sol = {
    expPart : 'a PuiseuxSeries.pser,
    ramification : int,
    logTerms : 'a PuiseuxSeries.pser list
  }

  type local_data = {
    isSingular : bool,
    isRegularSingular : bool,
    slopes : Rational.t list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Differential Field & Operator Construction ---- *)

  fun ratFuncDiffField (fctx : 'a RingCtx.field_ctx) : 'a RatFunc.rfrac diff_field = {
    field = RatFunc.fieldCtx fctx,
    deriv = RatFunc.deriv fctx
  }

  fun fromDerivation (fctx : 'a RingCtx.field_ctx, delta : 'a -> 'a) : 'a diff_field = {
    field = fctx,
    deriv = delta
  }

  fun baseField (df : 'a diff_field) : 'a RingCtx.field_ctx = #field df

  fun derivation (df : 'a diff_field, x : 'a) : 'a = (#deriv df) x

  fun trimOp (df : 'a diff_field, cs : 'a vector) : 'a diff_op =
    let
      val isZero = #isZero (#ring (#field df))
      fun findTop i =
        if i < 0 then ~1
        else if isZero (Vector.sub (cs, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length cs - 1)
    in
      if top < 0 then Vector.fromList []
      else if top = Vector.length cs - 1 then cs
      else Vector.tabulate (top + 1, fn i => Vector.sub (cs, i))
    end

  fun opFromCoeffs (df : 'a diff_field, cs : 'a vector) : 'a diff_op = trimOp (df, cs)

  fun opToCoeffs (lop : 'a diff_op) : 'a vector = lop

  fun opOrder (lop : 'a diff_op) : int = Vector.length lop - 1

  fun opZero (_ : 'a diff_field) : 'a diff_op = Vector.fromList []

  fun opOne (df : 'a diff_field) : 'a diff_op = Vector.fromList [#one (#ring (#field df))]

  fun opDeriv (df : 'a diff_field) : 'a diff_op =
    let val r = #ring (#field df) in Vector.fromList [#zero r, #one r] end

  fun opIsZero (lop : 'a diff_op) : bool = Vector.length lop = 0

  fun opEqual (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : bool =
    let
      val eq = #equal (#ring (#field df))
      val na = Vector.length a
      fun go i = i >= na orelse (eq (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      na = Vector.length b andalso go 0
    end

  fun opMakeMonic (df : 'a diff_field, lop : 'a diff_op) : 'a diff_op =
    let val n = Vector.length lop in
      if n = 0 then lop
      else
        let
          val fctx = #field df
          val r = #ring fctx
          val lc = Vector.sub (lop, n - 1)
        in
          if #equal r (lc, #one r) then lop
          else
            let val invLc = #inv fctx lc in
              Vector.map (fn c => #mul r (invLc, c)) lop
            end
        end
    end

  fun opCoeff (df : 'a diff_field, lop : 'a diff_op, k : int) : 'a =
    if k < 0 orelse k >= Vector.length lop then #zero (#ring (#field df))
    else Vector.sub (lop, k)

  (* ---- Non-Commutative Ore Arithmetic ---- *)

  fun opAdd (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    let
      val r = #ring (#field df)
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimOp (df, Vector.tabulate (n, fn i => #add r (opCoeff (df, a, i), opCoeff (df, b, i))))
    end

  fun opSub (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    let
      val r = #ring (#field df)
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimOp (df, Vector.tabulate (n, fn i => #sub r (opCoeff (df, a, i), opCoeff (df, b, i))))
    end

  fun opNeg (df : 'a diff_field, a : 'a diff_op) : 'a diff_op =
    let val neg = #neg (#ring (#field df)) in
      Vector.map neg a
    end

  fun opScaleLeft (df : 'a diff_field, c : 'a, a : 'a diff_op) : 'a diff_op =
    let val r = #ring (#field df) in
      if #isZero r c orelse opIsZero a then opZero df
      else if #equal r (c, #one r) then a
      else trimOp (df, Vector.map (fn x => #mul r (c, x)) a)
    end

  (* D * b = sum (delta(b_j) + b_{j-1}) D^j *)
  fun mulDerivLeft (df : 'a diff_field, b : 'a diff_op) : 'a diff_op =
    if opIsZero b then b
    else
      let
        val r = #ring (#field df)
        val delta = #deriv df
        val nb = Vector.length b
      in
        trimOp (df, Vector.tabulate (nb + 1, fn i =>
          if i = 0 then delta (Vector.sub (b, 0))
          else if i = nb then Vector.sub (b, nb - 1)
          else #add r (Vector.sub (b, i - 1), delta (Vector.sub (b, i)))))
      end

  fun opMul (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    if opIsZero a orelse opIsZero b then opZero df
    else
      let
        val na = Vector.length a
        val r = #ring (#field df)
        fun loop (k, dkB, acc) =
          if k >= na then acc
          else
            let
              val ak = Vector.sub (a, k)
              val acc' =
                if #isZero r ak then acc
                else opAdd (df, acc, opScaleLeft (df, ak, dkB))
              val nextB = if k + 1 < na then mulDerivLeft (df, dkB) else dkB
            in
              loop (k + 1, nextB, acc')
            end
      in
        loop (0, b, opZero df)
      end

  fun opApply (df : 'a diff_field, lop : 'a diff_op, y : 'a) : 'a =
    let
      val r = #ring (#field df)
      val delta = #deriv df
      val n = Vector.length lop
      fun loop (k, yk, acc) =
        if k >= n then acc
        else
          let
            val ak = Vector.sub (lop, k)
            val acc' =
              if #isZero r ak then acc
              else #add r (acc, #mul r (ak, yk))
            val nextY = if k + 1 < n then delta yk else yk
          in
            loop (k + 1, nextY, acc')
          end
    in
      loop (0, y, #zero r)
    end

  fun opMonomial (df : 'a diff_field, c : 'a, deg : int) : 'a diff_op =
    let val r = #ring (#field df) in
      if #isZero r c orelse deg < 0 then opZero df
      else Vector.tabulate (deg + 1, fn i => if i = deg then c else #zero r)
    end

  (* ---- Left/Right Euclidean Division, GCRD/GCLD, LCLM/LCRM, Adjoint ---- *)

  fun rightDivRem (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op * 'a diff_op =
    if opIsZero b then
      MathError.raiseError (MathError.DivByZero, "DiffRing.rightDivRem", "division by zero operator")
    else
      let
        val fctx = #field df
        val m = opOrder b
        val lb = Vector.sub (b, m)
        fun loop (q, rem) =
          let val k = opOrder rem in
            if k < m then (q, rem)
            else
              let
                val d = k - m
                val c = #divF fctx (Vector.sub (rem, k), lb)
                val term = opMonomial (df, c, d)
                val rem' = opSub (df, rem, opMul (df, term, b))
              in
                loop (opAdd (df, q, term), rem')
              end
          end
      in
        loop (opZero df, a)
      end

  fun leftDivRem (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op * 'a diff_op =
    if opIsZero b then
      MathError.raiseError (MathError.DivByZero, "DiffRing.leftDivRem", "division by zero operator")
    else
      let
        val fctx = #field df
        val m = opOrder b
        val lb = Vector.sub (b, m)
        fun loop (q, rem) =
          let val k = opOrder rem in
            if k < m then (q, rem)
            else
              let
                val d = k - m
                val c = #divF fctx (Vector.sub (rem, k), lb)
                val term = opMonomial (df, c, d)
                val rem' = opSub (df, rem, opMul (df, b, term))
              in
                loop (opAdd (df, q, term), rem')
              end
          end
      in
        loop (opZero df, a)
      end

  fun gcrd (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    if opIsZero b then opMakeMonic (df, a)
    else
      let val (_, r) = rightDivRem (df, a, b) in
        gcrd (df, b, r)
      end

  fun opMakeMonicRight (df : 'a diff_field, lop : 'a diff_op) : 'a diff_op =
    let val n = Vector.length lop in
      if n = 0 then lop
      else
        let
          val fctx = #field df
          val r = #ring fctx
          val lc = Vector.sub (lop, n - 1)
        in
          if #equal r (lc, #one r) then lop
          else opMul (df, lop, Vector.fromList [#inv fctx lc])
        end
    end

  fun gcld (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    if opIsZero b then opMakeMonicRight (df, a)
    else
      let val (_, r) = leftDivRem (df, a, b) in
        gcld (df, b, r)
      end

  fun lclm (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    if opIsZero a orelse opIsZero b then opZero df
    else
      let
        fun loop (r0, r1, u0, u1) =
          if opIsZero r1 then opMakeMonic (df, opMul (df, u1, a))
          else
            let
              val (q, r2) = rightDivRem (df, r0, r1)
              val u2 = opSub (df, u0, opMul (df, q, u1))
            in
              if opIsZero r2 then opMakeMonic (df, opMul (df, u2, a))
              else loop (r1, r2, u1, u2)
            end
      in
        loop (a, b, opOne df, opZero df)
      end

  fun lcrm (df : 'a diff_field, a : 'a diff_op, b : 'a diff_op) : 'a diff_op =
    if opIsZero a orelse opIsZero b then opZero df
    else
      let
        fun loop (r0, r1, u0, u1) =
          if opIsZero r1 then opMakeMonicRight (df, opMul (df, a, u1))
          else
            let
              val (q, r2) = leftDivRem (df, r0, r1)
              val u2 = opSub (df, u0, opMul (df, u1, q))
            in
              if opIsZero r2 then opMakeMonicRight (df, opMul (df, a, u2))
              else loop (r1, r2, u1, u2)
            end
      in
        loop (a, b, opOne df, opZero df)
      end

  fun adjoint (df : 'a diff_field, lop : 'a diff_op) : 'a diff_op =
    let
      val n = Vector.length lop
      val r = #ring (#field df)
      fun applyDerivK (k, opCur) =
        if k <= 0 then opCur else applyDerivK (k - 1, mulDerivLeft (df, opCur))
      fun loop (k, acc) =
        if k >= n then acc
        else
          let val ak = Vector.sub (lop, k) in
            if #isZero r ak then loop (k + 1, acc)
            else
              let
                val signedAk = if k mod 2 = 0 then ak else #neg r ak
                val term = applyDerivK (k, Vector.fromList [signedAk])
              in
                loop (k + 1, opAdd (df, acc, term))
              end
          end
    in
      loop (0, opZero df)
    end

  (* ---- Incremental Cyclic-Vector Dependence Solver over Differential Field ---- *)

  type 'a cyc_piv = {
    piv : int,
    row : 'a vector,
    comb : 'a vector
  }

  fun vecSubScale (r : 'a RingCtx.ring_ctx) (v : 'a vector, s : 'a, u : 'a vector) : 'a vector =
    let val d = Vector.length v in
      Vector.tabulate (d, fn i =>
        let val ui = Vector.sub (u, i) in
          if #isZero r ui then Vector.sub (v, i)
          else #sub r (Vector.sub (v, i), #mul r (s, ui))
        end)
    end

  fun firstNZ (r : 'a RingCtx.ring_ctx) (v : 'a vector) : (int * 'a) option =
    let
      val d = Vector.length v
      fun go i =
        if i >= d then NONE
        else
          let val vi = Vector.sub (v, i) in
            if #isZero r vi then go (i + 1) else SOME (i, vi)
          end
    in
      go 0
    end

  (* Computes minimal-order monic operator annihilating v0 under stepFn : 'a vector -> 'a vector,
     also returning the cyclic basis rows [v_0, v_1, ..., v_{k-1}] *)
  fun cyclicMinimalOperator (df : 'a diff_field)
        (maxOrder : int, v0 : 'a vector, stepFn : 'a vector -> 'a vector)
        : 'a diff_op * 'a vector list =
    let
      val fctx = #field df
      val r = #ring fctx
      val zeroV = #zero r
      val oneV = #one r
      fun reduce (pivs : 'a cyc_piv list, w0 : 'a vector, k : int)
            : 'a vector * 'a vector =
        let
          fun go ([], w, combArr) = (w, Array.vector combArr)
            | go ({piv, row, comb} :: rest, w, combArr) =
                let val c = Vector.sub (w, piv) in
                  if #isZero r c then go (rest, w, combArr)
                  else
                    let
                      val w' = vecSubScale r (w, c, row)
                      val clen = Vector.length comb
                      fun upd j =
                        if j >= clen then ()
                        else
                          let val cj = Vector.sub (comb, j) in
                            if #isZero r cj then upd (j + 1)
                            else
                              (Array.update (combArr, j, #add r (Array.sub (combArr, j), #mul r (c, cj)));
                               upd (j + 1))
                          end
                      val () = upd 0
                    in
                      go (rest, w', combArr)
                    end
                end
          val initArr = Array.array (k, zeroV)
        in
          go (pivs, w0, initArr)
        end

      fun loop (k : int, vCur : 'a vector, pivsRev : 'a cyc_piv list, basisRev : 'a vector list) =
        let
          val pivs = List.rev pivsRev
          val (wRed, comb) = reduce (pivs, vCur, k)
        in
          case firstNZ r wRed of
            NONE =>
              (* v_k = sum_{j=0}^{k-1} comb[j] * v_j  =>  (D^k - sum comb[j] D^j)(v_0) = 0 *)
              let
                val coeffs =
                  Vector.tabulate (k + 1, fn j =>
                    if j = k then oneV else #neg r (Vector.sub (comb, j)))
              in
                (trimOp (df, coeffs), List.rev basisRev)
              end
          | SOME (pCol, pVal) =>
              if k >= maxOrder then
                MathError.raiseError (MathError.Domain, "DiffRing.cyclicMinimalOperator",
                  "cyclic vector exceeded ambient dimension")
              else
                let
                  val invP = #inv fctx pVal
                  val normRow = Vector.map (fn x => #mul r (invP, x)) wRed
                  (* wRed = v_k - sum comb[j] v_j, so normRow = invP * (v_k - sum comb[j] v_j) *)
                  val normComb =
                    Vector.tabulate (k + 1, fn j =>
                      if j = k then invP
                      else #mul r (invP, #neg r (Vector.sub (comb, j))))
                  val entry : 'a cyc_piv = {piv = pCol, row = normRow, comb = normComb}
                in
                  loop (k + 1, stepFn vCur, entry :: pivsRev, vCur :: basisRev)
                end
        end
    in
      loop (0, v0, [], [])
    end

  fun binomialInt (n : int, k : int) : IntInf.int =
    if k < 0 orelse k > n then zeroI
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) =
          if i > kk then acc
          else go (i + 1, IntInf.quot (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
      in
        go (1, oneI)
      end

  (* ---- Symmetric Power Sym^m(L) ---- *)

  fun enumSymMonos (n : int, m : int) : int vector list =
    let
      fun go (varIdx, rem, revPref, acc) =
        if varIdx = n - 1 then
          Vector.fromList (List.rev (rem :: revPref)) :: acc
        else
          let
            fun tryE (e, a) =
              if e > rem then a
              else tryE (e + 1, go (varIdx + 1, rem - e, e :: revPref, a))
          in
            tryE (0, acc)
          end
    in
      List.rev (go (0, m, [], []))
    end

  fun intVecCompare (a : int vector, b : int vector) : order =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then EQUAL
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  structure IntVecMap = OrdMapFn (struct
    type ord_key = int vector
    val compare = intVecCompare
  end)

  fun symmetricPower (bdg : budget) (df : 'a diff_field, lop : 'a diff_op, m : int)
        : ('a diff_op, unit) MathError.decision =
    let
      val () =
        if m < 1 then
          MathError.raiseError (MathError.Domain, "DiffRing.symmetricPower", "power m must be >= 1")
        else ()
      val n = opOrder lop
    in
      if n < 0 then MathError.Decided (opZero df)
      else if n = 0 then MathError.Decided (opOne df)
      else
        let
          val dimInf = binomialInt (n + m - 1, m)
          val maxDim = IntInf.fromInt (Int.min (#maxMatrixRows bdg, #maxMatrixCols bdg))
        in
          if IntInf.> (dimInf, maxDim) then
            MathError.Undetermined {
              reason = "Sym^m dimension " ^ IntInf.toString dimInf ^ " exceeds matrix budget",
              partial = ()
            }
          else
            let
              val dim = IntInf.toInt dimInf
              val monic = opMakeMonic (df, lop)
              val r = #ring (#field df)
              val delta = #deriv df
              val basisList = enumSymMonos (n, m)
              val basisVec = Vector.fromList basisList
              val idxMap =
                let
                  fun build ([], _, acc) = acc
                    | build (u :: us, i, acc) = build (us, i + 1, IntVecMap.insert (acc, u, i))
                in
                  build (basisList, 0, IntVecMap.empty)
                end

              fun stepSym (v : 'a vector) : 'a vector =
                let
                  val arr = Array.tabulate (dim, fn i => delta (Vector.sub (v, i)))
                  fun addAt (idx, c) =
                    if #isZero r c then ()
                    else Array.update (arr, idx, #add r (Array.sub (arr, idx), c))
                  fun procBasis bIdx =
                    if bIdx >= dim then ()
                    else
                      let val vb = Vector.sub (v, bIdx) in
                        if #isZero r vb then procBasis (bIdx + 1)
                        else
                          let
                            val u = Vector.sub (basisVec, bIdx)
                            fun procVar i =
                              if i >= n then ()
                              else
                                let val ai = Vector.sub (u, i) in
                                  if ai = 0 then procVar (i + 1)
                                  else
                                    let val coeffBase = #mul r (vb, #fromInt r (IntInf.fromInt ai)) in
                                      if i < n - 1 then
                                        let
                                          val uNext = Vector.tabulate (n, fn j =>
                                            if j = i then ai - 1
                                            else if j = i + 1 then Vector.sub (u, j) + 1
                                            else Vector.sub (u, j))
                                        in
                                          addAt (IntVecMap.lookup (idxMap, uNext), coeffBase);
                                          procVar (i + 1)
                                        end
                                      else
                                        (* i = n - 1: substitute y^(n) = - sum_{k=0}^{n-1} c_k y^(k) *)
                                        let
                                          fun substK k =
                                            if k >= n then ()
                                            else
                                              let val ck = Vector.sub (monic, k) in
                                                if #isZero r ck then substK (k + 1)
                                                else
                                                  let
                                                    val uNext = Vector.tabulate (n, fn j =>
                                                      let val base = if j = i then ai - 1 else Vector.sub (u, j) in
                                                        if j = k then base + 1 else base
                                                      end)
                                                    val contrib = #neg r (#mul r (coeffBase, ck))
                                                  in
                                                    addAt (IntVecMap.lookup (idxMap, uNext), contrib);
                                                    substK (k + 1)
                                                  end
                                              end
                                        in
                                          substK 0;
                                          procVar (i + 1)
                                        end
                                    end
                                end
                          in
                            procVar 0;
                            procBasis (bIdx + 1)
                          end
                      end
                  val () = procBasis 0
                in
                  Array.vector arr
                end

              val startMono = Vector.tabulate (n, fn i => if i = 0 then m else 0)
              val startIdx = IntVecMap.lookup (idxMap, startMono)
              val v0 = Vector.tabulate (dim, fn i => if i = startIdx then #one r else #zero r)
              val (symOp, _) = cyclicMinimalOperator df (dim, v0, stepSym)
            in
              MathError.Decided symOp
            end
        end
    end

  (* ---- Exterior Power Lambda^m(L) ---- *)

  fun enumExtTuples (n : int, m : int) : int vector list =
    let
      fun go (start, rem, revPref, acc) =
        if rem = 0 then Vector.fromList (List.rev revPref) :: acc
        else if start + rem > n then acc
        else
          let
            val acc1 = go (start + 1, rem - 1, start :: revPref, acc)
          in
            go (start + 1, rem, revPref, acc1)
          end
    in
      List.rev (go (0, m, [], []))
    end

  (* Core exterior power returning both the operator and cyclic rows + basis index map *)
  fun exteriorPowerCore (bdg : budget) (df : 'a diff_field, lop : 'a diff_op, m : int)
        : ('a diff_op * 'a vector list * int vector vector * int IntVecMap.map, unit) MathError.decision =
    let
      val n = opOrder lop
      val () =
        if n < 1 orelse m < 1 orelse m > n then
          MathError.raiseError (MathError.Domain, "DiffRing.exteriorPower",
            "exterior power m must satisfy 1 <= m <= opOrder lop")
        else ()
      val dimInf = binomialInt (n, m)
      val maxDim = IntInf.fromInt (Int.min (#maxMatrixRows bdg, #maxMatrixCols bdg))
    in
      if IntInf.> (dimInf, maxDim) then
        MathError.Undetermined {
          reason = "Lambda^m dimension " ^ IntInf.toString dimInf ^ " exceeds matrix budget",
          partial = ()
        }
      else
        let
          val dim = IntInf.toInt dimInf
          val monic = opMakeMonic (df, lop)
          val r = #ring (#field df)
          val delta = #deriv df
          val basisList = enumExtTuples (n, m)
          val basisVec = Vector.fromList basisList
          val idxMap =
            let
              fun build ([], _, acc) = acc
                | build (u :: us, i, acc) = build (us, i + 1, IntVecMap.insert (acc, u, i))
            in
              build (basisList, 0, IntVecMap.empty)
            end

          fun stepExt (v : 'a vector) : 'a vector =
            let
              val arr = Array.tabulate (dim, fn i => delta (Vector.sub (v, i)))
              fun addAt (idx, c) =
                if #isZero r c then ()
                else Array.update (arr, idx, #add r (Array.sub (arr, idx), c))
              fun procBasis bIdx =
                if bIdx >= dim then ()
                else
                  let val vb = Vector.sub (v, bIdx) in
                    if #isZero r vb then procBasis (bIdx + 1)
                    else
                      let
                        val tup = Vector.sub (basisVec, bIdx)
                        fun procSlot slot =
                          if slot >= m then ()
                          else
                            let val iv = Vector.sub (tup, slot) in
                              if iv < n - 1 then
                                let
                                  val nxt = iv + 1
                                  val dup = slot + 1 < m andalso Vector.sub (tup, slot + 1) = nxt
                                in
                                  if dup then procSlot (slot + 1)
                                  else
                                    let
                                      val tNew = Vector.tabulate (m, fn j =>
                                        if j = slot then nxt else Vector.sub (tup, j))
                                    in
                                      addAt (IntVecMap.lookup (idxMap, tNew), vb);
                                      procSlot (slot + 1)
                                    end
                                end
                              else
                                (* iv = n - 1 (necessarily slot = m - 1): replace by -sum c_k e_k *)
                                let
                                  fun substK k =
                                    if k >= n then ()
                                    else
                                      let val ck = Vector.sub (monic, k) in
                                        if #isZero r ck then substK (k + 1)
                                        else
                                          let
                                            (* Check if k already in tup[0..m-2], else insert sorted *)
                                            fun findPos (j, acc) =
                                              if j >= m - 1 then SOME (List.rev (k :: acc), m - 1)
                                              else
                                                let val tj = Vector.sub (tup, j) in
                                                  if tj = k then NONE
                                                  else if k < tj then
                                                    let
                                                      fun tail j2 =
                                                        if j2 >= m - 1 then []
                                                        else Vector.sub (tup, j2) :: tail (j2 + 1)
                                                    in
                                                      SOME (List.revAppend (acc, k :: tail j), j)
                                                    end
                                                  else findPos (j + 1, tj :: acc)
                                                end
                                          in
                                            case findPos (0, []) of
                                              NONE => substK (k + 1)
                                            | SOME (lst, pos) =>
                                                let
                                                  val swaps = (m - 1) - pos
                                                  val prod = #mul r (vb, ck)
                                                  (* sign is -(-1)^swaps *)
                                                  val contrib = if swaps mod 2 = 0 then #neg r prod else prod
                                                in
                                                  addAt (IntVecMap.lookup (idxMap, Vector.fromList lst), contrib);
                                                  substK (k + 1)
                                                end
                                          end
                                      end
                                in
                                  substK 0;
                                  procSlot (slot + 1)
                                end
                            end
                      in
                        procSlot 0;
                        procBasis (bIdx + 1)
                      end
                  end
              val () = procBasis 0
            in
              Array.vector arr
            end

          val startTup = Vector.tabulate (m, fn i => i)
          val startIdx = IntVecMap.lookup (idxMap, startTup)
          val v0 = Vector.tabulate (dim, fn i => if i = startIdx then #one r else #zero r)
          val (extOp, cycRows) = cyclicMinimalOperator df (dim, v0, stepExt)
        in
          MathError.Decided (extOp, cycRows, basisVec, idxMap)
        end
    end

  fun exteriorPower (bdg : budget) (df : 'a diff_field, lop : 'a diff_op, m : int)
        : ('a diff_op, unit) MathError.decision =
    case exteriorPowerCore bdg (df, lop, m) of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided (extOp, _, _, _) => MathError.Decided extOp

  (* ---- Polynomial & Rational Function Helpers over K(t) ---- *)

  fun polyZero () : 'a PolyCtx.poly = Vector.fromList []

  fun polyConst (r : 'a RingCtx.ring_ctx, c : 'a) : 'a PolyCtx.poly =
    if #isZero r c then polyZero () else Vector.fromList [c]

  fun polyVar (r : 'a RingCtx.ring_ctx) : 'a PolyCtx.poly = Vector.fromList [#zero r, #one r]

  fun polyPow (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, e : int) : 'a PolyCtx.poly =
    let
      fun go (b, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then PolyCtx.mul r (acc, b) else acc in
            if k = 1 then acc' else go (PolyCtx.mul r (b, b), k div 2, acc')
          end
    in
      go (p, e, Vector.fromList [#one r])
    end

  fun polyShiftT (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, k : int) : 'a PolyCtx.poly =
    if Vector.length p = 0 orelse k <= 0 then p
    else
      Vector.tabulate (Vector.length p + k, fn i =>
        if i < k then #zero r else Vector.sub (p, i - k))

  fun polyRecip (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let val len = Vector.length p in
      if len = 0 then p
      else PolyCtx.normalize r (Vector.tabulate (len, fn i => Vector.sub (p, len - 1 - i)))
    end

  fun rfFromPoly (fctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly) : 'a RatFunc.rfrac =
    RatFunc.make fctx (p, Vector.fromList [#one (#ring fctx)])

  fun rfFromConst (fctx : 'a RingCtx.field_ctx, c : 'a) : 'a RatFunc.rfrac =
    rfFromPoly (fctx, polyConst (#ring fctx, c))

  (* Shift polynomial p(t) -> p(z + a) *)
  fun shiftPoly (fctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly, a : 'a) : 'a PolyCtx.poly =
    let val r = #ring fctx in
      if #isZero r a orelse Vector.length p = 0 then p
      else PolyCtx.compose r (p, Vector.fromList [a, #one r])
    end

  fun shiftRatFunc (fctx : 'a RingCtx.field_ctx, rf : 'a RatFunc.rfrac, a : 'a) : 'a RatFunc.rfrac =
    RatFunc.make fctx (shiftPoly (fctx, RatFunc.numerator rf, a),
                       shiftPoly (fctx, RatFunc.denominator rf, a))

  (* Substitute t = 1/u in rational function c(t) = p(t)/q(t) *)
  fun substInvRatFunc (fctx : 'a RingCtx.field_ctx, rf : 'a RatFunc.rfrac) : 'a RatFunc.rfrac =
    let
      val r = #ring fctx
      val p = RatFunc.numerator rf
      val q = RatFunc.denominator rf
    in
      if Vector.length p = 0 then rf
      else
        let
          val dp = PolyCtx.degree p
          val dq = PolyCtx.degree q
          val pr = polyRecip (r, p)
          val qr = polyRecip (r, q)
        in
          if dq >= dp then RatFunc.make fctx (polyShiftT (r, pr, dq - dp), qr)
          else RatFunc.make fctx (pr, polyShiftT (r, qr, dp - dq))
        end
    end

  (* Transform operator in K(t)[D_t] to local coordinate z at z = 0:
     SOME a => z = t - a, D_t = D_z
     NONE   => u = 1/t,   D_t = -u^2 D_u *)
  fun transformToOrigin (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op, ptOpt : 'a option)
        : 'a RatFunc.rfrac diff_op =
    let
      val df = ratFuncDiffField fctx
      val r = #ring fctx
    in
      if opIsZero lop then lop
      else
        case ptOpt of
          SOME a =>
            if #isZero r a then lop
            else trimOp (df, Vector.map (fn c => shiftRatFunc (fctx, c, a)) lop)
        | NONE =>
            let
              val negU2 = rfFromPoly (fctx, Vector.fromList [#zero r, #zero r, #neg r (#one r)])
              val negU2D = opFromCoeffs (df, Vector.fromList [rfFromConst (fctx, #zero r), negU2])
              val n = Vector.length lop
              fun loop (k, powD, acc) =
                if k >= n then acc
                else
                  let
                    val ck = Vector.sub (lop, k)
                    val acc' =
                      if Vector.length (RatFunc.numerator ck) = 0 then acc
                      else
                        let val ckInf = substInvRatFunc (fctx, ck) in
                          opAdd (df, acc, opScaleLeft (df, ckInf, powD))
                        end
                    val nextPow = if k + 1 < n then opMul (df, negU2D, powD) else powD
                  in
                    loop (k + 1, nextPow, acc')
                  end
            in
              loop (0, opOne df, opZero df)
            end
    end

  (* Valuation and leading Laurent coefficient of c(z) at z = 0 *)
  fun polyValAt0 (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly) : (int * 'a) option =
    let
      val len = Vector.length p
      fun go i =
        if i >= len then NONE
        else
          let val ci = Vector.sub (p, i) in
            if #isZero r ci then go (i + 1) else SOME (i, ci)
          end
    in
      go 0
    end

  fun rfValAt0 (fctx : 'a RingCtx.field_ctx, rf : 'a RatFunc.rfrac) : (int * 'a) option =
    let val r = #ring fctx in
      case (polyValAt0 (r, RatFunc.numerator rf), polyValAt0 (r, RatFunc.denominator rf)) of
        (SOME (vn, cn), SOME (vd, cd)) => SOME (vn - vd, #divF fctx (cn, cd))
      | _ => NONE
    end

  fun fallingFactorialPoly (r : 'a RingCtx.ring_ctx, k : int) : 'a PolyCtx.poly =
    let
      fun go (j, acc) =
        if j >= k then acc
        else
          let
            val fac = Vector.fromList [#neg r (#fromInt r (IntInf.fromInt j)), #one r]
          in
            go (j + 1, PolyCtx.mul r (acc, fac))
          end
    in
      go (0, Vector.fromList [#one r])
    end

  (* ---- Local Singularity Classification, Newton Slopes, and Indicial Polynomial ---- *)

  fun localDataAt (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op, ptOpt : 'a option)
        : local_data =
    let
      val df = ratFuncDiffField fctx
      val loc = opMakeMonic (df, transformToOrigin (fctx, lop, ptOpt))
      val n = opOrder loc
    in
      if n <= 0 then
        {isSingular = false, isRegularSingular = false, slopes = []}
      else
        let
          val vals =
            List.mapPartial (fn k =>
              case rfValAt0 (fctx, Vector.sub (loc, k)) of
                NONE => NONE
              | SOME (vk, _) => SOME (k, vk)) (List.tabulate (n + 1, fn k => k))
          val isSing = List.exists (fn (k, vk) => k < n andalso vk < 0) vals
          val allFuchsian = List.all (fn (k, vk) => vk >= k - n) vals
          val isRegSing = isSing andalso allFuchsian
          val pts = List.map (fn (k, vk) => (k, vk - k)) vals
          val yMin = List.foldl (fn ((_, y), acc) => Int.min (acc, y)) (#2 (List.hd pts)) (List.tl pts)
          val kMaxAtMin =
            List.foldl (fn ((k, y), acc) => if y = yMin then Int.max (acc, k) else acc) 0 pts
          val np = NewtonPoly.fromIntPoints pts
          val posSlopes =
            List.mapPartial (fn f =>
              if Rational.> (#slope f, Rational.zero) then SOME (#slope f) else NONE)
              (NewtonPoly.faces np)
          val slopes = if kMaxAtMin > 0 then Rational.zero :: posSlopes else posSlopes
        in
          {isSingular = isSing, isRegularSingular = isRegSing, slopes = slopes}
        end
    end

  fun indicialPolynomial (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op, ptOpt : 'a option)
        : 'a PolyCtx.poly =
    let
      val df = ratFuncDiffField fctx
      val r = #ring fctx
      val loc = opMakeMonic (df, transformToOrigin (fctx, lop, ptOpt))
      val n = opOrder loc
    in
      if n < 0 then polyZero ()
      else if n = 0 then Vector.fromList [#one r]
      else
        let
          val entries =
            List.mapPartial (fn k =>
              case rfValAt0 (fctx, Vector.sub (loc, k)) of
                NONE => NONE
              | SOME (vk, lck) => SOME (k, vk - k, lck)) (List.tabulate (n + 1, fn k => k))
          val yMin =
            List.foldl (fn ((_, y, _), acc) => Int.min (acc, y)) (#2 (List.hd entries)) (List.tl entries)
          val rawInd =
            List.foldl (fn ((k, y, lck), acc) =>
              if y <> yMin then acc
              else
                let
                  val ff = fallingFactorialPoly (r, k)
                  val scaled = Vector.map (fn c => #mul r (lck, c)) ff
                in
                  PolyCtx.add r (acc, PolyCtx.normalize r scaled)
                end) (polyZero ()) entries
        in
          PolyCtx.makeMonic fctx rawInd
        end
    end

  (* ---- Clear Denominators & Polynomial-Coefficient Operator Helpers ---- *)

  fun clearOpDenoms (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op)
        : 'a PolyCtx.poly vector =
    let
      val r = #ring fctx
      val n = Vector.length lop
      val denLcm =
        Vector.foldl (fn (rf, acc) => PolyCtx.lcm fctx (acc, RatFunc.denominator rf))
          (Vector.fromList [#one r]) lop
      val ps0 =
        Vector.tabulate (n, fn k =>
          let
            val rf = Vector.sub (lop, k)
            val num = RatFunc.numerator rf
            val den = RatFunc.denominator rf
          in
            if Vector.length num = 0 then polyZero ()
            else
              let val (q, _) = PolyCtx.divRem fctx (denLcm, den) in
                PolyCtx.mul r (num, q)
              end
          end)
      val gAll =
        Vector.foldl (fn (p, acc) =>
          if Vector.length p = 0 then acc
          else if Vector.length acc = 0 then PolyCtx.makeMonic fctx p
          else PolyCtx.gcd fctx (acc, p)) (polyZero ()) ps0
    in
      if PolyCtx.degree gAll <= 0 then ps0
      else Vector.map (fn p => if Vector.length p = 0 then p else #1 (PolyCtx.divRem fctx (p, gAll))) ps0
    end

  fun polyApplyOp (r : 'a RingCtx.ring_ctx, ps : 'a PolyCtx.poly vector, w : 'a PolyCtx.poly)
        : 'a PolyCtx.poly =
    let
      val n = Vector.length ps
      fun loop (k, wk, acc) =
        if k >= n then acc
        else
          let
            val pk = Vector.sub (ps, k)
            val acc' =
              if Vector.length pk = 0 orelse Vector.length wk = 0 then acc
              else PolyCtx.add r (acc, PolyCtx.mul r (pk, wk))
            val nextW = if k + 1 < n then PolyCtx.deriv r wk else wk
          in
            loop (k + 1, nextW, acc')
          end
    in
      loop (0, w, polyZero ())
    end

  (* q-adic valuation of p(t) modulo square-free q(t): returns (v, p / q^v) *)
  fun polyValModPoly (fctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly, q : 'a PolyCtx.poly)
        : (int * 'a PolyCtx.poly) option =
    if Vector.length p = 0 then NONE
    else
      let
        fun loop (cur, v) =
          case PolyCtx.exactDiv fctx (cur, q) of
            SOME quot => loop (quot, v + 1)
          | NONE => SOME (v, cur)
      in
        loop (p, 0)
      end

  fun polyEvalInt (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, m : int) : 'a =
    PolyCtx.eval r (p, #fromInt r (IntInf.fromInt m))

  (* Find all integer roots of p in [lo, hi] over arbitrary field_ctx *)
  fun findIntRootsInRange (fctx : 'a RingCtx.field_ctx, p0 : 'a PolyCtx.poly, lo : int, hi : int)
        : int list =
    let
      val r = #ring fctx
      fun divideOut (p, m) =
        let val fac = Vector.fromList [#neg r (#fromInt r (IntInf.fromInt m)), #one r] in
          case PolyCtx.exactDiv fctx (p, fac) of
            SOME q => divideOut (q, m)
          | NONE => p
        end
      fun scan (m, p, acc) =
        if m > hi orelse PolyCtx.degree p <= 0 then List.rev acc
        else if #isZero r (polyEvalInt (r, p, m)) then
          scan (m + 1, divideOut (p, m), m :: acc)
        else scan (m + 1, p, acc)
    in
      if PolyCtx.degree p0 <= 0 then []
      else if PolyCtx.degree p0 = 1 then
        let
          val root = #neg r (#divF fctx (Vector.sub (p0, 0), Vector.sub (p0, 1)))
          fun check m =
            if m > hi then []
            else if #equal r (root, #fromInt r (IntInf.fromInt m)) then [m]
            else check (m + 1)
        in
          check lo
        end
      else scan (lo, p0, [])
    end

  (* Find roots of univariate polynomial p in arbitrary field K (exact linear + sqf + rational search) *)
  fun findFieldRoots (fctx : 'a RingCtx.field_ctx, p0 : 'a PolyCtx.poly) : 'a list =
    let
      val r = #ring fctx
      val isZero = #isZero r
      val eq = #equal r
      fun addUnique (x, acc) =
        if List.exists (fn y => eq (x, y)) acc then acc else x :: acc
      fun divLinear (p, root) =
        let val fac = Vector.fromList [#neg r root, #one r] in
          case PolyCtx.exactDiv fctx (p, fac) of
            SOME q => divLinear (q, root)
          | NONE => p
        end
      fun solveSqfFactor (f : 'a PolyCtx.poly, acc : 'a list) : 'a list =
        let val d = PolyCtx.degree f in
          if d <= 0 then acc
          else if d = 1 then
            let val root = #neg r (#divF fctx (Vector.sub (f, 0), Vector.sub (f, 1))) in
              addUnique (root, acc)
            end
          else if #characteristic r > zeroI then
            let
              val pChar = IntInf.toInt (IntInf.min (#characteristic r, IntInf.fromInt 1024))
              fun scan (k, curF, curAcc) =
                if k >= pChar orelse PolyCtx.degree curF <= 0 then curAcc
                else if PolyCtx.degree curF = 1 then solveSqfFactor (curF, curAcc)
                else
                  let val cand = #fromInt r (IntInf.fromInt k) in
                    if isZero (PolyCtx.eval r (curF, cand)) then
                      scan (k + 1, divLinear (curF, cand), addUnique (cand, curAcc))
                    else scan (k + 1, curF, curAcc)
                  end
            in
              scan (0, f, acc)
            end
          else
            (* Characteristic 0: test 0, integers, and rational numbers via fromRational *)
            let
              fun tryCand (cand, curF, curAcc) =
                if PolyCtx.degree curF <= 1 then (curF, solveSqfFactor (curF, curAcc))
                else if isZero (PolyCtx.eval r (curF, cand)) then
                  let val nextF = divLinear (curF, cand) in
                    (nextF, addUnique (cand, curAcc))
                  end
                else (curF, curAcc)
              val (f1, acc1) = tryCand (#zero r, f, acc)
              fun scanInts (m, curF, curAcc) =
                if m > 64 orelse PolyCtx.degree curF <= 1 then
                  if PolyCtx.degree curF = 1 then (polyZero (), solveSqfFactor (curF, curAcc))
                  else (curF, curAcc)
                else
                  let
                    val (fa, acca) = tryCand (#fromInt r (IntInf.fromInt m), curF, curAcc)
                    val (fb, accb) = tryCand (#fromInt r (IntInf.fromInt (~m)), fa, acca)
                  in
                    scanInts (m + 1, fb, accb)
                  end
              val (f2, acc2) = scanInts (1, f1, acc1)
              fun scanRats (den, num, curF, curAcc) =
                if den > 12 orelse PolyCtx.degree curF <= 1 then
                  if PolyCtx.degree curF = 1 then solveSqfFactor (curF, curAcc)
                  else curAcc
                else if num > 36 then scanRats (den + 1, 1, curF, curAcc)
                else if Rational.gcd (IntInf.fromInt num, IntInf.fromInt den) <> oneI then
                  scanRats (den, num + 1, curF, curAcc)
                else
                  let
                    val qPos = Rational.make (IntInf.fromInt num, IntInf.fromInt den)
                    val qNeg = Rational.~ qPos
                    val (fa, acca) = tryCand (#fromRational fctx qPos, curF, curAcc)
                    val (fb, accb) = tryCand (#fromRational fctx qNeg, fa, acca)
                  in
                    scanRats (den, num + 1, fb, accb)
                  end
            in
              scanRats (2, 1, f2, acc2)
            end
        end
    in
      if PolyCtx.degree p0 <= 0 then []
      else
        let val sqfs = PolyCtx.factorSqfField fctx p0 in
          List.rev (List.foldl (fn ((fac, _), acc) => solveSqfFactor (fac, acc)) [] sqfs)
        end
    end

  (* ---- Polynomial Solutions & Abramov Rational Solutions ---- *)

  fun polynomialSolutions (bdg : budget) (fctx : 'a RingCtx.field_ctx, ps : 'a PolyCtx.poly vector)
        : ('a PolyCtx.poly list, unit) MathError.decision =
    let
      val r = #ring fctx
      val n = Vector.length ps - 1
    in
      if n < 0 then MathError.Decided []
      else
        let
          (* Indicial polynomial at infinity for polynomial solution w(t) = t^d + ... *)
          val entries =
            List.mapPartial (fn k =>
              let val pk = Vector.sub (ps, k) in
                if Vector.length pk = 0 then NONE
                else SOME (k, PolyCtx.degree pk - k, Vector.sub (pk, Vector.length pk - 1))
              end) (List.tabulate (n + 1, fn k => k))
        in
          case entries of
            [] => MathError.Decided []
          | e0 :: restE =>
              let
                val maxShift = List.foldl (fn ((_, s, _), acc) => Int.max (acc, s)) (#2 e0) restE
                val indInf =
                  List.foldl (fn ((k, s, lck), acc) =>
                    if s <> maxShift then acc
                    else
                      let
                        val ff = fallingFactorialPoly (r, k)
                        val scaled = Vector.map (fn c => #mul r (lck, c)) ff
                      in
                        PolyCtx.add r (acc, PolyCtx.normalize r scaled)
                      end) (polyZero ()) entries
                val degCap = Int.min (#maxDegree bdg, 256)
                val intRoots = findIntRootsInRange (fctx, indInf, 0, degCap)
              in
                case intRoots of
                  [] => MathError.Decided []
                | _ =>
                    let
                      val dMax = List.foldl Int.max 0 intRoots
                      val cols = dMax + 1
                      val rowsOut = Int.max (1, dMax + maxShift + 1)
                    in
                      if cols > #maxMatrixRows bdg orelse rowsOut > #maxMatrixCols bdg then
                        MathError.Undetermined {
                          reason = "polynomial solution system exceeds matrix budget",
                          partial = ()
                        }
                      else
                        let
                          (* Row j is coefficients of L(t^j) *)
                          val imgPolys =
                            Vector.tabulate (cols, fn j =>
                              let val tj = polyShiftT (r, Vector.fromList [#one r], j) in
                                polyApplyOp (r, ps, tj)
                              end)
                          val matCols =
                            Int.max (1, Vector.foldl (fn (p, acc) => Int.max (acc, Vector.length p)) 0 imgPolys)
                          val mat : 'a MatCtx.mat =
                            Vector.tabulate (cols, fn j =>
                              let val pj = Vector.sub (imgPolys, j) in
                                Vector.tabulate (matCols, fn c =>
                                  if c < Vector.length pj then Vector.sub (pj, c) else #zero r)
                              end)
                          val kerMat = MatCtx.ker fctx mat
                          val sols =
                            List.mapPartial (fn row =>
                              let val p = PolyCtx.normalize r row in
                                if Vector.length p = 0 then NONE
                                else SOME (PolyCtx.makeMonic fctx p)
                              end) (Vector.foldr (op ::) [] kerMat)
                        in
                          MathError.Decided sols
                        end
                    end
              end
        end
    end

  (* Sharp Abramov universal denominator U(t) in K[t] for rational solutions of L(y) = 0 *)
  fun universalDenominator (bdg : budget) (fctx : 'a RingCtx.field_ctx, ps : 'a PolyCtx.poly vector)
        : 'a PolyCtx.poly =
    let
      val r = #ring fctx
      val n = Vector.length ps - 1
      val pn = Vector.sub (ps, n)
      val maxPole = Int.min (#maxDegree bdg, 128)
    in
      if PolyCtx.degree pn <= 0 then Vector.fromList [#one r]
      else
        let
          val sqfs = PolyCtx.factorSqfField fctx pn
          fun factorPole (q : 'a PolyCtx.poly) : 'a PolyCtx.poly =
            if PolyCtx.degree q <= 0 then Vector.fromList [#one r]
            else
              let
                val qDeriv = PolyCtx.deriv r q
                val vals =
                  List.mapPartial (fn k =>
                    case polyValModPoly (fctx, Vector.sub (ps, k), q) of
                      NONE => NONE
                    | SOME (vk, sk) => SOME (k, vk - k, sk)) (List.tabulate (n + 1, fn k => k))
                val vMin =
                  List.foldl (fn ((_, y, _), acc) => Int.min (acc, y)) (#2 (List.hd vals)) (List.tl vals)
                val minTerms =
                  List.mapPartial (fn (k, y, sk) =>
                    if y <> vMin then NONE
                    else
                      let
                        val (_, sMod) = PolyCtx.divRem fctx (sk, q)
                        val qdk = polyPow (r, qDeriv, k)
                        val (_, coeffQ) = PolyCtx.divRem fctx (PolyCtx.mul r (sMod, qdk), q)
                      in
                        SOME (k, coeffQ)
                      end) vals
                fun evalIndAtNegM (m : int) : 'a PolyCtx.poly =
                  List.foldl (fn ((k, cPoly), acc) =>
                    let
                      val ffVal =
                        let
                          fun prod (j, a) =
                            if j >= k then a
                            else prod (j + 1, #mul r (a, #fromInt r (IntInf.fromInt (~m - j))))
                        in
                          prod (0, #one r)
                        end
                      val term = PolyCtx.normalize r (Vector.map (fn c => #mul r (ffVal, c)) cPoly)
                    in
                      PolyCtx.add r (acc, term)
                    end) (polyZero ()) minTerms
                (* Scan m from 1 .. maxPole; also check exact root if deg q = 1 and deg ind = 1 *)
                fun scanM (m : int, uAcc : 'a PolyCtx.poly) : 'a PolyCtx.poly =
                  if m > maxPole then uAcc
                  else
                    let
                      val imPoly = evalIndAtNegM m
                      val g = if Vector.length imPoly = 0 then q else PolyCtx.gcd fctx (q, imPoly)
                    in
                      if PolyCtx.degree g >= 1 then
                        scanM (m + 1, PolyCtx.lcm fctx (uAcc, polyPow (r, g, m)))
                      else
                        scanM (m + 1, uAcc)
                    end
              in
                scanM (1, Vector.fromList [#one r])
              end
        in
          List.foldl (fn ((q, _), acc) => PolyCtx.lcm fctx (acc, factorPole q))
            (Vector.fromList [#one r]) sqfs
        end
    end

  fun rationalSolutions (bdg : budget) (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op)
        : ('a RatFunc.rfrac list, unit) MathError.decision =
    let
      val df = ratFuncDiffField fctx
      val n = opOrder lop
    in
      if n <= 0 then MathError.Decided []
      else
        let
          val ps = clearOpDenoms (fctx, lop)
          val uPoly = universalDenominator bdg (fctx, ps)
          val invURf = RatFunc.make fctx (Vector.fromList [#one (#ring fctx)], uPoly)
          val conjOp = opMul (df, lop, Vector.fromList [invURf])
          val conjPs = clearOpDenoms (fctx, conjOp)
        in
          case polynomialSolutions bdg (fctx, conjPs) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided wPolys =>
              let
                val sols =
                  List.filter (fn y =>
                    Vector.length (RatFunc.numerator y) > 0
                    andalso Vector.length (RatFunc.numerator (opApply (df, lop, y))) = 0)
                    (List.map (fn w => RatFunc.make fctx (w, uPoly)) wPolys)
              in
                MathError.Decided sols
              end
        end
    end

  (* ---- Exponential Solutions (Riccati Local Principal Parts + Rational Solutions) ---- *)

  (* Substitute D -> D + s in lop *)
  fun shiftDerivOp (df : 'a diff_field, lop : 'a diff_op, s : 'a) : 'a diff_op =
    let
      val n = Vector.length lop
      val r = #ring (#field df)
      val dPlusS = opFromCoeffs (df, Vector.fromList [s, #one r])
      fun loop (k, powDS, acc) =
        if k >= n then acc
        else
          let
            val ak = Vector.sub (lop, k)
            val acc' =
              if #isZero r ak then acc
              else opAdd (df, acc, opScaleLeft (df, ak, powDS))
            val nextPow = if k + 1 < n then opMul (df, dPlusS, powDS) else powDS
          in
            loop (k + 1, nextPow, acc')
          end
    in
      loop (0, opOne df, opZero df)
    end

  (* Find irregular principal parts sum_{k=2}^{m} c_k / z^k at z = 0 with integer slopes >= 1 *)
  fun localIrregularPartsAt0 (fctx : 'a RingCtx.field_ctx, lop0 : 'a RatFunc.rfrac diff_op, depth : int)
        : 'a RatFunc.rfrac list =
    let
      val df = ratFuncDiffField fctx
      val r = #ring fctx
      val loc = opMakeMonic (df, lop0)
      val n = opOrder loc
      val zeroRf = rfFromConst (fctx, #zero r)
    in
      if n <= 0 orelse depth <= 0 then [zeroRf]
      else
        let
          val entries =
            List.mapPartial (fn k =>
              case rfValAt0 (fctx, Vector.sub (loc, k)) of
                NONE => NONE
              | SOME (vk, lck) => SOME (k, vk - k, lck)) (List.tabulate (n + 1, fn k => k))
          val pts = List.map (fn (k, y, _) => (k, y)) entries
          val np = NewtonPoly.fromIntPoints pts
          val intPosFaces =
            List.filter (fn face =>
              Rational.> (#slope face, Rational.zero) andalso Rational.isInt (#slope face))
              (NewtonPoly.faces np)
        in
          if List.null intPosFaces then [zeroRf]
          else
            let
              (* Include zero part if slope 0 exists *)
              val yMin = List.foldl (fn ((_, y, _), acc) => Int.min (acc, y)) (#2 (List.hd entries)) (List.tl entries)
              val kMaxAtMin =
                List.foldl (fn ((k, y, _), acc) => if y = yMin then Int.max (acc, k) else acc) 0 entries
              val regParts = if kMaxAtMin > 0 then [zeroRf] else []

              fun solveFace (face : NewtonPoly.face) : 'a RatFunc.rfrac list =
                let
                  val sInt = IntInf.toInt (Rational.num (#slope face))
                  val xL = IntInf.toInt (Rational.num (#1 (#left face)))
                  val yL = IntInf.toInt (Rational.num (#2 (#left face)))
                  val xR = IntInf.toInt (Rational.num (#1 (#right face)))
                  val degF = xR - xL
                  val faceArr = Array.array (degF + 1, #zero r)
                  val () =
                    List.app (fn (k, y, lck) =>
                      if k >= xL andalso k <= xR andalso (y - yL) = sInt * (k - xL) then
                        Array.update (faceArr, k - xL, lck)
                      else ()) entries
                  val facePoly = PolyCtx.normalize r (Array.vector faceArr)
                  val roots =
                    List.filter (fn c => not (#isZero r c)) (findFieldRoots (fctx, facePoly))
                in
                  List.concat (List.map (fn c =>
                    let
                      val term = RatFunc.make fctx (polyConst (r, c),
                                   polyShiftT (r, Vector.fromList [#one r], sInt + 1))
                      val shifted = shiftDerivOp (df, loc, term)
                      val subParts = localIrregularPartsAt0 (fctx, shifted, depth - 1)
                    in
                      List.map (fn sp => RatFunc.add fctx (term, sp)) subParts
                    end) roots)
                end
            in
              regParts @ List.concat (List.map solveFace intPosFaces)
            end
        end
    end

  (* Convert irregular part sum_{k >= 2} c_k u^{-k} at u = 1/t back to polynomial P_inf(t) *)
  fun infPartToPoly (fctx : 'a RingCtx.field_ctx, uPart : 'a RatFunc.rfrac) : 'a RatFunc.rfrac =
    let
      val r = #ring fctx
      val num = RatFunc.numerator uPart
      val den = RatFunc.denominator uPart
    in
      if Vector.length num = 0 then uPart
      else
        (* uPart = P(u) / u^m -> coeff of u^{-k} (k >= 2) becomes -c * t^{k-2} *)
        let
          val m = PolyCtx.degree den
          val terms =
            List.tabulate (Vector.length num, fn j =>
              let
                val k = m - j
                val c = Vector.sub (num, j)
              in
                if k >= 2 andalso not (#isZero r c) then
                  polyShiftT (r, polyConst (r, #neg r c), k - 2)
                else polyZero ()
              end)
          val pInf = List.foldl (fn (a, b) => PolyCtx.add r (a, b)) (polyZero ()) terms
        in
          rfFromPoly (fctx, pInf)
        end
    end

  fun dedupRatFuncs (fctx : 'a RingCtx.field_ctx, xs : 'a RatFunc.rfrac list) : 'a RatFunc.rfrac list =
    let
      val eqRf = #equal (#ring (RatFunc.fieldCtx fctx))
      fun go ([], acc) = List.rev acc
        | go (x :: rest, acc) =
            if List.exists (fn y => eqRf (x, y)) acc then go (rest, acc)
            else go (rest, x :: acc)
    in
      go (xs, [])
    end

  fun exponentialSolutions (bdg : budget) (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op)
        : ('a RatFunc.rfrac list, unit) MathError.decision =
    let
      val df = ratFuncDiffField fctx
      val r = #ring fctx
      val n = opOrder lop
    in
      if n <= 0 then MathError.Decided []
      else if n = 1 then
        let
          val a0 = Vector.sub (lop, 0)
          val a1 = Vector.sub (lop, 1)
        in
          MathError.Decided [RatFunc.neg fctx (RatFunc.divF fctx (a0, a1))]
        end
      else
        let
          (* 1. Candidate polynomial parts P_inf(t) from irregular slopes at infinity *)
          val lopInf = transformToOrigin (fctx, lop, NONE)
          val infPartsU = localIrregularPartsAt0 (fctx, lopInf, 6)
          val infPartsT = dedupRatFuncs (fctx, List.map (fn p => infPartToPoly (fctx, p)) infPartsU)

          (* 2. Finite singular points (roots of leading polynomial in K) *)
          val ps = clearOpDenoms (fctx, lop)
          val singPts = findFieldRoots (fctx, Vector.sub (ps, n))

          (* For each finite singular point a, compute local principal parts (irregular + minimal indicial) *)
          fun finitePartsAt (a : 'a) : 'a RatFunc.rfrac list =
            let
              val locA = transformToOrigin (fctx, lop, SOME a)
              val irregZ = dedupRatFuncs (fctx, localIrregularPartsAt0 (fctx, locA, 6))
              val tMinusA = Vector.fromList [#neg r a, #one r]
              fun substZtoT (rfZ : 'a RatFunc.rfrac) : 'a RatFunc.rfrac =
                RatFunc.make fctx (PolyCtx.compose r (RatFunc.numerator rfZ, tMinusA),
                                   PolyCtx.compose r (RatFunc.denominator rfZ, tMinusA))
              fun addIndicial (irregPartZ : 'a RatFunc.rfrac) : 'a RatFunc.rfrac list =
                let
                  val shifted = shiftDerivOp (df, locA, irregPartZ)
                  val indP = indicialPolynomial (fctx, shifted, SOME (#zero r))
                  val indRoots = findFieldRoots (fctx, indP)
                  (* Keep only minimal root per integer-difference class (rationalSolutions handles integer shifts!) *)
                  fun isNonMinimal (rho : 'a) : bool =
                    List.exists (fn rho2 =>
                      let val diff = #sub r (rho, rho2) in
                        not (#isZero r diff)
                        andalso List.exists (fn k => #equal r (diff, #fromInt r (IntInf.fromInt k)))
                                  (List.tabulate (32, fn i => i + 1))
                      end) indRoots
                  val minRoots =
                    case List.filter (fn rho => not (isNonMinimal rho)) indRoots of
                      [] => [#zero r]
                    | rs => rs
                in
                  List.map (fn rho =>
                    let
                      val pole1 =
                        if #isZero r rho then rfFromConst (fctx, #zero r)
                        else RatFunc.make fctx (polyConst (r, rho), tMinusA)
                    in
                      RatFunc.add fctx (substZtoT irregPartZ, pole1)
                    end) minRoots
                end
            in
              dedupRatFuncs (fctx, List.concat (List.map addIndicial irregZ))
            end

          val finPartLists = List.map finitePartsAt singPts

          (* Bounded Cartesian product of candidate exponential parts r_0 *)
          val maxCombos = Int.min (Int.max (#maxSPolys bdg, 64), 512)
          fun cartesian ([], acc) = acc
            | cartesian (choices :: rest, acc) =
                let
                  fun combine ([], out) = List.rev out
                    | combine (a :: as0, out) =
                        let
                          fun addAll ([], o2) = o2
                            | addAll (c :: cs, o2) =
                                if List.length o2 >= maxCombos then o2
                                else addAll (cs, RatFunc.add fctx (a, c) :: o2)
                        in
                          combine (as0, addAll (choices, out))
                        end
                in
                  cartesian (rest, combine (acc, []))
                end

          val allR0 = dedupRatFuncs (fctx, cartesian (finPartLists, infPartsT))

          fun verifyFirstOrder (rCand : 'a RatFunc.rfrac) : bool =
            let
              val fac = opFromCoeffs (df, Vector.fromList [RatFunc.neg fctx rCand, rfFromConst (fctx, #one r)])
              val (_, rem) = rightDivRem (df, lop, fac)
            in
              opIsZero rem
            end

          fun collectSols ([], acc) = MathError.Decided (dedupRatFuncs (fctx, List.rev acc))
            | collectSols (r0 :: rest, acc) =
                let
                  val shifted = shiftDerivOp (df, lop, r0)
                in
                  case rationalSolutions bdg (fctx, shifted) of
                    MathError.Undetermined _ => collectSols (rest, acc)
                  | MathError.Decided ratSols =>
                      let
                        val newRs =
                          List.mapPartial (fn y =>
                            if Vector.length (RatFunc.numerator y) = 0 then NONE
                            else
                              let
                                val logDeriv = RatFunc.divF fctx (RatFunc.deriv fctx y, y)
                                val rFull = RatFunc.add fctx (r0, logDeriv)
                              in
                                if verifyFirstOrder rFull then SOME rFull else NONE
                              end) ratSols
                      in
                        collectSols (rest, List.revAppend (newRs, acc))
                      end
                end
        in
          collectSols (allR0, [])
        end
    end

  (* ---- Beke Exterior-Power & Plucker Operator Factorization ---- *)

  fun verifyFactorization (df : 'a diff_field, lop : 'a diff_op, lc : 'a, factors : 'a diff_op list)
        : bool =
    let
      val init = opFromCoeffs (df, Vector.fromList [lc])
      val prod = List.foldl (fn (fac, acc) => opMul (df, acc, fac)) init factors
    in
      opEqual (df, lop, prod)
    end

  (* Square root in K(t) if exact square, else NONE *)
  fun ratFuncSqrtOpt (fctx : 'a RingCtx.field_ctx, rf : 'a RatFunc.rfrac) : 'a RatFunc.rfrac option =
    let
      val r = #ring fctx
      val num = RatFunc.numerator rf
      val den = RatFunc.denominator rf
      fun polySqrt (p : 'a PolyCtx.poly) : 'a PolyCtx.poly option =
        if Vector.length p = 0 then SOME p
        else
          let
            val lc = Vector.sub (p, Vector.length p - 1)
            val lcRoots = findFieldRoots (fctx, Vector.fromList [#neg r lc, #zero r, #one r])
          in
            case lcRoots of
              [] => NONE
            | sqLc :: _ =>
                let
                  val sqfs = PolyCtx.factorSqfField fctx p
                  fun build ([], acc) = SOME (PolyCtx.normalize r (Vector.map (fn c => #mul r (sqLc, c)) acc))
                    | build ((fac, e) :: rest, acc) =
                        if e mod 2 <> 0 then NONE
                        else build (rest, PolyCtx.mul r (acc, polyPow (r, fac, e div 2)))
                in
                  build (sqfs, Vector.fromList [#one r])
                end
          end
    in
      case (polySqrt num, polySqrt den) of
        (SOME sn, SOME sd) => SOME (RatFunc.make fctx (sn, sd))
      | _ => NONE
    end

  (* Solve quadratic A s^2 + B s + C = 0 in K(t) *)
  fun solveQuadRatFunc (fctx : 'a RingCtx.field_ctx,
                        a : 'a RatFunc.rfrac, b : 'a RatFunc.rfrac, c : 'a RatFunc.rfrac)
        : 'a RatFunc.rfrac list =
    let
      val r = #ring fctx
      val rfCtx = RatFunc.fieldCtx fctx
      val isZeroRf = #isZero (#ring rfCtx)
      val twoRf = rfFromConst (fctx, #fromInt r (IntInf.fromInt 2))
      val fourRf = rfFromConst (fctx, #fromInt r (IntInf.fromInt 4))
    in
      if isZeroRf a then
        if isZeroRf b then []
        else [RatFunc.neg fctx (RatFunc.divF fctx (c, b))]
      else
        let
          val disc = RatFunc.sub fctx (RatFunc.mul fctx (b, b),
                       RatFunc.mul fctx (fourRf, RatFunc.mul fctx (a, c)))
          val twoA = RatFunc.mul fctx (twoRf, a)
        in
          if isZeroRf disc then [RatFunc.neg fctx (RatFunc.divF fctx (b, twoA))]
          else
            case ratFuncSqrtOpt (fctx, disc) of
              NONE => []
            | SOME sd =>
                let
                  val s1 = RatFunc.divF fctx (RatFunc.sub fctx (sd, b), twoA)
                  val s2 = RatFunc.divF fctx (RatFunc.neg fctx (RatFunc.add fctx (b, sd)), twoA)
                in
                  dedupRatFuncs (fctx, [s1, s2])
                end
        end
    end

  (* Beke's method: search for a monic right factor of order d (2 <= d <= n/2) of monic L *)
  fun findBekeRightFactor (bdg : budget) (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op, d : int)
        : 'a RatFunc.rfrac diff_op option =
    let
      val df = ratFuncDiffField fctx
      val rfCtx = RatFunc.fieldCtx fctx
      val rfR = #ring rfCtx
      val r = #ring fctx
    in
      case exteriorPowerCore bdg (df, lop, d) of
        MathError.Undetermined _ => NONE
      | MathError.Decided (extOp, cycRows, _, idxMap) =>
          (case exponentialSolutions bdg (fctx, extOp) of
             MathError.Undetermined _ => NONE
           | MathError.Decided rWs =>
               let
                 val kRows = List.length cycRows
                 val dim = IntVecMap.size idxMap
                 val tMat : 'a RatFunc.rfrac MatCtx.mat = Vector.fromList cycRows
                 (* Plucker indices I_j = (0, ..., j-1, j+1, ..., d) for recovering c_j *)
                 val coeffIdxVec =
                   Vector.tabulate (d, fn j =>
                     let
                       val tup = Vector.tabulate (d, fn pos => if pos < j then pos else pos + 1)
                     in
                       IntVecMap.lookup (idxMap, tup)
                     end)

                 fun buildCandidateFromW (w : 'a RatFunc.rfrac vector) : 'a RatFunc.rfrac diff_op option =
                   let
                     val w0 = Vector.sub (w, 0)
                   in
                     if #isZero rfR w0 then NONE
                     else
                       let
                         val coeffs =
                           Vector.tabulate (d + 1, fn j =>
                             if j = d then #one rfR
                             else
                               let
                                 val ratio = #divF rfCtx (Vector.sub (w, Vector.sub (coeffIdxVec, j)), w0)
                                 val parity = (d - 1 - j) mod 2
                               in
                                 (* W_{I_j} / W = (-1)^{d-1-j} * (-c_j) => c_j = -(-1)^{d-1-j} * ratio *)
                                 if parity = 0 then #neg rfR ratio else ratio
                               end)
                         val cand = opFromCoeffs (df, coeffs)
                         val (_, rem) = rightDivRem (df, lop, cand)
                       in
                         if opIsZero rem then SOME cand else NONE
                       end
                   end

                 (* Solve T * w = p (where p_0 = 1, p_{j+1} = p_j' + rW * p_j) via RREF of [T | p] *)
                 fun tryRW (rW : 'a RatFunc.rfrac) : 'a RatFunc.rfrac diff_op option =
                   let
                     fun buildP (j, pCur, acc) =
                       if j >= kRows then Vector.fromList (List.rev acc)
                       else
                         let val pNext = RatFunc.add fctx (RatFunc.deriv fctx pCur, RatFunc.mul fctx (rW, pCur)) in
                           buildP (j + 1, pNext, pCur :: acc)
                         end
                     val pVec = buildP (0, #one rfR, [])
                     val aug : 'a RatFunc.rfrac MatCtx.mat =
                       Vector.tabulate (kRows, fn row =>
                         let val tRow = Vector.sub (tMat, row) in
                           Vector.tabulate (dim + 1, fn col =>
                             if col < dim then Vector.sub (tRow, col) else Vector.sub (pVec, row))
                         end)
                     val {echelon, pivots, rank, ...} = MatCtx.echelonForm rfCtx aug
                     (* Check consistency: no pivot at column dim *)
                     val consistent =
                       not (Vector.exists (fn p => p = dim) pivots)
                   in
                     if not consistent then NONE
                     else
                       let
                         val isPivCol = Array.array (dim, ~1)
                         val () =
                           let
                             fun mark i =
                               if i >= rank then ()
                               else (Array.update (isPivCol, Vector.sub (pivots, i), i); mark (i + 1))
                           in
                             mark 0
                           end
                         val freeCols =
                           List.filter (fn c => Array.sub (isPivCol, c) < 0)
                             (List.tabulate (dim, fn c => c))
                         (* Particular solution w0 (setting all free variables to 0) *)
                         val wPart =
                           Vector.tabulate (dim, fn c =>
                             let val pr = Array.sub (isPivCol, c) in
                               if pr < 0 then #zero rfR
                               else Vector.sub (Vector.sub (echelon, pr), dim)
                             end)
                       in
                         case freeCols of
                           [] => buildCandidateFromW wPart
                         | [fc] =>
                             (* 1-parameter family w = wPart + s * wNull: solve Plucker relation for d = 2 *)
                             let
                               val wNull =
                                 Vector.tabulate (dim, fn c =>
                                   if c = fc then #one rfR
                                   else
                                     let val pr = Array.sub (isPivCol, c) in
                                       if pr < 0 then #zero rfR
                                       else #neg rfR (Vector.sub (Vector.sub (echelon, pr), fc))
                                     end)
                             in
                               if d = 2 andalso dim >= 6 then
                                 (* Plucker relation: w_{01}*w_{23} - w_{02}*w_{13} + w_{03}*w_{12} = 0 *)
                                 let
                                   val i01 = IntVecMap.lookup (idxMap, Vector.fromList [0, 1])
                                   val i02 = IntVecMap.lookup (idxMap, Vector.fromList [0, 2])
                                   val i03 = IntVecMap.lookup (idxMap, Vector.fromList [0, 3])
                                   val i12 = IntVecMap.lookup (idxMap, Vector.fromList [1, 2])
                                   val i13 = IntVecMap.lookup (idxMap, Vector.fromList [1, 3])
                                   val i23 = IntVecMap.lookup (idxMap, Vector.fromList [2, 3])
                                   fun pairQuad (ia, ib) =
                                     let
                                       val a0 = Vector.sub (wPart, ia)
                                       val a1 = Vector.sub (wNull, ia)
                                       val b0 = Vector.sub (wPart, ib)
                                       val b1 = Vector.sub (wNull, ib)
                                     in
                                       (RatFunc.mul fctx (a1, b1),
                                        RatFunc.add fctx (RatFunc.mul fctx (a0, b1), RatFunc.mul fctx (a1, b0)),
                                        RatFunc.mul fctx (a0, b0))
                                     end
                                   val (q1a, q1b, q1c) = pairQuad (i01, i23)
                                   val (q2a, q2b, q2c) = pairQuad (i02, i13)
                                   val (q3a, q3b, q3c) = pairQuad (i03, i12)
                                   val qa = RatFunc.add fctx (RatFunc.sub fctx (q1a, q2a), q3a)
                                   val qb = RatFunc.add fctx (RatFunc.sub fctx (q1b, q2b), q3b)
                                   val qc = RatFunc.add fctx (RatFunc.sub fctx (q1c, q2c), q3c)
                                   val sVals = solveQuadRatFunc (fctx, qa, qb, qc)
                                   fun tryS [] = buildCandidateFromW wPart
                                     | tryS (s :: ss) =
                                         let
                                           val wS =
                                             Vector.tabulate (dim, fn c =>
                                               RatFunc.add fctx (Vector.sub (wPart, c),
                                                 RatFunc.mul fctx (s, Vector.sub (wNull, c))))
                                         in
                                           case buildCandidateFromW wS of
                                             SOME fac => SOME fac
                                           | NONE => tryS ss
                                         end
                                 in
                                   tryS sVals
                                 end
                               else buildCandidateFromW wPart
                             end
                         | _ => buildCandidateFromW wPart
                       end
                   end

                 fun scanRWs [] = NONE
                   | scanRWs (rW :: rest) =
                       case tryRW rW of
                         SOME fac => SOME fac
                       | NONE => scanRWs rest
               in
                 scanRWs rWs
               end)
    end

  fun factorOperator (bdg : budget) (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac diff_op)
        : ('a RatFunc.rfrac * 'a RatFunc.rfrac diff_op list, 'a RatFunc.rfrac diff_op list) MathError.decision =
    let
      val df = ratFuncDiffField fctx
      val r = #ring fctx
      val n = opOrder lop
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, "DiffRing.factorOperator",
            "cannot factor zero differential operator")
        else ()
    in
      if n = 0 then MathError.Decided (Vector.sub (lop, 0), [])
      else
        let
          val lc = Vector.sub (lop, n)
          val monic0 = opMakeMonic (df, lop)

          fun factorMonic (cur : 'a RatFunc.rfrac diff_op) : 'a RatFunc.rfrac diff_op list =
            let val ord = opOrder cur in
              if ord <= 1 then [cur]
              else
                (* Step 1: First-order right factors *)
                let
                  val right1Opt =
                    case exponentialSolutions bdg (fctx, cur) of
                      MathError.Decided (rSol :: _) =>
                        let
                          val rf1 = opFromCoeffs (df, Vector.fromList [RatFunc.neg fctx rSol, rfFromConst (fctx, #one r)])
                          val (q, rem) = rightDivRem (df, cur, rf1)
                        in
                          if opIsZero rem then SOME (opMakeMonic (df, q), rf1) else NONE
                        end
                    | _ => NONE
                in
                  case right1Opt of
                    SOME (q, rf1) => factorMonic q @ [rf1]
                  | NONE =>
                      (* Step 2: First-order left factors via adjoint *)
                      let
                        val adjCur = opMakeMonic (df, adjoint (df, cur))
                        val left1Opt =
                          case exponentialSolutions bdg (fctx, adjCur) of
                            MathError.Decided (rSol :: _) =>
                              let
                                val rfAdj = opFromCoeffs (df, Vector.fromList [RatFunc.neg fctx rSol, rfFromConst (fctx, #one r)])
                                val lf1 = opMakeMonic (df, adjoint (df, rfAdj))
                                val (q, rem) = leftDivRem (df, cur, lf1)
                              in
                                if opIsZero rem then SOME (lf1, opMakeMonic (df, q)) else NONE
                              end
                          | _ => NONE
                      in
                        case left1Opt of
                          SOME (lf1, q) => lf1 :: factorMonic q
                        | NONE =>
                            if ord <= 3 then [cur]
                            else
                              (* Step 3: Beke exterior-power factorization for 2 <= d <= ord/2 *)
                              let
                                fun tryDeg d =
                                  if d > ord div 2 then [cur]
                                  else
                                    case findBekeRightFactor bdg (fctx, cur, d) of
                                      SOME rf =>
                                        let val (q, rem) = rightDivRem (df, cur, rf) in
                                          if opIsZero rem then
                                            factorMonic (opMakeMonic (df, q)) @ factorMonic (opMakeMonic (df, rf))
                                          else tryDeg (d + 1)
                                        end
                                    | NONE =>
                                        (case findBekeRightFactor bdg (fctx, adjCur, d) of
                                           SOME rfAdj =>
                                             let
                                               val lf = opMakeMonic (df, adjoint (df, rfAdj))
                                               val (q, rem) = leftDivRem (df, cur, lf)
                                             in
                                               if opIsZero rem then
                                                 factorMonic (opMakeMonic (df, lf)) @ factorMonic (opMakeMonic (df, q))
                                               else tryDeg (d + 1)
                                             end
                                         | NONE => tryDeg (d + 1))
                              in
                                tryDeg 2
                              end
                      end
                end
            end

          val facs = factorMonic monic0
        in
          if verifyFactorization (df, lop, lc, facs) then
            MathError.Decided (lc, facs)
          else
            MathError.Decided (lc, [monic0])
        end
    end

  (* ---- Formal Frobenius / Turrittin-Levelt Local Solutions over AlgClosure ---- *)

  fun acInv (ac : 'k AlgClosure.closure, a : 'k AlgClosure.elt)
        : 'k AlgClosure.closure * 'k AlgClosure.elt =
    case AlgClosure.inv (ac, a) of
      AlgClosure.Resolved res => res
    | AlgClosure.Split ((ac1, v1) :: _) => (ac1, v1)
    | AlgClosure.Split [] =>
        MathError.raiseError (MathError.DivByZero, "DiffRing.acInv", "empty split in AlgClosure")

  fun makeAcFieldCtx (ac : 'k AlgClosure.closure) : 'k AlgClosure.elt RingCtx.field_ctx =
    let
      val baseR = #ring (AlgClosure.baseField ac)
      val rCtx : 'k AlgClosure.elt RingCtx.ring_ctx = {
        name = "Kbar",
        isCommutative = true,
        characteristic = #characteristic baseR,
        zero = AlgClosure.zero ac,
        one = AlgClosure.one ac,
        isZero = fn a => #2 (AlgClosure.isZero (ac, a)),
        equal = fn (a, b) => #2 (AlgClosure.equal (ac, a, b)),
        compare = fn (a, b) => String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
        toString = fn a => AlgClosure.toString (ac, a),
        add = fn (a, b) => AlgClosure.add (ac, a, b),
        sub = fn (a, b) => AlgClosure.sub (ac, a, b),
        neg = fn a => AlgClosure.neg (ac, a),
        mul = fn (a, b) => AlgClosure.mul (ac, a, b),
        fromInt = fn k => AlgClosure.fromBase (ac, #fromInt baseR k),
        invOpt = fn a =>
          if #2 (AlgClosure.isZero (ac, a)) then NONE
          else SOME (#2 (acInv (ac, a)))
      }
    in
      {
        ring = rCtx,
        inv = fn a => #2 (acInv (ac, a)),
        divF = fn (a, b) => AlgClosure.mul (ac, a, #2 (acInv (ac, b))),
        fromRational = fn q => AlgClosure.fromBase (ac, #fromRational (AlgClosure.baseField ac) q)
      }
    end

  (* Laurent series over Kbar: sum_{i=0}^{len-1} coeffs[i] * w^{val0 + i} + O(w^{val0 + len}) *)
  type 'a lser = {
    val0 : int,
    coeffs : 'a vector
  }

  fun lserZero (prec : int) : 'a lser = {val0 = prec, coeffs = Vector.fromList []}

  fun lserNorm (r : 'a RingCtx.ring_ctx) ({val0, coeffs} : 'a lser) : 'a lser =
    let
      val len = Vector.length coeffs
      fun firstNZ i =
        if i >= len then len
        else if #isZero r (Vector.sub (coeffs, i)) then firstNZ (i + 1)
        else i
      val k = firstNZ 0
    in
      if k >= len then {val0 = val0 + len, coeffs = Vector.fromList []}
      else if k = 0 then {val0 = val0, coeffs = coeffs}
      else {val0 = val0 + k, coeffs = Vector.tabulate (len - k, fn i => Vector.sub (coeffs, k + i))}
    end

  fun lserIsZero (s : 'a lser) : bool = Vector.length (#coeffs s) = 0

  fun lserAbsPrec (s : 'a lser) : int = #val0 s + Vector.length (#coeffs s)

  fun lserCoeff (r : 'a RingCtx.ring_ctx) (s : 'a lser, k : int) : 'a =
    let val idx = k - #val0 s in
      if idx < 0 orelse idx >= Vector.length (#coeffs s) then #zero r
      else Vector.sub (#coeffs s, idx)
    end

  fun lserShiftExp ({val0, coeffs} : 'a lser, shift : int) : 'a lser =
    {val0 = val0 + shift, coeffs = coeffs}

  fun lserAdd (r : 'a RingCtx.ring_ctx) (a : 'a lser, b : 'a lser) : 'a lser =
    let
      val vMin = Int.min (#val0 a, #val0 b)
      val pMin = Int.min (lserAbsPrec a, lserAbsPrec b)
      val len = Int.max (0, pMin - vMin)
    in
      lserNorm r {
        val0 = vMin,
        coeffs = Vector.tabulate (len, fn i =>
          #add r (lserCoeff r (a, vMin + i), lserCoeff r (b, vMin + i)))
      }
    end

  fun lserScale (r : 'a RingCtx.ring_ctx) (c : 'a, a : 'a lser) : 'a lser =
    if #isZero r c then lserZero (lserAbsPrec a)
    else lserNorm r {val0 = #val0 a, coeffs = Vector.map (fn x => #mul r (c, x)) (#coeffs a)}

  fun lserMul (r : 'a RingCtx.ring_ctx) (a : 'a lser, b : 'a lser) : 'a lser =
    if lserIsZero a orelse lserIsZero b then
      lserZero (Int.min (#val0 a + lserAbsPrec b, #val0 b + lserAbsPrec a))
    else
      let
        val v = #val0 a + #val0 b
        val len = Int.min (Vector.length (#coeffs a), Vector.length (#coeffs b))
        val ca = #coeffs a
        val cb = #coeffs b
        val arr = Array.array (len, #zero r)
        fun outer i =
          if i >= len then ()
          else
            let
              val ai = Vector.sub (ca, i)
              fun inner j =
                if i + j >= len then ()
                else
                  (Array.update (arr, i + j, #add r (Array.sub (arr, i + j), #mul r (ai, Vector.sub (cb, j))));
                   inner (j + 1))
            in
              if not (#isZero r ai) then inner 0 else ();
              outer (i + 1)
            end
        val () = outer 0
      in
        lserNorm r {val0 = v, coeffs = Array.vector arr}
      end

  (* theta_w(f) = w * f'(w) *)
  fun lserTheta (r : 'a RingCtx.ring_ctx) ({val0, coeffs} : 'a lser) : 'a lser =
    lserNorm r {
      val0 = val0,
      coeffs = Vector.tabulate (Vector.length coeffs, fn i =>
        #mul r (#fromInt r (IntInf.fromInt (val0 + i)), Vector.sub (coeffs, i)))
    }

  (* Ramify s(z) -> s(w^q) *)
  fun lserRamify (r : 'a RingCtx.ring_ctx) ({val0, coeffs} : 'a lser, q : int) : 'a lser =
    if q = 1 then {val0 = val0, coeffs = coeffs}
    else
      let val len = Vector.length coeffs in
        {
          val0 = val0 * q,
          coeffs = Vector.tabulate (len * q, fn i =>
            if i mod q = 0 then Vector.sub (coeffs, i div q) else #zero r)
        }
      end

  (* Theta-operator A = [A_0(w), ..., A_n(w)] representing sum A_j(w) theta_w^j *)
  type 'a theta_op = 'a lser vector

  fun thetaOpNorm (r : 'a RingCtx.ring_ctx) (op0 : 'a theta_op) : 'a theta_op =
    let
      val norm = Vector.map (lserNorm r) op0
      fun findTop i =
        if i < 0 then ~1
        else if lserIsZero (Vector.sub (norm, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length norm - 1)
    in
      if top < 0 then Vector.fromList []
      else Vector.tabulate (top + 1, fn i => Vector.sub (norm, i))
    end

  fun thetaOpAdd (r : 'a RingCtx.ring_ctx) (a : 'a theta_op, b : 'a theta_op, defPrec : int) : 'a theta_op =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val n = Int.max (na, nb)
      fun get (v, i) = if i < Vector.length v then Vector.sub (v, i) else lserZero defPrec
    in
      thetaOpNorm r (Vector.tabulate (n, fn i => lserAdd r (get (a, i), get (b, i))))
    end

  fun thetaOpScaleLeft (r : 'a RingCtx.ring_ctx) (s : 'a lser, a : 'a theta_op) : 'a theta_op =
    thetaOpNorm r (Vector.map (fn aj => lserMul r (s, aj)) a)

  (* (theta_w + s(w)) * B(theta_w) where theta_w * f = f * theta_w + theta_w(f) *)
  fun thetaOpMulLinearLeft (r : 'a RingCtx.ring_ctx) (s : 'a lser, b : 'a theta_op) : 'a theta_op =
    let
      val nb = Vector.length b
    in
      if nb = 0 then b
      else
        thetaOpNorm r (Vector.tabulate (nb + 1, fn i =>
          if i = 0 then
            lserAdd r (lserTheta r (Vector.sub (b, 0)), lserMul r (s, Vector.sub (b, 0)))
          else if i = nb then
            Vector.sub (b, nb - 1)
          else
            lserAdd r (Vector.sub (b, i - 1),
              lserAdd r (lserTheta r (Vector.sub (b, i)), lserMul r (s, Vector.sub (b, i))))))
    end

  (* Shift theta_w -> theta_w + c * w^{-p} in a theta-operator *)
  fun thetaOpShiftExp (r : 'a RingCtx.ring_ctx)
        (tOp : 'a theta_op, c : 'a, p : int, workPrec : int) : 'a theta_op =
    let
      val n = Vector.length tOp
      val sLen = workPrec + p + 4
      val sTerm : 'a lser = {
        val0 = ~p,
        coeffs = Vector.tabulate (sLen, fn i => if i = 0 then c else #zero r)
      }
      val oneSer : 'a lser = {
        val0 = 0,
        coeffs = Vector.tabulate (workPrec + 4, fn i => if i = 0 then #one r else #zero r)
      }
      val oneOp : 'a theta_op = Vector.fromList [oneSer]
      fun loop (k, qPow, acc) =
        if k >= n then acc
        else
          let
            val ak = Vector.sub (tOp, k)
            val acc' =
              if lserIsZero ak then acc
              else thetaOpAdd r (acc, thetaOpScaleLeft r (ak, qPow), workPrec)
            val nextQ = if k + 1 < n then thetaOpMulLinearLeft r (sTerm, qPow) else qPow
          in
            loop (k + 1, nextQ, acc')
          end
      val shifted = loop (0, oneOp, Vector.fromList [])
      (* Re-normalize so min valuation = 0 *)
      val minVal =
        Vector.foldl (fn (s, acc) =>
          if lserIsZero s then acc
          else case acc of NONE => SOME (#val0 s) | SOME m => SOME (Int.min (m, #val0 s)))
          NONE shifted
    in
      case minVal of
        NONE => shifted
      | SOME mv => Vector.map (fn s => lserShiftExp (s, ~mv)) shifted
    end

  (* Convert monic K(z)[D_z] operator into normalized Kbar((z))[theta_z] theta-operator *)
  fun buildInitialThetaOp (ac : 'k AlgClosure.closure,
                           lopZ : 'k RatFunc.rfrac diff_op,
                           workPrec : int) : 'k AlgClosure.elt theta_op =
    let
      val baseF = AlgClosure.baseField ac
      val baseR = #ring baseF
      val acF = makeAcFieldCtx ac
      val acR = #ring acF
      val n = opOrder lopZ
      val psTerms =
        Vector.tabulate (n + 1, fn k =>
          let
            val ck = Vector.sub (lopZ, k)
          in
            if Vector.length (RatFunc.numerator ck) = 0 then lserZero workPrec
            else
              let
                val ps = PowerSeries.taylor baseF (ck, workPrec)
                val v = PowerSeries.valuation ps
                val rp = PowerSeries.relPrec ps
                val cs =
                  Vector.tabulate (rp, fn i =>
                    AlgClosure.fromBase (ac, PowerSeries.coeff baseR (ps, v + i)))
              in
                (* z^{-k} c_k(z) *)
                lserNorm acR {val0 = v - k, coeffs = cs}
              end
          end)
      (* Accumulate A_j(z) = sum_{k=j}^n s(k, j) * (z^{-k} c_k(z)) *)
      val arr = Array.array (n + 1, lserZero workPrec)
      val () =
        let
          fun loopK k =
            if k > n then ()
            else
              let
                val ckSer = Vector.sub (psTerms, k)
                val ffPoly = fallingFactorialPoly (acR, k)
                fun loopJ j =
                  if j >= Vector.length ffPoly then ()
                  else
                    let val sj = Vector.sub (ffPoly, j) in
                      if #isZero acR sj then loopJ (j + 1)
                      else
                        (Array.update (arr, j, lserAdd acR (Array.sub (arr, j), lserScale acR (sj, ckSer)));
                         loopJ (j + 1))
                    end
              in
                if not (lserIsZero ckSer) then loopJ 0 else ();
                loopK (k + 1)
              end
        in
          loopK 0
        end
      val raw = thetaOpNorm acR (Array.vector arr)
      val minVal =
        Vector.foldl (fn (s, acc) =>
          if lserIsZero s then acc
          else case acc of NONE => SOME (#val0 s) | SOME m => SOME (Int.min (m, #val0 s)))
          NONE raw
    in
      case minVal of
        NONE => raw
      | SOME mv => Vector.map (fn s => lserShiftExp (s, ~mv)) raw
    end

  (* Evaluate P(theta) and its derivatives P^(s)(rho)/s! at rho *)
  fun polyTaylorCoeffs (fctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly, rho : 'a, maxS : int)
        : 'a vector =
    let
      val r = #ring fctx
      fun loop (s, curP, factI, acc) =
        if s >= maxS then Vector.fromList (List.rev acc)
        else
          let
            val v = PolyCtx.eval r (curP, rho)
            val entry = #divF fctx (v, #fromInt r factI)
            val nextP = if s + 1 < maxS then PolyCtx.deriv r curP else curP
            val nextFact = IntInf.* (factI, IntInf.fromInt (s + 1))
          in
            loop (s + 1, nextP, nextFact, entry :: acc)
          end
    in
      loop (0, p, oneI, [])
    end

  (* Compute the regular-singular (slope 0) Frobenius solutions of normalized theta-operator `tOp` *)
  fun solveRegularBlock (ac0 : 'k AlgClosure.closure,
                         tOp : 'k AlgClosure.elt theta_op,
                         precOut : int,
                         ramif : int,
                         expPrefixTerms : ('k AlgClosure.elt * Rational.t) list)
        : 'k AlgClosure.closure * 'k AlgClosure.elt formal_sol list =
    let
      val acF0 = makeAcFieldCtx ac0
      val acR0 = #ring acF0
      val ord = Vector.length tOp - 1
      (* Extract P_r(theta) for r = 0 .. precOut + 2 *)
      fun polyAtR (acR : 'k AlgClosure.elt RingCtx.ring_ctx, rIdx : int) : 'k AlgClosure.elt PolyCtx.poly =
        PolyCtx.normalize acR
          (Vector.tabulate (ord + 1, fn j => lserCoeff acR (Vector.sub (tOp, j), rIdx)))
      val p0 = polyAtR (acR0, 0)
    in
      if PolyCtx.degree p0 <= 0 then (ac0, [])
      else
        let
          val (ac2, rootPairs) = AlgClosure.roots (ac0, p0)
          val ac3 = AlgClosure.simplify ac2
          val acF = makeAcFieldCtx ac3
          val acR = #ring acF

          (* Group roots into equivalence classes where r1 - r2 is an integer *)
          fun intDiffOpt (a : 'k AlgClosure.elt, b : 'k AlgClosure.elt) : int option =
            let
              val d = #sub acR (a, b)
              val cap = Int.max (precOut + 2 * ord + 8, 64)
              fun scan k =
                if k > cap then NONE
                else if #equal acR (d, #fromInt acR (IntInf.fromInt k)) then SOME k
                else if k > 0 andalso #equal acR (d, #fromInt acR (IntInf.fromInt (~k))) then SOME (~k)
                else scan (k + 1)
            in
              scan 0
            end

          (* Each class is `(baseRoot, [(intOffset >= 0, mult)])` with min offset = 0 *)
          fun groupRoots ([], classes) = classes
            | groupRoots ((rt, mult) :: rest, classes) =
                let
                  fun tryInsert ([], acc) = (rt, [(0, mult)]) :: List.rev acc
                    | tryInsert ((cls as (baseR, members)) :: cs, acc) =
                        case intDiffOpt (rt, baseR) of
                          NONE => tryInsert (cs, cls :: acc)
                        | SOME d =>
                            if d >= 0 then
                              List.revAppend (acc, (baseR, (d, mult) :: members) :: cs)
                            else
                              (* rt is smaller by |d|: shift class base to rt *)
                              let
                                val shift = ~d
                                val shifted = List.map (fn (off, m) => (off + shift, m)) members
                              in
                                List.revAppend (acc, (rt, (0, mult) :: shifted) :: cs)
                              end
                in
                  groupRoots (rest, tryInsert (classes, []))
                end

          val classes = groupRoots (rootPairs, [])

          fun solveClass (rhoBot : 'k AlgClosure.elt, members : (int * int) list)
                : 'k AlgClosure.elt formal_sol list =
            let
              val mDim = List.foldl (fn ((_, m), acc) => acc + m) 0 members
              val deltaMax = List.foldl (fn ((off, _), acc) => Int.max (acc, off)) 0 members
              val totalTerms = Int.max (precOut, deltaMax + 1)
              val pPolys = Vector.tabulate (totalTerms, fn rIdx => polyAtR (acR, rIdx))

              (* Build block matrix for k = 0 .. deltaMax, total unknowns = (deltaMax + 1) * mDim *)
              val blkSize = (deltaMax + 1) * mDim
              val matRows =
                Array.tabulate (blkSize, fn _ => Array.array (blkSize, #zero acR))
              val () =
                let
                  fun fillK k =
                    if k > deltaMax then ()
                    else
                      let
                        fun fillR rIdx =
                          if rIdx > k then ()
                          else
                            let
                              val pr = Vector.sub (pPolys, rIdx)
                              val arg = #add acR (rhoBot, #fromInt acR (IntInf.fromInt (k - rIdx)))
                              val tCoeffs = polyTaylorCoeffs (acF, pr, arg, mDim)
                              fun fillJ j =
                                if j >= mDim then ()
                                else
                                  let
                                    fun fillS s =
                                      if j + s >= mDim then ()
                                      else
                                        let
                                          val v = Vector.sub (tCoeffs, s)
                                          val row = k * mDim + j
                                          val col = (k - rIdx) * mDim + (j + s)
                                        in
                                          if not (#isZero acR v) then
                                            Array.update (Array.sub (matRows, row), col,
                                              #add acR (Array.sub (Array.sub (matRows, row), col), v))
                                          else ();
                                          fillS (s + 1)
                                        end
                                  in
                                    fillS 0;
                                    fillJ (j + 1)
                                  end
                            in
                              fillJ 0;
                              fillR (rIdx + 1)
                            end
                      in
                        fillR 0;
                        fillK (k + 1)
                      end
                in
                  fillK 0
                end

              val blkMat : 'k AlgClosure.elt MatCtx.mat =
                Vector.tabulate (blkSize, fn i => Array.vector (Array.sub (matRows, i)))
              val kerCols = MatCtx.rightKer acF blkMat
              val numSols =
                if Vector.length kerCols = 0 then 0 else Vector.length (Vector.sub (kerCols, 0))

              (* Extend each kernel column vector from k = deltaMax + 1 .. totalTerms - 1 *)
              fun extendSol (solIdx : int) : 'k AlgClosure.elt formal_sol =
                let
                  val cArr = Array.tabulate (totalTerms, fn k =>
                    Array.tabulate (mDim, fn j =>
                      if k <= deltaMax then Vector.sub (Vector.sub (kerCols, k * mDim + j), solIdx)
                      else #zero acR))
                  fun stepK k =
                    if k >= totalTerms then ()
                    else
                      let
                        (* Compute RHS[j] = - sum_{r=1}^k (M_{P_r}(k-r) * c_{k-r})[j] *)
                        val rhs = Array.array (mDim, #zero acR)
                        fun sumR rIdx =
                          if rIdx > k then ()
                          else
                            let
                              val pr = Vector.sub (pPolys, rIdx)
                              val arg = #add acR (rhoBot, #fromInt acR (IntInf.fromInt (k - rIdx)))
                              val tCoeffs = polyTaylorCoeffs (acF, pr, arg, mDim)
                              val cPrev = Array.sub (cArr, k - rIdx)
                              fun doJ j =
                                if j >= mDim then ()
                                else
                                  let
                                    fun doS s =
                                      if j + s >= mDim then ()
                                      else
                                        let
                                          val term = #mul acR (Vector.sub (tCoeffs, s), Array.sub (cPrev, j + s))
                                        in
                                          if not (#isZero acR term) then
                                            Array.update (rhs, j, #sub acR (Array.sub (rhs, j), term))
                                          else ();
                                          doS (s + 1)
                                        end
                                  in
                                    doS 0;
                                    doJ (j + 1)
                                  end
                            in
                              doJ 0;
                              sumR (rIdx + 1)
                            end
                        val () = sumR 1
                        (* Upper-triangular back-substitution with M_{P_0}(k) *)
                        val arg0 = #add acR (rhoBot, #fromInt acR (IntInf.fromInt k))
                        val t0 = polyTaylorCoeffs (acF, Vector.sub (pPolys, 0), arg0, mDim)
                        val diag = Vector.sub (t0, 0)
                        val cCur = Array.sub (cArr, k)
                        fun backSub j =
                          if j < 0 then ()
                          else
                            let
                              fun subTail (s, acc) =
                                if j + s >= mDim then acc
                                else
                                  subTail (s + 1,
                                    #sub acR (acc, #mul acR (Vector.sub (t0, s), Array.sub (cCur, j + s))))
                              val num = subTail (1, Array.sub (rhs, j))
                              val valJ = if #isZero acR diag then #zero acR else #divF acF (num, diag)
                            in
                              Array.update (cCur, j, valJ);
                              backSub (j - 1)
                            end
                        val () = backSub (mDim - 1)
                      in
                        stepK (k + 1)
                      end
                  val () = stepK (deltaMax + 1)

                  (* Find minimum starting power s0 across all log terms to shift expPart cleanly *)
                  fun minStartPower () =
                    let
                      fun findK k =
                        if k >= totalTerms then 0
                        else
                          let
                            val ck = Array.sub (cArr, k)
                            fun anyNZ j = j < mDim andalso (not (#isZero acR (Array.sub (ck, j))) orelse anyNZ (j + 1))
                          in
                            if anyNZ 0 then k else findK (k + 1)
                          end
                    in
                      findK 0
                    end
                  val s0 = minStartPower ()
                  val effPrec = Int.max (1, totalTerms - s0)
                  val qRat = Rational.fromInt ramif
                  val effRho = #add acR (rhoBot, #fromInt acR (IntInf.fromInt s0))
                  val rhoZ = #divF acF (effRho, #fromInt acR (IntInf.fromInt ramif))
                  val expTermsAll =
                    if #isZero acR rhoZ then expPrefixTerms
                    else (rhoZ, Rational.zero) :: expPrefixTerms
                  val expPser =
                    if List.null expTermsAll then PuiseuxSeries.zero Rational.one
                    else PuiseuxSeries.fromTerms acR {terms = expTermsAll, prec = Rational.one}

                  (* Build logTerms Puiseux series and trim trailing zero log powers *)
                  val rawLogs =
                    List.tabulate (mDim, fn j =>
                      let
                        val ts =
                          List.mapPartial (fn i =>
                            let val cij = Array.sub (Array.sub (cArr, s0 + i), j) in
                              if #isZero acR cij then NONE
                              else SOME (cij, Rational.make (IntInf.fromInt i, IntInf.fromInt ramif))
                            end) (List.tabulate (effPrec, fn i => i))
                        val pRat = Rational.make (IntInf.fromInt effPrec, IntInf.fromInt ramif)
                      in
                        PuiseuxSeries.fromTerms acR {terms = ts, prec = pRat}
                      end)
                  fun trimLogs xs =
                    let
                      fun dropZ [] = []
                        | dropZ [x] = [x]
                        | dropZ (x :: rest) =
                            if PuiseuxSeries.isZero x then dropZ rest else x :: rest
                    in
                      List.rev (dropZ (List.rev xs))
                    end
                  val logTerms = trimLogs rawLogs
                  val _ = qRat
                in
                  {expPart = expPser, ramification = ramif, logTerms = logTerms}
                end
            in
              List.tabulate (numSols, extendSol)
            end

          val allSols = List.concat (List.map solveClass classes)
        in
          (ac3, allSols)
        end
    end

  fun formalSolutions (bdg : budget)
        (ac0 : 'k AlgClosure.closure,
         lop : 'k RatFunc.rfrac diff_op,
         ptOpt : 'k option,
         precTerms : int)
        : ('k AlgClosure.closure * 'k AlgClosure.elt formal_sol list, unit) MathError.decision =
    let
      val baseF = AlgClosure.baseField ac0
      val baseR = #ring baseF
      val () =
        if #characteristic baseR <> zeroI then
          MathError.raiseError (MathError.Unsupported, "DiffRing.formalSolutions",
            "formalSolutions requires characteristic 0")
        else if precTerms < 1 then
          MathError.raiseError (MathError.Domain, "DiffRing.formalSolutions",
            "precTerms must be >= 1")
        else ()
      val n = opOrder lop
    in
      if precTerms > #maxSeriesTerms (#math bdg) then
        MathError.Undetermined {reason = "precTerms exceeds series budget", partial = ()}
      else if n <= 0 then
        MathError.Decided (ac0, [])
      else
        let
          val locZ = opMakeMonic (ratFuncDiffField baseF, transformToOrigin (baseF, lop, ptOpt))
          val ld = localDataAt (baseF, lop, ptOpt)
          val maxSlopeCeil =
            List.foldl (fn (s, acc) => Int.max (acc, IntInf.toInt (Rational.ceil s))) 0 (#slopes ld)
          val workPrec = precTerms + 4 * n * (maxSlopeCeil + 2) + 8
          val initTheta = buildInitialThetaOp (ac0, locZ, workPrec)

          (* Turrittin-Levelt recursive decomposition of normalized theta-operator *)
          fun decompose (ac : 'k AlgClosure.closure,
                         tOp : 'k AlgClosure.elt theta_op,
                         ramif : int,
                         expPrefix : ('k AlgClosure.elt * Rational.t) list,
                         maxSlopeZ : Rational.t option,
                         depth : int)
                : 'k AlgClosure.closure * 'k AlgClosure.elt formal_sol list =
            let
              val ord = Vector.length tOp - 1
            in
              if ord <= 0 orelse depth <= 0 then (ac, [])
              else
                let
                  (* 1. Regular (slope 0) block *)
                  val (ac1, regSols) =
                    solveRegularBlock (ac, tOp, precTerms * ramif, ramif, expPrefix)

                  (* 2. Irregular (positive slope strictly < maxSlopeZ) faces of Newton polygon of tOp *)
                  val pts =
                    List.mapPartial (fn j =>
                      let val sj = Vector.sub (tOp, j) in
                        if lserIsZero sj then NONE else SOME (j, #val0 sj)
                      end) (List.tabulate (ord + 1, fn j => j))
                  val np = NewtonPoly.fromIntPoints pts
                  val ramifRat = Rational.fromInt ramif
                  val posFaces =
                    List.filter (fn f =>
                      Rational.> (#slope f, Rational.zero)
                      andalso (case maxSlopeZ of
                                 NONE => true
                               | SOME lim => Rational.< (Rational./ (#slope f, ramifRat), lim)))
                      (NewtonPoly.faces np)

                  fun handleFace (face : NewtonPoly.face,
                                  (acCur, solsAcc) : 'k AlgClosure.closure * 'k AlgClosure.elt formal_sol list) =
                    let
                      val slope = #slope face
                      val slopeZ = Rational./ (slope, ramifRat)
                      val pInt = IntInf.toInt (Rational.num slope)
                      val qInt = IntInf.toInt (Rational.den slope)
                      val newRamif = ramif * qInt
                      val acFCur = makeAcFieldCtx acCur
                      val acRCur = #ring acFCur
                      (* Ramify tOp if qInt > 1: w_old = w_new^qInt, theta_old = (1/qInt) * theta_new *)
                      val qInv = #divF acFCur (#one acRCur, #fromInt acRCur (IntInf.fromInt qInt))
                      val ramOp =
                        if qInt = 1 then tOp
                        else
                          let
                            fun powQInv k =
                              let
                                fun go (i, a) = if i >= k then a else go (i + 1, #mul acRCur (a, qInv))
                              in
                                go (0, #one acRCur)
                              end
                          in
                            Vector.tabulate (ord + 1, fn j =>
                              lserScale acRCur (powQInv j, lserRamify acRCur (Vector.sub (tOp, j), qInt)))
                          end
                      (* Extract face polynomial along slope pInt in ramOp *)
                      val xL = IntInf.toInt (Rational.num (#1 (#left face)))
                      val yL = IntInf.toInt (Rational.num (#2 (#left face))) * qInt
                      val xR = IntInf.toInt (Rational.num (#1 (#right face)))
                      val degF = xR - xL
                      val fArr = Array.array (degF + 1, #zero acRCur)
                      val () =
                        let
                          fun fill j =
                            if j > xR then ()
                            else
                              let val sj = Vector.sub (ramOp, j) in
                                if not (lserIsZero sj) andalso (#val0 sj - yL) = pInt * (j - xL) then
                                  Array.update (fArr, j - xL, Vector.sub (#coeffs sj, 0))
                                else ();
                                fill (j + 1)
                              end
                        in
                          fill xL
                        end
                      val facePoly = PolyCtx.normalize acRCur (Array.vector fArr)
                      val (acSplit, faceRoots) = AlgClosure.roots (acCur, facePoly)
                      val acSimp = AlgClosure.simplify acSplit
                      val acFSimp = makeAcFieldCtx acSimp
                      val acRSimp = #ring acFSimp
                      val nzRoots = List.filter (fn (c, _) => not (#isZero acRSimp c)) faceRoots
                      val expExponent = Rational.make (IntInf.fromInt (~pInt), IntInf.fromInt newRamif)
                      val ramifScalar = #fromInt acRSimp (IntInf.fromInt newRamif)

                      fun handleRoot ((cRoot, _), (acR0, sAcc)) =
                        let
                          val acFR0 = makeAcFieldCtx acR0
                          val acRR0 = #ring acFR0
                          val shifted = thetaOpShiftExp acRR0 (ramOp, cRoot, pInt, workPrec * qInt)
                          val cOverRamif = #divF acFR0 (cRoot, ramifScalar)
                          val nextPrefix = (cOverRamif, expExponent) :: expPrefix
                          val (acNext, subSols) =
                            decompose (acR0, shifted, newRamif, nextPrefix, SOME slopeZ, depth - 1)
                        in
                          (acNext, sAcc @ subSols)
                        end
                    in
                      List.foldl handleRoot (acSimp, solsAcc) nzRoots
                    end

                  val (acFinal, allSols) = List.foldl handleFace (ac1, regSols) posFaces
                in
                  (acFinal, allSols)
                end
            end

          val (acOut, solsOut) = decompose (ac0, initTheta, 1, [], NONE, 6)
        in
          MathError.Decided (acOut, solsOut)
        end
    end
end
