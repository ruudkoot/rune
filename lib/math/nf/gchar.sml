(* Hecke Grossencharacters over number fields (`gchar*`): initialization,
   evaluation on ideals and elements, conductors, algebraic Grossencharacters,
   local components, and discrete logarithms.

   Implements: GCHAR *)

structure GChar :> GCHAR =
struct
  (* ---- Constants and helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  type t = {
    bnf : Bnf.t,
    nf : Nf.t,
    modl : Ideal.modulus,
    fFacs : (Nf.prime_ideal * int) list,
    bid : Ideal.bid,
    clCyc : IntInf.int list,
    sPrimes : Ideal.t vector,
    sAlphas : Nf.elt vector,
    sRatShifts : Nf.elt vector,
    u0 : IntMat.t,
    mInv : RealBall.t vector vector,
    torsRatInv : Rational.t vector vector,
    ntors : int,
    nfree : int,
    nalg : int,
    cyc : IntInf.int list,
    uMat : IntMat.t,
    uInvMat : IntMat.t,
    algFreeBasis : Rational.t vector vector,
    prec : int
  }

  type chi = {
    coords : IntInf.int list,
    normS : Rational.t
  }

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun samePrime (nf : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso
    Ideal.fromPrime (nf, p1) = Ideal.fromPrime (nf, p2)

  fun isZeroIdl (idl : Ideal.t) : bool =
    let val (h, _) = Ideal.toMatrix idl in
      IntMat.rows h = 0 orelse IntMat.sub (h, 0, 0) = zeroI
    end

  fun checkNonZeroIdeal (oper : string, nf : Nf.t, idl : Ideal.t) : unit =
    let val (h, _) = Ideal.toMatrix idl in
      if IntMat.rows h <> Nf.degree nf orelse IntMat.cols h <> Nf.degree nf then
        MathError.raiseError (MathError.DimensionMismatch, oper,
          "ideal degree does not match base field")
      else if isZeroIdl idl then
        MathError.raiseError (MathError.Domain, oper, "ideal cannot be zero")
      else ()
    end

  fun eltPowModHnf (nf : Nf.t, base : Nf.elt, exp : IntInf.int, hnfMat : IntMat.t) : Nf.elt =
    let
      fun go (b, e, acc) =
        if IntInf.<= (e, zeroI) then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then
                Nf.eltReduce (nf, Nf.eltMul (nf, acc, b), hnfMat)
              else acc
            val eHalf = IntInf.~>> (e, 0w1)
          in
            if IntInf.<= (eHalf, zeroI) then acc'
            else go (Nf.eltReduce (nf, Nf.eltMul (nf, b, b), hnfMat), eHalf, acc')
          end
    in
      go (Nf.eltReduce (nf, base, hnfMat), exp, Nf.one nf)
    end

  fun fracPartBall (prec : int, x : RealBall.t) : RealBall.t =
    case RealBall.floor x of
      SOME f => RealBall.sub prec (x, RealBall.fromIntInf f)
    | NONE =>
        let
          val m = RealBall.mid x
          val f = BigFloat.floor m
        in
          RealBall.sub prec (x, RealBall.fromIntInf f)
        end

  fun roundRat (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val (n, d) = if IntInf.< (den, zeroI) then (IntInf.~ num, IntInf.~ den) else (num, den)
      val s = IntInf.>= (n, zeroI)
      val a = IntInf.abs n
      val q = IntInf.quot (IntInf.+ (IntInf.* (twoI, a), d), IntInf.* (twoI, d))
    in
      if s then q else IntInf.~ q
    end

  (* Extended integer HNF on matrix M (rows x cols): returns (H, U) with M * U = H
     such that trailing zero columns of H sit at the end (or leading zero columns if col HNF).
     Specifically, reduces columns of M by right-multiplying by unimodular U so that the
     first `rank` columns form a basis and the remaining `cols - rank` columns are ZERO. *)
  fun colHnfWithTransform (mRows : int, mCols : int, entries : IntInf.int vector vector)
      : IntMat.t * IntMat.t =
    let
      val h = Array.tabulate (mRows, fn i =>
        Array.tabulate (mCols, fn j => Vector.sub (Vector.sub (entries, i), j)))
      val u = Array.tabulate (mCols, fn i =>
        Array.tabulate (mCols, fn j => if i = j then oneI else zeroI))
      fun getH (i, j) = Array.sub (Array.sub (h, i), j)
      fun setH (i, j, v) = Array.update (Array.sub (h, i), j, v)
      fun getU (i, j) = Array.sub (Array.sub (u, i), j)
      fun setU (i, j, v) = Array.update (Array.sub (u, i), j, v)
      fun swapCols (c1, c2) =
        if c1 = c2 then ()
        else
          let
            fun swH i =
              if i >= mRows then ()
              else
                let val t = getH (i, c1) in
                  setH (i, c1, getH (i, c2)); setH (i, c2, t); swH (i + 1)
                end
            fun swU i =
              if i >= mCols then ()
              else
                let val t = getU (i, c1) in
                  setU (i, c1, getU (i, c2)); setU (i, c2, t); swU (i + 1)
                end
          in
            swH 0; swU 0
          end
      fun negCol c =
        let
          fun ngH i = if i >= mRows then () else (setH (i, c, IntInf.~ (getH (i, c))); ngH (i + 1))
          fun ngU i = if i >= mCols then () else (setU (i, c, IntInf.~ (getU (i, c))); ngU (i + 1))
        in
          ngH 0; ngU 0
        end
      fun addCol (dst, src, q) =
        if q = zeroI then ()
        else
          let
            fun adH i =
              if i >= mRows then ()
              else (setH (i, dst, IntInf.+ (getH (i, dst), IntInf.* (q, getH (i, src)))); adH (i + 1))
            fun adU i =
              if i >= mCols then ()
              else (setU (i, dst, IntInf.+ (getU (i, dst), IntInf.* (q, getU (i, src)))); adU (i + 1))
          in
            adH 0; adU 0
          end
      fun step (row, pivCol) =
        if row >= mRows orelse pivCol >= mCols then ()
        else
          let
            fun findMinCol () =
              let
                fun loop (j, best) =
                  if j >= mCols then best
                  else
                    let val v = IntInf.abs (getH (row, j)) in
                      if v = zeroI then loop (j + 1, best)
                      else
                        case best of
                          NONE => loop (j + 1, SOME (v, j))
                        | SOME (bv, _) =>
                            loop (j + 1, if IntInf.< (v, bv) then SOME (v, j) else best)
                    end
              in
                loop (pivCol, NONE)
              end
            fun reducePivot () =
              case findMinCol () of
                NONE => false
              | SOME (_, pj) =>
                  let
                    val () = swapCols (pivCol, pj)
                    val () = if IntInf.< (getH (row, pivCol), zeroI) then negCol pivCol else ()
                    val piv = getH (row, pivCol)
                    fun elim (j, changed) =
                      if j >= mCols then changed
                      else
                        let val v = getH (row, j) in
                          if v = zeroI then elim (j + 1, changed)
                          else
                            let val q = IntInf.quot (v, piv) in
                              addCol (j, pivCol, IntInf.~ q);
                              elim (j + 1, true)
                            end
                        end
                  in
                    if elim (pivCol + 1, false) then reducePivot ()
                    else true
                  end
          in
            if reducePivot () then
              let
                val piv = getH (row, pivCol)
                fun redPrev j =
                  if j >= pivCol then ()
                  else
                    let
                      val v = getH (row, j)
                      val r = IntInf.mod (v, piv)
                      val q = IntInf.quot (IntInf.- (v, r), piv)
                    in
                      addCol (j, pivCol, IntInf.~ q);
                      redPrev (j + 1)
                    end
              in
                redPrev 0;
                step (row + 1, pivCol + 1)
              end
            else step (row + 1, pivCol)
          end
      val () = step (0, 0)
      val hMat = IntMat.fromRows (Vector.tabulate (mRows, fn i => Array.vector (Array.sub (h, i))))
      val uMat = IntMat.fromRows (Vector.tabulate (mCols, fn i => Array.vector (Array.sub (u, i))))
    in
      (hMat, uMat)
    end

  (* Extended SNF on square `m x m` integer matrix `A`: returns `(cyc, U, Ui)` with
     `U * A * V = diag(cyc)` and `Ui = U^{-1}` (rows of `U`, cols of `Ui`). *)
  fun snfWithLeftTransform (aMat : IntMat.t) : IntInf.int list * IntMat.t * IntMat.t =
    let
      val r = IntMat.rows aMat
    in
      if r = 0 then ([], IntMat.identity 0, IntMat.identity 0)
      else
        let
          val m = Array.tabulate (r, fn i => Array.tabulate (r, fn j => IntMat.sub (aMat, i, j)))
          val u = Array.tabulate (r, fn i => Array.tabulate (r, fn j => if i = j then oneI else zeroI))
          val ui = Array.tabulate (r, fn i => Array.tabulate (r, fn j => if i = j then oneI else zeroI))
          fun get (arr, i, j) = Array.sub (Array.sub (arr, i), j)
          fun set (arr, i, j, v) = Array.update (Array.sub (arr, i), j, v)
          fun swapRows (arr, i, j) =
            if i = j then ()
            else
              let val t = Array.sub (arr, i) in
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, t)
              end
          fun swapCols (arr, i, j) =
            if i = j then ()
            else
              let
                fun go k =
                  if k >= r then ()
                  else
                    let val t = get (arr, k, i) in
                      set (arr, k, i, get (arr, k, j));
                      set (arr, k, j, t);
                      go (k + 1)
                    end
              in
                go 0
              end
          fun addRow (arr, dst, src, q) =
            if q = zeroI then ()
            else
              let fun go k = if k >= r then () else (set (arr, dst, k, IntInf.+ (get (arr, dst, k), IntInf.* (q, get (arr, src, k)))); go (k + 1))
              in go 0 end
          fun addCol (arr, dst, src, q) =
            if q = zeroI then ()
            else
              let fun go k = if k >= r then () else (set (arr, k, dst, IntInf.+ (get (arr, k, dst), IntInf.* (q, get (arr, k, src)))); go (k + 1))
              in go 0 end
          fun negRow (arr, i) =
            let fun go k = if k >= r then () else (set (arr, i, k, IntInf.~ (get (arr, i, k))); go (k + 1))
            in go 0 end
          fun negCol (arr, j) =
            let fun go k = if k >= r then () else (set (arr, k, j, IntInf.~ (get (arr, k, j))); go (k + 1))
            in go 0 end
          fun rAdd (dst, src, q) =
            (addRow (m, dst, src, q); addRow (u, dst, src, q); addCol (ui, src, dst, IntInf.~ q))
          fun rSwap (i, j) =
            if i = j then ()
            else (swapRows (m, i, j); swapRows (u, i, j); swapCols (ui, i, j))
          fun rNeg i = (negRow (m, i); negRow (u, i); negCol (ui, i))
          fun cAdd (dst, src, q) = addCol (m, dst, src, q)
          fun cSwap (i, j) = swapCols (m, i, j)
          fun snfStep s =
            if s >= r then ()
            else
              let
                fun findMin () =
                  let
                    fun loop (i, j, best) =
                      if i >= r then best
                      else if j >= r then loop (i + 1, s, best)
                      else
                        let val v = IntInf.abs (get (m, i, j)) in
                          if v = zeroI then loop (i, j + 1, best)
                          else
                            case best of
                              NONE => loop (i, j + 1, SOME (v, i, j))
                            | SOME (bv, _, _) => loop (i, j + 1, if IntInf.< (v, bv) then SOME (v, i, j) else best)
                        end
                  in
                    loop (s, s, NONE)
                  end
                fun pivotLoop () =
                  case findMin () of
                    NONE => ()
                  | SOME (_, pi, pj) =>
                      let
                        val () = rSwap (s, pi)
                        val () = cSwap (s, pj)
                        val () = if IntInf.< (get (m, s, s), zeroI) then rNeg s else ()
                        val piv = get (m, s, s)
                        fun elR (i, ch) =
                          if i >= r then ch
                          else
                            let val v = get (m, i, s) in
                              if v = zeroI then elR (i + 1, ch)
                              else (rAdd (i, s, IntInf.~ (IntInf.quot (v, piv))); elR (i + 1, true))
                            end
                        val c1 = elR (s + 1, false)
                      in
                        if c1 then pivotLoop ()
                        else
                          let
                            fun elC (j, ch) =
                              if j >= r then ch
                              else
                                let val v = get (m, s, j) in
                                  if v = zeroI then elC (j + 1, ch)
                                  else (cAdd (j, s, IntInf.~ (IntInf.quot (v, piv))); elC (j + 1, true))
                                end
                            val c2 = elC (s + 1, false)
                          in
                            if c2 then pivotLoop ()
                            else
                              let
                                fun findNonDiv (i, j) =
                                  if i >= r then NONE
                                  else if j >= r then findNonDiv (i + 1, s + 1)
                                  else if IntInf.rem (get (m, i, j), piv) <> zeroI then SOME i
                                  else findNonDiv (i, j + 1)
                              in
                                case findNonDiv (s + 1, s + 1) of
                                  SOME badI => (rAdd (s, badI, oneI); pivotLoop ())
                                | NONE => ()
                              end
                          end
                      end
              in
                pivotLoop ();
                snfStep (s + 1)
              end
          val () = snfStep 0
          (* Order diagonals descending so d_1 | ... (largest first), keeping only > 1 *)
          val idxsDesc = List.rev (List.tabulate (r, fn i => i))
          val cyc = List.map (fn i => get (m, i, i)) idxsDesc
          val uMat = IntMat.fromRows (Vector.fromList (List.map (fn i => Array.vector (Array.sub (u, i))) idxsDesc))
          val uiMat = IntMat.fromCols (Vector.fromList (List.map (fn i =>
            Vector.tabulate (r, fn j => get (ui, j, i))) idxsDesc))
        in
          (cyc, uMat, uiMat)
        end
    end

  (* Compute normalized archimedean log of element `alpha` in `K^*`:
     first `r1 + r2` entries: `n_tau * (log|tau(alpha)| - 1/n * log|N(alpha)|) / (2*pi)`
     next `r2` entries: `arg(tau(alpha)) / (2*pi)` *)
  fun nfEmbedLog (prec : int, nf : Nf.t, alpha : Nf.elt) : RealBall.t vector =
    let
      val (r1, r2) = Nf.sign nf
      val n = r1 + 2 * r2
      val pWork = Int.max (prec, 128) + 64
      val nfP = if Nf.degree nf > 1 then Nf.newPrec (nf, pWork) else nf
      val embs = Nf.eltEmbed pWork (nfP, alpha)
      val twoPi = RealConst.tau pWork
      val nRat = Rational.fromInt n
      val logs = Vector.tabulate (r1 + r2, fn i =>
        let
          val z = Vector.sub (embs, i)
          val absZ = ComplexBall.abs pWork z
          val lnAbs = RealElem.ln pWork absZ
        in
          if i < r1 then lnAbs else RealBall.mul2Exp (lnAbs, oneI)
        end)
      val sumLog = Vector.foldl (fn (v, acc) => RealBall.add pWork (acc, v)) RealBall.zero logs
      val lPart = Vector.tabulate (r1 + r2, fn i =>
        let
          val wt = RealBall.fromRational pWork (Rational.make (if i < r1 then oneI else twoI, IntInf.fromInt n))
          val normPart = RealBall.mul pWork (wt, sumLog)
        in
          RealBall.divide pWork (RealBall.sub pWork (Vector.sub (logs, i), normPart), twoPi)
        end)
      val _ = nRat
      val aPart = Vector.tabulate (r2, fn j =>
        let
          val z = Vector.sub (embs, r1 + j)
          val ang = ComplexBall.arg pWork z
        in
          RealBall.divide pWork (ang, twoPi)
        end)
    in
      Vector.concat [lPart, aPart]
    end

  fun ballMatInv (prec : int, mat : RealBall.t vector vector) : RealBall.t vector vector =
    (* Invert square RealBall matrix `mat` (m x m) via Gaussian elimination with partial pivoting *)
    let
      val m = Vector.length mat
    in
      if m = 0 then Vector.fromList []
      else
        let
          val pWork = Int.max (prec, 128) + 64
          val aug = Array.tabulate (m, fn i =>
            Array.tabulate (2 * m, fn j =>
              if j < m then Vector.sub (Vector.sub (mat, i), j)
              else if j - m = i then RealBall.one
              else RealBall.zero))
          fun get (i, j) = Array.sub (Array.sub (aug, i), j)
          fun set (i, j, v) = Array.update (Array.sub (aug, i), j, v)
          fun elim col =
            if col >= m then ()
            else
              let
                fun findPiv (i, bestI, bestAbsOpt : BigFloat.t option) =
                  if i >= m then bestI
                  else
                    let
                      val v = get (i, col)
                    in
                      if RealBall.containsZero v then findPiv (i + 1, bestI, bestAbsOpt)
                      else
                        let val a = RealBall.mid (RealBall.abs v) in
                          case bestAbsOpt of
                            NONE => findPiv (i + 1, i, SOME a)
                          | SOME ba =>
                              if BigFloat.compare (a, ba) = GREATER then
                                findPiv (i + 1, i, SOME a)
                              else findPiv (i + 1, bestI, bestAbsOpt)
                        end
                    end
                val pr = findPiv (col, ~1, NONE)
                val () =
                  if pr < 0 orelse RealBall.containsZero (get (pr, col)) then
                    MathError.raiseError (MathError.Precision, "GChar", "singular or low-precision period matrix")
                  else ()
                val tmp = Array.sub (aug, col)
                val () = Array.update (aug, col, Array.sub (aug, pr))
                val () = Array.update (aug, pr, tmp)
                val piv = get (col, col)
                fun scaleRow j =
                  if j >= 2 * m then ()
                  else (set (col, j, RealBall.divide pWork (get (col, j), piv)); scaleRow (j + 1))
                val () = scaleRow col
                fun elimRow i =
                  if i >= m then ()
                  else if i = col then elimRow (i + 1)
                  else
                    let val f = get (i, col) in
                      if RealBall.isZero f then ()
                      else
                        let
                          fun subJ j =
                            if j >= 2 * m then ()
                            else (set (i, j, RealBall.sub pWork (get (i, j), RealBall.mul pWork (f, get (col, j))));
                                  subJ (j + 1))
                        in
                          subJ col
                        end;
                      elimRow (i + 1)
                    end
              in
                elimRow 0;
                elim (col + 1)
              end
          val () = elim 0
        in
          (* Inverse: entry (i, j) is (inv)_{i, j} *)
          Vector.tabulate (m, fn i =>
            Vector.tabulate (m, fn j => get (i, m + j)))
        end
    end

  fun normalizePhiRow (prec : int, r1 : int, r2 : int, ns : int, nc : int, row : RealBall.t vector)
      : RealBall.t vector =
    if r1 + r2 = 0 then row
    else
      let
        val n = r1 + 2 * r2
        val lStart = ns + nc
        val lEnd = lStart + r1 + r2
        val weightedSum =
          let
            fun go (i, acc) =
              if i >= lEnd then acc
              else
                let val wt = if i - lStart < r1 then RealBall.one else RealBall.fromInt 2 in
                  go (i + 1, RealBall.add prec (acc, RealBall.mul prec (wt, Vector.sub (row, i))))
                end
          in
            go (lStart, RealBall.zero)
          end
        val shift = RealBall.divide prec (weightedSum, RealBall.fromInt n)
      in
        Vector.tabulate (Vector.length row, fn i =>
          if i >= lStart andalso i < lEnd then RealBall.sub prec (Vector.sub (row, i), shift)
          else Vector.sub (row, i))
      end

  fun buildMatrices (prec : int, nf : Nf.t, bid : Ideal.bid,
                     sAlphas : Nf.elt vector, clCyc : IntInf.int list,
                     fus : Nf.elt list, tuOrder : int, tuGen : Nf.elt,
                     u0Opt : IntMat.t option, nalg : int) =
    let
      val (r1, r2) = Nf.sign nf
      val n = r1 + 2 * r2
      val nu = r1 + r2 - 1
      val ns = Vector.length sAlphas
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val nc = List.length bidCyc
      val nm = ns + nc + (r1 + r2) + r2
      val pWork = Int.max (prec, 128) + 64
      val wK = IntInf.fromInt tuOrder

      fun zmLogVec (x : Nf.elt) : IntInf.int vector =
        if nc = 0 then Vector.fromList []
        else Vector.fromList (Ideal.log (nf, x, bid))

      (* Build raw M0 of size nm x nm *)
      val sLogs = Vector.tabulate (ns, fn i =>
        let val a = Vector.sub (sAlphas, i)
        in (zmLogVec a, nfEmbedLog (pWork, nf, a)) end)
      val fuLogs = Vector.fromList (List.map (fn u =>
        (zmLogVec u, nfEmbedLog (pWork, nf, u))) fus)
      val tuLog = (zmLogVec tuGen, nfEmbedLog (pWork, nf, tuGen))

      (* Column indices in M0:
         0..ns-1 : S_i^{d_i} = (alpha_i), relation (d_i e_i, +zm(alpha_i), +arch(alpha_i))
         ns..ns+nu-1 : fundamental units u_j, relation (0, -zm(u_j), -arch(u_j))
         ns+nu..ns+nu+nc-1 : bidCyc_k * e_{ns+k}
         ns+nu+nc : zeta_K, relation (0, -zm(zeta_K), -arch(zeta_K))
         ns+nu+nc+1..nm-1 : r2 arg shifts *)
      fun m0IntEntry (ri : int, k : int) : IntInf.int =
        if k < ns then
          (if ri < ns then (if ri = k then List.nth (clCyc, k) else zeroI)
           else Vector.sub (#1 (Vector.sub (sLogs, k)), ri - ns))
        else if k < ns + nu then
          (if ri < ns then zeroI
           else IntInf.~ (Vector.sub (#1 (Vector.sub (fuLogs, k - ns)), ri - ns)))
        else if k < ns + nu + nc then
          (if ri = ns + (k - ns - nu) then List.nth (bidCyc, k - ns - nu) else zeroI)
        else if k = ns + nu + nc then
          (if ri < ns then zeroI
           else IntInf.~ (Vector.sub (#1 tuLog, ri - ns)))
        else zeroI

      fun getM0Col (c : int) : RealBall.t vector =
        if c < ns then
          let
            val (zm, arch) = Vector.sub (sLogs, c)
            val di = List.nth (clCyc, c)
          in
            Vector.tabulate (nm, fn r =>
              if r < ns then (if r = c then RealBall.fromIntInf di else RealBall.zero)
              else if r < ns + nc then RealBall.fromIntInf (Vector.sub (zm, r - ns))
              else Vector.sub (arch, r - ns - nc))
          end
        else if c < ns + nu then
          let val (zm, arch) = Vector.sub (fuLogs, c - ns) in
            Vector.tabulate (nm, fn r =>
              if r < ns then RealBall.zero
              else if r < ns + nc then RealBall.fromIntInf (IntInf.~ (Vector.sub (zm, r - ns)))
              else RealBall.neg (Vector.sub (arch, r - ns - nc)))
          end
        else if c < ns + nu + nc then
          let
            val k = c - ns - nu
            val ck = List.nth (bidCyc, k)
          in
            Vector.tabulate (nm, fn r =>
              if r = ns + k then RealBall.fromIntInf ck else RealBall.zero)
          end
        else if c = ns + nu + nc then
          let val (zm, arch) = tuLog in
            Vector.tabulate (nm, fn r =>
              if r < ns then RealBall.zero
              else if r < ns + nc then RealBall.fromIntInf (IntInf.~ (Vector.sub (zm, r - ns)))
              else RealBall.neg (Vector.sub (arch, r - ns - nc)))
          end
        else
          let val sIdx = c - (ns + nu + nc + 1) in
            Vector.tabulate (nm, fn r =>
              if r = ns + nc + r1 + r2 + sIdx then RealBall.one else RealBall.zero)
          end

      val u0 =
        case u0Opt of
          SOME u => u
        | NONE =>
            let
              (* Step A: integer HNF on rows (ns..ns+nc-1) and w_K * (nm-r2..nm-1)
                 across cols (ns+nu .. nm-1) [count = nc + 1 + r2] *)
              val nA = nc + 1 + r2
              val rA = nc + r2
              val matA = Vector.tabulate (rA, fn ri =>
                Vector.tabulate (nA, fn ci =>
                  let val c = ns + nu + ci in
                    if ri < nc then
                      if c < ns + nu + nc then
                        (if c - ns - nu = ri then List.nth (bidCyc, ri) else zeroI)
                      else if c = ns + nu + nc then
                        IntInf.~ (Vector.sub (#1 tuLog, ri))
                      else zeroI
                    else
                      let val sIdx = ri - nc in
                        if c < ns + nu + nc then zeroI
                        else if c = ns + nu + nc then
                          let
                            val argBall = Vector.sub (#2 tuLog, r1 + r2 + sIdx)
                            val scaled = RealBall.mul pWork (RealBall.fromIntInf wK, RealBall.neg argBall)
                          in
                            case RealBall.roundInt scaled of
                              SOME v => v
                            | NONE => MathError.raiseError (MathError.Precision, "GChar.init",
                                        "insufficient precision for torsion unit argument")
                          end
                        else
                          if c - (ns + nu + nc + 1) = sIdx then wK else zeroI
                      end
                  end))
              val (_, uA) = colHnfWithTransform (rA, nA, matA)
              (* Lift uA to full nm x nm, dropping the single zero column at index rA (last col of uA) *)
              val colsStepA =
                let
                  val liftU = Vector.tabulate (nm, fn i =>
                    Vector.tabulate (nm - 1, fn j =>
                      if j < ns + nu then (if i = j then oneI else zeroI)
                      else if i < ns + nu then zeroI
                      else IntMat.sub (uA, i - ns - nu, j - ns - nu)))
                in
                  liftU
                end
              (* Step B: integer HNF on rows (0..ns+nc-1) across first (ns + nu + nc) cols *)
              val rB = ns + nc
              val nB = ns + nu + nc
              val matB = Vector.tabulate (rB, fn ri =>
                Vector.tabulate (nB, fn ci =>
                  let
                    fun sum (k, acc) =
                      if k >= nm then acc
                      else
                        let
                          val uVal = Vector.sub (Vector.sub (colsStepA, k), ci)
                        in
                          if uVal = zeroI then sum (k + 1, acc)
                          else sum (k + 1, IntInf.+ (acc, IntInf.* (m0IntEntry (ri, k), uVal)))
                        end
                  in
                    sum (0, zeroI)
                  end))
              val (_, uB) = colHnfWithTransform (rB, nB, matB)
              (* Multiply colsStepA (nm x (nm-1)) by diag(uB, I_{r2}) *)
              val uFull = IntMat.fromRows (Vector.tabulate (nm, fn i =>
                Vector.tabulate (nm - 1, fn j =>
                  if j >= nB then Vector.sub (Vector.sub (colsStepA, i), j)
                  else
                    let
                      fun sum (k, acc) =
                        if k >= nB then acc
                        else sum (k + 1, IntInf.+ (acc, IntInf.* (Vector.sub (Vector.sub (colsStepA, i), k),
                                                                  IntMat.sub (uB, k, j))))
                    in
                      sum (0, zeroI)
                    end)))
            in
              uFull
            end

      val m0Cols = Vector.tabulate (nm, getM0Col)
      (* M = M0 * u0 of size nm x (nm - 1) *)
      val mMat = Vector.tabulate (nm, fn i =>
        Vector.tabulate (nm - 1, fn j =>
          let
            fun sum (k, acc) =
              if k >= nm then acc
              else
                let val uVal = IntMat.sub (u0, k, j) in
                  if uVal = zeroI then sum (k + 1, acc)
                  else sum (k + 1, RealBall.add pWork (acc, RealBall.mul pWork (Vector.sub (Vector.sub (m0Cols, k), i),
                                                                                RealBall.fromIntInf uVal)))
                end
          in
            sum (0, RealBall.zero)
          end))

      (* Exact integer top-left H_tors = M[0..ns+nc-1, 0..ns+nc-1] computed directly in IntInf *)
      val n0 = ns + nc
      val hTors = IntMat.fromRows (Vector.tabulate (n0, fn i =>
        Vector.tabulate (n0, fn j =>
          let
            fun sum (k, acc) =
              if k >= nm then acc
              else
                let val uVal = IntMat.sub (u0, k, j) in
                  if uVal = zeroI then sum (k + 1, acc)
                  else sum (k + 1, IntInf.+ (acc, IntInf.* (m0IntEntry (i, k), uVal)))
                end
          in
            sum (0, zeroI)
          end)))
      val hTorsT = IntMat.transpose hTors
      val (snfCycRaw, uSnfRaw, uiSnfRaw) = snfWithLeftTransform hTorsT
      val keptIdxs =
        let
          fun go ([], _, acc) = List.rev acc
            | go (d :: ds, i, acc) = if IntInf.> (d, oneI) then go (ds, i + 1, i :: acc) else go (ds, i + 1, acc)
        in
          go (snfCycRaw, 0, [])
        end
      val cycTors = List.map (fn i => List.nth (snfCycRaw, i)) keptIdxs
      val ntors = List.length cycTors
      val uSnf = IntMat.fromRows (Vector.fromList (List.map (fn i =>
        Vector.tabulate (n0, fn j => IntMat.sub (uSnfRaw, i, j))) keptIdxs))
      val uiSnf = IntMat.fromCols (Vector.fromList (List.map (fn i =>
        Vector.tabulate (n0, fn j => IntMat.sub (uiSnfRaw, j, i))) keptIdxs))

      (* Drop redundant row n0 (= ns + nc) of M to form invertible (nm-1) x (nm-1) M_red *)
      val mRed = Vector.tabulate (nm - 1, fn i =>
        let val srcRow = if i < n0 then i else i + 1 in
          Vector.sub (mMat, srcRow)
        end)
      val mInvRed = ballMatInv (pWork, mRed)
      val mInv = Vector.tabulate (nm - 1, fn r =>
        let
          val rowPad = Vector.tabulate (nm, fn c =>
            if c < n0 then Vector.sub (Vector.sub (mInvRed, r), c)
            else if c = n0 then RealBall.zero
            else Vector.sub (Vector.sub (mInvRed, r), c - 1))
        in
          normalizePhiRow (pWork, r1, r2, ns, nc, rowPad)
        end)
      (* Exact rational inverse H_tors^{-1} for the first n0 rows, n0 cols *)
      val torsRatInv =
        if n0 = 0 then Vector.fromList []
        else
          let
            val hInv = Option.valOf (RatMat.invOpt (RatMat.fromIntMat hTors))
          in
            Vector.tabulate (n0, fn i =>
              Vector.tabulate (n0, fn j => RatMat.sub (hInv, i, j)))
          end
      val nfree = nm - 1 - n0
      val _ = n
      val _ = nalg
    in
      (u0, mInv, torsRatInv, ntors, nfree, cycTors, uSnf, uiSnf)
    end

  fun computeCmAlgBasis (prec : int, nf : Nf.t, mInv : RealBall.t vector vector,
                         ns : int, nc : int, ntors : int, nfree : int, u0 : IntMat.t)
      : int * Rational.t vector vector =
    let
      val (r1, r2) = Nf.sign nf
      val n0 = ns + nc
      val pWork = Int.max (prec, 128) + 64
    in
      if r1 > 0 orelse r2 = 0 then (0, Vector.fromList [])
      else if r2 = 1 then
        (* Imaginary quadratic: the 1 free generator IS algebraic *)
        (1, Vector.fromList [Vector.fromList [Rational.one]])
      else
        case Nf.subfieldsCm nf of
          NONE => (0, Vector.fromList [])
        | SOME (pCm, embCm) =>
            let
              val mDeg = IntPoly.degree pCm div 2
              val nfCm = Nf.init {poly = pCm, prec = pWork, partialMaxOrder = true}
              val rtsK = Nf.roots nf
              val rtsCm = Nf.roots nfCm
              fun evalRatC (p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
                let
                  val d = RatPoly.degree p
                  fun go (i, acc) =
                    if i < 0 then acc
                    else
                      let val ci = ComplexBall.fromRational pWork (RatPoly.coeff (p, i)) in
                        go (i - 1, ComplexBall.add pWork (ComplexBall.mul pWork (acc, z), ci))
                      end
                in
                  if d < 0 then ComplexBall.zero else go (d, ComplexBall.zero)
                end
              (* For each complex embedding a of K_cm, build vector in Z^{r2} of +/-1 occurrences *)
              val vCm = Vector.tabulate (mDeg, fn a =>
                let val ra = Vector.sub (rtsCm, a) in
                  Vector.tabulate (r2, fn j =>
                    let val img = evalRatC (embCm, Vector.sub (rtsK, j)) in
                      if ComplexBall.overlaps (img, ra) then 1
                      else if ComplexBall.overlaps (img, ComplexBall.conj ra) then ~1
                      else 0
                    end)
                end)
              (* Look at free rows n0 .. n0+nfree-1 of mInv at columns (lEnd .. nm-1) [the r2 arg cols]
                 and columns (lStart .. lEnd-1) [the phi cols].
                 Actually, a free character sum c_j * row_{n0+j} is algebraic iff its phi part is 0,
                 i.e. sum c_j * (mInv[n0+j, phi]) = 0!
                 Compute rational relation space for phi = 0 on free rows via CM embeddings! *)
              val lStart = n0
              val lEnd = n0 + r2
              val nm = lEnd + r2
              (* Build matrix of phi entries of free rows: r2 x nfree *)
              val phiMat = Vector.tabulate (r2 - 1, fn r =>
                Vector.tabulate (nfree, fn c => Vector.sub (Vector.sub (mInv, n0 + c), lStart + r)))
              (* Use high-precision integer nullspace on scaled phiMat or V_cm arg projection:
                 Specifically, for each row of vCm, solve c in Z^{nfree} with c . arg_rows = vCm_a *)
              val argFree = Vector.tabulate (nfree, fn j =>
                Vector.tabulate (r2, fn s => Vector.sub (Vector.sub (mInv, n0 + j), lEnd + s)))
              (* Each free row has rational or real entries; algebraic combinations lie in span(vCm) on arg
                 and 0 on phi! Solve argFree^T * c = vCm_a via least-squares / Gaussian elimination *)
              val _ = phiMat
              val _ = argFree
              val _ = nm
              val _ = u0
              (* Solve [phiMat; argFree_nonCm] * c = 0 or match vCm directly on arg + 0 on phi *)
              val freeBasisList =
                let
                  (* Check integer combinations of free rows matching vCm_a in arg and 0 in phi:
                     Since mInv[n0..n0+nfree-1, lEnd..nm-1] is invertible after appending phi,
                     let M_free (nfree x nfree) = [phi[0..r2-2], arg[0..r2-1]]^T;
                     invert M_free and take rows corresponding to arg! *)
                  val mFree = Vector.tabulate (nfree, fn i =>
                    Vector.tabulate (nfree, fn j =>
                      if i < r2 - 1 then Vector.sub (Vector.sub (mInv, n0 + j), lStart + i)
                      else Vector.sub (Vector.sub (mInv, n0 + j), lEnd + (i - (r2 - 1)))))
                  val mFreeInv = ballMatInv (pWork, mFree)
                  (* mFree * c = [0; vCm_a] => c = mFree^{-1} * [0; vCm_a] *)
                  fun colOfInv i = Vector.tabulate (nfree, fn r => Vector.sub (Vector.sub (mFreeInv, r), i))
                  fun solveTarget (tVec : int vector) : Rational.t vector option =
                    let
                      val cs = Vector.tabulate (nfree, fn j =>
                        let
                          fun sum (s, acc) =
                            if s >= r2 then acc
                            else
                              let
                                val ts = Vector.sub (tVec, s)
                                val entry = Vector.sub (colOfInv (r2 - 1 + s), j)
                              in
                                if ts = 0 then sum (s + 1, acc)
                                else sum (s + 1, RealBall.add pWork (acc, RealBall.mul pWork (RealBall.fromInt ts, entry)))
                              end
                        in
                          sum (0, RealBall.zero)
                        end)
                      (* Rationalize each entry with small denominator *)
                      fun toRatB b =
                        let val r = BallAnalysis.bestAppr (b, IntInf.fromInt 1024) in
                          if RealBall.contains (b, RealBall.fromRational pWork r) then SOME r
                          else NONE
                        end
                      fun collect (j, acc) =
                        if j >= nfree then SOME (Vector.fromList (List.rev acc))
                        else
                          case toRatB (Vector.sub (cs, j)) of
                            SOME r => collect (j + 1, r :: acc)
                          | NONE => NONE
                    in
                      collect (0, [])
                    end
                  val rawCols = List.mapPartial (fn a => solveTarget (Vector.sub (vCm, a)))
                    (List.tabulate (mDeg, fn i => i))
                  (* Clear denominators and HNF-reduce to primitive integral basis *)
                  val intCols = List.map (fn v =>
                    let
                      val lcmD = Vector.foldl (fn (q, acc) =>
                        let val d = Rational.den q val g = gcdInf (acc, d)
                        in IntInf.* (IntInf.quot (acc, g), d) end) oneI v
                    in
                      Vector.map (fn q => Rational.num (Rational.* (q, Rational.fromIntInf lcmD))) v
                    end) rawCols
                in
                  if List.null intCols then []
                  else
                    let
                      val matC = IntMat.fromCols (Vector.fromList intCols)
                      val hC = IntMat.colHnf matC
                      val rk = IntMat.cols hC
                    in
                      List.tabulate (rk, fn j =>
                        Vector.tabulate (nfree, fn i => Rational.fromIntInf (IntMat.sub (hC, i, j))))
                    end
                end
            in
              (List.length freeBasisList, Vector.fromList freeBasisList)
            end
    end

  fun init (prec : int) (baseBnf : Bnf.t, modl : Ideal.modulus) : t =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.init", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128)
      val nf0 = Bnf.nf baseBnf
      val nf = Nf.newPrec (nf0, pWork)
      val (r1, _) = Nf.sign nf
      val (fIdl, archMask) = modl
      val (hF, denF) = Ideal.toMatrix fIdl
      val () =
        if IntMat.rows hF <> Nf.degree nf orelse IntMat.cols hF <> Nf.degree nf then
          MathError.raiseError (MathError.DimensionMismatch, "GChar.init",
            "modulus ideal degree does not match base field")
        else if isZeroIdl fIdl orelse denF <> oneI then
          MathError.raiseError (MathError.Domain, "GChar.init",
            "modulus ideal must be nonzero and integral")
        else if Vector.length archMask <> r1 then
          MathError.raiseError (MathError.DimensionMismatch, "GChar.init", "archMask length must equal r1")
        else ()
      val fFacs = Ideal.factor (nf, fIdl)
      val bid = Ideal.star (nf, modl)
      val {group = clGrp, gens = clGens} = Bnf.classGroup baseBnf
      val clCyc = AbelianGroup.invariants clGrp
      val ns = List.length clGens
      val sPairs = List.tabulate (ns, fn i =>
        let
          val gi = List.nth (clGens, i)
          val beta = Ideal.coprime (nf, gi, fIdl)
          val si = Ideal.mul (nf, Ideal.hnf (nf, [beta]), gi)
          val di = List.nth (clCyc, i)
          val powS = Ideal.pow (nf, si, di)
          val alpha =
            case #generator (Bnf.isPrincipal (baseBnf, powS)) of
              SOME a => a
            | NONE => MathError.raiseError (MathError.Domain, "GChar.init", "class generator power is not principal")
        in
          (si, alpha, beta)
        end)
      val sPrimes = Vector.fromList (List.map #1 sPairs)
      val sAlphas = Vector.fromList (List.map #2 sPairs)
      val sRatShifts = Vector.fromList (List.map #3 sPairs)
      val fus = Bnf.fundUnits baseBnf
      val (tuOrder, tuGen) = Bnf.torsionUnit baseBnf
      val (u0, mInv, torsRatInv, ntors, nfree, cycTors, uSnf, uiSnf) =
        buildMatrices (pWork, nf, bid, sAlphas, clCyc, fus, tuOrder, tuGen, NONE, 0)
      val (nalg, algFreeBasis) =
        computeCmAlgBasis (pWork, nf, mInv, ns, List.length (AbelianGroup.invariants (Ideal.bidGroup bid)),
                           ntors, nfree, u0)
      val fullCyc = cycTors @ List.tabulate (nfree, fn _ => zeroI)
    in
      {
        bnf = baseBnf,
        nf = nf,
        modl = modl,
        fFacs = fFacs,
        bid = bid,
        clCyc = clCyc,
        sPrimes = sPrimes,
        sAlphas = sAlphas,
        sRatShifts = sRatShifts,
        u0 = u0,
        mInv = mInv,
        torsRatInv = torsRatInv,
        ntors = ntors,
        nfree = nfree,
        nalg = nalg,
        cyc = fullCyc,
        uMat = uSnf,
        uInvMat = uiSnf,
        algFreeBasis = algFreeBasis,
        prec = pWork
      }
    end

  fun newPrec (gc : t, prec : int) : t =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.newPrec", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128)
      val nf = Nf.newPrec (#nf gc, pWork)
      val fus = Bnf.fundUnits (#bnf gc)
      val (tuOrder, tuGen) = Bnf.torsionUnit (#bnf gc)
      val (_, mInv, torsRatInv, _, _, _, _, _) =
        buildMatrices (pWork, nf, #bid gc, #sAlphas gc, #clCyc gc, fus, tuOrder, tuGen, SOME (#u0 gc), #nalg gc)
    in
      {
        bnf = #bnf gc,
        nf = nf,
        modl = #modl gc,
        fFacs = #fFacs gc,
        bid = #bid gc,
        clCyc = #clCyc gc,
        sPrimes = #sPrimes gc,
        sAlphas = #sAlphas gc,
        sRatShifts = #sRatShifts gc,
        u0 = #u0 gc,
        mInv = mInv,
        torsRatInv = torsRatInv,
        ntors = #ntors gc,
        nfree = #nfree gc,
        nalg = #nalg gc,
        cyc = #cyc gc,
        uMat = #uMat gc,
        uInvMat = #uInvMat gc,
        algFreeBasis = #algFreeBasis gc,
        prec = pWork
      }
    end

  fun isCoprimeToMod (gc : t, idl : Ideal.t) : bool =
    let val nf = #nf gc in
      List.all (fn (pr, _) => Ideal.valAt (nf, idl, pr) = 0) (#fFacs gc)
    end

  fun logInternal (prec : int, gc : t, idl : Ideal.t) : RealBall.t vector * RealBall.t =
    let
      val pWork = Int.max (prec, 128) + 64
      val nf = if pWork > #prec gc then Nf.newPrec (#nf gc, pWork) else #nf gc
      val () = checkNonZeroIdeal ("GChar.log", nf, idl)
      val {classCoords, ...} = Bnf.isPrincipal (#bnf gc, idl)
      val ns = Vector.length (#sPrimes gc)
      val prodS =
        let
          fun go (i, acc) =
            if i >= ns then acc
            else
              let val ai = List.nth (classCoords, i) in
                if ai = zeroI then go (i + 1, acc)
                else Ideal.mul (nf, acc, Ideal.pow (nf, Vector.sub (#sPrimes gc, i), ai))
              end
        in
          go (0, Ideal.fromInt (nf, oneI))
        end
      val quotIdl = Ideal.divI (nf, idl, prodS)
      val alpha =
        case #generator (Bnf.isPrincipal (#bnf gc, quotIdl)) of
          SOME a => a
        | NONE => MathError.raiseError (MathError.Domain, "GChar.log", "quotient ideal is not principal")
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup (#bid gc))
      val zm = if List.null bidCyc then [] else Ideal.log (nf, alpha, #bid gc)
      val arch = nfEmbedLog (pWork, nf, alpha)
      val normIdl = Ideal.norm (nf, idl)
      val logNorm = RealElem.ln pWork (RealBall.fromRational pWork normIdl)
      val vPart = Vector.fromList (List.map RealBall.fromIntInf classCoords)
      val zmPart = Vector.fromList (List.map (fn x => RealBall.fromIntInf (IntInf.~ x)) zm)
      val archPart = Vector.map RealBall.neg arch
    in
      (Vector.concat [vPart, zmPart, archPart], logNorm)
    end

  fun log (prec : int) (gc : t, idl : Ideal.t) : RealBall.t vector =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.log", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128) + 64
      val (vec, logNorm) = logInternal (prec, gc, idl)
      val normComp = RealBall.divide pWork (logNorm, RealConst.tau pWork)
    in
      Vector.concat [vec, Vector.fromList [normComp]]
    end

  fun dualLogParts (prec : int, gc0 : t, c : chi) : RealBall.t vector * RealBall.t =
    let
      val pWork = Int.max (prec, 128) + 64
      val gc = if prec > #prec gc0 then newPrec (gc0, prec) else gc0
      val ntors = #ntors gc
      val nfree = #nfree gc
      val ns = Vector.length (#sPrimes gc)
      val nc = List.length (AbelianGroup.invariants (Ideal.bidGroup (#bid gc)))
      val n0 = ns + nc
      val () =
        if List.length (#coords c) <> ntors + nfree then
          MathError.raiseError (MathError.DimensionMismatch, "GChar.dualLog", "character coordinate length mismatch")
        else ()
      val coordsVec = Vector.fromList (#coords c)
      (* Internal coordinates: (Ui * c_tors, c_free) *)
      val torsInt = Vector.tabulate (n0, fn i =>
        let
          fun sum (j, acc) =
            if j >= ntors then acc
            else sum (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (#uInvMat gc, i, j),
                                                      Vector.sub (coordsVec, j))))
        in
          sum (0, zeroI)
        end)
      val mInv = #mInv gc
      val nm = if Vector.length mInv = 0 then ns + nc + 1 else Vector.length (Vector.sub (mInv, 0))
      val vec = Vector.tabulate (nm, fn col =>
        let
          fun sumTors (r, acc) =
            if r >= n0 then acc
            else
              let val v = Vector.sub (torsInt, r) in
                if v = zeroI then sumTors (r + 1, acc)
                else sumTors (r + 1, RealBall.add pWork (acc,
                  RealBall.mul pWork (RealBall.fromIntInf v, Vector.sub (Vector.sub (mInv, r), col))))
              end
          fun sumFree (r, acc) =
            if r >= nfree then acc
            else
              let val v = Vector.sub (coordsVec, ntors + r) in
                if v = zeroI then sumFree (r + 1, acc)
                else sumFree (r + 1, RealBall.add pWork (acc,
                  RealBall.mul pWork (RealBall.fromIntInf v, Vector.sub (Vector.sub (mInv, n0 + r), col))))
              end
          val raw = sumFree (0, sumTors (0, RealBall.zero))
        in
          if col < n0 then fracPartBall (pWork, raw) else raw
        end)
    in
      (vec, RealBall.fromRational pWork (#normS c))
    end

  fun dualLog (prec : int) (gc : t, c : chi) : RealBall.t vector =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.dualLog", "precision must be positive")
        else ()
      val (vec, sBall) = dualLogParts (prec, gc, c)
    in
      Vector.concat [vec, Vector.fromList [sBall]]
    end

  fun eval (prec : int) (gc : t, c : chi, idl : Ideal.t) : ComplexBall.t =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.eval", "precision must be positive")
        else ()
      val () = checkNonZeroIdeal ("GChar.eval", #nf gc, idl)
    in
      if not (isCoprimeToMod (gc, idl)) then ComplexBall.zero
      else
        let
          val pWork = Int.max (prec, 128) + 64
          val (dl, sBall) = dualLogParts (pWork, gc, c)
          val (lx, logNorm) = logInternal (pWork, gc, idl)
          val nm = Vector.length dl
          val phaseSum =
            let
              fun go (i, acc) =
                if i >= nm then acc
                else go (i + 1, RealBall.add pWork (acc,
                  RealBall.mul pWork (Vector.sub (dl, i), Vector.sub (lx, i))))
            in
              go (0, RealBall.zero)
            end
          val phaseMod1 = fracPartBall (pWork, phaseSum)
          val unitPhase = ComplexElem.expPiI pWork (ComplexBall.fromRealBall (RealBall.mul2Exp (phaseMod1, oneI)))
          (* Norm factor: exp(-s * log N(idl)) *)
          val normExp = RealBall.neg (RealBall.mul pWork (sBall, logNorm))
          val normFactor = RealElem.exp pWork normExp
        in
          ComplexBall.scale pWork (normFactor, unitPhase)
        end
    end

  fun conductor (gc : t, c : chi) : Ideal.t =
    let
      val nf = #nf gc
      val ns = Vector.length (#sPrimes gc)
      val ntors = #ntors gc
      val nfree = #nfree gc
      val coordsVec = Vector.fromList (#coords c)
      val bid = #bid gc
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val nc = List.length bidCyc
      val n0 = ns + nc
      val () =
        if List.length (#coords c) <> ntors + nfree then
          MathError.raiseError (MathError.DimensionMismatch, "GChar.conductor",
            "character coordinate length mismatch")
        else ()
      val torsInt = Vector.tabulate (n0, fn i =>
        let
          fun sum (j, acc) =
            if j >= ntors then acc
            else sum (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (#uInvMat gc, i, j),
                                                      Vector.sub (coordsVec, j))))
        in
          sum (0, zeroI)
        end)
      val allFreeZero =
        let
          fun chk i = if i >= nfree then true else Vector.sub (coordsVec, ntors + i) = zeroI andalso chk (i + 1)
        in
          chk 0
        end
      (* Exact finite bid character coordinates dl[ns + j] in (1/bidCyc[j]) * Z / Z *)
      val dlBidRats : Rational.t vector =
        if nc = 0 then Vector.fromList []
        else if allFreeZero then
          Vector.tabulate (nc, fn j =>
            let
              val col = ns + j
              fun sumTors (r, acc) =
                if r >= n0 then acc
                else
                  let
                    val v = Vector.sub (torsInt, r)
                    val e = Vector.sub (Vector.sub (#torsRatInv gc, r), col)
                  in
                    sumTors (r + 1, Rational.+ (acc, Rational.* (Rational.fromIntInf v, e)))
                  end
              val rSum = sumTors (0, Rational.zero)
              val numMod = IntInf.mod (Rational.num rSum, Rational.den rSum)
            in
              Rational.make (numMod, Rational.den rSum)
            end)
        else
          let
            val bidCycVec = Vector.fromList bidCyc
            fun extractAt (pTry : int) : Rational.t vector =
              let
                val (dlVec, _) = dualLogParts (pTry, gc, c)
                fun collect (j, acc) =
                  if j >= nc then SOME (Vector.fromList (List.rev acc))
                  else
                    let
                      val cj = Vector.sub (bidCycVec, j)
                      val scaled = RealBall.mul (pTry + 64) (RealBall.fromIntInf cj, Vector.sub (dlVec, ns + j))
                    in
                      case RealBall.roundInt scaled of
                        SOME kv =>
                          if RealBall.containsInt (scaled, kv) then
                            collect (j + 1, Rational.make (IntInf.mod (kv, cj), cj) :: acc)
                          else NONE
                      | NONE => NONE
                    end
              in
                case collect (0, []) of
                  SOME v => v
                | NONE =>
                    if pTry >= 2048 then
                      MathError.raiseError (MathError.Precision, "GChar.conductor",
                        "insufficient precision to recover exact finite character coordinates")
                    else extractAt (pTry * 2)
              end
          in
            extractAt (Int.max (#prec gc, 128))
          end
      val fFacs = #fFacs gc
      fun primeConductor ((pr, e) : Nf.prime_ideal * int) : int =
        let
          fun charValOnElt (elt : Nf.elt) : Rational.t =
            let
              val lg = Vector.fromList (Ideal.log (nf, elt, bid))
              fun sum (j, acc) =
                if j >= nc then acc
                else
                  let
                    val dlj = Vector.sub (dlBidRats, j)
                    val lj = Vector.sub (lg, j)
                  in
                    sum (j + 1, Rational.+ (acc, Rational.* (dlj, Rational.fromIntInf lj)))
                  end
            in
              sum (0, Rational.zero)
            end
          fun isRatInt q = Rational.den q = oneI
          val otherCongs = List.mapPartial (fn (pr2, e2) =>
            if samePrime (nf, pr2, pr) then NONE else SOME (pr2, e2, Nf.one nf)) fFacs
          val (r1Sign, _) = Nf.sign nf
          val signPos = if r1Sign = 0 then NONE else SOME (Vector.tabulate (r1Sign, fn _ => 1))
          fun liftLocal elt =
            if List.null otherCongs andalso not (Option.isSome signPos) then elt
            else Ideal.chinese (nf, (pr, e, elt) :: otherCongs, signPos)
          fun testLevel k =
            if k = 0 then
              let
                val peIdl = Ideal.pow (nf, Ideal.fromPrime (nf, pr), IntInf.fromInt e)
                val (r1, _) = Nf.sign nf
                val archZ = Vector.tabulate (r1, fn _ => false)
                val bidPr = Ideal.star (nf, (peIdl, archZ))
              in
                List.all (fn g => isRatInt (charValOnElt (liftLocal g))) (Ideal.bidGens bidPr)
              end
            else
              let
                val prK = Ideal.pow (nf, Ideal.fromPrime (nf, pr), IntInf.fromInt k)
                val (hMat, denom) = Ideal.toMatrix prK
                val dDeg = IntMat.rows hMat
                val nCols = IntMat.cols hMat
                val denRat = Rational.fromIntInf denom
                fun checkCol j =
                  if j >= nCols then true
                  else
                    let
                      val bj = Nf.fromCoords (Vector.tabulate (dDeg, fn i =>
                        Rational./ (Rational.fromIntInf (IntMat.sub (hMat, i, j)), denRat)))
                      val g = Nf.eltAdd (nf, Nf.one nf, bj)
                    in
                      isRatInt (charValOnElt (liftLocal g)) andalso checkCol (j + 1)
                    end
              in
                checkCol 0
              end
          fun findMinK k =
            if k < 0 then 0
            else if testLevel k then findMinK (k - 1)
            else k + 1
        in
          findMinK (e - 1)
        end
    in
      Ideal.factorBack (nf, List.map (fn (pr, e) =>
        (Ideal.fromPrime (nf, pr), primeConductor (pr, e))) fFacs)
    end

  fun algebraic (gc : t, infType : int vector, finitePart : IntInf.int list) : chi =
    let
      val nf = #nf gc
      val (r1, r2) = Nf.sign nf
      val nPlaces = r1 + r2
      val ntors = #ntors gc
      val nfree = #nfree gc
      val len = Vector.length infType
      val pairs =
        if len = 2 * nPlaces then
          Vector.tabulate (nPlaces, fn i => (Vector.sub (infType, 2 * i), Vector.sub (infType, 2 * i + 1)))
        else if len = nPlaces then
          if r1 > 0 then
            Vector.tabulate (nPlaces, fn i =>
              let val w = Vector.sub (infType, i)
              in if i < r1 then (w, 0) else (w, w) end)
          else
            Vector.tabulate (nPlaces, fn i => (Vector.sub (infType, i), 0))
        else
          MathError.raiseError (MathError.DimensionMismatch, "GChar.algebraic",
            "infType length must equal r1+r2 or 2*(r1+r2)")
      val (p0, q0) = Vector.sub (pairs, 0)
      val w = p0 + q0
      val torsCyc = List.take (#cyc gc, ntors)
      val torsCoords = List.tabulate (ntors, fn i =>
        let val di = List.nth (torsCyc, i) in
          if i < List.length finitePart then IntInf.mod (List.nth (finitePart, i), di)
          else zeroI
        end)
    in
      if r1 > 0 then
        let
          val () =
            let
              fun chk i =
                if i >= nPlaces then ()
                else
                  let val (pi, qi) = Vector.sub (pairs, i) in
                    if i < r1 then
                      if pi + qi <> w then
                        MathError.raiseError (MathError.Domain, "GChar.algebraic",
                          "infinity weights p + q must be constant across real places")
                      else chk (i + 1)
                    else
                      if pi <> w orelse qi <> w then
                        MathError.raiseError (MathError.Domain, "GChar.algebraic",
                          "non-totally-complex algebraic character must have p=q=w at complex places")
                      else chk (i + 1)
                  end
            in
              chk 0
            end
          val freeZero = List.tabulate (nfree, fn _ => zeroI)
        in
          {coords = torsCoords @ freeZero, normS = Rational.fromInt (~w)}
        end
      else
        let
          val () = Vector.app (fn (pi, qi) =>
            if pi + qi <> w then
              MathError.raiseError (MathError.Domain, "GChar.algebraic",
                "infinity weights p + q must be constant")
            else ()) pairs
          val pWork = Int.max (#prec gc, 128) + 64
          val n0 = Vector.length (#sPrimes gc) + List.length (AbelianGroup.invariants (Ideal.bidGroup (#bid gc)))
          val lEnd = n0 + r2
          val kReq = Vector.tabulate (r2, fn i =>
            let val (pi, qi) = Vector.sub (pairs, i) in qi - pi end)
          val mInv = #mInv gc
          (* Solve sum_{j=0}^{nfree-1} x_j * mInv[n0 + j, lEnd + s] = kReq[s] and phi = 0 *)
          val mFree = Vector.tabulate (nfree, fn i =>
            Vector.tabulate (nfree, fn j =>
              if i < r2 - 1 then Vector.sub (Vector.sub (mInv, n0 + j), n0 + i)
              else Vector.sub (Vector.sub (mInv, n0 + j), lEnd + (i - (r2 - 1)))))
          val mFreeInv = ballMatInv (pWork, mFree)
          fun colInv i = Vector.tabulate (nfree, fn r => Vector.sub (Vector.sub (mFreeInv, r), i))
          val freeSol = Vector.tabulate (nfree, fn j =>
            let
              fun sum (s, acc) =
                if s >= r2 then acc
                else
                  sum (s + 1, RealBall.add pWork (acc, RealBall.mul pWork (RealBall.fromInt (Vector.sub (kReq, s)),
                                                                          Vector.sub (colInv (r2 - 1 + s), j))))
              val valBall = sum (0, RealBall.zero)
            in
              case RealBall.roundInt valBall of
                SOME v =>
                  if RealBall.contains (valBall, RealBall.fromIntInf v) then v
                  else MathError.raiseError (MathError.Domain, "GChar.algebraic",
                         "no algebraic Grossencharacter exists for the given infinity type")
              | NONE =>
                  MathError.raiseError (MathError.Domain, "GChar.algebraic",
                    "no algebraic Grossencharacter exists for the given infinity type")
            end)
          val freeList = List.tabulate (nfree, fn j => Vector.sub (freeSol, j))
        in
          {coords = torsCoords @ freeList, normS = Rational.make (IntInf.fromInt (~w), twoI)}
        end
    end

  fun isAlgebraic (gc : t, c : chi) : int vector option =
    let
      val nf = #nf gc
      val (r1, r2) = Nf.sign nf
      val pWork = Int.max (#prec gc, 128) + 64
      val (dl, sBall) = dualLogParts (pWork, gc, c)
    in
      if r1 > 0 then
        if Rational.den (#normS c) <> oneI then NONE
        else
          let
            val ntors = #ntors gc
            val nfree = #nfree gc
            val coordsVec = Vector.fromList (#coords c)
            val allFreeZ =
              let fun chk i = if i >= nfree then true else Vector.sub (coordsVec, ntors + i) = zeroI andalso chk (i + 1)
              in chk 0 end
          in
            if not allFreeZ then NONE
            else
              let
                val w = IntInf.toInt (IntInf.~ (Rational.num (#normS c)))
                val _ = sBall
              in
                SOME (Vector.tabulate (2 * (r1 + r2), fn idx =>
                  let val i = idx div 2 val isQ = idx mod 2 = 1 in
                    if i < r1 then (if isQ then 0 else w)
                    else w
                  end))
              end
          end
      else
        let
          val sDoubled = Rational.* (Rational.fromInt (~2), #normS c)
        in
          if Rational.den sDoubled <> oneI then NONE
          else
            let
              val w = Rational.num sDoubled
              val n0 = Vector.length (#sPrimes gc) + List.length (AbelianGroup.invariants (Ideal.bidGroup (#bid gc)))
              val lStart = n0
              val lEnd = n0 + r2
              (* Check phi entries are all zero *)
              val phiZero =
                let
                  fun chk i =
                    if i >= lEnd then true
                    else RealBall.containsZero (Vector.sub (dl, i)) andalso chk (i + 1)
                in
                  chk lStart
                end
            in
              if not phiZero then NONE
              else
                let
                  val wMod2 = IntInf.mod (w, twoI)
                  fun parseK (s, acc) =
                    if s >= r2 then SOME (List.rev acc)
                    else
                      case RealBall.roundInt (Vector.sub (dl, lEnd + s)) of
                        NONE => NONE
                      | SOME ks =>
                          if not (RealBall.contains (Vector.sub (dl, lEnd + s), RealBall.fromIntInf ks)) then NONE
                          else if IntInf.mod (IntInf.+ (w, ks), twoI) <> zeroI then NONE
                          else
                            let
                              val ps = IntInf.toInt (IntInf.quot (IntInf.- (w, ks), twoI))
                              val qs = IntInf.toInt w - ps
                            in
                              parseK (s + 1, qs :: ps :: acc)
                            end
                  val _ = wMod2
                in
                  case parseK (0, []) of
                    NONE => NONE
                  | SOME pqFlat => SOME (Vector.fromList pqFlat)
                end
            end
        end
    end

  fun localComponent (prec : int) (gc : t, c : chi, pr : Nf.prime_ideal, x : Nf.elt) : ComplexBall.t =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.localComponent", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128) + 64
      val nf = if pWork > #prec gc then Nf.newPrec (#nf gc, pWork) else #nf gc
      val () =
        if Vector.length (Nf.toCoords x) <> Nf.degree nf then
          MathError.raiseError (MathError.DimensionMismatch, "GChar.localComponent",
            "element degree does not match base field")
        else ()
      val v =
        case Nf.eltVal (nf, x, pr) of
          SOME k => k
        | NONE => MathError.raiseError (MathError.DivByZero, "GChar.localComponent", "element is zero")
      val fFacs = #fFacs gc
      val prMatch = List.find (fn (q, _) => samePrime (nf, q, pr)) fFacs
    in
      case prMatch of
        NONE =>
          let val valPr = eval pWork (gc, c, Ideal.fromPrime (nf, pr)) in
            ComplexBall.powInt pWork (valPr, IntInf.fromInt v)
          end
      | SOME (_, e) =>
          let
            val (r1, _) = Nf.sign nf
            val archOnes = Vector.tabulate (r1, fn _ => 1)
            val pi =
              case Nf.eltVal (nf, #gen pr, pr) of
                SOME 1 => #gen pr
              | _ => Ideal.appr (nf, Ideal.fromPrime (nf, pr))
            val uElt =
              if v = 0 then x
              else Nf.eltDiv (nf, x, Nf.eltPow (nf, pi, IntInf.fromInt v))
            val uNum =
              let
                val peIdl = Ideal.pow (nf, Ideal.fromPrime (nf, pr), IntInf.fromInt e)
                val (peHnf, _) = Ideal.toMatrix peIdl
                val archZ = Vector.tabulate (r1, fn _ => false)
                val bidPr = Ideal.star (nf, (peIdl, archZ))
                val lgPr = Ideal.log (nf, uElt, bidPr)
                val gensPr = Ideal.bidGens bidPr
              in
                ListPair.foldl (fn (g, ex, acc) =>
                  if ex = zeroI then acc
                  else Nf.eltReduce (nf, Nf.eltMul (nf, acc, eltPowModHnf (nf, g, ex, peHnf)), peHnf))
                  (Nf.one nf) (gensPr, lgPr)
              end
            val otherCongs = List.mapPartial (fn (pr2, e2) =>
              if samePrime (nf, pr2, pr) then NONE else SOME (pr2, e2, Nf.one nf)) fFacs
            val (dl, sBall) = dualLogParts (pWork, gc, c)
            val ns = Vector.length (#sPrimes gc)
            val bid = #bid gc
            val nc = List.length (AbelianGroup.invariants (Ideal.bidGroup bid))
            fun unitChar (uInt : Nf.elt) : ComplexBall.t =
              let
                val uLift = Ideal.chinese (nf, (pr, e, uInt) :: otherCongs, SOME archOnes)
                val lg = Vector.fromList (Ideal.log (nf, uLift, bid))
                fun sum (j, acc) =
                  if j >= nc then acc
                  else sum (j + 1, RealBall.add pWork (acc,
                    RealBall.mul pWork (Vector.sub (dl, ns + j), RealBall.fromIntInf (Vector.sub (lg, j)))))
                val theta = fracPartBall (pWork, sum (0, RealBall.zero))
              in
                ComplexElem.expPiI pWork (ComplexBall.fromRealBall (RealBall.mul2Exp (theta, oneI)))
              end
            val uVal = unitChar uNum
            val piVal =
              if v = 0 then ComplexBall.one
              else
                let
                  val piLift = Ideal.chinese (nf, (pr, e + 1, pi) :: otherCongs, SOME archOnes)
                  val piIdl = Ideal.hnf (nf, [piLift])
                  val aIdl = Ideal.divI (nf, piIdl, Ideal.fromPrime (nf, pr))
                  val chiA = eval pWork (gc, c, aIdl)
                  val arch = nfEmbedLog (pWork, nf, piLift)
                  val nArch = Vector.length arch
                  fun sumA (i, acc) =
                    if i >= nArch then acc
                    else sumA (i + 1, RealBall.add pWork (acc,
                      RealBall.mul pWork (Vector.sub (dl, ns + nc + i), Vector.sub (arch, i))))
                  val archPhase = ComplexElem.expPiI pWork (ComplexBall.fromRealBall
                    (RealBall.mul2Exp (fracPartBall (pWork, sumA (0, RealBall.zero)), oneI)))
                  val normPi = RealBall.abs (RealBall.fromRational pWork (Nf.eltNorm (nf, piLift)))
                  val normFac = RealElem.exp pWork
                    (RealBall.mul pWork (sBall, RealElem.ln pWork normPi))
                  val chiOoPi = ComplexBall.scale pWork (normFac, archPhase)
                in
                  ComplexBall.inv pWork (ComplexBall.mul pWork (chiA, chiOoPi))
                end
          in
            ComplexBall.mul pWork (uVal, ComplexBall.powInt pWork (piVal, IntInf.fromInt v))
          end
    end

  fun identify (prec : int) (gc : t, c : chi) : RealBall.t vector =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "GChar.identify", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128)
      val ntors = #ntors gc
      val nfree = #nfree gc
      val () =
        if List.length (#coords c) <> ntors + nfree then
          MathError.raiseError (MathError.DimensionMismatch, "GChar.identify",
            "character coordinate length mismatch")
        else ()
      val cycVec = Vector.fromList (#cyc gc)
      val cs = Vector.fromList (#coords c)
      val discBalls = Vector.tabulate (Vector.length cs, fn i =>
        let val v = Vector.sub (cs, i) in
          if i < ntors then RealBall.fromIntInf (IntInf.mod (v, Vector.sub (cycVec, i)))
          else RealBall.fromIntInf v
        end)
    in
      Vector.concat [discBalls, Vector.fromList [RealBall.fromRational pWork (#normS c)]]
    end
end
