(* Assaf-Greenberg-Hein-Voight algebraic modular forms on definite orthogonal
   and unitary groups via LatticeExt genus certification and Kneser p-neighbor
   Hecke operators T_p and T_{p,k}, Petersson inner products, cuspidal
   subspaces, and eigenform decomposition.

   Implements: ALG_MF *)

structure AlgMF :> ALG_MF =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val r0 = Rational.zero
  val r1 = Rational.one

  type eigenform = {
    dimension : int,
    basis : RatMat.t,
    eigenvalue : IntInf.int -> Rational.t option,
    minPoly : IntInf.int -> RatPoly.t
  }

  (* ---- Common helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then i1
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in go (IntInf.* (base, base), k div 2, acc') end
      in
        go (b, e, i1)
      end

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m) in
      if IntInf.< (r, i0) then IntInf.+ (r, m) else r
    end

  fun invModPrime (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val a0 = modPos (a, p)
      fun egcd (r0, r1, s0, s1) =
        if r1 = i0 then (r0, s0)
        else
          let val q = IntInf.quot (r0, r1) in
            egcd (r1, IntInf.- (r0, IntInf.* (q, r1)), s1, IntInf.- (s0, IntInf.* (q, s1)))
          end
      val (g, s) = egcd (a0, p, i1, i0)
    in
      if g <> i1 then
        MathError.raiseError (MathError.DivByZero, "AlgMF.invModPrime", "non-invertible residue mod p")
      else modPos (s, p)
    end

  fun vecMatMulInt (v : IntInf.int vector, g : IntMat.t) : IntInf.int vector =
    let val n = IntMat.cols g in
      Vector.tabulate (n, fn j =>
        let
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (g, i, j))))
        in
          loop (0, i0)
        end)
    end

  fun dotInt (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
    let
      val n = Vector.length u
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      loop (0, i0)
    end

  fun evalQuadInt (g : IntMat.t, v : IntInf.int vector) : IntInf.int =
    dotInt (vecMatMulInt (v, g), v)

  fun stripZeroRowsInt (m : IntMat.t) : IntMat.t =
    let
      val rows = IntMat.toRows m
      val kept = List.filter (fn r => Vector.exists (fn x => x <> i0) r)
                   (Vector.foldr op:: [] rows)
    in
      IntMat.fromRows (Vector.fromList kept)
    end

  fun normalizeDetPos (pMat : RatMat.t) : RatMat.t =
    if Rational.< (RatMat.det pMat, r0) then
      let
        val rows = RatMat.toRows pMat
        val rows' = Vector.tabulate (Vector.length rows, fn i =>
          if i = 0 then Vector.map Rational.~ (Vector.sub (rows, 0))
          else Vector.sub (rows, i))
      in
        RatMat.fromRows rows'
      end
    else pMat

  (* ---- Harmonic polynomial module H_w(G) for orthogonal higher weights ---- *)

  (* Multi-indices alpha of length n with sum(alpha) = w *)
  fun enumMonomials (n : int, w : int) : int vector list =
    if n = 1 then [Vector.fromList [w]]
    else
      let
        fun loop (a, acc) =
          if a > w then List.rev acc
          else
            let
              val tails = enumMonomials (n - 1, w - a)
              val added = List.map (fn t =>
                Vector.tabulate (n, fn i => if i = 0 then a else Vector.sub (t, i - 1))) tails
            in
              loop (a + 1, List.revAppend (added, acc))
            end
      in
        loop (0, [])
      end

  fun findMonomial (mons : int vector vector, target : int vector) : int =
    let
      val m = Vector.length mons
      fun go i =
        if i >= m then ~1
        else if Vector.sub (mons, i) = target then i
        else go (i + 1)
    in
      go 0
    end

  (* Matrix of right-substitution P(x) |-> P(x * M) on Sym^w(Q^n) (column action on poly coords) *)
  fun symActionMatrix (n : int, w : int, mons : int vector vector, m : RatMat.t) : RatMat.t =
    let
      val dimS = Vector.length mons
      fun mulPoly (p1 : Rational.t vector, deg1 : int, p2 : Rational.t vector, deg2 : int,
                   m1 : int vector vector, m2 : int vector vector, mOut : int vector vector) : Rational.t vector =
        let
          val dOut = Vector.length mOut
          val arr = Array.array (dOut, r0)
          val n1 = Vector.length m1
          val n2 = Vector.length m2
          fun loop1 i =
            if i >= n1 then ()
            else
              let val c1 = Vector.sub (p1, i) in
                if Rational.isZero c1 then loop1 (i + 1)
                else
                  let
                    val a1 = Vector.sub (m1, i)
                    fun loop2 j =
                      if j >= n2 then ()
                      else
                        let val c2 = Vector.sub (p2, j) in
                          if Rational.isZero c2 then loop2 (j + 1)
                          else
                            let
                              val a2 = Vector.sub (m2, j)
                              val sumA = Vector.tabulate (n, fn k => Vector.sub (a1, k) + Vector.sub (a2, k))
                              val idx = findMonomial (mOut, sumA)
                            in
                              Array.update (arr, idx, Rational.+ (Array.sub (arr, idx), Rational.* (c1, c2)));
                              loop2 (j + 1)
                            end
                        end
                  in
                    loop2 0; loop1 (i + 1)
                  end
              end
          val () = loop1 0
          val _ = (deg1, deg2)
        in
          Array.vector arr
        end
      val monsByDeg = Vector.tabulate (w + 1, fn d => Vector.fromList (enumMonomials (n, d)))
      (* Linear form for variable j: (x * M)_j = sum_i x_i * M_{i, j} *)
      val linForms = Vector.tabulate (n, fn j =>
        let val m1 = Vector.sub (monsByDeg, 1) in
          Vector.tabulate (Vector.length m1, fn idx =>
            let
              val a = Vector.sub (m1, idx)
              fun findOne i = if Vector.sub (a, i) = 1 then i else findOne (i + 1)
            in
              RatMat.sub (m, findOne 0, j)
            end)
        end)
      fun evalMonomial (alpha : int vector) : Rational.t vector =
        let
          fun loopVar (j, curDeg, curPoly) =
            if j >= n then curPoly
            else
              let
                val ej = Vector.sub (alpha, j)
                val lf = Vector.sub (linForms, j)
                fun mulPow (0, d, p) = (d, p)
                  | mulPow (e, d, p) =
                      let
                        val nextD = d + 1
                        val p' = mulPoly (p, d, lf, 1,
                                          Vector.sub (monsByDeg, d),
                                          Vector.sub (monsByDeg, 1),
                                          Vector.sub (monsByDeg, nextD))
                      in
                        mulPow (e - 1, nextD, p')
                      end
                val (d', p') = mulPow (ej, curDeg, curPoly)
              in
                loopVar (j + 1, d', p')
              end
        in
          loopVar (0, 0, Vector.fromList [r1])
        end
      val cols = Vector.tabulate (dimS, fn j => evalMonomial (Vector.sub (mons, j)))
    in
      RatMat.transpose (RatMat.fromRows cols)
    end

  (* Harmonic subspace H_w(G) = ker(Delta_G) inside Sym^w(Q^n), returned as colBasis (dimS x dimH) *)
  fun harmonicColBasis (g : IntMat.t, w : int, mons : int vector vector) : RatMat.t =
    let
      val n = IntMat.rows g
      val dimS = Vector.length mons
    in
      if w <= 1 then RatMat.identity dimS
      else
        let
          val gInv =
            case RatMat.invOpt (RatMat.fromIntMat g) of
              SOME inv => inv
            | NONE => MathError.raiseError (MathError.Singular, "AlgMF.orthogonalSpace", "singular Gram matrix")
          val monsLow = Vector.fromList (enumMonomials (n, w - 2))
          val dimLow = Vector.length monsLow
          (* Laplacian Delta_G : Sym^w -> Sym^{w-2}, stored as dimS x dimLow so left kernel = H_w(G) *)
          val lapRows = Vector.tabulate (dimS, fn colIdx =>
            let
              val alpha = Vector.sub (mons, colIdx)
              val rowArr = Array.array (dimLow, r0)
              fun loopA a =
                if a >= n then ()
                else
                  let val aa = Vector.sub (alpha, a) in
                    if aa = 0 then loopA (a + 1)
                    else
                      let
                        fun loopB b =
                          if b >= n then ()
                          else
                            let
                              val ab = Vector.sub (alpha, b)
                              val coef =
                                if a = b then
                                  if aa >= 2 then Rational.fromInt (aa * (aa - 1)) else r0
                                else Rational.fromInt (aa * ab)
                            in
                              if not (Rational.isZero coef) then
                                let
                                  val target = Vector.tabulate (n, fn k =>
                                    Vector.sub (alpha, k) - (if k = a then 1 else 0) - (if k = b then 1 else 0))
                                  val rIdx = findMonomial (monsLow, target)
                                  val entry = Rational.* (RatMat.sub (gInv, a, b), coef)
                                in
                                  Array.update (rowArr, rIdx, Rational.+ (Array.sub (rowArr, rIdx), entry))
                                end
                              else ();
                              loopB (b + 1)
                            end
                      in
                        loopB 0; loopA (a + 1)
                      end
                  end
              val () = loopA 0
            in
              Array.vector rowArr
            end)
          val kRows = RatMat.ker (RatMat.fromRows lapRows)
        in
          RatMat.transpose kRows
        end
    end

  (* ---- Orthogonal representation ---- *)

  type ortho_rep = {
    lat : LatticeExt.t,
    gram : IntMat.t,
    minNorm : IntInf.int,
    kissing : IntInf.int,
    isom : Lattice.isom_data,
    autOrder : IntInf.int,
    autGens : IntMat.t list,
    offset : int,
    dimBlock : int,
    colBasis : RatMat.t option (* for weight > 0: dimSym x dimBlock *)
  }

  (* ---- Unitary lattice representation over O_K = Z[w], w^2 - t*w + n = 0 ---- *)

  type quad_k = {disc : IntInf.int, tr : IntInf.int, nrm : IntInf.int}
  type ok = IntInf.int * IntInf.int (* a + b*w *)

  fun okAdd ((a0, a1) : ok, (b0, b1) : ok) : ok = (IntInf.+ (a0, b0), IntInf.+ (a1, b1))
  fun okSub ((a0, a1) : ok, (b0, b1) : ok) : ok = (IntInf.- (a0, b0), IntInf.- (a1, b1))
  fun okNeg ((a0, a1) : ok) : ok = (IntInf.~ a0, IntInf.~ a1)
  fun okMul (qk : quad_k) ((a0, a1) : ok, (b0, b1) : ok) : ok =
    let val ab1 = IntInf.* (a1, b1) in
      (IntInf.- (IntInf.* (a0, b0), IntInf.* (#nrm qk, ab1)),
       IntInf.+ (IntInf.+ (IntInf.* (a0, b1), IntInf.* (a1, b0)), IntInf.* (#tr qk, ab1)))
    end
  fun okConj (qk : quad_k) ((a0, a1) : ok) : ok =
    (IntInf.+ (a0, IntInf.* (#tr qk, a1)), IntInf.~ a1)
  fun okTrace (qk : quad_k) ((a0, a1) : ok) : IntInf.int =
    IntInf.+ (IntInf.* (i2, a0), IntInf.* (#tr qk, a1))
  fun okModP ((a0, a1) : ok, p : IntInf.int) : ok = (modPos (a0, p), modPos (a1, p))

  fun okScaleRat (qk : quad_k) ((a0, a1) : ok, (b0, b1) : Rational.t * Rational.t) : Rational.t * Rational.t =
    let
      val rA0 = Rational.fromIntInf a0
      val rA1 = Rational.fromIntInf a1
      val ab1 = Rational.* (rA1, b1)
    in
      (Rational.- (Rational.* (rA0, b0), Rational.* (Rational.fromIntInf (#nrm qk), ab1)),
       Rational.+ (Rational.+ (Rational.* (rA0, b1), Rational.* (rA1, b0)),
                   Rational.* (Rational.fromIntInf (#tr qk), ab1)))
    end

  fun kMul (qk : quad_k) ((a0, a1) : Rational.t * Rational.t, (b0, b1) : Rational.t * Rational.t)
        : Rational.t * Rational.t =
    let val ab1 = Rational.* (a1, b1) in
      (Rational.- (Rational.* (a0, b0), Rational.* (Rational.fromIntInf (#nrm qk), ab1)),
       Rational.+ (Rational.+ (Rational.* (a0, b1), Rational.* (a1, b0)),
                   Rational.* (Rational.fromIntInf (#tr qk), ab1)))
    end

  fun kAdd ((a0, a1) : Rational.t * Rational.t, (b0, b1) : Rational.t * Rational.t) : Rational.t * Rational.t =
    (Rational.+ (a0, b0), Rational.+ (a1, b1))

  fun kConj (qk : quad_k) ((a0, a1) : Rational.t * Rational.t) : Rational.t * Rational.t =
    (Rational.+ (a0, Rational.* (Rational.fromIntInf (#tr qk), a1)), Rational.~ a1)

  fun hermToTraceGram (qk : quad_k, h : ok vector vector) : IntMat.t =
    let
      val r = Vector.length h
      val n = 2 * r
      val wElt : ok = (i0, i1)
      fun entry (row, col) =
        let
          val i = row div 2
          val wi = row mod 2
          val j = col div 2
          val wj = col mod 2
          val hij = Vector.sub (Vector.sub (h, i), j)
          val t1 = if wi = 1 then okMul qk (wElt, hij) else hij
          val t2 = if wj = 1 then okMul qk (t1, okConj qk wElt) else t1
        in
          okTrace qk t2
        end
    in
      IntMat.tabulate (n, n, entry)
    end

  fun evalHermPair (qk : quad_k, h : ok vector vector, u : ok vector, v : ok vector) : ok =
    let
      val r = Vector.length h
      fun loopI (i, acc) =
        if i >= r then acc
        else
          let
            val ui = Vector.sub (u, i)
            fun loopJ (j, a2) =
              if j >= r then a2
              else
                let
                  val vj = Vector.sub (v, j)
                  val hij = Vector.sub (Vector.sub (h, i), j)
                  val term = okMul qk (ui, okMul qk (hij, okConj qk vj))
                in
                  loopJ (j + 1, okAdd (a2, term))
                end
          in
            loopI (i + 1, loopJ (0, acc))
          end
    in
      loopI (0, (i0, i0))
    end

  fun zVecToOkVec (r : int, v : IntInf.int vector) : ok vector =
    Vector.tabulate (r, fn i => (Vector.sub (v, 2 * i), Vector.sub (v, 2 * i + 1)))

  (* Exact unitary automorphism count and isometry test via short vectors of trace Gram matrix *)
  fun unitaryIsomSearch (qk : quad_k, hTarget : ok vector vector,
                         hCand : ok vector vector, gCand : IntMat.t,
                         stopAtFirst : bool) : int =
    let
      val r = Vector.length hTarget
      val maxDiag = List.foldl (fn (i, mx) =>
        let val d = #1 (Vector.sub (Vector.sub (hTarget, i), i)) in
          if IntInf.> (d, mx) then d else mx
        end) i0 (List.tabulate (r, fn i => i))
      val bound = IntInf.* (i2, maxDiag)
      val {vectors, ...} = Lattice.qfMinim {gram = gCand, boundOpt = SOME bound, maxVecsOpt = NONE}
      val allOkVecs = List.concat (List.map (fn v =>
        let
          val ov = zVecToOkVec (r, v)
          val negOv = Vector.map okNeg ov
        in
          [ov, negOv]
        end) vectors)
      val candsBySlot = Vector.tabulate (r, fn i =>
        let val targetNorm = Vector.sub (Vector.sub (hTarget, i), i) in
          List.filter (fn ov => evalHermPair (qk, hCand, ov, ov) = targetNorm) allOkVecs
        end)
      fun backtrack (slot : int, chosen : ok vector list, count : int) : int =
        if stopAtFirst andalso count > 0 then count
        else if slot >= r then count + 1
        else
          let
            fun tryList ([], acc) = acc
              | tryList (v :: vs, acc) =
                  if stopAtFirst andalso acc > 0 then acc
                  else
                    let
                      fun checkPrev (j, []) = true
                        | checkPrev (j, prevV :: rest) =
                            evalHermPair (qk, hCand, v, prevV) = Vector.sub (Vector.sub (hTarget, slot), j)
                            andalso checkPrev (j - 1, rest)
                    in
                      if checkPrev (slot - 1, chosen) then
                        tryList (vs, backtrack (slot + 1, v :: chosen, acc))
                      else tryList (vs, acc)
                    end
          in
            tryList (Vector.sub (candsBySlot, slot), count)
          end
    in
      backtrack (0, [], 0)
    end

  fun unitaryAutoOrder (qk : quad_k, h : ok vector vector, g : IntMat.t) : IntInf.int =
    IntInf.fromInt (unitaryIsomSearch (qk, h, h, g, false))

  fun unitaryAreIsometric (qk : quad_k, h1 : ok vector vector, h2 : ok vector vector, g2 : IntMat.t) : bool =
    unitaryIsomSearch (qk, h1, h2, g2, true) > 0

  (* Reduce Hermitian O_K-Gram matrix by unimodular O_K size reduction to keep entries small *)
  fun reduceHermitianGram (qk : quad_k, h : ok vector vector) : ok vector vector =
    let
      val r = Vector.length h
      fun floorDiv (a, b) =
        let val q = IntInf.quot (a, b) val rem = IntInf.rem (a, b) in
          if rem <> i0 andalso (IntInf.< (a, i0) <> IntInf.< (b, i0)) then IntInf.- (q, i1) else q
        end
      fun roundDiv (a, b) = floorDiv (IntInf.+ (IntInf.* (i2, a), b), IntInf.* (i2, b))
      fun nearestOk (x : ok, d : IntInf.int) : ok =
        (* Nearest O_K integer to x / d (d > 0 integer) *)
        let
          val q0 = roundDiv (#1 x, d)
          val q1 = roundDiv (#2 x, d)
          fun normDiff (d0, d1) =
            let
              val c0 = IntInf.+ (q0, IntInf.fromInt d0)
              val c1 = IntInf.+ (q1, IntInf.fromInt d1)
              val r0' = IntInf.- (#1 x, IntInf.* (c0, d))
              val r1' = IntInf.- (#2 x, IntInf.* (c1, d))
            in
              ((c0, c1), IntInf.+ (IntInf.+ (IntInf.* (r0', r0'), IntInf.* (#tr qk, IntInf.* (r0', r1'))),
                                   IntInf.* (#nrm qk, IntInf.* (r1', r1'))))
            end
          val offsets = [(0,0),(1,0),(~1,0),(0,1),(0,~1),(1,1),(1,~1),(~1,1),(~1,~1)]
          val (best, _) = List.foldl (fn (off, cur as (_, bn)) =>
            let val cand as (_, cn) = normDiff off in
              if IntInf.< (cn, bn) then cand else cur
            end) (normDiff (0, 0)) (tl offsets)
        in
          best
        end
      (* Build basis of O_K^r and do greedy pair reduction + sorting *)
      fun applyBasis (bas : ok vector vector) : ok vector vector =
        Vector.tabulate (r, fn i =>
          Vector.tabulate (r, fn j => evalHermPair (qk, h, Vector.sub (bas, i), Vector.sub (bas, j))))
      val idBas = Vector.tabulate (r, fn i =>
        Vector.tabulate (r, fn j => if i = j then (i1, i0) else (i0, i0)))
      fun step (bas : ok vector vector, iter : int) : ok vector vector =
        if iter >= 12 then bas
        else
          let
            val curH = applyBasis bas
            (* Size-reduce row i against row j (i <> j) *)
            fun reduceRows (i, bCur, changed) =
              if i >= r then (bCur, changed)
              else
                let
                  fun inner (j, b0, ch) =
                    if j >= r then (b0, ch)
                    else if i = j then inner (j + 1, b0, ch)
                    else
                      let
                        val vi = Vector.sub (b0, i)
                        val vj = Vector.sub (b0, j)
                        val djj = #1 (evalHermPair (qk, h, vj, vj))
                        val hij = evalHermPair (qk, h, vi, vj)
                        val q = nearestOk (hij, djj)
                      in
                        if q = (i0, i0) then inner (j + 1, b0, ch)
                        else
                          let
                            val vi' = Vector.tabulate (r, fn k =>
                              okSub (Vector.sub (vi, k), okMul qk (q, Vector.sub (vj, k))))
                          in
                            if IntInf.< (#1 (evalHermPair (qk, h, vi', vi')),
                                         #1 (evalHermPair (qk, h, vi, vi))) then
                              let
                                val b1 = Vector.tabulate (r, fn k => if k = i then vi' else Vector.sub (b0, k))
                              in
                                inner (j + 1, b1, true)
                              end
                            else inner (j + 1, b0, ch)
                          end
                      end
                  val (b1, ch1) = inner (0, bCur, changed)
                in
                  reduceRows (i + 1, b1, ch1)
                end
            val (bNext, ch) = reduceRows (0, bas, false)
            val _ = curH
          in
            if ch then step (bNext, iter + 1) else bNext
          end
    in
      applyBasis (step (idBas, 0))
    end

  type unit_rep = {
    hGram : ok vector vector,
    zGram : IntMat.t,
    autOrder : IntInf.int,
    minNorm : IntInf.int,
    kissing : IntInf.int
  }

  (* ---- Space datatype ---- *)

  datatype space_impl =
      OrthoSpace of {
        rank : int,
        baseGram : IntMat.t,
        baseDet : IntInf.int,
        isEven : bool,
        wt : int,
        charOpt : (IntMat.t -> Rational.t) option,
        monsOpt : int vector vector option,
        reps : ortho_rep vector,
        massVal : Rational.t,
        weights : Rational.t vector,
        totalDim : int,
        eisenBasis : RatMat.t,
        cuspBasis : RatMat.t,
        budget : MathBudget.t
      }
    | UnitSpace of {
        rank : int,
        qk : quad_k,
        baseDet : IntInf.int,
        reps : unit_rep vector,
        massVal : Rational.t,
        weights : Rational.t vector,
        eisenBasis : RatMat.t,
        cuspBasis : RatMat.t,
        budget : MathBudget.t
      }

  type t = space_impl

  (* ---- Build orthogonal space from representatives ---- *)

  fun buildOrthoFromReps (baseLat : LatticeExt.t, wt : int,
                          charOpt : (IntMat.t -> Rational.t) option,
                          massVal : Rational.t, budget : MathBudget.t,
                          lats : LatticeExt.t list) : t =
    let
      val n = LatticeExt.rank baseLat
      val baseG = LatticeExt.intGramMatrix baseLat
      val baseDet = IntMat.det baseG
      val evenFlag = LatticeExt.isEven baseLat
      val monsOpt = if wt = 0 then NONE else SOME (Vector.fromList (enumMonomials (n, wt)))
      fun buildOne (l : LatticeExt.t, off : int) : ortho_rep * int =
        let
          val lRed = LatticeExt.lllReduce l
          val g = LatticeExt.intGramMatrix lRed
          val mr = Lattice.qfMinim {gram = g, boundOpt = NONE, maxVecsOpt = SOME 0}
          val minN = Rational.num (#maxNorm mr)
          val kiss = #count mr
          val isom = Lattice.qfIsomInit (g, NONE)
          val {order = autOrd, generators = autGens} = Lattice.qfAuto (g, [])
        in
          if wt = 0 then
            let
              val survives =
                case charOpt of
                  NONE => true
                | SOME chi => List.all (fn u => chi u = r1) autGens
              val dBlk = if survives then 1 else 0
            in
              ({lat = lRed, gram = g, minNorm = minN, kissing = kiss, isom = isom,
                autOrder = autOrd, autGens = autGens, offset = off, dimBlock = dBlk, colBasis = NONE},
               off + dBlk)
            end
          else
            let
              val mons = valOf monsOpt
              val dimS = Vector.length mons
              val hCol = harmonicColBasis (g, wt, mons) (* dimS x dimH *)
              val dimH = RatMat.cols hCol
              val colB =
                if dimH = 0 then hCol
                else
                  let
                    val idH = RatMat.identity dimH
                    val hColT = RatMat.transpose hCol
                    val eqCols = List.concat (List.map (fn u =>
                      let
                        val chiU = case charOpt of NONE => r1 | SOME chi => chi u
                        val actS = symActionMatrix (n, wt, mons, RatMat.fromIntMat u)
                        val actScaled = RatMat.scale (chiU, actS)
                        (* Restrict actScaled to hCol: hCol * A_H = actScaled * hCol *)
                        val rhs = RatMat.mul (actScaled, hCol)
                        val actH =
                          case RatMat.inverseImage (hColT, RatMat.transpose rhs) of
                            SOME aT => RatMat.transpose aT
                          | NONE => MathError.raiseError (MathError.Domain, "AlgMF.orthogonalSpace",
                                      "automorphism failed to preserve harmonic subspace")
                        val diffT = RatMat.transpose (RatMat.subMat (actH, idH))
                      in
                        Vector.foldr op:: [] (RatMat.toRows diffT)
                      end) autGens)
                  in
                    if List.null eqCols then hCol
                    else
                      let
                        val kerRows = RatMat.ker (RatMat.transpose (RatMat.fromRows (Vector.fromList eqCols)))
                      in
                        if RatMat.rows kerRows = 0 then
                          RatMat.fromRows (Vector.tabulate (dimS, fn _ => Vector.fromList []))
                        else RatMat.mul (hCol, RatMat.transpose kerRows)
                      end
                  end
              val dBlk = RatMat.cols colB
            in
              ({lat = lRed, gram = g, minNorm = minN, kissing = kiss, isom = isom,
                autOrder = autOrd, autGens = autGens, offset = off, dimBlock = dBlk, colBasis = SOME colB},
               off + dBlk)
            end
        end
      fun foldReps ([], off, acc) = (Vector.fromList (List.rev acc), off)
        | foldReps (l :: ls, off, acc) =
            let val (rep, off') = buildOne (l, off) in
              foldReps (ls, off', rep :: acc)
            end
      val (reps, totalDim) = foldReps (lats, 0, [])
      val weights = Vector.fromList (List.concat (Vector.foldr (fn (rep, acc) =>
        let val w = Rational.make (i1, #autOrder rep) in
          List.tabulate (#dimBlock rep, fn _ => w) :: acc
        end) [] reps))
      val (eisenBasis, cuspBasis) =
        if wt = 0 andalso not (Option.isSome charOpt) andalso totalDim > 0 then
          let
            val eMat = RatMat.fromRows (Vector.fromList [Vector.tabulate (totalDim, fn _ => r1)])
            val wCol = RatMat.fromRows (Vector.tabulate (totalDim, fn i =>
              Vector.fromList [Vector.sub (weights, i)]))
            val cMat = RatMat.ker wCol
          in
            (eMat, cMat)
          end
        else
          (RatMat.fromRows (Vector.fromList []), RatMat.identity totalDim)
    in
      OrthoSpace {
        rank = n, baseGram = baseG, baseDet = baseDet, isEven = evenFlag,
        wt = wt, charOpt = charOpt, monsOpt = monsOpt, reps = reps,
        massVal = massVal, weights = weights, totalDim = totalDim,
        eisenBasis = eisenBasis, cuspBasis = cuspBasis, budget = budget
      }
    end

  fun orthogonalSpace {gram, weight, character, budget} : (t, t) MathError.decision =
    let
      val () =
        if weight < 0 then
          MathError.raiseError (MathError.Domain, "AlgMF.orthogonalSpace", "weight must be >= 0")
        else ()
      val lat0 = LatticeExt.fromGram gram
      val massVal = LatticeExt.mass lat0
      val opts : LatticeExt.genus_opts = {
        maxReps = Int.min (#maxMatrixDim budget, 256),
        maxSteps = #maxIters budget,
        maxPrime = IntInf.fromInt 31
      }
    in
      case LatticeExt.genusRepresentatives opts lat0 of
        MathError.Decided reps =>
          MathError.Decided (buildOrthoFromReps (lat0, weight, character, massVal, budget, reps))
      | MathError.Undetermined {reason, partial} =>
          let
            val spPart = buildOrthoFromReps (lat0, weight, character, massVal, budget, partial)
          in
            MathError.Undetermined {reason = reason, partial = spPart}
          end
    end

  (* ---- Unitary p-neighbors (inert prime p: exact O_K-free basis) ---- *)

  (* Residue field F_{p^2} = F_p[w]/(w^2 - t*w + n) arithmetic for inert prime p *)
  fun fp2Inv (qk : quad_k, p : IntInf.int) ((a, b) : ok) : ok =
    let
      val nrm = modPos (IntInf.+ (IntInf.+ (IntInf.* (a, a), IntInf.* (#tr qk, IntInf.* (a, b))),
                                  IntInf.* (#nrm qk, IntInf.* (b, b))), p)
      val invN = invModPrime (nrm, p)
      val (c0, c1) = okConj qk (a, b)
    in
      (modPos (IntInf.* (c0, invN), p), modPos (IntInf.* (c1, invN), p))
    end

  fun unitaryInertNeighbors (qk : quad_k, h : ok vector vector, p : IntInf.int,
                             maxCount : int) : ok vector vector list =
    let
      val r = Vector.length h
      val pInt = IntInf.toInt p
      val fp2Elems = List.concat (List.tabulate (pInt, fn a =>
        List.tabulate (pInt, fn b => (IntInf.fromInt a, IntInf.fromInt b))))
      val p2 = IntInf.* (p, p)
      (* Trace-zero elements of F_{p^2}: tr(t) = 2*t0 + tr*t1 == 0 (mod p) *)
      val traceZeroElems = List.filter (fn t => modPos (okTrace qk t, p) = i0) fp2Elems
      fun buildForLine (v : ok vector) : ok vector vector list =
        let
          (* Find pivot k with H(v, e_k) <> 0 (mod p) *)
          val hve = Vector.tabulate (r, fn j =>
            let
              fun loop (i, acc) =
                if i >= r then acc
                else loop (i + 1, okAdd (acc, okMul qk (Vector.sub (v, i), Vector.sub (Vector.sub (h, i), j))))
            in
              loop (0, (i0, i0))
            end)
          fun findK j =
            if j >= r then ~1
            else if okModP (Vector.sub (hve, j), p) <> (i0, i0) then j
            else findK (j + 1)
          val k = findK 0
        in
          if k < 0 then []
          else
            let
              (* Find i0 <> k with v_{i0} <> 0 (mod p); prefer one already equal to 1,
                 otherwise rescale v in P^{r-1}(F_{p^2}) so v_{i0} = (1, 0) (exact global unit!),
                 guaranteeing basis-change det = p * (1/p) * 1 = 1! *)
              fun findUnitI0 i =
                if i >= r then ~1
                else if i <> k andalso Vector.sub (v, i) = (i1, i0) then i
                else findUnitI0 (i + 1)
              fun findAnyI0 i =
                if i >= r then ~1
                else if i <> k andalso okModP (Vector.sub (v, i), p) <> (i0, i0) then i
                else findAnyI0 (i + 1)
              val i0Idx =
                let val u = findUnitI0 0 in
                  if u >= 0 then u else findAnyI0 0
                end
            in
              if i0Idx < 0 then []
              else
                let
                  val vNorm =
                    if Vector.sub (v, i0Idx) = (i1, i0) then v
                    else
                      let val invVi0 = fp2Inv (qk, p) (okModP (Vector.sub (v, i0Idx), p)) in
                        Vector.tabulate (r, fn i =>
                          if i = i0Idx then (i1, i0)
                          else okModP (okMul qk (invVi0, Vector.sub (v, i)), p))
                      end
                  val hveN = Vector.tabulate (r, fn j =>
                    let
                      fun loop (i, acc) =
                        if i >= r then acc
                        else loop (i + 1, okAdd (acc, okMul qk (Vector.sub (vNorm, i), Vector.sub (Vector.sub (h, i), j))))
                    in
                      loop (0, (i0, i0))
                    end)
                  val hkN = Vector.sub (hveN, k)
                  val qvN = #1 (evalHermPair (qk, h, vNorm, vNorm))
                  val targetN = modPos (IntInf.~ (IntInf.quot (qvN, p)), p)
                  val conjHkN = okConj qk (okModP (hkN, p))
                  val t0N =
                    case List.find (fn t => modPos (okTrace qk (okMul qk (t, conjHkN)), p) = targetN) fp2Elems of
                      SOME t => t
                    | NONE => MathError.raiseError (MathError.Singular, "AlgMF.unitaryNeighbors",
                                "failed to lift normalized isotropic vector mod p^2")
                  val conjHkNInv = fp2Inv (qk, p) conjHkN
                  val liftsN = List.map (fn z =>
                    okModP (okAdd (t0N, okMul qk (z, conjHkNInv)), p)) traceZeroElems
                in
                  List.map (fn t =>
                    let
                      val vTilde = Vector.tabulate (r, fn i =>
                        if i = k then okAdd (Vector.sub (vNorm, i), okMul qk ((p, i0), t))
                        else Vector.sub (vNorm, i))
                    (* Explicit O_K-basis of M = L_v + O_K * (vTilde / p) in Q(w)^r coordinates:
                       f_k = p * e_k
                       f_{i0} = (1/p) * vTilde
                       f_i = e_i - (H(e_i, vTilde) * conj(H(e_k, vTilde))^-1 mod p) * e_k for i <> k, i0 *)
                    val hvTilde = Vector.tabulate (r, fn j =>
                      let
                        fun loop (i, acc) =
                          if i >= r then acc
                          else loop (i + 1, okAdd (acc, okMul qk (Vector.sub (vTilde, i),
                                                                  Vector.sub (Vector.sub (h, i), j))))
                      in
                        loop (0, (i0, i0))
                      end)
                    val hkTInv = fp2Inv (qk, p) (okModP (okConj qk (Vector.sub (hvTilde, k)), p))
                    val invP = Rational.make (i1, p)
                    val basisRat : (Rational.t * Rational.t) vector vector =
                      Vector.tabulate (r, fn i =>
                        if i = k then
                          Vector.tabulate (r, fn j =>
                            if j = k then (Rational.fromIntInf p, r0) else (r0, r0))
                        else if i = i0Idx then
                          Vector.tabulate (r, fn j =>
                            let val (a, b) = Vector.sub (vTilde, j) in
                              (Rational.* (invP, Rational.fromIntInf a),
                               Rational.* (invP, Rational.fromIntInf b))
                            end)
                        else
                          let
                            val heiv = okConj qk (Vector.sub (hvTilde, i))
                            val coeff = okModP (okMul qk (heiv, hkTInv), p)
                            val negC = okNeg coeff
                          in
                            Vector.tabulate (r, fn j =>
                              if j = i then (r1, r0)
                              else if j = k then (Rational.fromIntInf (#1 negC), Rational.fromIntInf (#2 negC))
                              else (r0, r0))
                          end)
                    (* Compute exact new Hermitian Gram matrix H_M(f_a, f_b) *)
                    fun evalRatPair (u : (Rational.t * Rational.t) vector, wv : (Rational.t * Rational.t) vector) : ok =
                      let
                        fun loopA (a, acc) =
                          if a >= r then acc
                          else
                            let
                              val ua = Vector.sub (u, a)
                              fun loopB (b, a2) =
                                if b >= r then a2
                                else
                                  let
                                    val wb = Vector.sub (wv, b)
                                    val hab = Vector.sub (Vector.sub (h, a), b)
                                    val hRat = (Rational.fromIntInf (#1 hab), Rational.fromIntInf (#2 hab))
                                    val term = kMul qk (ua, kMul qk (hRat, kConj qk wb))
                                  in
                                    loopB (b + 1, kAdd (a2, term))
                                  end
                            in
                              loopA (a + 1, loopB (0, acc))
                            end
                        val (x0, x1) = loopA (0, (r0, r0))
                      in
                        if Rational.den x0 <> i1 orelse Rational.den x1 <> i1 then
                          MathError.raiseError (MathError.Domain, "AlgMF.unitaryNeighbors",
                            "constructed unitary neighbor is not integral")
                        else (Rational.num x0, Rational.num x1)
                      end
                    val hNew = Vector.tabulate (r, fn a =>
                      Vector.tabulate (r, fn b => evalRatPair (Vector.sub (basisRat, a), Vector.sub (basisRat, b))))
                    val _ = p2
                  in
                    reduceHermitianGram (qk, hNew)
                  end) liftsN
                end
            end
        end
      (* Enumerate P^{r-1}(F_{p^2}) *)
      fun enumLead (lead, count, acc) =
        if lead >= r orelse count >= maxCount then List.rev acc
        else
          let
            val tailLen = r - lead - 1
            fun recTail (pos, tailAcc, cnt, aCur) =
              if cnt >= maxCount then (cnt, aCur)
              else if pos = tailLen then
                let
                  val v = Vector.tabulate (r, fn i =>
                    if i < lead then (i0, i0)
                    else if i = lead then (i1, i0)
                    else List.nth (tailAcc, i - lead - 1))
                  val qv = #1 (evalHermPair (qk, h, v, v))
                in
                  if modPos (qv, p) = i0 then
                    let val nbrs = buildForLine v in
                      (cnt + 1, List.revAppend (nbrs, aCur))
                    end
                  else (cnt + 1, aCur)
                end
              else
                List.foldl (fn (e, (c0, a0)) =>
                  if c0 >= maxCount then (c0, a0)
                  else recTail (pos + 1, tailAcc @ [e], c0, a0)) (cnt, aCur) fp2Elems
            val (cnt', acc') = recTail (0, [], count, acc)
          in
            enumLead (lead + 1, cnt', acc')
          end
    in
      enumLead (0, 0, [])
    end

  fun unitarySpace {hermitianGram, disc, budget} : (t, t) MathError.decision =
    let
      val () =
        if IntInf.>= (disc, i0) orelse QuadField.disc (Rational.fromIntInf disc) <> disc then
          MathError.raiseError (MathError.Domain, "AlgMF.unitarySpace",
            "disc must be a negative fundamental discriminant")
        else ()
      val r = Vector.length hermitianGram
      val () =
        if r < 1 orelse Vector.exists (fn row => Vector.length row <> r) hermitianGram then
          MathError.raiseError (MathError.DimensionMismatch, "AlgMF.unitarySpace",
            "hermitianGram must be a nonempty square matrix")
        else ()
      val tr = if IntInf.rem (IntInf.abs disc, i2) = i1 then i1 else i0
      val nrm = IntInf.quot (IntInf.- (tr, disc), i4)
      val qk : quad_k = {disc = disc, tr = tr, nrm = nrm}
      (* Validate integral Hermitian entries *)
      val h0 : ok vector vector = Vector.tabulate (r, fn i =>
        Vector.tabulate (r, fn j =>
          let
            val (a, b) = Vector.sub (Vector.sub (hermitianGram, i), j)
            val (c, d) = Vector.sub (Vector.sub (hermitianGram, j), i)
            val (cj0, cj1) = kConj qk (a, b)
          in
            if c <> cj0 orelse d <> cj1 then
              MathError.raiseError (MathError.Domain, "AlgMF.unitarySpace",
                "matrix is not Hermitian")
            else if Rational.den a <> i1 orelse Rational.den b <> i1 then
              MathError.raiseError (MathError.Domain, "AlgMF.unitarySpace",
                "hermitianGram entries must be O_K-integral")
            else (Rational.num a, Rational.num b)
          end))
      val hRed0 = reduceHermitianGram (qk, h0)
      val gZ0 = hermToTraceGram (qk, hRed0)
      (* Verify positive definiteness via LatticeExt.fromGram *)
      val _ = LatticeExt.fromGram gZ0
      val baseDet = IntMat.det gZ0
      fun makeUnitRep (hM : ok vector vector) : unit_rep =
        let
          val gZ = hermToTraceGram (qk, hM)
          val mr = Lattice.qfMinim {gram = gZ, boundOpt = NONE, maxVecsOpt = SOME 0}
          val aut = unitaryAutoOrder (qk, hM, gZ)
        in
          {hGram = hM, zGram = gZ, autOrder = aut,
           minNorm = Rational.num (#maxNorm mr), kissing = #count mr}
        end
      val rep0 = makeUnitRep hRed0
      fun finish (repList : unit_rep list) : t =
        let
          val reps = Vector.fromList repList
          val hSize = Vector.length reps
          val weights = Vector.map (fn rp => Rational.make (i1, #autOrder rp)) reps
          val massVal = Vector.foldl Rational.+ r0 weights
          val eMat = RatMat.fromRows (Vector.fromList [Vector.tabulate (hSize, fn _ => r1)])
          val wCol = RatMat.fromRows (Vector.tabulate (hSize, fn i => Vector.fromList [Vector.sub (weights, i)]))
          val cMat = RatMat.ker wCol
        in
          UnitSpace {
            rank = r, qk = qk, baseDet = baseDet, reps = reps,
            massVal = massVal, weights = weights,
            eisenBasis = eMat, cuspBasis = cMat, budget = budget
          }
        end
    in
      if r = 1 then MathError.Decided (finish [rep0])
      else
        let
          val maxReps = Int.min (#maxMatrixDim budget, 64)
          val maxSteps = #maxIters budget
          (* Pick smallest odd inert prime not dividing disc * baseDet *)
          fun nextInertPrime (p : IntInf.int) : IntInf.int =
            let val p' = Prime.nextPrime p in
              if p' = i2 orelse IntInf.rem (baseDet, p') = i0 orelse IntInf.rem (disc, p') = i0
                 orelse ArithFn.kronecker (disc, p') <> ~1 then
                nextInertPrime (IntInf.+ (p', i1))
              else p'
            end
          val p0 = nextInertPrime i3
          fun isKnown (reps : unit_rep list, candH : ok vector vector, candG : IntMat.t,
                       mn : IntInf.int, ks : IntInf.int) : bool =
            List.exists (fn rp =>
              #minNorm rp = mn andalso #kissing rp = ks andalso
              unitaryAreIsometric (qk, #hGram rp, candH, candG)) reps
          fun bfs (queue : unit_rep list, found : unit_rep list, steps : int)
                : (unit_rep list, unit_rep list) MathError.decision =
            case queue of
              [] => MathError.Decided (List.rev found)
            | cur :: restQ =>
                if steps >= maxSteps orelse List.length found >= maxReps then
                  MathError.Undetermined {reason = "unitary genus exploration reached budget", partial = List.rev found}
                else
                  let
                    val nbrs = unitaryInertNeighbors (qk, #hGram cur, p0, maxSteps - steps)
                    fun stepN ([], qAcc, fAcc, st) = (qAcc, fAcc, st, false)
                      | stepN (nbH :: nbs, qAcc, fAcc, st) =
                          if st >= maxSteps orelse List.length fAcc >= maxReps then
                            (qAcc, fAcc, st, true)
                          else
                            let
                              val nbG = hermToTraceGram (qk, nbH)
                              val mr = Lattice.qfMinim {gram = nbG, boundOpt = NONE, maxVecsOpt = SOME 0}
                              val mn = Rational.num (#maxNorm mr)
                              val ks = #count mr
                            in
                              if isKnown (fAcc, nbH, nbG, mn, ks) then
                                stepN (nbs, qAcc, fAcc, st + 1)
                              else
                                let
                                  val rp = {hGram = nbH, zGram = nbG,
                                            autOrder = unitaryAutoOrder (qk, nbH, nbG),
                                            minNorm = mn, kissing = ks}
                                in
                                  stepN (nbs, qAcc @ [rp], rp :: fAcc, st + 1)
                                end
                            end
                    val (q', f', st', hitCap) = stepN (nbrs, restQ, found, steps)
                  in
                    if hitCap then
                      MathError.Undetermined {reason = "unitary genus exploration reached budget", partial = List.rev f'}
                    else bfs (q', f', st')
                  end
        in
          case bfs ([rep0], [rep0], 0) of
            MathError.Decided reps => MathError.Decided (finish reps)
          | MathError.Undetermined {reason, partial} =>
              MathError.Undetermined {reason = reason, partial = finish partial}
        end
    end

  (* ---- Accessors ---- *)

  fun dimension (OrthoSpace s) = #totalDim s
    | dimension (UnitSpace s) = Vector.length (#reps s)

  fun genusSize (OrthoSpace s) = Vector.length (#reps s)
    | genusSize (UnitSpace s) = Vector.length (#reps s)

  fun genusRepresentatives (OrthoSpace s) =
        Vector.foldr (fn (r, acc) => #gram r :: acc) [] (#reps s)
    | genusRepresentatives (UnitSpace s) =
        Vector.foldr (fn (r, acc) => #zGram r :: acc) [] (#reps s)

  fun automorphismOrders (OrthoSpace s) = Vector.map #autOrder (#reps s)
    | automorphismOrders (UnitSpace s) = Vector.map #autOrder (#reps s)

  fun mass (OrthoSpace s) = #massVal s
    | mass (UnitSpace s) = #massVal s

  fun peterssonWeights (OrthoSpace s) = #weights s
    | peterssonWeights (UnitSpace s) = #weights s

  fun eisensteinSubspace (OrthoSpace s) = #eisenBasis s
    | eisensteinSubspace (UnitSpace s) = #eisenBasis s

  fun cuspidalSubspace (OrthoSpace s) = #cuspBasis s
    | cuspidalSubspace (UnitSpace s) = #cuspBasis s

  fun isSelfAdjoint (sp : t, opMat : RatMat.t) : bool =
    let
      val d = dimension sp
      val () =
        if RatMat.rows opMat <> d orelse RatMat.cols opMat <> d then
          MathError.raiseError (MathError.DimensionMismatch, "AlgMF.isSelfAdjoint",
            "operator dimensions must match space dimension")
        else ()
      val ws = peterssonWeights sp
      fun checkI i =
        if i >= d then true
        else
          let
            val wi = Vector.sub (ws, i)
            fun checkJ j =
              if j >= d then true
              else
                let
                  val wj = Vector.sub (ws, j)
                  val lhs = Rational.* (wi, RatMat.sub (opMat, i, j))
                  val rhs = Rational.* (RatMat.sub (opMat, j, i), wj)
                in
                  lhs = rhs andalso checkJ (j + 1)
                end
          in
            checkJ (i + 1) andalso checkI (i + 1)
          end
    in
      checkI 0
    end

  (* ---- Orthogonal Kneser p-neighbor construction (k = 1 and general k >= 1) ---- *)

  fun buildOrthoK1Neighbor (g : IntMat.t, p : IntInf.int, v : IntInf.int vector)
        : IntMat.t * RatMat.t =
    let
      val n = IntMat.rows g
      val rVec = vecMatMulInt (v, g)
      fun findNz k =
        if k >= n then
          MathError.raiseError (MathError.Singular, "AlgMF.heckeOperator", "degenerate isotropic vector mod p")
        else if IntInf.rem (Vector.sub (rVec, k), p) <> i0 then k
        else findNz (k + 1)
      val k = findNz 0
      val rk = Vector.sub (rVec, k)
      val qv = evalQuadInt (g, v)
      val vTilde =
        if p = i2 then
          let
            val halfQ = IntInf.quot (qv, i2)
            val t = modPos (IntInf.quot (halfQ, i2), i2)
          in
            Vector.tabulate (n, fn i =>
              if i = k then IntInf.+ (Vector.sub (v, i), IntInf.* (i2, t))
              else Vector.sub (v, i))
          end
        else
          let
            val qDivP = IntInf.quot (qv, p)
            val inv2rk = invModPrime (IntInf.* (i2, rk), p)
            val t = modPos (IntInf.* (IntInf.~ qDivP, inv2rk), p)
          in
            Vector.tabulate (n, fn i =>
              if i = k then IntInf.+ (Vector.sub (v, i), IntInf.* (p, t))
              else Vector.sub (v, i))
          end
      val r2 = vecMatMulInt (vTilde, g)
      val invRk = invModPrime (Vector.sub (r2, k), p)
      val pSq = IntInf.* (p, p)
      val rows = Vector.tabulate (n + 1, fn i =>
        if i < n then
          if i = k then
            Vector.tabulate (n, fn j => if j = k then pSq else i0)
          else
            let
              val coeff = modPos (IntInf.* (Vector.sub (r2, i), invRk), p)
              val negPcoeff = IntInf.~ (IntInf.* (p, coeff))
            in
              Vector.tabulate (n, fn j =>
                if j = i then p else if j = k then negPcoeff else i0)
            end
        else vTilde)
      val h = stripZeroRowsInt (IntMat.hnf (IntMat.fromRows rows))
      val pRat0 = normalizeDetPos (RatMat.scale (Rational.make (i1, p), RatMat.fromIntMat h))
      val gRat = RatMat.mul (RatMat.mul (pRat0, RatMat.fromIntMat g), RatMat.transpose pRat0)
      val (gNewRaw, den) = RatMat.clearDenom gRat
      val () =
        if den <> i1 then
          MathError.raiseError (MathError.Domain, "AlgMF.heckeOperator", "neighbor Gram matrix is not integral")
        else ()
      val uLll = Lattice.lllGram {delta = Rational.make (IntInf.fromInt 3, i4)} gNewRaw
      val gRed = IntMat.mul (IntMat.mul (uLll, gNewRaw), IntMat.transpose uLll)
      val pTotal = normalizeDetPos (RatMat.mul (RatMat.fromIntMat uLll, pRat0))
    in
      (gRed, pTotal)
    end

  (* General k-dimensional totally isotropic subspace Kneser p-neighbors (T_{p, k}) *)
  fun invMatModP (a : IntInf.int vector vector, p : IntInf.int) : IntInf.int vector vector option =
    let
      val k = Vector.length a
      val aug = Array.tabulate (k, fn i =>
        Array.tabulate (2 * k, fn j =>
          if j < k then modPos (Vector.sub (Vector.sub (a, i), j), p)
          else if j - k = i then i1 else i0))
      fun elim col =
        if col >= k then true
        else
          let
            fun findPiv r =
              if r >= k then ~1
              else if Array.sub (Array.sub (aug, r), col) <> i0 then r
              else findPiv (r + 1)
            val piv = findPiv col
          in
            if piv < 0 then false
            else
              let
                val () =
                  if piv <> col then
                    let val tmp = Array.sub (aug, col) in
                      Array.update (aug, col, Array.sub (aug, piv));
                      Array.update (aug, piv, tmp)
                    end
                  else ()
                val pRow = Array.sub (aug, col)
                val invP = invModPrime (Array.sub (pRow, col), p)
                fun scaleC c =
                  if c >= 2 * k then ()
                  else (Array.update (pRow, c, modPos (IntInf.* (Array.sub (pRow, c), invP), p)); scaleC (c + 1))
                val () = scaleC 0
                fun elimR r =
                  if r >= k then ()
                  else if r = col then elimR (r + 1)
                  else
                    let
                      val row = Array.sub (aug, r)
                      val f = Array.sub (row, col)
                      fun subC c =
                        if c >= 2 * k then ()
                        else
                          (Array.update (row, c, modPos (IntInf.- (Array.sub (row, c), IntInf.* (f, Array.sub (pRow, c))), p));
                           subC (c + 1))
                    in
                      if f <> i0 then subC 0 else ();
                      elimR (r + 1)
                    end
                val () = elimR 0
              in
                elim (col + 1)
              end
          end
    in
      if elim 0 then
        SOME (Vector.tabulate (k, fn i =>
          Vector.tabulate (k, fn j => Array.sub (Array.sub (aug, i), k + j))))
      else NONE
    end

  fun orthoKSubspaceNeighbors (g : IntMat.t, p : IntInf.int, k : int, maxWork : int)
        : (IntMat.t * RatMat.t) list =
    let
      val n = IntMat.rows g
      val pInt = IntInf.toInt p
      fun isIsoVec (v : IntInf.int vector) : bool =
        let val qv = evalQuadInt (g, v) in
          if p = i2 then IntInf.rem (qv, i4) = i0 else IntInf.rem (qv, p) = i0
        end
      fun isOrthogModP (u : IntInf.int vector, v : IntInf.int vector) : bool =
        IntInf.rem (dotInt (vecMatMulInt (u, g), v), p) = i0
      (* Enumerate RREF k x n totally isotropic subspaces over F_p *)
      fun enumPivots (startCol : int, need : int) : int list list =
        if need = 0 then [[]]
        else if startCol + need > n then []
        else
          List.map (fn rest => startCol :: rest) (enumPivots (startCol + 1, need - 1)) @
          enumPivots (startCol + 1, need)
      val pivSets = enumPivots (0, k)
      (* Given a totally isotropic k-basis W = [w_0, ..., w_{k-1}], generate all p^(k(k-1)/2) neighbor lifts *)
      fun buildLifts (wBas : IntInf.int vector vector) : (IntMat.t * RatMat.t) list =
        let
          (* Pairing rows: M_{a, j} = (w_a * G)_j mod p *)
          val pairRows = Vector.tabulate (k, fn a =>
            Vector.map (fn x => modPos (x, p)) (vecMatMulInt (Vector.sub (wBas, a), g)))
          (* Find k column indices r_0 < ... < r_{k-1} giving invertible k x k submatrix C *)
          fun findDualCols [] =
                MathError.raiseError (MathError.Singular, "AlgMF.heckeOperatorK",
                  "failed to find dual basis for isotropic subspace")
            | findDualCols (cols :: rest) =
                let
                  val cMat = Vector.tabulate (k, fn a =>
                    Vector.tabulate (k, fn b => Vector.sub (Vector.sub (pairRows, a), List.nth (cols, b))))
                in
                  case invMatModP (cMat, p) of
                    SOME cInv => (Vector.fromList cols, cInv)
                  | NONE => findDualCols rest
                end
          val (dualCols, cInv) = findDualCols pivSets
          (* cInvT = (C^T)^{-1} = (C^{-1})^T *)
          val cInvT = Vector.tabulate (k, fn a => Vector.tabulate (k, fn b => Vector.sub (Vector.sub (cInv, b), a)))
          (* Compute raw Gram matrix S_{a, c} = <w_a, w_c> *)
          val rawG = Vector.tabulate (k, fn a =>
            Vector.tabulate (k, fn c => dotInt (vecMatMulInt (Vector.sub (wBas, a), g), Vector.sub (wBas, c))))
          (* Enumerate upper-triangular choices x_{a, c} in F_p for a < c *)
          val upperPairs = List.concat (List.tabulate (k, fn a =>
            List.tabulate (k - a - 1, fn dc => (a, a + 1 + dc))))
          fun enumChoices [] = [[]]
            | enumChoices (_ :: rest) =
                let val tails = enumChoices rest in
                  List.concat (List.tabulate (pInt, fn d =>
                    List.map (fn t => IntInf.fromInt d :: t) tails))
                end
          val choices = enumChoices upperPairs
          val inv2 = if p = i2 then i1 else invModPrime (i2, p)
          fun liftOne (upperVals : IntInf.int list) : IntMat.t * RatMat.t =
            let
              val xArr = Array.tabulate (k, fn _ => Array.array (k, i0))
              val () =
                if p = i2 then
                  let
                    fun setDiag a =
                      if a >= k then ()
                      else
                        let val qaa = Vector.sub (Vector.sub (rawG, a), a) in
                          Array.update (Array.sub (xArr, a), a, modPos (IntInf.quot (qaa, i4), i2));
                          setDiag (a + 1)
                        end
                    val () = setDiag 0
                    val () = ListPair.app (fn ((a, c), valAC) =>
                      let
                        val sac = modPos (IntInf.quot (Vector.sub (Vector.sub (rawG, a), c), i2), i2)
                        val valCA = modPos (IntInf.- (sac, valAC), i2)
                      in
                        Array.update (Array.sub (xArr, a), c, valAC);
                        Array.update (Array.sub (xArr, c), a, valCA)
                      end) (upperPairs, upperVals)
                  in
                    ()
                  end
                else
                  let
                    fun setDiag a =
                      if a >= k then ()
                      else
                        let val saa = modPos (IntInf.~ (IntInf.quot (Vector.sub (Vector.sub (rawG, a), a), p)), p) in
                          Array.update (Array.sub (xArr, a), a, modPos (IntInf.* (saa, inv2), p));
                          setDiag (a + 1)
                        end
                    val () = setDiag 0
                    val () = ListPair.app (fn ((a, c), skewAC) =>
                      let
                        val sac = modPos (IntInf.~ (IntInf.quot (Vector.sub (Vector.sub (rawG, a), c), p)), p)
                        val halfS = modPos (IntInf.* (sac, inv2), p)
                      in
                        Array.update (Array.sub (xArr, a), c, modPos (IntInf.+ (halfS, skewAC), p));
                        Array.update (Array.sub (xArr, c), a, modPos (IntInf.- (halfS, skewAC), p))
                      end) (upperPairs, upperVals)
                  in
                    ()
                  end
              (* T = X * (C^T)^{-1} mod p *)
              val tMat = Vector.tabulate (k, fn a =>
                Vector.tabulate (k, fn b =>
                  let
                    fun sumC (c, acc) =
                      if c >= k then modPos (acc, p)
                      else sumC (c + 1, IntInf.+ (acc, IntInf.* (Array.sub (Array.sub (xArr, a), c),
                                                                 Vector.sub (Vector.sub (cInvT, c), b))))
                  in
                    sumC (0, i0)
                  end))
              val wTilde = Vector.tabulate (k, fn a =>
                let val wa = Vector.sub (wBas, a) in
                  Vector.tabulate (n, fn col =>
                    let
                      fun findDual b =
                        if b >= k then i0
                        else if Vector.sub (dualCols, b) = col then IntInf.* (p, Vector.sub (Vector.sub (tMat, a), b))
                        else findDual (b + 1)
                    in
                      IntInf.+ (Vector.sub (wa, col), findDual 0)
                    end)
                end)
              (* Build p * M = p * L_W + sum Z * wTilde_a.
                 First compute kernel L_W = {x in Z^n : x * G * wTilde^T == 0 (mod p)} *)
              val pSq = IntInf.* (p, p)
              val pairTilde = Vector.tabulate (k, fn a => vecMatMulInt (Vector.sub (wTilde, a), g))
              (* For each non-dual index i, adjust e_i by dual cols so it lies in L_W *)
              val lwBasis = Vector.tabulate (n, fn i =>
                let
                  fun isDual b = if b >= k then false else Vector.sub (dualCols, b) = i orelse isDual (b + 1)
                in
                  if isDual 0 then
                    Vector.tabulate (n, fn j => if j = i then pSq else i0)
                  else
                    (* Solve sum_b coeff_b * <w_a, e_{dual_b}> == <w_a, e_i> (mod p), i.e. coeff = C^{-1} * rhs *)
                    let
                      val rhs = Vector.tabulate (k, fn a => modPos (Vector.sub (Vector.sub (pairTilde, a), i), p))
                      val coeffs = Vector.tabulate (k, fn b =>
                        let
                          fun sumA (a, acc) =
                            if a >= k then modPos (acc, p)
                            else sumA (a + 1, IntInf.+ (acc, IntInf.* (Vector.sub (Vector.sub (cInv, b), a),
                                                                       Vector.sub (rhs, a))))
                        in
                          sumA (0, i0)
                        end)
                    in
                      Vector.tabulate (n, fn j =>
                        if j = i then p
                        else
                          let
                            fun findD b =
                              if b >= k then i0
                              else if Vector.sub (dualCols, b) = j then IntInf.~ (IntInf.* (p, Vector.sub (coeffs, b)))
                              else findD (b + 1)
                          in
                            findD 0
                          end)
                    end
                end)
              val allRows = Vector.concat [lwBasis, wTilde]
              val h = stripZeroRowsInt (IntMat.hnf (IntMat.fromRows allRows))
              val pRat0 = normalizeDetPos (RatMat.scale (Rational.make (i1, p), RatMat.fromIntMat h))
              val gRat = RatMat.mul (RatMat.mul (pRat0, RatMat.fromIntMat g), RatMat.transpose pRat0)
              val (gNewRaw, den) = RatMat.clearDenom gRat
              val () =
                if den <> i1 then
                  MathError.raiseError (MathError.Domain, "AlgMF.heckeOperatorK",
                    "higher Kneser neighbor Gram matrix is not integral")
                else ()
              val uLll = Lattice.lllGram {delta = Rational.make (IntInf.fromInt 3, i4)} gNewRaw
              val gRed = IntMat.mul (IntMat.mul (uLll, gNewRaw), IntMat.transpose uLll)
              val pTotal = normalizeDetPos (RatMat.mul (RatMat.fromIntMat uLll, pRat0))
            in
              (gRed, pTotal)
            end
        in
          List.map liftOne choices
        end
      (* Enumerate RREF matrices for each pivot set *)
      fun enumForPivots (pivs : int list, cnt0 : int, acc0 : (IntMat.t * RatMat.t) list)
            : int * (IntMat.t * RatMat.t) list =
        let
          val pivVec = Vector.fromList pivs
          fun isPiv c = List.exists (fn x => x = c) pivs
          fun recRow (rowIdx : int, chosenRows : IntInf.int vector list, cnt : int, acc) =
            if cnt > maxWork then
              MathError.raiseError (MathError.Budget, "AlgMF.heckeOperatorK",
                "isotropic k-subspace enumeration exceeded budget")
            else if rowIdx >= k then
              let val lifts = buildLifts (Vector.fromList (List.rev chosenRows)) in
                (cnt + List.length lifts, List.revAppend (lifts, acc))
              end
            else
              let
                val pivCol = Vector.sub (pivVec, rowIdx)
                val freeCols = List.filter (fn c => c > pivCol andalso not (isPiv c))
                                 (List.tabulate (n, fn j => j))
                fun fillFree ([], vals, c0, a0) =
                      let
                        val v = Vector.tabulate (n, fn col =>
                          if col = pivCol then i1
                          else
                            let
                              fun lookup ([], []) = i0
                                | lookup (fc :: fcs, fv :: fvs) =
                                    if fc = col then fv else lookup (fcs, fvs)
                                | lookup _ = i0
                            in
                              lookup (freeCols, vals)
                            end)
                      in
                        if isIsoVec v andalso List.all (fn prev => isOrthogModP (prev, v)) chosenRows then
                          recRow (rowIdx + 1, v :: chosenRows, c0, a0)
                        else (c0 + 1, a0)
                      end
                  | fillFree (fc :: restF, vals, c0, a0) =
                      let
                        val _ = fc
                        fun loopD (d, cc, aa) =
                          if d >= pInt then (cc, aa)
                          else if cc > maxWork then
                            MathError.raiseError (MathError.Budget, "AlgMF.heckeOperatorK",
                              "isotropic k-subspace enumeration exceeded budget")
                          else
                            let val (c1, a1) = fillFree (restF, vals @ [IntInf.fromInt d], cc, aa) in
                              loopD (d + 1, c1, a1)
                            end
                      in
                        loopD (0, c0, a0)
                      end
              in
                fillFree (freeCols, [], cnt, acc)
              end
        in
          recRow (0, [], cnt0, acc0)
        end
      val (_, res) = List.foldl (fn (ps, (c, a)) => enumForPivots (ps, c, a)) (0, []) pivSets
    in
      List.rev res
    end

  (* ---- Hecke operators T_p and T_{p, k} ---- *)

  fun checkOrthoPrime (oper : string, baseDet : IntInf.int, evenFlag : bool, rank : int,
                       p : IntInf.int) : unit =
    if rank < 2 then
      MathError.raiseError (MathError.Domain, oper, "p-neighbors require lattice rank >= 2")
    else if IntInf.< (p, i2) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, oper, "p must be prime")
    else if IntInf.rem (baseDet, p) = i0 then
      MathError.raiseError (MathError.Domain, oper, "prime p must not divide lattice discriminant")
    else if p = i2 andalso not evenFlag then
      MathError.raiseError (MathError.Domain, oper, "2-neighbors require an even lattice of odd discriminant")
    else ()

  fun applyOrthoNeighbors (oper : string, s : {
        rank : int, baseGram : IntMat.t, baseDet : IntInf.int, isEven : bool,
        wt : int, charOpt : (IntMat.t -> Rational.t) option,
        monsOpt : int vector vector option, reps : ortho_rep vector,
        massVal : Rational.t, weights : Rational.t vector, totalDim : int,
        eisenBasis : RatMat.t, cuspBasis : RatMat.t, budget : MathBudget.t
      }, nbrsForRep : ortho_rep -> (IntMat.t * RatMat.t) list) : RatMat.t =
    let
      val reps = #reps s
      val h = Vector.length reps
      val totalD = #totalDim s
      val wt = #wt s
      val charOpt = #charOpt s
      val n = #rank s
      fun matchRep (gM : IntMat.t) : int * IntMat.t =
        let
          val mr = Lattice.qfMinim {gram = gM, boundOpt = NONE, maxVecsOpt = SOME 0}
          val mn = Rational.num (#maxNorm mr)
          val ks = #count mr
          fun go j =
            if j >= h then
              MathError.raiseError (MathError.Domain, oper,
                "p-neighbor did not match any genus representative (incomplete genus?)")
            else
              let val rj = Vector.sub (reps, j) in
                if #minNorm rj = mn andalso #kissing rj = ks then
                  case Lattice.qfIsom (#isom rj, gM) of
                    SOME u => (j, u) (* u * G_j * u^T = gM => u^{-1} * gM * (u^{-1})^T = G_j *)
                  | NONE => go (j + 1)
                else go (j + 1)
              end
        in
          go 0
        end
    in
      if totalD = 0 then RatMat.identity 0
      else if wt = 0 then
        let
          val outArr = Array.tabulate (totalD, fn _ => Array.array (totalD, r0))
          fun procI i =
            if i >= h then ()
            else
              let val ri = Vector.sub (reps, i) in
                if #dimBlock ri = 0 then procI (i + 1)
                else
                  let
                    val oi = #offset ri
                    val nbrs = nbrsForRep ri
                    val rowArr = Array.sub (outArr, oi)
                    val () = List.app (fn (gM, _) =>
                      let
                        val (j, u) = matchRep gM
                        val rj = Vector.sub (reps, j)
                      in
                        if #dimBlock rj > 0 then
                          let
                            val oj = #offset rj
                            val contrib = case charOpt of NONE => r1 | SOME chi => chi u
                          in
                            Array.update (rowArr, oj, Rational.+ (Array.sub (rowArr, oj), contrib))
                          end
                        else ()
                      end) nbrs
                  in
                    procI (i + 1)
                  end
              end
          val () = procI 0
        in
          RatMat.fromRows (Vector.tabulate (totalD, fn i => Array.vector (Array.sub (outArr, i))))
        end
      else
        let
          val mons = valOf (#monsOpt s)
          val dimS = Vector.length mons
          val zeroS = RatMat.fromRows (Vector.tabulate (dimS, fn _ => Vector.tabulate (dimS, fn _ => r0)))
          val outArr = Array.tabulate (totalD, fn _ => Array.array (totalD, r0))
          fun procI i =
            if i >= h then ()
            else
              let val ri = Vector.sub (reps, i) in
                if #dimBlock ri = 0 then procI (i + 1)
                else
                  let
                    val oi = #offset ri
                    val di = #dimBlock ri
                    val colBi = valOf (#colBasis ri)
                    val nbrs = nbrsForRep ri
                    val sumsJ = Array.array (h, zeroS)
                    val hasJ = Array.array (h, false)
                    val () = List.app (fn (gM, pMat) =>
                      let
                        val (j, u) = matchRep gM
                        val rj = Vector.sub (reps, j)
                      in
                        if #dimBlock rj > 0 then
                          (* u * G_j * u^T = gM = pMat * G_i * pMat^T => (u^{-1} * pMat) * G_i * (...)^T = G_j *)
                          let
                            val uInv =
                              case RatMat.invOpt (RatMat.fromIntMat u) of
                                SOME inv => inv
                              | NONE => MathError.raiseError (MathError.Singular, oper, "singular isometry")
                            val gMap = RatMat.mul (uInv, pMat)
                            val chiU = case charOpt of NONE => r1 | SOME chi => chi u
                            val act = RatMat.scale (chiU, symActionMatrix (n, wt, mons, gMap))
                          in
                            Array.update (sumsJ, j, RatMat.add (Array.sub (sumsJ, j), act));
                            Array.update (hasJ, j, true)
                          end
                        else ()
                      end) nbrs
                    fun fillJ j =
                      if j >= h then ()
                      else
                        let val rj = Vector.sub (reps, j) in
                          if #dimBlock rj = 0 orelse not (Array.sub (hasJ, j)) then fillJ (j + 1)
                          else
                            let
                              val oj = #offset rj
                              val dj = #dimBlock rj
                              val colBj = valOf (#colBasis rj)
                              val rhs = RatMat.mul (Array.sub (sumsJ, j), colBj)
                              val xMat =
                                case RatMat.inverseImage (RatMat.transpose colBi, RatMat.transpose rhs) of
                                  SOME xT => RatMat.transpose xT
                                | NONE => MathError.raiseError (MathError.Domain, oper,
                                            "Hecke operator did not preserve invariant harmonic subspace")
                              fun copyR r =
                                if r >= di then ()
                                else
                                  let
                                    val rowA = Array.sub (outArr, oi + r)
                                    fun copyC c =
                                      if c >= dj then ()
                                      else (Array.update (rowA, oj + c, RatMat.sub (xMat, r, c)); copyC (c + 1))
                                  in
                                    copyC 0; copyR (r + 1)
                                  end
                            in
                              copyR 0; fillJ (j + 1)
                            end
                        end
                  in
                    fillJ 0; procI (i + 1)
                  end
              end
          val () = procI 0
        in
          RatMat.fromRows (Vector.tabulate (totalD, fn i => Array.vector (Array.sub (outArr, i))))
        end
    end

  fun heckeOperatorK (sp : t, p : IntInf.int, k : int) : RatMat.t =
    case sp of
      UnitSpace _ =>
        if k <> 1 then
          MathError.raiseError (MathError.Unsupported, "AlgMF.heckeOperatorK",
            "higher isotropic k-subspace operators are supported for orthogonal spaces")
        else heckeOperator (sp, p)
    | OrthoSpace s =>
        let
          val n = #rank s
          val () = checkOrthoPrime ("AlgMF.heckeOperatorK", #baseDet s, #isEven s, n, p)
          val () =
            if k < 1 orelse 2 * k > n then
              MathError.raiseError (MathError.Domain, "AlgMF.heckeOperatorK",
                "isotropic subspace dimension k must satisfy 1 <= k <= rank div 2")
            else ()
          val cap = #maxIters (#budget s)
        in
          if k = 1 then
            let
              val estLines =
                if IntInf.> (p, IntInf.fromInt 1000) then IntInf.fromInt (cap + 1)
                else IntInf.quot (IntInf.- (powInf (p, n), i1), IntInf.- (p, i1))
              val () =
                if IntInf.> (estLines, IntInf.fromInt cap) then
                  MathError.raiseError (MathError.Budget, "AlgMF.heckeOperator",
                    "projective space P^(n-1)(F_p) exceeds budget")
                else ()
              val pInt = IntInf.toInt p
              fun k1Nbrs (rep : ortho_rep) : (IntMat.t * RatMat.t) list =
                let
                  val g = #gram rep
                  fun isIso v =
                    let val qv = evalQuadInt (g, v) in
                      if p = i2 then IntInf.rem (qv, i4) = i0 else IntInf.rem (qv, p) = i0
                    end
                  fun loopLead (lead, acc) =
                    if lead >= n then List.rev acc
                    else
                      let
                        val tailLen = n - lead - 1
                        fun recTail (pos, tailAcc, a0) =
                          if pos = tailLen then
                            let
                              val v = Vector.tabulate (n, fn i =>
                                if i < lead then i0
                                else if i = lead then i1
                                else List.nth (tailAcc, i - lead - 1))
                            in
                              if isIso v then buildOrthoK1Neighbor (g, p, v) :: a0
                              else a0
                            end
                          else
                            let
                              fun loopD (d, aCur) =
                                if d >= pInt then aCur
                                else loopD (d + 1, recTail (pos + 1, tailAcc @ [IntInf.fromInt d], aCur))
                            in
                              loopD (0, a0)
                            end
                      in
                        loopLead (lead + 1, recTail (0, [], acc))
                      end
                in
                  loopLead (0, [])
                end
            in
              applyOrthoNeighbors ("AlgMF.heckeOperator", s, k1Nbrs)
            end
          else
            applyOrthoNeighbors ("AlgMF.heckeOperatorK", s,
              fn rep => orthoKSubspaceNeighbors (#gram rep, p, k, cap))
        end

  and heckeOperator (sp : t, p : IntInf.int) : RatMat.t =
    case sp of
      OrthoSpace _ => heckeOperatorK (sp, p, 1)
    | UnitSpace s =>
        let
          val qk = #qk s
          val () =
            if #rank s < 2 then
              MathError.raiseError (MathError.Domain, "AlgMF.heckeOperator",
                "unitary p-neighbors require rank >= 2")
            else if IntInf.< (p, i2) orelse not (Prime.isPrime p) then
              MathError.raiseError (MathError.NotPrime, "AlgMF.heckeOperator", "p must be prime")
            else if IntInf.rem (#baseDet s, p) = i0 orelse IntInf.rem (#disc qk, p) = i0 then
              MathError.raiseError (MathError.Domain, "AlgMF.heckeOperator",
                "prime p must not divide field or lattice discriminant")
            else if p = i2 orelse ArithFn.kronecker (#disc qk, p) <> ~1 then
              MathError.raiseError (MathError.Unsupported, "AlgMF.heckeOperator",
                "unitary Hecke operator currently requires an odd inert prime p")
            else ()
          val reps = #reps s
          val h = Vector.length reps
          val cap = #maxIters (#budget s)
          fun matchUnit (candH : ok vector vector) : int =
            let
              val candG = hermToTraceGram (qk, candH)
              val mr = Lattice.qfMinim {gram = candG, boundOpt = NONE, maxVecsOpt = SOME 0}
              val mn = Rational.num (#maxNorm mr)
              val ks = #count mr
              fun go j =
                if j >= h then
                  MathError.raiseError (MathError.Domain, "AlgMF.heckeOperator",
                    "unitary p-neighbor did not match any genus representative")
                else
                  let val rj = Vector.sub (reps, j) in
                    if #minNorm rj = mn andalso #kissing rj = ks andalso
                       unitaryAreIsometric (qk, #hGram rj, candH, candG) then j
                    else go (j + 1)
                  end
            in
              go 0
            end
          val rows = Vector.tabulate (h, fn i =>
            let
              val ri = Vector.sub (reps, i)
              val nbrs = unitaryInertNeighbors (qk, #hGram ri, p, cap)
              val counts = Array.array (h, 0)
              val () = List.app (fn nbH =>
                let val j = matchUnit nbH in
                  Array.update (counts, j, Array.sub (counts, j) + 1)
                end) nbrs
            in
              Vector.tabulate (h, fn j => Rational.fromInt (Array.sub (counts, j)))
            end)
        in
          RatMat.fromRows rows
        end

  (* ---- Eigenform decomposition (column-action operators) ---- *)

  fun evalPolyMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val deg = RatPoly.degree p
    in
      if n = 0 then a
      else if deg < 0 then RatMat.scale (r0, a)
      else
        let
          val idN = RatMat.identity n
          fun loop (k, acc) =
            if k < 0 then acc
            else
              let
                val ck = RatPoly.coeff (p, k)
                val acc' = RatMat.add (RatMat.mul (acc, a), RatMat.scale (ck, idN))
              in
                loop (k - 1, acc')
              end
        in
          loop (deg - 1, RatMat.scale (RatPoly.coeff (p, deg), idN))
        end
    end

  fun powMat (a : RatMat.t, e : int) : RatMat.t =
    if e <= 1 then a
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then RatMat.mul (acc, base) else acc
            in go (RatMat.mul (base, base), k div 2, acc') end
      in
        go (a, e, RatMat.identity (RatMat.rows a))
      end

  fun restrictColAction (oper : string, u : RatMat.t, opMat : RatMat.t) : RatMat.t =
    if RatMat.rows u = 0 then RatMat.identity 0
    else
      case RatMat.inverseImage (u, RatMat.mul (u, RatMat.transpose opMat)) of
        SOME resT => RatMat.transpose resT
      | NONE =>
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "subspace is not Hecke-invariant")

  fun splitSubspace (u : RatMat.t, opMat : RatMat.t) : RatMat.t list =
    if RatMat.rows u <= 1 then [u]
    else
      let
        val a = restrictColAction ("AlgMF.eigenformDecomposition", u, opMat)
        val cp = RatMat.charPoly a
        val (_, facs) = PolyFactor.factorRatPoly cp
      in
        if List.length facs <= 1 then [u]
        else
          List.mapPartial (fn (f, e) =>
            let
              val fa = powMat (evalPolyMat (f, a), e)
              val kerRows = RatMat.ker (RatMat.transpose fa)
            in
              if RatMat.rows kerRows = 0 then NONE
              else SOME (RatMat.mul (kerRows, u))
            end) facs
      end

  fun eigenformDecomposition (sp : t, primes : IntInf.int list) : eigenform list =
    let
      val cBas = cuspidalSubspace sp
    in
      if RatMat.rows cBas = 0 then []
      else
        let
          val ops = List.map (fn p => heckeOperator (sp, p)) primes
          val subs = List.foldl (fn (opM, curSubs) =>
            List.concat (List.map (fn u => splitSubspace (u, opM)) curSubs)) [cBas] ops
          fun mkEigen (u : RatMat.t) : eigenform =
            let
              val dimU = RatMat.rows u
              fun minP (p : IntInf.int) : RatPoly.t =
                let
                  val tp = heckeOperator (sp, p)
                  val a = restrictColAction ("AlgMF.eigenformMinPoly", u, tp)
                in
                  RatPoly.makeMonic (RatMat.minPoly a)
                end
              fun eig (p : IntInf.int) : Rational.t option =
                let val mp = minP p in
                  if RatPoly.degree mp = 1 then
                    SOME (Rational.~ (RatPoly.coeff (mp, 0)))
                  else NONE
                end
            in
              {dimension = dimU, basis = u, eigenvalue = eig, minPoly = minP}
            end
        in
          List.map mkEigen subs
        end
    end
end
