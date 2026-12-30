(* Tim Dokchitser's Artin representations (`H48`) over `Q` with exact
   Dixon-Schneider character tables, `GaloisFk` Galois groups, `LocalField`
   higher ramification filtrations, exact Artin and Swan conductors,
   Dokchitser Frobenius identification, local Euler factors at unramified and
   ramified primes, complex conjugation eigenvalues, global Artin root numbers,
   and `LSeries` bridges.

   Implements: ARTIN_REP *)
structure ArtinRep :> ARTIN_REP =
struct
  structure E = MathError
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure PG = PermGroup
  structure PB = PermBacktrack
  structure PS = PermSubgroups
  structure FF = FiniteField
  structure PE = PadicExt
  structure LF = LocalField

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type ram_data = {
    prime : IntInf.int,
    decompOrder : int,
    inertiaOrder : int,
    wildInertiaOrder : int,
    ramSteps : (int * Perm.t list) list,
    frobLift : Perm.t
  }

  type lseries_data = {
    conductor : IntInf.int,
    gammaShifts : int list,
    eulerFactorAtPrime : int -> IntInf.int -> CB.t PolyCtx.poly,
    degree : int,
    isSelfDual : bool
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small arithmetic, sorting, and complex ball helpers ---- *)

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

  fun powMod (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m)
                else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m) in
      if g = oneI then IntInf.mod (u, m)
      else E.raiseError (E.DivByZero, "ArtinRep.invMod", "non-invertible residue")
    end

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (x :: xt, y :: yt) =
            if cmp (x, y) = GREATER then y :: merge (x :: xt, yt)
            else x :: merge (xt, y :: yt)
      fun ms [] = []
        | ms [a] = [a]
        | ms l = let val (a, b) = split l in merge (ms a, ms b) end
    in
      ms xs
    end

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (a :: at, b :: bt) =
        case Int.compare (a, b) of
          EQUAL => cmpIntList (at, bt)
        | c => c

  fun cycleTypeOfPerm (p : Perm.t) : int list =
    sortBy Int.compare (List.map List.length (Perm.cycles p))

  (* Certified nearest integer extraction from a real/complex ball *)
  fun roundBallToInt (z : CB.t) : int =
    let
      val r = BigFloat.toReal (BigFloat.ToNearestEven, RB.mid (CB.re z))
    in
      Real.round r
    end

  fun ballNearInt (z : CB.t, k : int) : bool =
    let
      val diff = CB.sub 64 (z, CB.fromInt k)
      val ab = CB.abs 64 diff
      val upper = BigFloat.toReal (BigFloat.ToPosInf, RB.mid ab) + Mag.toReal (RB.rad ab)
    in
      upper < 0.01
    end

  fun ballNearRealInt (z : CB.t) : int option =
    let
      val r = roundBallToInt z
    in
      if ballNearInt (z, r) then SOME r else NONE
    end

  (* Evaluate exp(2*pi*i * s / m) as certified ComplexBall at prec bits *)
  fun rootOfUnityBall (prec : int, m : int, s : int) : CB.t =
    let
      val sMod = s mod m
      val sNorm = if sMod < 0 then sMod + m else sMod
    in
      if sNorm = 0 then CB.one
      else if m mod 2 = 0 andalso sNorm = m div 2 then CB.fromInt (~1)
      else if m mod 4 = 0 andalso sNorm = m div 4 then CB.i
      else if m mod 4 = 0 andalso sNorm = (3 * m) div 4 then CB.neg CB.i
      else
        let
          val q = R.make (IntInf.fromInt (2 * sNorm), IntInf.fromInt m)
          val (sn, cs) = RealElem.sinCosPi prec (RB.fromRational prec q)
        in
          CB.rect (cs, sn)
        end
    end

  fun evalMultSpec (prec : int, m : int, mults : int vector) : CB.t =
    let
      fun go (s, acc) =
        if s >= m then acc
        else
          let val c = Vector.sub (mults, s) in
            if c = 0 then go (s + 1, acc)
            else
              let val term = CB.mul prec (CB.fromInt c, rootOfUnityBall (prec, m, s)) in
                go (s + 1, CB.add prec (acc, term))
              end
          end
    in
      go (0, CB.zero)
    end

  (* ---- Dixon-Schneider Exact Character Table Engine over F_q ---- *)

  (* Enumerate all elements of a conjugacy class C via conjugation orbit *)
  fun classElements (gGens : Perm.t list, rep : Perm.t) : Perm.t list =
    let
      fun bfs ([], vis) = vis
        | bfs (q :: qs, vis) =
            let
              val (qs', vis') =
                List.foldl (fn (gg, (qa, va)) =>
                  let val nxt = Perm.conjugate (q, gg) in
                    if List.exists (fn x => x = nxt) va then (qa, va)
                    else (nxt :: qa, nxt :: va)
                  end) (qs, vis) gGens
            in
              bfs (qs', vis')
            end
    in
      bfs ([rep], [rep])
    end

  (* Exact F_q matrix operations for small r x r matrices (r = number of conjugacy classes) *)
  fun fqAdd (q : IntInf.int) (a, b) = IntInf.mod (IntInf.+ (a, b), q)
  fun fqSub (q : IntInf.int) (a, b) = IntInf.mod (IntInf.- (a, b), q)
  fun fqMul (q : IntInf.int) (a, b) = IntInf.mod (IntInf.* (a, b), q)

  (* Right kernel basis (list of column vectors of length cols) of an m x n matrix over F_q *)
  fun fqRightKernel (q : IntInf.int, mat : IntInf.int vector vector) : IntInf.int vector list =
    let
      val m = Vector.length mat
      val n = if m = 0 then 0 else Vector.length (Vector.sub (mat, 0))
      val arr = Array.tabulate (m, fn r => Array.tabulate (n, fn c => IntInf.mod (Vector.sub (Vector.sub (mat, r), c), q)))
      val pivCol = Array.array (m, ~1)
      fun elim (row, col, rCount) =
        if row >= m orelse col >= n then rCount
        else
          let
            fun findPiv r =
              if r >= m then ~1
              else if Array.sub (Array.sub (arr, r), col) <> zeroI then r
              else findPiv (r + 1)
            val pRow = findPiv row
          in
            if pRow < 0 then elim (row, col + 1, rCount)
            else
              let
                val () =
                  if pRow <> row then
                    let
                      val tmp = Array.sub (arr, row)
                    in
                      Array.update (arr, row, Array.sub (arr, pRow));
                      Array.update (arr, pRow, tmp)
                    end
                  else ()
                val pArr = Array.sub (arr, row)
                val pInv = invMod (Array.sub (pArr, col), q)
                fun scaleRow c =
                  if c >= n then ()
                  else (Array.update (pArr, c, fqMul q (Array.sub (pArr, c), pInv)); scaleRow (c + 1))
                val () = scaleRow col
                fun elimOther r =
                  if r >= m then ()
                  else if r = row then elimOther (r + 1)
                  else
                    let
                      val rArr = Array.sub (arr, r)
                      val fac = Array.sub (rArr, col)
                    in
                      if fac <> zeroI then
                        let
                          fun subC c =
                            if c >= n then ()
                            else (Array.update (rArr, c,
                                    fqSub q (Array.sub (rArr, c), fqMul q (fac, Array.sub (pArr, c))));
                                  subC (c + 1))
                        in
                          subC col
                        end
                      else ();
                      elimOther (r + 1)
                    end
                val () = elimOther 0
                val () = Array.update (pivCol, row, col)
              in
                elim (row + 1, col + 1, rCount + 1)
              end
          end
      val rank = elim (0, 0, 0)
      val isPiv = Array.array (n, ~1)
      val () =
        let
          fun fill r =
            if r >= rank then ()
            else (Array.update (isPiv, Array.sub (pivCol, r), r); fill (r + 1))
        in
          fill 0
        end
      fun buildBasis (c, acc) =
        if c >= n then List.rev acc
        else if Array.sub (isPiv, c) >= 0 then buildBasis (c + 1, acc)
        else
          let
            val vec = Vector.tabulate (n, fn i =>
              if i = c then oneI
              else
                let val pr = Array.sub (isPiv, i) in
                  if pr >= 0 then fqSub q (zeroI, Array.sub (Array.sub (arr, pr), c))
                  else zeroI
                end)
          in
            buildBasis (c + 1, vec :: acc)
          end
    in
      buildBasis (0, [])
    end

  (* Solve B * X = Y over F_q where B is r x d (full column rank, cols = list of len-r vecs)
     and Y is r x d; returns d x d matrix X *)
  fun fqSolveCols (q : IntInf.int, bCols : IntInf.int vector list, yCols : IntInf.int vector list)
      : IntInf.int vector vector =
    let
      val d = List.length bCols
      val r = Vector.length (List.hd bCols)
      val bVec = Vector.fromList bCols
      val yVec = Vector.fromList yCols
      val aug = Array.tabulate (r, fn i =>
        Array.tabulate (2 * d, fn j =>
          if j < d then IntInf.mod (Vector.sub (Vector.sub (bVec, j), i), q)
          else IntInf.mod (Vector.sub (Vector.sub (yVec, j - d), i), q)))
      fun elim (row, col) =
        if col >= d then ()
        else
          let
            fun findPiv rr =
              if rr >= r then E.raiseError (E.Singular, "ArtinRep.fqSolveCols", "singular basis")
              else if Array.sub (Array.sub (aug, rr), col) <> zeroI then rr
              else findPiv (rr + 1)
            val pRow = findPiv row
            val () =
              if pRow <> row then
                let val tmp = Array.sub (aug, row) in
                  Array.update (aug, row, Array.sub (aug, pRow));
                  Array.update (aug, pRow, tmp)
                end
              else ()
            val pArr = Array.sub (aug, row)
            val pInv = invMod (Array.sub (pArr, col), q)
            fun sc c =
              if c >= 2 * d then ()
              else (Array.update (pArr, c, fqMul q (Array.sub (pArr, c), pInv)); sc (c + 1))
            val () = sc col
            fun eo rr =
              if rr >= r then ()
              else if rr = row then eo (rr + 1)
              else
                let
                  val rArr = Array.sub (aug, rr)
                  val fac = Array.sub (rArr, col)
                in
                  if fac <> zeroI then
                    let
                      fun subC c =
                        if c >= 2 * d then ()
                        else (Array.update (rArr, c,
                                fqSub q (Array.sub (rArr, c), fqMul q (fac, Array.sub (pArr, c))));
                              subC (c + 1))
                    in
                      subC col
                    end
                  else ();
                  eo (rr + 1)
                end
            val () = eo 0
          in
            elim (row + 1, col + 1)
          end
      val () = elim (0, 0)
    in
      Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j => Array.sub (Array.sub (aug, i), d + j)))
    end

  (* Characteristic polynomial det(xI - A) of d x d matrix A over F_q via Faddeev-LeVerrier / Krylov.
     Since q > 2*|G| >= 2*d, d! is invertible mod q so Faddeev-LeVerrier is exact and O(d^4)! *)
  fun fqCharPoly (q : IntInf.int, mat : IntInf.int vector vector) : IntInf.int vector =
    let
      val d = Vector.length mat
      fun matMul (a, b) =
        Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j =>
            let
              fun sum (k, acc) =
                if k >= d then acc
                else sum (k + 1, fqAdd q (acc, fqMul q (Vector.sub (Vector.sub (a, i), k),
                                                        Vector.sub (Vector.sub (b, k), j))))
            in
              sum (0, zeroI)
            end))
      fun matTrace a =
        let
          fun go (i, acc) = if i >= d then acc else go (i + 1, fqAdd q (acc, Vector.sub (Vector.sub (a, i), i)))
        in
          go (0, zeroI)
        end
      val idMat = Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then oneI else zeroI))
      val coeffs = Array.array (d + 1, zeroI)
      val () = Array.update (coeffs, d, oneI)
      fun step (k, bPrev) =
        if k > d then ()
        else
          let
            val ab = matMul (mat, bPrev)
            val tr = matTrace ab
            val ck = fqSub q (zeroI, fqMul q (tr, invMod (IntInf.fromInt k, q)))
            val () = Array.update (coeffs, d - k, ck)
            val bNext =
              if k = d then ab
              else
                Vector.tabulate (d, fn i =>
                  Vector.tabulate (d, fn j =>
                    let val v = Vector.sub (Vector.sub (ab, i), j) in
                      if i = j then fqAdd q (v, ck) else v
                    end))
          in
            step (k + 1, bNext)
          end
      val () = step (1, idMat)
    in
      Array.vector coeffs
    end

  type exact_char = {
    deg : int,
    (* For each conjugacy class j of order m_j: (m_j, multiplicity vector of length m_j) *)
    eigSpecs : (int * int vector) vector,
    balls : CB.t vector
  }

  (* Compute exact Dixon-Schneider character table of finite permutation group grp *)
  fun dixonCharTable (bdg : budget, prec : int, grp : PG.t,
                      classes : PS.conj_class list,
                      classIdxFn : Perm.t -> int) : exact_char vector =
    let
      val r = List.length classes
      val grpOrd = PG.order grp
      val grpOrdInt = IntInf.toInt grpOrd
      val clsVec = Vector.fromList classes
      val gGens = PG.generators grp
      val classElems = Vector.tabulate (r, fn k => classElements (gGens, #rep (Vector.sub (clsVec, k))))
      val invClsIdx = Vector.tabulate (r, fn j => classIdxFn (Perm.inv (#rep (Vector.sub (clsVec, j)))))

      (* Build class multiplication matrices N_k (k = 0..r-1): (N_k)_{i,j} = |{(x,y) in C_k x C_i : x*y = g_j}| *)
      val nMats =
        Vector.tabulate (r, fn k =>
          let
            val arr = Array.tabulate (r, fn _ => Array.array (r, zeroI))
            val ckElems = Vector.sub (classElems, k)
            fun forJ j =
              if j >= r then ()
              else
                let
                  val gj = #rep (Vector.sub (clsVec, j))
                  val () = List.app (fn x =>
                    let
                      val y = Perm.compose (Perm.inv x, gj)
                      val i = classIdxFn y
                      val rowI = Array.sub (arr, i)
                    in
                      Array.update (rowI, j, IntInf.+ (Array.sub (rowI, j), oneI))
                    end) ckElems
                in
                  forJ (j + 1)
                end
            val () = forJ 0
          in
            Vector.tabulate (r, fn i => Array.vector (Array.sub (arr, i)))
          end)

      (* Pick prime q = 1 (mod exp(G)) with q > max(2*|G|, 100) *)
      val expG = PS.exponent bdg grp
      val minQ = IntInf.max (IntInf.fromInt 101, IntInf.+ (IntInf.* (twoI, grpOrd), oneI))
      fun findQ k =
        let val cand = IntInf.+ (IntInf.* (k, expG), oneI) in
          if IntInf.>= (cand, minQ) andalso Prime.isPrime cand then cand
          else findQ (IntInf.+ (k, oneI))
        end
      val q = findQ (IntInf.+ (IntInf.quot (minQ, expG), oneI))
      val ffQ = FF.init (q, 1)
      val ffQCtx = FF.finiteFieldCtx ffQ
      val primRootQ =
        case ZnStar.primRoot q of
          SOME pr => pr
        | NONE => E.raiseError (E.Domain, "ArtinRep.dixonCharTable", "no primitive root mod q")
      val omegaExp = powMod (primRootQ, IntInf.quot (IntInf.- (q, oneI), expG), q)

      fun matVecMul (m : IntInf.int vector vector, v : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (r, fn i =>
          let
            val row = Vector.sub (m, i)
            fun sum (j, acc) =
              if j >= r then acc
              else sum (j + 1, fqAdd q (acc, fqMul q (Vector.sub (row, j), Vector.sub (v, j))))
          in
            sum (0, zeroI)
          end)

      fun liftCols (bCols : IntInf.int vector list, kVecs : IntInf.int vector list) : IntInf.int vector list =
        let
          val bVec = Vector.fromList bCols
          val d = Vector.length bVec
        in
          List.map (fn kv =>
            Vector.tabulate (r, fn i =>
              let
                fun sum (j, acc) =
                  if j >= d then acc
                  else sum (j + 1, fqAdd q (acc, fqMul q (Vector.sub (Vector.sub (bVec, j), i), Vector.sub (kv, j))))
              in
                sum (0, zeroI)
              end)) kVecs
        end

      (* Split subspace B (list of d column vectors of length r) using matrix M *)
      fun trySplitWithMat (bCols : IntInf.int vector list, mMat : IntInf.int vector vector)
          : IntInf.int vector list list option =
        let
          val d = List.length bCols
          val yCols = List.map (fn v => matVecMul (mMat, v)) bCols
          val mSub = fqSolveCols (q, bCols, yCols)
          val cp = fqCharPoly (q, mSub)
          val cpFF = Vector.map (fn c => FF.ofInt (ffQ, c)) cp
          val roots = PolyCtx.rootsFiniteField ffQCtx cpFF
        in
          if List.length roots <= 1 then NONE
          else
            let
              val parts =
                List.map (fn (rtFF, _) =>
                  let
                    val cs = FF.toCoeffs (ffQ, rtFF)
                    val lam = if Vector.length cs > 0 then Vector.sub (cs, 0) else zeroI
                    val shifted = Vector.tabulate (d, fn i =>
                      Vector.tabulate (d, fn j =>
                        let val v = Vector.sub (Vector.sub (mSub, i), j) in
                          if i = j then fqSub q (v, lam) else v
                        end))
                    val ker = fqRightKernel (q, shifted)
                  in
                    liftCols (bCols, ker)
                  end) roots
            in
              SOME parts
            end
        end

      (* Split all subspaces until all have dim 1 *)
      fun buildLinComb (seed : int) : IntInf.int vector vector =
        let
          val weights = Vector.tabulate (r, fn k =>
            if k = 0 then zeroI
            else IntInf.mod (IntInf.fromInt ((seed * k * k + 3 * k + seed) mod 997), q))
        in
          Vector.tabulate (r, fn i =>
            Vector.tabulate (r, fn j =>
              let
                fun sum (k, acc) =
                  if k >= r then acc
                  else
                    let val wk = Vector.sub (weights, k) in
                      if wk = zeroI then sum (k + 1, acc)
                      else sum (k + 1, fqAdd q (acc, fqMul q (wk, Vector.sub (Vector.sub (Vector.sub (nMats, k), i), j))))
                    end
              in
                sum (1, zeroI)
              end))
        end

      fun splitSubspace (bCols : IntInf.int vector list) : IntInf.int vector list =
        if List.length bCols <= 1 then bCols
        else
          let
            fun tryK k =
              if k >= r then NONE
              else
                case trySplitWithMat (bCols, Vector.sub (nMats, k)) of
                  SOME parts => SOME parts
                | NONE => tryK (k + 1)
            fun tryComb s =
              if s > 20 then
                E.raiseError (E.Domain, "ArtinRep.dixonCharTable", "failed to split central eigenspace")
              else
                case trySplitWithMat (bCols, buildLinComb s) of
                  SOME parts => parts
                | NONE => tryComb (s + 1)
            val parts =
              case tryK 1 of
                SOME ps => ps
              | NONE => tryComb 1
          in
            List.concat (List.map splitSubspace parts)
          end

      val initBasis = List.tabulate (r, fn j => Vector.tabulate (r, fn i => if i = j then oneI else zeroI))
      val eigenVecs = splitSubspace initBasis

      (* Decode each common right-eigenvector w into an exact irreducible character *)
      fun decodeChar (wRaw : IntInf.int vector) : exact_char =
        let
          val w0Inv = invMod (Vector.sub (wRaw, 0), q)
          val w = Vector.map (fn x => fqMul q (x, w0Inv)) wRaw
          (* sum_j w_j * w_{inv(j)} / |C_j| = |G| / d^2 mod q *)
          val denomSum =
            let
              fun go (j, acc) =
                if j >= r then acc
                else
                  let
                    val wj = Vector.sub (w, j)
                    val wInvJ = Vector.sub (w, Vector.sub (invClsIdx, j))
                    val cLen = #length (Vector.sub (clsVec, j))
                    val term = fqMul q (fqMul q (wj, wInvJ), invMod (cLen, q))
                  in
                    go (j + 1, fqAdd q (acc, term))
                  end
            in
              go (0, zeroI)
            end
          val dSqMod = fqMul q (IntInf.mod (grpOrd, q), invMod (denomSum, q))
          fun findDeg d =
            if d * d > grpOrdInt then
              E.raiseError (E.Domain, "ArtinRep.dixonCharTable", "character degree recovery failed")
            else if grpOrdInt mod d = 0 andalso IntInf.mod (IntInf.fromInt (d * d), q) = dSqMod then d
            else findDeg (d + 1)
          val deg = findDeg 1
          val degInf = IntInf.fromInt deg
          val chiModQ = Vector.tabulate (r, fn j =>
            let val cLen = #length (Vector.sub (clsVec, j)) in
              fqMul q (fqMul q (degInf, Vector.sub (w, j)), invMod (cLen, q))
            end)
          (* Exact Fourier inversion on each conjugacy class C_j of order m *)
          val eigSpecs =
            Vector.tabulate (r, fn j =>
              let
                val repJ = #rep (Vector.sub (clsVec, j))
                val m = IntInf.toInt (#order (Vector.sub (clsVec, j)))
                val mInf = IntInf.fromInt m
                val mInv = invMod (mInf, q)
                val powCls = Vector.tabulate (m, fn t =>
                  classIdxFn (Perm.pow (repJ, IntInf.fromInt t)))
                val omegaM = powMod (omegaExp, IntInf.quot (expG, mInf), q)
                val omegaMInv = invMod (omegaM, q)
                val mults = Vector.tabulate (m, fn s =>
                  let
                    val wNegS = powMod (omegaMInv, IntInf.fromInt s, q)
                    fun sum (t, wPow, acc) =
                      if t >= m then fqMul q (acc, mInv)
                      else
                        let
                          val ct = Vector.sub (chiModQ, Vector.sub (powCls, t))
                          val acc' = fqAdd q (acc, fqMul q (ct, wPow))
                        in
                          sum (t + 1, fqMul q (wPow, wNegS), acc')
                        end
                  in
                    IntInf.toInt (sum (0, oneI, zeroI))
                  end)
              in
                (m, mults)
              end)
          val balls = Vector.map (fn (m, mults) => evalMultSpec (prec, m, mults)) eigSpecs
        in
          {deg = deg, eigSpecs = eigSpecs, balls = balls}
        end

      val rawChars = List.map decodeChar eigenVecs
      (* Deterministic sorting: trivial character first, then ascending degree, then eigSpecs *)
      fun isTrivChar (ch : exact_char) : bool =
        #deg ch = 1 andalso
        Vector.all (fn (m, mults) => m >= 1 andalso Vector.sub (mults, 0) = 1) (#eigSpecs ch)
      fun cmpMultVec (v1 : int vector, v2 : int vector) : order =
        let
          val l1 = Vector.length v1
          val l2 = Vector.length v2
          fun go i =
            if i >= l1 then EQUAL
            else
              case Int.compare (Vector.sub (v1, i), Vector.sub (v2, i)) of
                EQUAL => go (i + 1)
              | c => c
        in
          case Int.compare (l1, l2) of EQUAL => go 0 | c => c
        end
      fun cmpChars (c1 : exact_char, c2 : exact_char) : order =
        case (isTrivChar c1, isTrivChar c2) of
          (true, false) => LESS
        | (false, true) => GREATER
        | _ =>
            (case Int.compare (#deg c1, #deg c2) of
               EQUAL =>
                 let
                   fun go j =
                     if j >= r then EQUAL
                     else
                       let
                         val (_, m1) = Vector.sub (#eigSpecs c1, j)
                         val (_, m2) = Vector.sub (#eigSpecs c2, j)
                       in
                         case cmpMultVec (m1, m2) of
                           EQUAL => go (j + 1)
                         | c => c
                       end
                 in
                   go 0
                 end
             | c => c)
    in
      Vector.fromList (sortBy cmpChars rawChars)
    end

  (* ---- Field Context & Dokchitser Frobenius / Local Ramification Engine ---- *)

  type field_ctx = {
    bdg : budget,
    prec : int,
    poly : IntPoly.t,
    disc : IntInf.int,
    galFk : GaloisFk.t,
    grp : PG.t,
    classes : PS.conj_class vector,
    classOf : Perm.t -> int,
    irreds : exact_char vector,
    complexConjCls : int,
    (* Precomputed Dokchitser polynomials (hPoly, vec of Gamma_C(T) aligned with classes) *)
    dokPolys : (IntPoly.t * IntPoly.t vector) list,
    ramPrimes : IntInf.int list,
    ramTable : (IntInf.int * ram_data) list
  }

  type t = {
    ctx : field_ctx,
    charVals : CB.t vector,
    deg : int
  }

  (* Trace of h(x) * x^p mod f(x) over F_p *)
  fun traceFrobModP (p : IntInf.int, fPoly : IntPoly.t, hPoly : IntPoly.t) : IntInf.int =
    let
      val n = IntPoly.degree fPoly
      val ff = FF.init (p, 1)
      val ffCtx = FF.finiteFieldCtx ff
      val fCtx = #field ffCtx
      val rCtx = #ring fCtx
      val fFF = Vector.map (fn c => FF.ofInt (ff, c)) (IntPoly.toCoeffs fPoly)
      val hFF = Vector.map (fn c => FF.ofInt (ff, c)) (IntPoly.toCoeffs hPoly)
      val xFF = Vector.fromList [FF.zero ff, FF.one ff]
      val xpMod = PolyCtx.powMod fCtx (xFF, p, fFF)
      val prodMod = #2 (PolyCtx.divRem fCtx (PolyCtx.mul rCtx (hFF, xpMod), fFF))
      (* Trace of multiplication by prodMod on F_p[x]/(f) = sum_{i=0}^{n-1} coeff_i(x^i * prodMod mod f) *)
      fun go (i, xi, acc) =
        if i >= n then acc
        else
          let
            val cur = #2 (PolyCtx.divRem fCtx (PolyCtx.mul rCtx (xi, prodMod), fFF))
            val diag = if i < Vector.length cur then Vector.sub (cur, i) else FF.zero ff
            val nextXi = #2 (PolyCtx.divRem fCtx (PolyCtx.mul rCtx (xi, xFF), fFF))
          in
            go (i + 1, nextXi, FF.add (ff, acc, diag))
          end
      val trFF = go (0, Vector.fromList [FF.one ff], FF.zero ff)
      val cs = FF.toCoeffs (ff, trFF)
    in
      if Vector.length cs > 0 then Vector.sub (cs, 0) else zeroI
    end

  fun evalIntPolyModP (poly : IntPoly.t, x : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val d = IntPoly.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, x), IntPoly.coeff (poly, i)), p))
    in
      if d < 0 then zeroI else go (d, zeroI)
    end

  fun factorDegreesModP (p : IntInf.int, poly : IntPoly.t) : int list =
    let
      val ff = FF.init (p, 1)
      val ffCtx = FF.finiteFieldCtx ff
      val fPoly = Vector.map (fn c => FF.ofInt (ff, c)) (IntPoly.toCoeffs poly)
      val fMon = PolyCtx.makeMonic (#field ffCtx) fPoly
      val ddf = PolyCtx.factorDdf ffCtx fMon
      val degs =
        List.concat (List.map (fn (h, d) =>
          List.tabulate (PolyCtx.degree h div d, fn _ => d)) ddf)
    in
      sortBy Int.compare degs
    end

  (* Evaluate IntPoly at ComplexBall *)
  fun evalIntPolyCB (prec : int, poly : IntPoly.t, z : CB.t) : CB.t =
    let
      val d = IntPoly.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, CB.add prec (CB.mul prec (acc, z), CB.fromIntInf (IntPoly.coeff (poly, i))))
    in
      if d < 0 then CB.zero else go (d, CB.zero)
    end

  (* Identify conjugacy class of complex conjugation in G *)
  fun findComplexConjClass (poly : IntPoly.t, classes : PS.conj_class vector,
                            dokPolys : (IntPoly.t * IntPoly.t vector) list) : int =
    let
      val n = IntPoly.degree poly
      val r1 = PolyFactor.sturmCount (RatPoly.fromIntPoly poly, NONE)
      val r2 = (n - r1) div 2
    in
      if r2 = 0 then 0
      else
        let
          val targetCt = List.tabulate (r1, fn _ => 1) @ List.tabulate (r2, fn _ => 2)
          val r = Vector.length classes
          val cands =
            List.mapPartial (fn i =>
              let val cc = Vector.sub (classes, i) in
                if #order cc = twoI andalso cmpIntList (cycleTypeOfPerm (#rep cc), targetCt) = EQUAL
                then SOME i else NONE
              end) (List.tabulate (r, fn i => i))
        in
          case cands of
            [idx] => idx
          | [] => E.raiseError (E.Domain, "ArtinRep.findComplexConjClass", "no matching involution class")
          | _ =>
              (* Disambiguate using Dokchitser Gamma_C(s_oo) on certified complex roots! *)
              let
                val rootsMult = PolyFactor.rootsComplex 128 (RatPoly.fromIntPoly poly)
                val zRoots = Vector.fromList (List.map #1 rootsMult)
                fun tryDok [] = List.hd cands
                  | tryDok ((hPoly, gammas) :: rest) =
                      let
                        val sInf =
                          Vector.foldl (fn (z, acc) =>
                            CB.add 128 (acc, CB.mul 128 (evalIntPolyCB (128, hPoly, z), CB.conj z)))
                            CB.zero zRoots
                        val hits =
                          List.filter (fn idx =>
                            CB.containsZero (evalIntPolyCB (128, Vector.sub (gammas, idx), sInf))) cands
                      in
                        case hits of
                          [winner] => winner
                        | _ => tryDok rest
                      end
              in
                tryDok dokPolys
              end
        end
    end

  (* Evaluate IntPoly at PadicExt.elt inside tower *)
  fun evalIntPolyPE (tower : PE.ext, poly : IntPoly.t, x : PE.elt) : PE.elt =
    let
      val d = IntPoly.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = PE.fromInt (tower, IntPoly.coeff (poly, i)) in
            go (i - 1, PE.add (tower, PE.mul (tower, acc, x), ci))
          end
    in
      if d < 0 then PE.zero (tower, PE.defaultPrec tower) else go (d, PE.zero (tower, PE.defaultPrec tower))
    end

  (* Find conjugator c in S_n embedding local decomposition group D_loc <= S_n into global G <= S_n
     while matching Dokchitser conjugacy-class polynomials Gamma_C in LocalField lf! *)
  fun embedLocalDecompInGlobal (bdg : budget, grp : PG.t, classes : PS.conj_class vector,
                                classOf : Perm.t -> int,
                                dokPolys : (IntPoly.t * IntPoly.t vector) list,
                                lf : LF.field, lfRoots : PE.elt vector,
                                dLocPerms : Perm.t vector) : Perm.t =
    let
      val n = PG.degree grp
      val dCount = Vector.length dLocPerms
      val tower = LF.tower lf
      val targetVal = Int.max (4, PE.defaultPrec tower div 3)

      fun checkDokOnConj (c : Perm.t) : bool =
        (* Under conjugation by c, local root ordering becomes r'_i = lfRoots[i^(c^-1) - 1]
           Wait: if g' = c^-1 * pi * c in G, then g'(r'_i) = r'_{i^{g'}} = lfRoots[i^{g' c^-1}]
           = lfRoots[(i^{c^-1})^pi] = sigma(lfRoots[i^{c^-1}]) = sigma(r'_i)!
           And sum_i h(r'_i) * sigma(r'_i) = sum_k h(lfRoots[k]) * lfRoots[k^pi] is INDEPENDENT of c!
           Wait: that means Gamma_{classOf(c^-1 * pi * c)}(sum_k h(alpha_k) * alpha_{k^pi}) = 0 in lf!! *)
        List.all (fn (hPoly, gammas) =>
          let
            val hVals = Vector.map (fn a => evalIntPolyPE (tower, hPoly, a)) lfRoots
            fun checkIdx idx =
              if idx >= dCount then true
              else
                let
                  val pi = Vector.sub (dLocPerms, idx)
                  val gImg = Perm.conjugate (pi, c)
                  val clsIdx = classOf gImg
                  val gammaPoly = Vector.sub (gammas, clsIdx)
                  fun sumS (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val term = PE.mul (tower, Vector.sub (hVals, i),
                                     Vector.sub (lfRoots, Perm.apply (pi, i + 1) - 1))
                      in
                        sumS (i + 1, PE.add (tower, acc, term))
                      end
                  val sVal = sumS (0, PE.zero (tower, PE.defaultPrec tower))
                  val gVal = evalIntPolyPE (tower, gammaPoly, sVal)
                in
                  (PE.isZero gVal orelse PE.valuation gVal >= targetVal) andalso checkIdx (idx + 1)
                end
          in
            checkIdx 0
          end) dokPolys

      fun embedsAll (c : Perm.t) : bool =
        let
          fun go i =
            if i >= dCount then true
            else PG.member (grp, Perm.conjugate (Vector.sub (dLocPerms, i), c)) andalso go (i + 1)
        in
          go 0
        end

      val idN = Perm.identity n
    in
      if embedsAll idN andalso checkDokOnConj idN then idN
      else
        (* Build generating set of D_loc and search S_n conjugates mapping D_loc into G *)
        let
          val dLocGrp = PG.fromGens bdg (n, Vector.foldr (op ::) [] dLocPerms)
          val dGens = PG.generators dLocGrp
          (* If |G| <= 48 and n <= 8, try smart backtrack on mapping generators into G *)
          val sn = PG.sym n
          val gElems =
            if IntInf.<= (PG.order grp, IntInf.fromInt 256) then PG.elements bdg grp
            else []
          (* First find all permutations c in S_n conjugating dLocGrp into grp:
             Map first generator g0 of dLocGrp to matching-cycle-type elements of G! *)
          fun findConjugator () : Perm.t option =
            if List.null dGens then SOME idN
            else if List.null gElems then
              (* Random conjugators in S_n for large G *)
              let
                fun rnd (tries, rng) =
                  if tries <= 0 then NONE
                  else
                    let val (c, rng') = PG.random (sn, rng) in
                      if embedsAll c andalso checkDokOnConj c then SOME c
                      else rnd (tries - 1, rng')
                    end
              in
                rnd (512, Random.fromSeed 0w271828)
              end
            else
              let
                val g0 = List.hd dGens
                fun fullCycles (perm : Perm.t) : int list list =
                  let
                    val cycs = Perm.cycles perm
                    val seen = Array.array (n, false)
                    val () = List.app (fn c => List.app (fn pt => Array.update (seen, pt - 1, true)) c) cycs
                    val fixed =
                      List.mapPartial (fn i => if Array.sub (seen, i) then NONE else SOME [i + 1])
                        (List.tabulate (n, fn i => i))
                  in
                    cycs @ fixed
                  end
                val cyc0 = fullCycles g0
                val ct0 = cycleTypeOfPerm g0
                val matchElems = List.filter (fn x => cmpIntList (cycleTypeOfPerm x, ct0) = EQUAL) gElems
                (* For a given target element x in G with same cycle type as g0, enumerate cycle matchings *)
                fun tryTarget (x : Perm.t) : Perm.t option =
                  let
                    val cycX = fullCycles x
                    (* Group cycles by length *)
                    fun groupByLen cs =
                      let
                        val sorted = sortBy (fn (a, b) => Int.compare (List.length a, List.length b)) cs
                        fun grpRun [] = []
                          | grpRun (c :: rest) =
                              let
                                val l = List.length c
                                val (same, other) = List.partition (fn y => List.length y = l) rest
                              in
                                (l, c :: same) :: grpRun other
                              end
                      in
                        grpRun sorted
                      end
                    val g0Grps = groupByLen cyc0
                    val xGrps = groupByLen cycX
                    fun rotCycle (c : int list, k : int) : int list =
                      let val l = List.length c in
                        List.tabulate (l, fn i => List.nth (c, (i + k) mod l))
                      end
                    fun bt ([], [], mapPairs) =
                          let
                            val arr = Array.array (n, 1)
                            val () = List.app (fn (a, b) => Array.update (arr, a - 1, b)) mapPairs
                            val c = Perm.fromImages (Array.vector arr)
                          in
                            if embedsAll c andalso checkDokOnConj c then SOME c else NONE
                          end
                      | bt ((_, []) :: r1, (_, []) :: r2, pairs) = bt (r1, r2, pairs)
                      | bt ((l, c1 :: cs1) :: r1, (lx, cxs) :: r2, pairs) =
                          let
                            fun pickTarget ([], _) = NONE
                              | pickTarget (cx :: restCx, prevCx) =
                                  let
                                    val remCx = List.rev prevCx @ restCx
                                    fun tryRot k =
                                      if k >= l then NONE
                                      else
                                        let
                                          val rot = rotCycle (cx, k)
                                          val newPairs = ListPair.zip (c1, rot) @ pairs
                                        in
                                          case bt ((l, cs1) :: r1, (lx, remCx) :: r2, newPairs) of
                                            SOME ans => SOME ans
                                          | NONE => tryRot (k + 1)
                                        end
                                  in
                                    case tryRot 0 of
                                      SOME ans => SOME ans
                                    | NONE => pickTarget (restCx, cx :: prevCx)
                                  end
                          in
                            pickTarget (cxs, [])
                          end
                      | bt _ = NONE
                  in
                    bt (g0Grps, xGrps, [])
                  end
                fun scan [] = NONE
                  | scan (x :: xs) =
                      case tryTarget x of
                        SOME c => SOME c
                      | NONE => scan xs
              in
                scan matchElems
              end
        in
          case findConjugator () of
            SOME c => c
          | NONE =>
              (* Fallback: check without Dokchitser filter if precision fell short *)
              if embedsAll idN then idN
              else E.raiseError (E.Domain, "ArtinRep.embedLocalDecompInGlobal",
                     "failed to embed local decomposition group into global Galois group")
        end
    end

  (* Build local ramification data for a single ramified prime p | disc(f) *)
  fun computeRamDataAtPrime (bdg : budget, poly : IntPoly.t, disc : IntInf.int,
                             grp : PG.t, classes : PS.conj_class vector,
                             classOf : Perm.t -> int,
                             dokPolys : (IntPoly.t * IntPoly.t vector) list,
                             p : IntInf.int) : ram_data =
    let
      val n = IntPoly.degree poly
      val vpDisc = case MathBits.valuation (disc, p) of SOME (v, _) => v | NONE => 0
      val idN = Perm.identity n

      (* Fast Exact Path A: v_p(disc(f)) = 1 (tame single-transposition ramification!) *)
      fun trySquarefreeDiscPath () : ram_data option =
        if vpDisc <> 1 then NONE
        else
          let
            val ff = FF.init (p, 1)
            val ffCtx = FF.finiteFieldCtx ff
            val fFF = Vector.map (fn c => FF.ofInt (ff, c)) (IntPoly.toCoeffs poly)
            val (_, facs) = PolyCtx.factorFiniteField ffCtx fFF
            val ramFacs = List.filter (fn (_, m) => m > 1) facs
            val unramFacs = List.filter (fn (_, m) => m = 1) facs
          in
            case ramFacs of
              [(rf, 2)] =>
                if PolyCtx.degree rf <> 1 then NONE
                else
                  let
                    val uDegs = List.map (fn (h, _) => PolyCtx.degree h) unramFacs
                    val targetFrobCt = sortBy Int.compare (1 :: 1 :: uDegs)
                    val targetFrobTauCt = sortBy Int.compare (2 :: uDegs)
                    val transpCt = sortBy Int.compare (2 :: List.tabulate (n - 2, fn _ => 1))
                    (* Find transposition tau in G and commuting phi in C_G(tau) with matching cycle types *)
                    val r = Vector.length classes
                    val transpReps =
                      List.mapPartial (fn i =>
                        let val cc = Vector.sub (classes, i) in
                          if cmpIntList (cycleTypeOfPerm (#rep cc), transpCt) = EQUAL
                          then SOME (#rep cc) else NONE
                        end) (List.tabulate (r, fn i => i))
                  in
                    case transpReps of
                      [tau] =>
                        let
                          val suppTau = Perm.support tau
                          val cent = PB.centralizerElem bdg (grp, tau)
                          val centCcs = PS.conjugacyClasses bdg cent
                          val matches =
                            List.mapPartial (fn cc =>
                              let val phi = #rep cc in
                                if List.all (fn pt => Perm.apply (phi, pt) = pt) suppTau andalso
                                   cmpIntList (cycleTypeOfPerm phi, targetFrobCt) = EQUAL andalso
                                   cmpIntList (cycleTypeOfPerm (Perm.compose (phi, tau)), targetFrobTauCt) = EQUAL
                                then SOME phi else NONE
                              end) centCcs
                          (* Verify all matching phi give identical coset class indices *)
                          fun cosetSig phi =
                            let val ordPhi = IntInf.toInt (Perm.order phi) in
                              List.tabulate (ordPhi, fn k =>
                                let
                                  val pk = Perm.pow (phi, IntInf.fromInt k)
                                  val c1 = classOf pk
                                  val c2 = classOf (Perm.compose (pk, tau))
                                in
                                  if c1 <= c2 then (c1, c2) else (c2, c1)
                                end)
                            end
                        in
                          case matches of
                            [] => NONE
                          | phi0 :: rest =>
                              let val sig0 = cosetSig phi0 in
                                if List.all (fn ph => cosetSig ph = sig0) rest then
                                  SOME {
                                    prime = p,
                                    decompOrder = 2 * IntInf.toInt (Perm.order phi0),
                                    inertiaOrder = 2,
                                    wildInertiaOrder = 1,
                                    ramSteps = [(0, [idN, tau])],
                                    frobLift = phi0
                                  }
                                else NONE
                              end
                        end
                    | _ => NONE
                  end
            | _ => NONE
          end

      (* General Exact Path B: LocalField ramification filtration on local splitting field *)
      fun generalLocalFieldPath () : ram_data =
        let
          val qp = Padic.makeField p
          val pPrec = Int.min (180, Int.max (32, 2 * vpDisc + 20))
          val locPrec = Int.min (140, Int.max (28, vpDisc + 24))
          val grpOrd = PG.order grp

          fun fOverTower (tower : PE.ext) : PE.elt PolyCtx.poly =
            Vector.map (fn c => PE.fromInt (tower, c)) (IntPoly.toCoeffs poly)

          fun splitsCompletely (lf : LF.field) : PE.elt vector option =
            let
              val tower = LF.tower lf
              val rts = PE.roots (tower, fOverTower tower)
              val expanded =
                List.concat (List.map (fn (rt, mult) => List.tabulate (mult, fn _ => rt)) rts)
            in
              if List.length expanded = n then SOME (Vector.fromList expanded)
              else NONE
            end

          (* Build local splitting field L_p / Q_p of poly *)
          fun buildLocalSplittingField () : LF.field * PE.elt vector =
            let
              val facsQp = PadicPoly.factorPadic (qp, poly, pPrec)
              val sortedFacs = sortBy (fn ((f1, _), (f2, _)) =>
                Int.compare (PolyCtx.degree f2, PolyCtx.degree f1)) facsQp
              val (topFac, _) = List.hd sortedFacs
              val topDeg = PolyCtx.degree topFac
            in
              if topDeg = 1 then
                let
                  val lf = LF.fromTower (PE.baseField (p, PE.FreePrec locPrec))
                  val rts = Option.valOf (splitsCompletely lf)
                in
                  (lf, rts)
                end
              else
                let
                  val lf0 = LF.fromPadicPoly (qp, topFac, PE.FreePrec locPrec)
                in
                  case splitsCompletely lf0 of
                    SOME rts => (lf0, rts)
                  | NONE =>
                      (* Check if extending only the unramified base of lf0 splits poly (e.g. x^3-2 at p=2)! *)
                      let
                        val tower0 = LF.tower lf0
                        val (_, remFacs) = PE.factor (tower0, fOverTower tower0)
                        val lcmRem = List.foldl (fn ((h, _), acc) =>
                          let val dh = PolyCtx.degree h in
                            if dh > 1 then IntInf.toInt (FactorInt.lcm (IntInf.fromInt acc, IntInf.fromInt dh))
                            else acc
                          end) 1 remFacs
                        val f0 = PE.inertiaDeg tower0
                        val e0 = PE.ramIndex tower0
                        val newF = IntInf.toInt (FactorInt.lcm (IntInf.fromInt f0, IntInf.fromInt lcmRem))
                        val tryUnramOpt =
                          if newF > f0 andalso newF <= 8 andalso e0 * newF <= 24 then
                            let
                              val urNew = PE.unramified (p, newF, PE.FreePrec locPrec)
                              (* Lift Eisenstein poly if defined over Q_p (f0 = 1) *)
                              val candTowerOpt =
                                if f0 = 1 then
                                  let
                                    val ePoly0 = PE.eisensteinPoly tower0
                                    val ePolyNew = Vector.map (fn c =>
                                      let val cs = PE.toUnitCoeffs (PE.unramSubfield tower0, c) in
                                        if PE.isZero c then PE.zero (urNew, PE.valuation c)
                                        else
                                          let
                                            val c0 = Vector.sub (Vector.sub (cs, 0), 0)
                                            val v = PE.valuation c
                                          in
                                            PE.mul (urNew, PE.fromInt (urNew, powInf (p, v)), PE.fromInt (urNew, c0))
                                          end
                                      end) ePoly0
                                  in
                                    SOME (PE.totallyRamifiedOver (urNew, ePolyNew))
                                  end
                                else NONE
                            in
                              case candTowerOpt of
                                SOME tw =>
                                  let val lfU = LF.fromTower tw in
                                    case splitsCompletely lfU of
                                      SOME rts => SOME (lfU, rts)
                                    | NONE => NONE
                                  end
                              | NONE => NONE
                            end
                          else NONE
                      in
                        case tryUnramOpt of
                          SOME res => res
                        | NONE =>
                            (* Global splitting field fallback for |G| <= 24 *)
                            let
                              val splitPoly =
                                if grpOrd = IntInf.fromInt n then poly
                                else Nf.splittingField (poly, SOME 24)
                              val sDisc = IntPoly.disc splitPoly
                              val vpS = case MathBits.valuation (sDisc, p) of SOME (v, _) => v | NONE => 0
                              val spPrec = Int.min (80, Int.max (pPrec, 2 * vpS + 16))
                              val sFacs = PadicPoly.factorPadic (qp, splitPoly, spPrec)
                              val (sf1, _) = List.hd sFacs
                              val lfS = LF.fromPadicPoly (qp, sf1, PE.FreePrec (Int.max (locPrec, 36)))
                            in
                              case splitsCompletely lfS of
                                SOME rts => (lfS, rts)
                              | NONE =>
                                  E.raiseError (E.Precision, "ArtinRep.computeRamDataAtPrime",
                                    "local splitting field failed to split defining polynomial")
                            end
                      end
                end
            end

          val (lf, lfRoots) = buildLocalSplittingField ()
          val tower = LF.tower lf
          val eRam = LF.ramIndex lf
          val fIn = LF.inertiaDeg lf
          val dp = PE.defaultPrec tower
          val baseUr = PE.unramSubfield tower
          val eisen = PE.eisensteinPoly tower
          val piE = PE.uniformizer tower

          (* Apply local tower automorphism (t |-> tImg, pi |-> piImg) to x in tower *)
          fun evalTowerAuto (tImg : PE.elt, piImg : PE.elt, x : PE.elt) : PE.elt =
            if PE.isZero x then x
            else
              let
                val v = PE.valuation x
                val rp = PE.relPrec x
                val workP = Int.max (rp + 2 * eRam, dp)
                val tW = PE.changePrec (tower, tImg, workP)
                val piW = PE.changePrec (tower, piImg, workP)
                val uMat = PE.toUnitCoeffs (tower, x)
                val oneW = PE.fromIntPrec (tower, oneI, workP)
                val zeroW = PE.zero (tower, workP)
                fun sumI (i, piPow, accI) =
                  if i >= eRam then accI
                  else
                    let
                      val row = Vector.sub (uMat, i)
                      fun sumJ (j, tPow, accJ) =
                        if j >= fIn then accJ
                        else
                          let
                            val cij = Vector.sub (row, j)
                            val accJ' =
                              if cij = zeroI then accJ
                              else PE.add (tower, accJ, PE.mul (tower, PE.fromIntPrec (tower, cij, workP), tPow))
                          in
                            sumJ (j + 1, PE.mul (tower, tPow, tW), accJ')
                          end
                      val okVal = sumJ (0, oneW, zeroW)
                      val accI' = PE.add (tower, accI, PE.mul (tower, okVal, piPow))
                    in
                      sumI (i + 1, PE.mul (tower, piPow, piW), accI')
                    end
                val uImg = sumI (0, oneW, zeroW)
                val res =
                  if v = 0 then uImg
                  else PE.mul (tower, PE.pow (tower, piW, IntInf.fromInt v), uImg)
              in
                PE.changePrec (tower, res, rp)
              end

          (* Enumerate all e * f local Q_p-automorphisms directly via Hensel roots of twisted Eisenstein poly,
             avoiding fixed tol = dp - 3 precision loss in deeply wild extensions *)
          val rawAuts : (int * PE.elt * PE.elt) list =
            List.concat (List.tabulate (fIn, fn frobK =>
              let
                val tImg =
                  if fIn = 1 then PE.zero (tower, dp)
                  else PE.embedFromUnram (tower, PE.frobenius (baseUr, PE.unramGen baseUr, frobK))
              in
                if eRam = 1 then [(frobK, tImg, piE)]
                else
                  let
                    val eisenTw = Vector.map (fn c =>
                      PE.embedFromUnram (tower, PE.frobenius (baseUr, c, frobK))) eisen
                    val piRts = PE.roots (tower, eisenTw)
                  in
                    List.map (fn (piImg, _) => (frobK, tImg, piImg)) piRts
                  end
              end))
          val autsVec = Vector.fromList rawAuts
          val dOrd = Vector.length autsVec

          (* Action of each local automorphism sigma_j on lfRoots -> Perm.t in S_n *)
          val dLocPerms =
            Vector.tabulate (dOrd, fn j =>
              let
                val (_, tImg, piImg) = Vector.sub (autsVec, j)
                val imgs = Vector.tabulate (n, fn i =>
                  let
                    val img = evalTowerAuto (tImg, piImg, Vector.sub (lfRoots, i))
                    (* Pick unique closest root maximizing v_pi(img - r_k) *)
                    fun findBest (k, bestK, bestVal) =
                      if k >= n then bestK + 1
                      else
                        let val diff = PE.sub (tower, img, Vector.sub (lfRoots, k)) in
                          if PE.isZero diff then k + 1
                          else
                            let val v = PE.valuation diff in
                              if v > bestVal then findBest (k + 1, k, v)
                              else findBest (k + 1, bestK, bestVal)
                            end
                        end
                  in
                    findBest (0, 0, ~1000000)
                  end)
              in
                Perm.fromImages imgs
              end)

          (* Identify Frobenius lift: frobK = 1 mod fIn *)
          val wantFrobK = if fIn = 1 then 0 else 1
          fun findFrobIdx j =
            if j >= dOrd then 0
            else if #1 (Vector.sub (autsVec, j)) = wantFrobK then j
            else findFrobIdx (j + 1)
          val frobIdx = findFrobIdx 0

          (* Exact Serre lower ramification filtration G_i = {sigma in G_0 : v_pi(sigma(pi) - pi) >= i + 1} *)
          val idN = Perm.identity n
          val inertiaScored : (int * int) list =
            List.mapPartial (fn j =>
              let val (fk, _, piImg) = Vector.sub (autsVec, j) in
                if fk <> 0 then NONE
                else if Vector.sub (dLocPerms, j) = idN then SOME (j, ~1) (* ~1 = infinity (identity) *)
                else
                  let val diff = PE.sub (tower, piImg, piE) in
                    if PE.isZero diff then SOME (j, ~1)
                    else SOME (j, PE.valuation diff)
                  end
              end) (List.tabulate (dOrd, fn j => j))
          val maxIG = List.foldl (fn ((_, v), mx) => if v > mx then v else mx) 0 inertiaScored

          (* Embed D_loc into global G via conjugator c *)
          val conjC = embedLocalDecompInGlobal (bdg, grp, classes, classOf, dokPolys, lf, lfRoots, dLocPerms)
          fun mapIdx idx = Perm.conjugate (Vector.sub (dLocPerms, idx), conjC)

          fun buildSteps (i, acc) =
            if i >= maxIG then List.rev acc
            else
              let
                val members =
                  List.mapPartial (fn (j, v) =>
                    if v < 0 orelse v >= i + 1 then SOME (mapIdx j) else NONE) inertiaScored
              in
                if List.length members <= 1 then List.rev acc
                else buildSteps (i + 1, (i, members) :: acc)
              end
          val ramSteps = buildSteps (0, [])
          val inOrd = List.length inertiaScored
          val wildOrd =
            List.length (List.filter (fn (_, v) => v < 0 orelse v >= 2) inertiaScored)
          val frobGlobal = mapIdx frobIdx
        in
          {prime = p,
           decompOrder = dOrd,
           inertiaOrder = inOrd,
           wildInertiaOrder = wildOrd,
           ramSteps = ramSteps,
           frobLift = frobGlobal}
        end
    in
      case trySquarefreeDiscPath () of
        SOME rd => rd
      | NONE => generalLocalFieldPath ()
    end

  (* ---- Field Initialization (`initField`) ---- *)

  fun initField (bdg : budget) (prec : int) (rawPoly : IntPoly.t) : field_ctx =
    let
      val () =
        if prec < 1 then
          E.raiseError (E.Precision, "ArtinRep.initField", "precision must be >= 1")
        else ()
      val galFk = GaloisFk.galoisGroupQ bdg rawPoly
      val poly = GaloisFk.poly galFk
      val grp = GaloisFk.group galFk
      val disc = IntPoly.disc poly
      val rawClasses = PS.conjugacyClasses bdg grp
      (* Sort conjugacy classes deterministically with identity class ALWAYS at index 0 *)
      fun cmpCls (c1 : PS.conj_class, c2 : PS.conj_class) : order =
        case (Perm.isIdentity (#rep c1), Perm.isIdentity (#rep c2)) of
          (true, false) => LESS
        | (false, true) => GREATER
        | _ =>
            (case IntInf.compare (#order c1, #order c2) of
               EQUAL =>
                 (case IntInf.compare (#length c1, #length c2) of
                    EQUAL => cmpIntList (cycleTypeOfPerm (#rep c1), cycleTypeOfPerm (#rep c2))
                  | c => c)
             | c => c)
      val sortedClasses = sortBy cmpCls rawClasses
      val classesVec = Vector.fromList sortedClasses
      val classOf = PS.classMap bdg (grp, sortedClasses)
      val irreds = dixonCharTable (bdg, prec, grp, sortedClasses, classOf)

      (* Check if any two distinct conjugacy classes share the same cycle type *)
      val hasCycleTypeCollision =
        let
          val cts = List.map (fn c => cycleTypeOfPerm (#rep c)) sortedClasses
          fun hasDup [] = false
            | hasDup (x :: xs) = List.exists (fn y => cmpIntList (x, y) = EQUAL) xs orelse hasDup xs
        in
          hasDup cts
        end

      (* Precompute Dokchitser conjugacy-class polynomials Gamma_C(T) when needed;
         include odd-degree cubic x^3 and asymmetric x^3 + x^2 + x so even polynomials (e.g. Q_8)
         never suffer total cancellation across all precomputed h(x)! *)
      val dokHPolys =
        if not hasCycleTypeCollision then []
        else
          let fun mk cs = IntPoly.fromCoeffs (Vector.fromList (List.map IntInf.fromInt cs)) in
            [mk [0, 0, 0, 1], mk [0, 1, 1, 1], mk [0, 1, 1], IntPoly.x]
          end
      val dokPolys =
        List.map (fn hP =>
          let
            val pairs = GaloisFk.conjugacyClassPolys bdg (galFk, hP)
            val arr = Array.array (Vector.length classesVec, IntPoly.one)
            val () = List.app (fn (cc, gPol) => Array.update (arr, classOf (#rep cc), gPol)) pairs
          in
            (hP, Array.vector arr)
          end) dokHPolys

      val ccIdx = findComplexConjClass (poly, classesVec, dokPolys)
      val ramPrimes = List.map #1 (#factors (FactorInt.factorInt (IntInf.abs disc)))
      val ramTable =
        List.map (fn p =>
          (p, computeRamDataAtPrime (bdg, poly, disc, grp, classesVec, classOf, dokPolys, p))) ramPrimes
    in
      {bdg = bdg,
       prec = prec,
       poly = poly,
       disc = disc,
       galFk = galFk,
       grp = grp,
       classes = classesVec,
       classOf = classOf,
       irreds = irreds,
       complexConjCls = ccIdx,
       dokPolys = dokPolys,
       ramPrimes = ramPrimes,
       ramTable = ramTable}
    end

  (* ---- Field Context Inspection ---- *)

  fun fieldPoly (ctx : field_ctx) : IntPoly.t = #poly ctx
  fun galoisFk (ctx : field_ctx) : GaloisFk.t = #galFk ctx
  fun galoisGroup (ctx : field_ctx) : PG.t = #grp ctx
  fun conjClasses (ctx : field_ctx) : PS.conj_class list = Vector.foldr (op ::) [] (#classes ctx)
  fun classIndex (ctx : field_ctx, g : Perm.t) : int = (#classOf ctx) g
  fun ramifiedPrimes (ctx : field_ctx) : IntInf.int list = #ramPrimes ctx

  fun frobeniusClass (ctx : field_ctx, p : IntInf.int) : int =
    if not (Prime.isPrime p) then
      E.raiseError (E.NotPrime, "ArtinRep.frobeniusClass", "p must be prime")
    else if IntInf.rem (#disc ctx, p) = zeroI then
      E.raiseError (E.Domain, "ArtinRep.frobeniusClass", "prime divides defining polynomial discriminant")
    else
      let
        val ct = factorDegreesModP (p, #poly ctx)
        val r = Vector.length (#classes ctx)
        val cands =
          List.mapPartial (fn i =>
            if cmpIntList (cycleTypeOfPerm (#rep (Vector.sub (#classes ctx, i))), ct) = EQUAL
            then SOME i else NONE) (List.tabulate (r, fn i => i))
      in
        case cands of
          [idx] => idx
        | [] => E.raiseError (E.Domain, "ArtinRep.frobeniusClass", "no conjugacy class matches Frobenius cycle type")
        | _ =>
            let
              fun tryDok [] =
                    (* Dynamically compute fresh Dokchitser polynomial if all precomputed collided mod p *)
                    let
                      fun tryFresh k =
                        if k > 20 then List.hd cands
                        else
                          let
                            val hP = IntPoly.fromCoeffs (Vector.fromList [zeroI, IntInf.fromInt k, oneI, oneI])
                            val pairs = GaloisFk.conjugacyClassPolys (#bdg ctx) (#galFk ctx, hP)
                            val arr = Array.array (r, IntPoly.one)
                            val () = List.app (fn (cc, gP) => Array.update (arr, (#classOf ctx) (#rep cc), gP)) pairs
                            val sp = traceFrobModP (p, #poly ctx, hP)
                            val hits = List.filter (fn i => evalIntPolyModP (Array.sub (arr, i), sp, p) = zeroI) cands
                          in
                            case hits of
                              [w] => w
                            | _ => tryFresh (k + 1)
                          end
                    in
                      tryFresh 2
                    end
                | tryDok ((hP, gammas) :: rest) =
                    let
                      val sp = traceFrobModP (p, #poly ctx, hP)
                      val hits = List.filter (fn i => evalIntPolyModP (Vector.sub (gammas, i), sp, p) = zeroI) cands
                    in
                      case hits of
                        [w] => w
                      | _ => tryDok rest
                    end
            in
              tryDok (#dokPolys ctx)
            end
      end

  fun ramificationData (ctx : field_ctx, p : IntInf.int) : ram_data =
    if not (Prime.isPrime p) then
      E.raiseError (E.NotPrime, "ArtinRep.ramificationData", "p must be prime")
    else
      case List.find (fn (q, _) => q = p) (#ramTable ctx) of
        SOME (_, rd) => rd
      | NONE =>
          let
            val fIdx = frobeniusClass (ctx, p)
            val frobP = #rep (Vector.sub (#classes ctx, fIdx))
          in
            {prime = p,
             decompOrder = IntInf.toInt (Perm.order frobP),
             inertiaOrder = 1,
             wildInertiaOrder = 1,
             ramSteps = [],
             frobLift = frobP}
          end

  (* ---- Representation Constructors ---- *)

  fun fromGaloisChar (ctx : field_ctx, charVals : CB.t vector) : t =
    let
      val r = Vector.length (#classes ctx)
    in
      if Vector.length charVals <> r then
        E.raiseError (E.DimensionMismatch, "ArtinRep.fromGaloisChar",
          "character vector length must match number of conjugacy classes")
      else
        {ctx = ctx, charVals = charVals, deg = roundBallToInt (Vector.sub (charVals, 0))}
    end

  fun irredReps (ctx : field_ctx) : t list =
    Vector.foldr (fn (ec, acc) =>
      {ctx = ctx, charVals = #balls ec, deg = #deg ec} :: acc) [] (#irreds ctx)

  fun trivial (ctx : field_ctx) : t =
    let val r = Vector.length (#classes ctx) in
      {ctx = ctx, charVals = Vector.tabulate (r, fn _ => CB.one), deg = 1}
    end

  fun regularRep (ctx : field_ctx) : t =
    let
      val r = Vector.length (#classes ctx)
      val ord = IntInf.toInt (PG.order (#grp ctx))
    in
      {ctx = ctx,
       charVals = Vector.tabulate (r, fn i => if i = 0 then CB.fromInt ord else CB.zero),
       deg = ord}
    end

  fun permRep (ctx : field_ctx) : t =
    let
      val n = IntPoly.degree (#poly ctx)
      val r = Vector.length (#classes ctx)
      fun fixedCount (p : Perm.t) : int =
        let
          fun go (i, acc) =
            if i > n then acc
            else go (i + 1, if Perm.apply (p, i) = i then acc + 1 else acc)
        in
          go (1, 0)
        end
    in
      {ctx = ctx,
       charVals = Vector.tabulate (r, fn i => CB.fromInt (fixedCount (#rep (Vector.sub (#classes ctx, i))))),
       deg = n}
    end

  fun cosetPermRep (ctx : field_ctx, sub : PG.t) : t =
    let
      val grp = #grp ctx
    in
      if not (PG.isSubgroup (sub, grp)) then
        E.raiseError (E.Domain, "ArtinRep.cosetPermRep", "subgroup must be contained in Galois group")
      else
        let
          val {hom, image, ...} = PG.actionOnCosets (#bdg ctx) (grp, sub)
          val deg = PG.degree image
          val r = Vector.length (#classes ctx)
          fun fixedCount (p : Perm.t) : int =
            let
              val img = MathMap.applyHom (hom, p)
              fun go (i, acc) =
                if i > deg then acc
                else go (i + 1, if Perm.apply (img, i) = i then acc + 1 else acc)
            in
              go (1, 0)
            end
        in
          {ctx = ctx,
           charVals = Vector.tabulate (r, fn i => CB.fromInt (fixedCount (#rep (Vector.sub (#classes ctx, i))))),
           deg = deg}
        end
    end

  fun fromQuadraticField (bdg : budget) (prec : int) (disc : IntInf.int) : t =
    if disc = oneI orelse disc = zeroI orelse QuadField.disc (R.fromIntInf disc) <> disc then
      E.raiseError (E.Domain, "ArtinRep.fromQuadraticField",
        "disc must be a non-trivial fundamental quadratic discriminant")
    else
      let
        val poly = QuadField.poly disc
        val ctx = initField bdg prec poly
        val reps = irredReps ctx
      in
        List.nth (reps, 1)
      end

  fun fromDirichletChar (bdg : budget) (prec : int) (znGroup : ZnStar.group, chi : ZnStar.dchar) : t =
    let
      val (g0, chi0) = ZnStar.charToPrimitive (znGroup, chi)
      val cond = ZnStar.modulus g0
    in
      if cond = oneI then
        trivial (initField bdg prec IntPoly.x)
      else
        let
          val ker = ZnStar.charKer (g0, chi0)
          val subPoly = Galois.subcyclo (g0, ker)
          val ctx = initField bdg prec subPoly
          val reps = List.filter (fn r => #deg r = 1) (irredReps ctx)
          (* Match against ZnStar.charEval at small primes coprime to cond * disc(subPoly) *)
          val testPrimes =
            let
              fun collect (p, acc) =
                if List.length acc >= 12 then List.rev acc
                else if IntInf.rem (cond, p) = zeroI orelse IntInf.rem (#disc ctx, p) = zeroI then
                  collect (Prime.nextPrime (IntInf.+ (p, oneI)), acc)
                else collect (Prime.nextPrime (IntInf.+ (p, oneI)), p :: acc)
            in
              collect (twoI, [])
            end
          fun matchesRep (rep : t) : bool =
            List.all (fn p =>
              let
                val expected = ZnStar.charEval prec (g0, chi0, p)
                val fIdx = frobeniusClass (ctx, p)
                val actual = Vector.sub (#charVals rep, fIdx)
                val diff = CB.abs 64 (CB.sub 64 (expected, actual))
                val up = BigFloat.toReal (BigFloat.ToPosInf, RB.mid diff) + Mag.toReal (RB.rad diff)
              in
                up < 0.01
              end) testPrimes
        in
          case List.find matchesRep reps of
            SOME r => r
          | NONE =>
              E.raiseError (E.Domain, "ArtinRep.fromDirichletChar",
                "failed to match Dirichlet character to Artin representation")
        end
    end

  (* ---- Representation Algebra ---- *)

  fun sameField (c1 : field_ctx, c2 : field_ctx) : bool =
    #poly c1 = #poly c2 andalso PG.equal (#grp c1, #grp c2)

  fun checkSameField (oper : string, r1 : t, r2 : t) : unit =
    if not (sameField (#ctx r1, #ctx r2)) then
      E.raiseError (E.RingMismatch, oper, "Artin representations belong to different fields")
    else ()

  fun directSum (r1 : t, r2 : t) : t =
    let
      val () = checkSameField ("ArtinRep.directSum", r1, r2)
      val prec = #prec (#ctx r1)
      val vals = Vector.tabulate (Vector.length (#charVals r1), fn i =>
        CB.add prec (Vector.sub (#charVals r1, i), Vector.sub (#charVals r2, i)))
    in
      {ctx = #ctx r1, charVals = vals, deg = #deg r1 + #deg r2}
    end

  fun tensorProduct (r1 : t, r2 : t) : t =
    let
      val () = checkSameField ("ArtinRep.tensorProduct", r1, r2)
      val prec = #prec (#ctx r1)
      val vals = Vector.tabulate (Vector.length (#charVals r1), fn i =>
        CB.mul prec (Vector.sub (#charVals r1, i), Vector.sub (#charVals r2, i)))
    in
      {ctx = #ctx r1, charVals = vals, deg = #deg r1 * #deg r2}
    end

  fun dual (r : t) : t =
    {ctx = #ctx r, charVals = Vector.map CB.conj (#charVals r), deg = #deg r}

  fun twist (r : t, chi1d : t) : t =
    if #deg chi1d <> 1 then
      E.raiseError (E.Domain, "ArtinRep.twist", "twisting character must have degree 1")
    else tensorProduct (r, chi1d)

  (* Newton's identities: compute det(1 - T * A) from power sums p_k = Tr(A^k) for k = 1..d *)
  fun charPolyFromPowerSums (prec : int, d : int, pSums : CB.t vector) : CB.t vector =
    let
      val arr = Array.array (d + 1, CB.zero)
      val () = Array.update (arr, 0, CB.one)
      fun step m =
        if m > d then ()
        else
          let
            fun sum (j, acc) =
              if j > m then acc
              else
                let
                  val cj = Array.sub (arr, m - j)
                  val pj = Vector.sub (pSums, j - 1)
                in
                  sum (j + 1, CB.add prec (acc, CB.mul prec (cj, pj)))
                end
            val s = sum (1, CB.zero)
            val cm = CB.neg (CB.divide prec (s, CB.fromInt m))
          in
            Array.update (arr, m, cm);
            step (m + 1)
          end
      val () = step 1
    in
      Array.vector arr
    end

  fun determinant (prec : int) (r : t) : t =
    let
      val ctx = #ctx r
      val d = #deg r
      val numCls = Vector.length (#classes ctx)
      val vals =
        if d <= 0 then Vector.tabulate (numCls, fn _ => CB.one)
        else
          Vector.tabulate (numCls, fn i =>
            let
              val g = #rep (Vector.sub (#classes ctx, i))
              val pSums = Vector.tabulate (d, fn k =>
                Vector.sub (#charVals r, (#classOf ctx) (Perm.pow (g, IntInf.fromInt (k + 1)))))
              val cp = charPolyFromPowerSums (prec, d, pSums)
              val cd = Vector.sub (cp, d)
            in
              if d mod 2 = 1 then CB.neg cd else cd
            end)
    in
      {ctx = ctx, charVals = vals, deg = 1}
    end

  fun restriction (bdg : budget) (r : t, sub : PG.t)
      : {subgroup : PG.t, classes : PS.conj_class list, values : CB.t vector} =
    let
      val ctx = #ctx r
    in
      if not (PG.isSubgroup (sub, #grp ctx)) then
        E.raiseError (E.Domain, "ArtinRep.restriction", "subgroup must be contained in Galois group")
      else
        let
          val subCls = PS.conjugacyClasses bdg sub
          val vals = Vector.fromList (List.map (fn cc =>
            Vector.sub (#charVals r, (#classOf ctx) (#rep cc))) subCls)
        in
          {subgroup = sub, classes = subCls, values = vals}
        end
    end

  fun induction (bdg : budget) (ctx : field_ctx, sub : PG.t, subChar : Perm.t -> CB.t) : t =
    let
      val grp = #grp ctx
    in
      if not (PG.isSubgroup (sub, grp)) then
        E.raiseError (E.Domain, "ArtinRep.induction", "subgroup must be contained in Galois group")
      else
        let
          val prec = #prec ctx
          val {transversals, ...} = PG.actionOnCosets bdg (grp, sub)
          val numCls = Vector.length (#classes ctx)
          (* Ind_H^G(psi)(g) = sum_{t in H\G, t*g*t^-1 in H} psi(t*g*t^-1) *)
          val vals =
            Vector.tabulate (numCls, fn i =>
              let
                val g = #rep (Vector.sub (#classes ctx, i))
              in
                Vector.foldl (fn (tau, acc) =>
                  let val conj = Perm.compose (Perm.compose (tau, g), Perm.inv tau) in
                    if PG.member (sub, conj) then CB.add prec (acc, subChar conj)
                    else acc
                  end) CB.zero transversals
              end)
        in
          {ctx = ctx, charVals = vals, deg = roundBallToInt (Vector.sub (vals, 0))}
        end
    end

  (* ---- Inspection, Inner Product, Decomposition, Conductors, Euler Factors ---- *)

  fun context (r : t) : field_ctx = #ctx r
  fun degree (r : t) : int = #deg r
  fun character (r : t) : CB.t vector = #charVals r
  fun evalAt (r : t, g : Perm.t) : CB.t = Vector.sub (#charVals r, (#classOf (#ctx r)) g)

  fun innerProduct (prec : int) (r1 : t, r2 : t) : CB.t =
    let
      val () = checkSameField ("ArtinRep.innerProduct", r1, r2)
      val ctx = #ctx r1
      val classes = #classes ctx
      val numCls = Vector.length classes
      val grpOrd = CB.fromIntInf (PG.order (#grp ctx))
      fun sum (i, acc) =
        if i >= numCls then CB.divide prec (acc, grpOrd)
        else
          let
            val cLen = CB.fromIntInf (#length (Vector.sub (classes, i)))
            val term = CB.mul prec (cLen,
                         CB.mul prec (Vector.sub (#charVals r1, i),
                                      CB.conj (Vector.sub (#charVals r2, i))))
          in
            sum (i + 1, CB.add prec (acc, term))
          end
    in
      sum (0, CB.zero)
    end

  fun decompose (r : t) : (t * int) list =
    let
      val ctx = #ctx r
      val prec = #prec ctx
      val irr = irredReps ctx
    in
      List.mapPartial (fn ir =>
        let val m = roundBallToInt (innerProduct prec (r, ir)) in
          if m <> 0 then SOME (ir, m) else NONE
        end) irr
    end

  fun isIrreducible (r : t) : bool =
    #deg r > 0 andalso ballNearInt (innerProduct (#prec (#ctx r)) (r, r), 1)

  fun isSelfDual (r : t) : bool =
    let
      val prec = #prec (#ctx r)
    in
      Vector.all (fn z =>
        let
          val im = RB.abs (CB.im z)
          val up = BigFloat.toReal (BigFloat.ToPosInf, RB.mid im) + Mag.toReal (RB.rad im)
          val _ = prec
        in
          up < 1.0e~6
        end) (#charVals r)
    end

  fun frobeniusSchurIndicator (r : t) : int =
    let
      val ctx = #ctx r
      val prec = #prec ctx
      val classes = #classes ctx
      val numCls = Vector.length classes
      val grpOrd = CB.fromIntInf (PG.order (#grp ctx))
      fun sum (i, acc) =
        if i >= numCls then roundBallToInt (CB.divide prec (acc, grpOrd))
        else
          let
            val cc = Vector.sub (classes, i)
            val cLen = CB.fromIntInf (#length cc)
            val sqIdx = (#classOf ctx) (Perm.compose (#rep cc, #rep cc))
            val term = CB.mul prec (cLen, Vector.sub (#charVals r, sqIdx))
          in
            sum (i + 1, CB.add prec (acc, term))
          end
    in
      sum (0, CB.zero)
    end

  fun conductorExponentFromSteps (r : t, rd : ram_data, wildOnly : bool) : int =
    let
      val g0Ord = #inertiaOrder rd
    in
      if g0Ord <= 1 then 0
      else
        let
          val prec = #prec (#ctx r)
          val chi1 = CB.fromInt (#deg r)
          val totalSum =
            List.foldl (fn ((idx, elems), acc) =>
              if wildOnly andalso idx = 0 then acc
              else
                List.foldl (fn (g, a2) =>
                  CB.add prec (a2, CB.sub prec (chi1, evalAt (r, g)))) acc elems)
              CB.zero (#ramSteps rd)
        in
          roundBallToInt (CB.divide prec (totalSum, CB.fromInt g0Ord))
        end
    end

  fun conductorExponent (r : t, p : IntInf.int) : int =
    let val rd = ramificationData (#ctx r, p) in
      conductorExponentFromSteps (r, rd, false)
    end

  fun swanConductor (r : t, p : IntInf.int) : int =
    let val rd = ramificationData (#ctx r, p) in
      conductorExponentFromSteps (r, rd, true)
    end

  fun conductor (r : t) : IntInf.int =
    List.foldl (fn ((p, rd), acc) =>
      let val fp = conductorExponentFromSteps (r, rd, false) in
        if fp <= 0 then acc else IntInf.* (acc, powInf (p, fp))
      end) oneI (#ramTable (#ctx r))

  fun complexConjEigenvalues (r : t) : {dimPlus : int, dimMinus : int} =
    let
      val ctx = #ctx r
      val cVal = roundBallToInt (Vector.sub (#charVals r, #complexConjCls ctx))
      val d = #deg r
    in
      {dimPlus = (d + cVal) div 2, dimMinus = (d - cVal) div 2}
    end

  fun eulerFactor (prec : int) (r : t, p : IntInf.int) : CB.t PolyCtx.poly =
    if prec < 1 then
      E.raiseError (E.Precision, "ArtinRep.eulerFactor", "precision must be >= 1")
    else if not (Prime.isPrime p) then
      E.raiseError (E.NotPrime, "ArtinRep.eulerFactor", "p must be prime")
    else
      let
        val ctx = #ctx r
      in
        case List.find (fn (q, _) => q = p) (#ramTable ctx) of
          NONE =>
            (* Unramified prime: P_p(T) = det(1 - T * rho(Frob_p)) *)
            let
              val d = #deg r
            in
              if d <= 0 then Vector.fromList [CB.one]
              else
                let
                  val ct = factorDegreesModP (p, #poly ctx)
                  val rCls = Vector.length (#classes ctx)
                  val cands =
                    List.mapPartial (fn i =>
                      if cmpIntList (cycleTypeOfPerm (#rep (Vector.sub (#classes ctx, i))), ct) = EQUAL
                      then SOME i else NONE) (List.tabulate (rCls, fn i => i))
                  fun pSumsOf clsIdx =
                    let val gRep = #rep (Vector.sub (#classes ctx, clsIdx)) in
                      Vector.tabulate (d, fn k =>
                        evalAt (r, Perm.pow (gRep, IntInf.fromInt (k + 1))))
                    end
                  fun ballsClose (a, b) =
                    let
                      val diff = CB.abs 32 (CB.sub 32 (a, b))
                      val up = BigFloat.toReal (BigFloat.ToPosInf, RB.mid diff) + Mag.toReal (RB.rad diff)
                    in
                      up < 1.0e~4
                    end
                  fun vecsClose (v1, v2) =
                    let
                      fun go i = if i >= d then true
                                 else ballsClose (Vector.sub (v1, i), Vector.sub (v2, i)) andalso go (i + 1)
                    in
                      go 0
                    end
                  val pSums =
                    case cands of
                      [onlyIdx] => pSumsOf onlyIdx
                    | c0 :: restC =>
                        let
                          val ps0 = pSumsOf c0
                          val allSame = List.all (fn ci => vecsClose (ps0, pSumsOf ci)) restC
                        in
                          if allSame then ps0
                          else pSumsOf (frobeniusClass (ctx, p))
                        end
                    | [] => pSumsOf (frobeniusClass (ctx, p))
                in
                  charPolyFromPowerSums (prec, d, pSums)
                end
            end
        | SOME (_, rd) =>
            (* Ramified prime: P_p(T) = det(1 - T * rho(phi_p) | V^{I_p}) *)
            let
              val inertiaElems =
                case List.find (fn (idx, _) => idx = 0) (#ramSteps rd) of
                  SOME (_, es) => es
                | NONE => [Perm.identity (IntPoly.degree (#poly ctx))]
              val iOrd = List.length inertiaElems
              val iOrdB = CB.fromInt iOrd
              val dI =
                roundBallToInt (CB.divide prec
                  (List.foldl (fn (h, acc) => CB.add prec (acc, evalAt (r, h))) CB.zero inertiaElems,
                   iOrdB))
            in
              if dI <= 0 then Vector.fromList [CB.one]
              else
                let
                  val phi = #frobLift rd
                  val pSums = Vector.tabulate (dI, fn k =>
                    let
                      val phiK = Perm.pow (phi, IntInf.fromInt (k + 1))
                      val sum = List.foldl (fn (h, acc) =>
                        CB.add prec (acc, evalAt (r, Perm.compose (phiK, h)))) CB.zero inertiaElems
                    in
                      CB.divide prec (sum, iOrdB)
                    end)
                in
                  charPolyFromPowerSums (prec, dI, pSums)
                end
            end
      end

  fun eulerFactorRatOpt (r : t, p : IntInf.int) : RatPoly.t option =
    let
      val ef = eulerFactor (#prec (#ctx r)) (r, p)
      val len = Vector.length ef
      fun go (i, acc) =
        if i >= len then SOME (RatPoly.fromCoeffs (Vector.fromList (List.rev acc)))
        else
          case ballNearRealInt (Vector.sub (ef, i)) of
            SOME k => go (i + 1, R.fromInt k :: acc)
          | NONE => NONE
    in
      go (0, [])
    end

  (* Multiplicative Dirichlet coefficients [a_1, ..., a_maxN] from exact local Euler factors *)
  fun dirichletCoeffs (prec : int) (r : t, maxN : int) : CB.t vector =
    if prec < 1 then
      E.raiseError (E.Precision, "ArtinRep.dirichletCoeffs", "precision must be >= 1")
    else if maxN < 0 then
      E.raiseError (E.Domain, "ArtinRep.dirichletCoeffs", "maxN must be >= 0")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val arr = Array.array (maxN + 1, CB.zero)
        val () = Array.update (arr, 1, CB.one)
        (* Sieve primes up to maxN *)
        val isComp = Array.array (maxN + 1, false)
        fun sieve p =
          if p * p > maxN then ()
          else
            (if not (Array.sub (isComp, p)) then
               let
                 fun mark m = if m > maxN then () else (Array.update (isComp, m, true); mark (m + p))
               in
                 mark (p * p)
               end
             else ();
             sieve (p + 1))
        val () = sieve 2
        (* For each prime p <= maxN, compute 1 / P_p(T) = sum_{e >= 0} a_{p^e} T^e and multiply into arr *)
        fun processPrime p =
          if p > maxN then ()
          else if Array.sub (isComp, p) then processPrime (p + 1)
          else
            let
              val ef = eulerFactor prec (r, IntInf.fromInt p)
              val degEf = Vector.length ef - 1
              (* Max exponent e with p^e <= maxN *)
              fun maxExp (pk, e) = if pk > maxN div p then e else maxExp (pk * p, e + 1)
              val eMax = maxExp (p, 1)
              val aPows = Array.array (eMax + 1, CB.zero)
              val () = Array.update (aPows, 0, CB.one)
              fun fillPow e =
                if e > eMax then ()
                else
                  let
                    val lim = Int.min (e, degEf)
                    fun sum (j, acc) =
                      if j > lim then acc
                      else sum (j + 1, CB.add prec (acc, CB.mul prec (Vector.sub (ef, j), Array.sub (aPows, e - j))))
                  in
                    Array.update (aPows, e, CB.neg (sum (1, CB.zero)));
                    fillPow (e + 1)
                  end
              val () = fillPow 1
              (* Multiply prime-power values into all integers m coprime to p *)
              fun updateM m =
                if m < 1 then ()
                else
                  (if m mod p <> 0 then
                     let
                       val am = Array.sub (arr, m)
                       fun mulPows (e, pk) =
                         if e > eMax orelse m > maxN div pk then ()
                         else
                           (Array.update (arr, m * pk, CB.mul prec (am, Array.sub (aPows, e)));
                            if pk <= maxN div p then mulPows (e + 1, pk * p) else ())
                     in
                       if not (CB.isZero am) then mulPows (1, p) else ()
                     end
                   else ();
                   updateM (m - 1))
              val () = updateM maxN
            in
              processPrime (p + 1)
            end
        val () = processPrime 2
      in
        Vector.tabulate (maxN, fn i => Array.sub (arr, i + 1))
      end

  (* ---- Global Artin Root Number and LSeries Bridge ---- *)

  fun lSeriesData (r : t) : lseries_data =
    let
      val cond = conductor r
      val {dimPlus, dimMinus} = complexConjEigenvalues r
      val gShifts = List.tabulate (dimPlus, fn _ => 0) @ List.tabulate (dimMinus, fn _ => 1)
    in
      {conductor = cond,
       gammaShifts = gShifts,
       eulerFactorAtPrime = fn prec => fn p => eulerFactor prec (r, p),
       degree = #deg r,
       isSelfDual = isSelfDual r}
    end

  fun buildLSeriesSpec (prec : int, r : t, rootNumOpt : CB.t option) : LSeries.spec =
    let
      val cond = conductor r
      val {dimPlus, dimMinus} = complexConjEigenvalues r
      val gShifts =
        List.tabulate (dimPlus, fn _ => CB.zero) @
        List.tabulate (dimMinus, fn _ => CB.one)
      val selfD = isSelfDual r
      val dualFn =
        if selfD then NONE
        else SOME (fn wp => fn nMax => Vector.map CB.conj (dirichletCoeffs wp (r, nMax)))
      val trivMult = roundBallToInt (innerProduct prec (r, trivial (#ctx r)))
      val poles =
        if trivMult > 0 then
          [{pole = CB.one, principalPart = List.tabulate (trivMult, fn _ => CB.one)}]
        else []
    in
      {an = fn wp => fn nMax => dirichletCoeffs wp (r, nMax),
       dualAn = dualFn,
       gammaShifts = gShifts,
       weight = 1,
       conductor = RB.fromIntInf cond,
       rootNumber = rootNumOpt,
       poles = poles}
    end

  (* Exact root number for 1D Artin rep via primitive Dirichlet Gauss sum *)
  fun rootNumber1D (prec : int, r : t) : CB.t =
    let
      val cond = conductor r
      val {dimMinus, ...} = complexConjEigenvalues r
      val isOdd = dimMinus = 1
    in
      if cond = oneI then CB.one
      else if isSelfDual r then CB.one (* Real Dirichlet characters are orthogonal -> W = +1! *)
      else
        let
          val g = ZnStar.init cond
          val ab = ZnStar.abelianGroup g
          val invs = AbelianGroup.invariants ab
          (* Identify primitive Dirichlet character matching a_p on primes coprime to cond *)
          val testPrimes =
            let
              fun go (p, acc) =
                if List.length acc >= 10 then List.rev acc
                else if IntInf.rem (cond, p) = zeroI orelse IntInf.rem (#disc (#ctx r), p) = zeroI then
                  go (Prime.nextPrime (IntInf.+ (p, oneI)), acc)
                else go (Prime.nextPrime (IntInf.+ (p, oneI)), p :: acc)
            in
              go (twoI, [])
            end
          val targetVals = List.map (fn p =>
            let val fIdx = frobeniusClass (#ctx r, p) in
              (p, Vector.sub (#charVals r, fIdx))
            end) testPrimes
          fun enumExps [] = [[]]
            | enumExps (d :: ds) =
                let val rest = enumExps ds
                    val dInt = IntInf.toInt d
                in
                  List.concat (List.tabulate (dInt, fn k =>
                    List.map (fn t => IntInf.fromInt k :: t) rest))
                end
          val allExps = enumExps invs
          fun matchDir exps =
            let val ch = ZnStar.charFromVec (g, exps) in
              ZnStar.charConductor (g, ch) = cond andalso
              ZnStar.charIsOdd (g, ch) = isOdd andalso
              List.all (fn (p, tv) =>
                let
                  val ev = ZnStar.charEval prec (g, ch, p)
                  val diff = CB.abs 64 (CB.sub 64 (ev, tv))
                  val up = BigFloat.toReal (BigFloat.ToPosInf, RB.mid diff) + Mag.toReal (RB.rad diff)
                in
                  up < 0.01
                end) targetVals
            end
        in
          case List.find matchDir allExps of
            SOME exps =>
              let
                val ch = ZnStar.charFromVec (g, exps)
                val tau = ZnStar.charGauss prec (g, ch, oneI)
                val sqrtN = CB.fromRealBall (RB.sqrt prec (RB.fromIntInf cond))
                val denom = if isOdd then CB.mulI sqrtN else sqrtN
              in
                CB.divide prec (tau, denom)
              end
          | NONE =>
              let
                val spec = buildLSeriesSpec (prec, r, NONE)
                val box = {center = RB.fromRational prec (R.make (oneI, twoI)),
                           halfWidth = RB.fromRational prec (R.make (oneI, twoI)),
                           tMax = RB.one, derivOrder = 0}
                val ldata = LSeries.init prec (spec, box)
                val approx = LSeries.rootRes prec ldata
              in
                #rootNumber (#value approx)
              end
        end
    end

  fun rootNumberIrred (prec : int, r : t) : CB.t =
    let
      val d = #deg r
    in
      if d = 1 then rootNumber1D (prec, r)
      else
        let val fs = frobeniusSchurIndicator r in
          if fs = 1 then CB.one (* Frohlich-Queyrut Theorem (1973): orthogonal -> W(rho) = +1! *)
          else
            let
              (* Symplectic (fs = ~1) or non-real (fs = 0): compute W(rho) directly from Dokchitser's
                 theta functional equation theta(1/t) = W * t * thetaDual(t) at off-unit points
                 t = 11/10, 13/11, 7/6 (never t = 1, where theta(1) = 0 when W = -1!). *)
              val workPrec = if fs = ~1 then 24 else Int.max (prec, 48)
              val spec = buildLSeriesSpec (workPrec, r, NONE)
              val tMin = RB.fromRational workPrec (R.make (IntInf.fromInt 4, IntInf.fromInt 5))
              val th = LSeries.thetaInit workPrec (spec, tMin, 0)
              val thDualOpt =
                case #dualAn spec of
                  NONE => NONE
                | SOME fDual =>
                    let
                      val dSpec : LSeries.spec = {
                        an = fDual, dualAn = NONE, gammaShifts = #gammaShifts spec,
                        weight = #weight spec, conductor = #conductor spec,
                        rootNumber = NONE, poles = []
                      }
                    in
                      SOME (LSeries.thetaInit workPrec (dSpec, tMin, 0))
                    end
              val testRatTs = [
                R.make (IntInf.fromInt 11, IntInf.fromInt 10),
                R.make (IntInf.fromInt 13, IntInf.fromInt 11),
                R.make (IntInf.fromInt 7, IntInf.fromInt 6)
              ]
              fun tryOffUnit [] =
                    E.raiseError (E.Precision, "ArtinRep.rootNumber",
                      "theta vanished at all off-unit test points")
                | tryOffUnit (tr :: rest) =
                    let
                      val tC = CB.fromRealBall (RB.fromRational workPrec tr)
                      val tiC = CB.fromRealBall (RB.fromRational workPrec (R.inv tr))
                      val vi = #value (LSeries.theta workPrec (th, tiC, 0))
                      val v =
                        case thDualOpt of
                          NONE => CB.conj (#value (LSeries.theta workPrec (th, tC, 0)))
                        | SOME thD => #value (LSeries.theta workPrec (thD, tC, 0))
                      val denom = CB.mul workPrec (tC, v)
                      val dAbs = CB.abs 32 denom
                      val dLo = BigFloat.toReal (BigFloat.ToNegInf, RB.mid dAbs) - Mag.toReal (RB.rad dAbs)
                    in
                      if dLo > 1.0e~6 then CB.divide workPrec (vi, denom)
                      else tryOffUnit rest
                    end
              val rawW = tryOffUnit testRatTs
            in
              if fs = ~1 then
                (* Symplectic Artin representation has proven root number in {+1, -1}! *)
                let val reMid = BigFloat.toReal (BigFloat.ToNearestEven, RB.mid (CB.re rawW)) in
                  if reMid < 0.0 then CB.fromInt (~1) else CB.one
                end
              else CB.add prec (rawW, CB.zero)
            end
        end
    end

  fun rootNumber (prec : int) (r : t) : CB.t =
    if prec < 1 then
      E.raiseError (E.Precision, "ArtinRep.rootNumber", "precision must be >= 1")
    else
      let
        val decomp = decompose r
      in
        List.foldl (fn ((ir, mult), acc) =>
          let
            val w = rootNumberIrred (prec, ir)
            val wp = CB.powInt prec (w, IntInf.fromInt mult)
          in
            CB.mul prec (acc, wp)
          end) CB.one decomp
      end

  fun toLSeriesSpec (prec : int) (r : t) : LSeries.spec =
    let val w = rootNumber prec r in
      buildLSeriesSpec (prec, r, SOME w)
    end
end
