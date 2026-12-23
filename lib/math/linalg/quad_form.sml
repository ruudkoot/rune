(* General n-ary quadratic forms (evaluation, Gauss reduction, signature,
   Cholesky, Jacobi eigendecomposition, determinant minimization, Denis Simon's
   `solve` and `param`) plus arbitrary-precision QR / Householder /
   eigenvalue / Lp-norm wrappers over `BallLinAlg`.

   Implements: QUAD_FORM *)

structure QuadForm :> QUAD_FORM =
struct
  datatype solve_result =
      Isotropic of IntInf.int vector
    | LocalObstruction of IntInf.int

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val negOneI : IntInf.int = IntInf.fromInt ~1

  (* ---- General helpers ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun isqrtInf (n : IntInf.int) : IntInf.int =
    if IntInf.< (n, zeroI) then
      MathError.raiseError (MathError.Domain, "QuadForm.isqrtInf", "negative argument")
    else if n = zeroI then zeroI
    else if n = oneI then oneI
    else
      let
        fun initBit (x, bit) =
          if IntInf.> (bit, x) then bit else initBit (x, IntInf.* (bit, IntInf.fromInt 4))
        fun go (x, cur) =
          let
            val nxt = IntInf.quot (IntInf.+ (cur, IntInf.quot (x, cur)), twoI)
          in
            if IntInf.>= (nxt, cur) then cur else go (x, nxt)
          end
        val approx = IntInf.quot (initBit (n, oneI), twoI)
      in
        go (n, if IntInf.< (approx, oneI) then oneI else approx)
      end

  fun roundDiv (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val twoNum = IntInf.* (twoI, num)
      val shifted =
        if IntInf.>= (num, zeroI) then IntInf.+ (twoNum, den)
        else IntInf.- (twoNum, den)
    in
      IntInf.quot (shifted, IntInf.* (twoI, den))
    end

  fun roundRat (q : Rational.t) : IntInf.int =
    Rational.round q

  fun checkRatSym (oper : string, g : RatMat.t) : int =
    let
      val r = RatMat.rows g
      val c = RatMat.cols g
      val () =
        if r <> c then
          MathError.raiseError (MathError.DimensionMismatch, oper, "matrix must be square")
        else ()
      fun chk (i, j) =
        if i >= r then ()
        else if j >= r then chk (i + 1, i + 2)
        else if RatMat.sub (g, i, j) <> RatMat.sub (g, j, i) then
          MathError.raiseError (MathError.Domain, oper, "matrix must be symmetric")
        else chk (i, j + 1)
    in
      chk (0, 1);
      r
    end

  fun checkIntSym (oper : string, g : IntMat.t) : int =
    let
      val r = IntMat.rows g
      val c = IntMat.cols g
      val () =
        if r <> c then
          MathError.raiseError (MathError.DimensionMismatch, oper, "matrix must be square")
        else ()
      fun chk (i, j) =
        if i >= r then ()
        else if j >= r then chk (i + 1, i + 2)
        else if IntMat.sub (g, i, j) <> IntMat.sub (g, j, i) then
          MathError.raiseError (MathError.Domain, oper, "matrix must be symmetric")
        else chk (i, j + 1)
    in
      chk (0, 1);
      r
    end

  fun normalizePrimVec (v : IntInf.int vector) : IntInf.int vector =
    let
      val n = Vector.length v
      fun gLoop (i, acc) =
        if i >= n then acc
        else gLoop (i + 1, gcdInf (acc, Vector.sub (v, i)))
      val g = gLoop (0, zeroI)
      val g' = if g = zeroI then oneI else g
      fun sLoop i =
        if i >= n then 1
        else
          let val x = Vector.sub (v, i) in
            if x = zeroI then sLoop (i + 1)
            else if IntInf.< (x, zeroI) then ~1 else 1
          end
      val s = sLoop 0
    in
      Vector.tabulate (n, fn i =>
        let val q = IntInf.quot (Vector.sub (v, i), g') in
          if s < 0 then IntInf.~ q else q
        end)
    end

  fun invUnimodular (u : IntMat.t) : IntMat.t =
    let
      val n = IntMat.rows u
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        case RatMat.invOpt (RatMat.fromIntMat u) of
          NONE => MathError.raiseError (MathError.Singular, "QuadForm.invUnimodular", "singular matrix")
        | SOME rInv =>
            let val (numMat, den) = RatMat.clearDenom rInv in
              if den = oneI then numMat
              else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numMat, i, j), den))
            end
    end

  fun intMatVec (m : IntMat.t, v : IntInf.int vector) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (r, fn i =>
        let
          fun go (j, acc) =
            if j >= c then acc
            else go (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (m, i, j), Vector.sub (v, j))))
        in
          go (0, zeroI)
        end)
    end

  fun evalIntQuad (g : IntMat.t, v : IntInf.int vector) : IntInf.int =
    let
      val gv = intMatVec (g, v)
      val n = Vector.length v
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), Vector.sub (gv, i))))
    in
      go (0, zeroI)
    end

  fun ratVecToPrimInt (v : Rational.t vector) : IntInf.int vector =
    let
      val n = Vector.length v
      fun lcmDen (i, acc) =
        if i >= n then acc
        else lcmDen (i + 1, Rational.lcm (acc, Rational.den (Vector.sub (v, i))))
      val l = lcmDen (0, oneI)
      val scaled = Vector.tabulate (n, fn i =>
        let val r = Vector.sub (v, i) in
          IntInf.* (Rational.num r, IntInf.quot (l, Rational.den r))
        end)
    in
      normalizePrimVec scaled
    end

  (* ---- Evaluation, Gauss reduction, signature ---- *)

  fun bil (g : RatMat.t, x : Rational.t vector, y : Rational.t vector) : Rational.t =
    let
      val r = RatMat.rows g
      val c = RatMat.cols g
      val () =
        if r <> c orelse Vector.length x <> r orelse Vector.length y <> c then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.bil", "dimension mismatch")
        else ()
      fun outer (i, acc) =
        if i >= r then acc
        else
          let
            val xi = Vector.sub (x, i)
          in
            if Rational.isZero xi then outer (i + 1, acc)
            else
              let
                fun inner (j, s) =
                  if j >= c then s
                  else
                    let val yj = Vector.sub (y, j) in
                      if Rational.isZero yj then inner (j + 1, s)
                      else inner (j + 1, Rational.+ (s, Rational.* (RatMat.sub (g, i, j), yj)))
                    end
              in
                outer (i + 1, Rational.+ (acc, Rational.* (xi, inner (0, Rational.zero))))
              end
          end
    in
      outer (0, Rational.zero)
    end

  fun eval (g : RatMat.t, x : Rational.t vector) : Rational.t =
    bil (g, x, x)

  fun evalMat (g : RatMat.t, xMat : RatMat.t) : RatMat.t =
    let
      val r = RatMat.rows g
      val c = RatMat.cols g
      val () =
        if r <> c orelse RatMat.rows xMat <> r then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.evalMat", "dimension mismatch")
        else ()
    in
      RatMat.mul (RatMat.transpose xMat, RatMat.mul (g, xMat))
    end

  fun gaussRed (g : RatMat.t) : {transform : RatMat.t, diag : Rational.t vector} =
    let
      val n = checkRatSym ("QuadForm.gaussRed", g)
    in
      if n = 0 then
        {transform = RatMat.identity 0, diag = Vector.fromList []}
      else
        let
          val a = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => RatMat.sub (g, i, j)))
          val p = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => if i = j then Rational.one else Rational.zero))

          fun aSub (i, j) = Array.sub (Array.sub (a, i), j)
          fun aSet (i, j, x) = Array.update (Array.sub (a, i), j, x)
          fun pSub (i, j) = Array.sub (Array.sub (p, i), j)
          fun pSet (i, j, x) = Array.update (Array.sub (p, i), j, x)

          fun swapBoth (k, l) =
            if k = l then ()
            else
              let
                fun swP i =
                  if i >= n then ()
                  else
                    let val t = pSub (i, k) in
                      pSet (i, k, pSub (i, l));
                      pSet (i, l, t);
                      swP (i + 1)
                    end
                fun swR i =
                  if i >= n then ()
                  else
                    let val t = aSub (k, i) in
                      aSet (k, i, aSub (l, i));
                      aSet (l, i, t);
                      swR (i + 1)
                    end
                fun swC i =
                  if i >= n then ()
                  else
                    let val t = aSub (i, k) in
                      aSet (i, k, aSub (i, l));
                      aSet (i, l, t);
                      swC (i + 1)
                    end
              in
                swP 0; swR 0; swC 0
              end

          (* col_j <- col_j - q * col_k symmetrically *)
          fun elimCol (k, j, q) =
            if Rational.isZero q then ()
            else
              let
                fun updP i =
                  if i >= n then ()
                  else (pSet (i, j, Rational.- (pSub (i, j), Rational.* (q, pSub (i, k)))); updP (i + 1))
                val ajj = aSub (j, j)
                val ajk = aSub (j, k)
                val akk = aSub (k, k)
                val newAjj = Rational.+ (Rational.- (ajj, Rational.* (Rational.fromInt 2, Rational.* (q, ajk))),
                                         Rational.* (Rational.* (q, q), akk))
                fun updA i =
                  if i >= n then ()
                  else if i = j then updA (i + 1)
                  else
                    let val v = Rational.- (aSub (j, i), Rational.* (q, aSub (k, i))) in
                      aSet (j, i, v);
                      aSet (i, j, v);
                      updA (i + 1)
                    end
              in
                updP 0;
                updA 0;
                aSet (j, j, newAjj)
              end

          (* Shear col_k' = col_k + col_j, col_j' = col_k - col_j when a[k,k] = a[j,j] = 0 *)
          fun shearPair (k, j) =
            let
              fun updP i =
                if i >= n then ()
                else
                  let
                    val pk = pSub (i, k)
                    val pj = pSub (i, j)
                  in
                    pSet (i, k, Rational.+ (pk, pj));
                    pSet (i, j, Rational.- (pk, pj));
                    updP (i + 1)
                  end
              val rowK = Vector.tabulate (n, fn i => aSub (k, i))
              val rowJ = Vector.tabulate (n, fn i => aSub (j, i))
              val twoAkj = Rational.* (Rational.fromInt 2, aSub (k, j))
              fun updRow i =
                if i >= n then ()
                else if i = k orelse i = j then updRow (i + 1)
                else
                  let
                    val rk = Vector.sub (rowK, i)
                    val rj = Vector.sub (rowJ, i)
                    val nk = Rational.+ (rk, rj)
                    val nj = Rational.- (rk, rj)
                  in
                    aSet (k, i, nk); aSet (i, k, nk);
                    aSet (j, i, nj); aSet (i, j, nj);
                    updRow (i + 1)
                  end
            in
              updP 0;
              updRow 0;
              aSet (k, k, twoAkj);
              aSet (j, j, Rational.~ twoAkj);
              aSet (k, j, Rational.zero);
              aSet (j, k, Rational.zero)
            end

          fun step k =
            if k >= n then ()
            else
              let
                val akk = aSub (k, k)
              in
                if not (Rational.isZero akk) then
                  let
                    fun elimRest j =
                      if j >= n then ()
                      else (elimCol (k, j, Rational./ (aSub (k, j), akk)); elimRest (j + 1))
                  in
                    elimRest (k + 1);
                    step (k + 1)
                  end
                else
                  let
                    fun findNzDiag j =
                      if j >= n then NONE
                      else if not (Rational.isZero (aSub (j, j))) then SOME j
                      else findNzDiag (j + 1)
                  in
                    case findNzDiag (k + 1) of
                      SOME j => (swapBoth (k, j); step k)
                    | NONE =>
                        let
                          fun findNzOff j =
                            if j >= n then NONE
                            else if not (Rational.isZero (aSub (k, j))) then SOME j
                            else findNzOff (j + 1)
                        in
                          case findNzOff (k + 1) of
                            SOME j => (shearPair (k, j); step k)
                          | NONE => step (k + 1)
                        end
                  end
              end

          val () = step 0
          val trans = RatMat.fromRows (Vector.tabulate (n, fn i => Array.vector (Array.sub (p, i))))
          val diag = Vector.tabulate (n, fn i => aSub (i, i))
        in
          {transform = trans, diag = diag}
        end
    end

  fun sign (g : RatMat.t) : int * int =
    let
      val {diag, ...} = gaussRed g
      val n = Vector.length diag
      fun count (i, pos, neg) =
        if i >= n then (pos, neg)
        else
          let val s = Rational.sign (Vector.sub (diag, i)) in
            if s > 0 then count (i + 1, pos + 1, neg)
            else if s < 0 then count (i + 1, pos, neg + 1)
            else count (i + 1, pos, neg)
          end
    in
      count (0, 0, 0)
    end

  (* ---- Cholesky and Jacobi ---- *)

  fun cholesky (prec : int) (g : BallLinAlg.real_mat) : BallLinAlg.real_mat option =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.cholesky", "prec must be positive")
        else ()
      val r = BallLinAlg.realRows g
      val c = BallLinAlg.realCols g
      val () =
        if r <> c then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.cholesky", "matrix must be square")
        else ()
    in
      Option.map BallLinAlg.realTranspose (BallLinAlg.realCholesky prec g)
    end

  fun jacobi (prec : int) (g : BallLinAlg.real_mat) : {values : RealBall.t vector, vectors : BallLinAlg.real_mat} =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.jacobi", "prec must be positive")
        else ()
      val n = BallLinAlg.realRows g
      val c = BallLinAlg.realCols g
      val () =
        if n <> c then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.jacobi", "matrix must be square")
        else ()
      val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, prec + 64 + 4 * n))
      val symRows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if i = j then BallLinAlg.realSub (g, i, i)
          else
            case RealBall.intersect wp (BallLinAlg.realSub (g, i, j), BallLinAlg.realSub (g, j, i)) of
              SOME v => v
            | NONE => MathError.raiseError (MathError.Domain, "QuadForm.jacobi", "matrix is not symmetric")))
      val symMat = BallLinAlg.realFromRows symRows
    in
      if n = 1 then
        {values = Vector.fromList [RealBall.add prec (BallLinAlg.realSub (symMat, 0, 0), RealBall.zero)],
         vectors = BallLinAlg.realIdentity 1}
      else
        let
          val aMid = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => RealBall.mid (Vector.sub (Vector.sub (symRows, i), j))))
          val vArr = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => if i = j then BigFloat.one else BigFloat.zero))
          fun aSub (i, j) = Array.sub (Array.sub (aMid, i), j)
          fun aSet (i, j, x) = Array.update (Array.sub (aMid, i), j, x)
          fun vSub (i, j) = Array.sub (Array.sub (vArr, i), j)
          fun vSet (i, j, x) = Array.update (Array.sub (vArr, i), j, x)

          val twoBf = BigFloat.fromInt 2
          val tol = BigFloat.from2Exp (IntInf.fromInt (~ (wp - 16)))
          val maxSweeps = Int.max (20, 4 * n)

          fun maxOff () =
            let
              fun go (i, j, bestV, bestP, bestQ) =
                if i >= n then (bestV, bestP, bestQ)
                else if j >= n then go (i + 1, i + 2, bestV, bestP, bestQ)
                else
                  let val x = BigFloat.abs (aSub (i, j)) in
                    if BigFloat.gt (x, bestV) then go (i, j + 1, x, i, j)
                    else go (i, j + 1, bestV, bestP, bestQ)
                  end
            in
              go (0, 1, BigFloat.zero, 0, 1)
            end

          fun maxDiag () =
            let
              fun go (i, best) =
                if i >= n then best
                else go (i + 1, BigFloat.max (best, BigFloat.abs (aSub (i, i))))
            in
              go (0, BigFloat.one)
            end

          fun rot (p, q) =
            let
              val apq = aSub (p, q)
            in
              if BigFloat.isZero apq then ()
              else
                let
                  val app = aSub (p, p)
                  val aqq = aSub (q, q)
                  val tau = BigFloat.divide (wp, BigFloat.ToNearestEven,
                              BigFloat.sub (wp, BigFloat.ToNearestEven, aqq, app),
                              BigFloat.mul (wp, BigFloat.ToNearestEven, twoBf, apq))
                  val absTau = BigFloat.abs tau
                  val root = BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                               BigFloat.add (wp, BigFloat.ToNearestEven, BigFloat.one,
                                 BigFloat.sqr (wp, BigFloat.ToNearestEven, absTau)))
                  val denom = BigFloat.add (wp, BigFloat.ToNearestEven, absTau, root)
                  val t =
                    if BigFloat.ge (tau, BigFloat.zero) then BigFloat.inv (wp, BigFloat.ToNearestEven, denom)
                    else BigFloat.neg (BigFloat.inv (wp, BigFloat.ToNearestEven, denom))
                  val c = BigFloat.inv (wp, BigFloat.ToNearestEven,
                            BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                              BigFloat.add (wp, BigFloat.ToNearestEven, BigFloat.one,
                                BigFloat.sqr (wp, BigFloat.ToNearestEven, t))))
                  val s = BigFloat.mul (wp, BigFloat.ToNearestEven, t, c)
                  fun updOff i =
                    if i >= n then ()
                    else if i = p orelse i = q then updOff (i + 1)
                    else
                      let
                        val aip = aSub (i, p)
                        val aiq = aSub (i, q)
                        val nip = BigFloat.sub (wp, BigFloat.ToNearestEven,
                                    BigFloat.mul (wp, BigFloat.ToNearestEven, c, aip),
                                    BigFloat.mul (wp, BigFloat.ToNearestEven, s, aiq))
                        val niq = BigFloat.add (wp, BigFloat.ToNearestEven,
                                    BigFloat.mul (wp, BigFloat.ToNearestEven, s, aip),
                                    BigFloat.mul (wp, BigFloat.ToNearestEven, c, aiq))
                      in
                        aSet (i, p, nip); aSet (p, i, nip);
                        aSet (i, q, niq); aSet (q, i, niq);
                        updOff (i + 1)
                      end
                  fun updV i =
                    if i >= n then ()
                    else
                      let
                        val vip = vSub (i, p)
                        val viq = vSub (i, q)
                      in
                        vSet (i, p, BigFloat.sub (wp, BigFloat.ToNearestEven,
                                      BigFloat.mul (wp, BigFloat.ToNearestEven, c, vip),
                                      BigFloat.mul (wp, BigFloat.ToNearestEven, s, viq)));
                        vSet (i, q, BigFloat.add (wp, BigFloat.ToNearestEven,
                                      BigFloat.mul (wp, BigFloat.ToNearestEven, s, vip),
                                      BigFloat.mul (wp, BigFloat.ToNearestEven, c, viq)));
                        updV (i + 1)
                      end
                  val tapq = BigFloat.mul (wp, BigFloat.ToNearestEven, t, apq)
                in
                  updOff 0;
                  aSet (p, p, BigFloat.sub (wp, BigFloat.ToNearestEven, app, tapq));
                  aSet (q, q, BigFloat.add (wp, BigFloat.ToNearestEven, aqq, tapq));
                  aSet (p, q, BigFloat.zero);
                  aSet (q, p, BigFloat.zero);
                  updV 0
                end
            end

          fun sweep iter =
            if iter >= maxSweeps then ()
            else
              let
                val (mOff, _, _) = maxOff ()
                val thr = BigFloat.mul (wp, BigFloat.ToNearestEven, tol, maxDiag ())
              in
                if BigFloat.le (mOff, thr) then ()
                else
                  let
                    fun loopP p =
                      if p >= n - 1 then ()
                      else
                        let
                          fun loopQ q =
                            if q >= n then ()
                            else (rot (p, q); loopQ (q + 1))
                        in
                          loopQ (p + 1);
                          loopP (p + 1)
                        end
                  in
                    loopP 0;
                    sweep (iter + 1)
                  end
              end
          val () = sweep 0

          (* Sort eigenpairs ascending by midpoint eigenvalue *)
          val perm = List.tabulate (n, fn i => i)
          fun ins (i, []) = [i]
            | ins (i, j :: js) =
                if BigFloat.le (aSub (i, i), aSub (j, j)) then i :: j :: js
                else j :: ins (i, js)
          val sortedIdx = Vector.fromList (List.foldl ins [] perm)

          val vMat = BallLinAlg.realFromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => RealBall.fromBigFloat (vSub (i, Vector.sub (sortedIdx, j))))))
          val vtMat = BallLinAlg.realTranspose vMat
          val tMat = BallLinAlg.realMul wp (vtMat, BallLinAlg.realMul wp (symMat, vMat))
          val gMat = BallLinAlg.realSubMat wp (BallLinAlg.realIdentity n, BallLinAlg.realMul wp (vtMat, vMat))
          val eta = BallLinAlg.realInfNorm wp gMat
          val useCong = RealBall.provablyLt (eta, RealBall.fromRational wp (Rational.make (oneI, twoI)))
          val congFactor =
            if useCong then
              RealBall.inv wp (RealBall.fromMidRad (BigFloat.one, BigFloat.magUpper (RealBall.upper wp eta)))
            else RealBall.one
          val targetMat = if useCong then tMat else symMat
          val rawEigs = Vector.tabulate (n, fn i =>
            let
              val diag = BallLinAlg.realSub (targetMat, i, i)
              fun offSum (j, acc) =
                if j >= n then acc
                else if j = i then offSum (j + 1, acc)
                else offSum (j + 1, RealBall.add wp (acc, RealBall.abs (BallLinAlg.realSub (targetMat, i, j))))
              val rOff = offSum (0, RealBall.zero)
              val eigD = RealBall.fromInterval wp
                           (RealBall.lower wp (RealBall.sub wp (diag, rOff)),
                            RealBall.upper wp (RealBall.add wp (diag, rOff)))
            in
              RealBall.mul wp (eigD, congFactor)
            end)

          (* Compute residual norms ||symMat * v_j - eig_j * v_j|| for Davis-Kahan eigenvector error *)
          val avMat = BallLinAlg.realMul wp (symMat, vMat)
          val vecErrs = Vector.tabulate (n, fn j =>
            let
              val lamJ = Vector.sub (rawEigs, j)
              fun gap (i, cur) =
                if i >= n then cur
                else if i = j then gap (i + 1, cur)
                else
                  let val d = RealBall.abs (RealBall.sub wp (lamJ, Vector.sub (rawEigs, i)))
                      val dLo = RealBall.lower wp d
                  in
                    case cur of
                      NONE => SOME dLo
                    | SOME m => SOME (BigFloat.min (m, dLo))
                  end
              val resSq =
                let
                  fun go (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val diff = RealBall.sub wp (BallLinAlg.realSub (avMat, i, j),
                                     RealBall.mul wp (lamJ, BallLinAlg.realSub (vMat, i, j)))
                      in
                        go (i + 1, RealBall.add wp (acc, RealBall.sqr wp diff))
                      end
                in
                  RealBall.sqrt wp (go (0, RealBall.zero))
                end
              val resUp = RealBall.upper wp resSq
              val fallbackMag = Mag.from2Exp (IntInf.fromInt (~prec))
            in
              case gap (0, NONE) of
                NONE => fallbackMag
              | SOME gLo =>
                  if BigFloat.gt (gLo, BigFloat.zero) then
                    let
                      val dk = BigFloat.divide (wp, BigFloat.ToPosInf, resUp, gLo)
                      val tot = BigFloat.add (wp, BigFloat.ToPosInf, dk, RealBall.upper wp eta)
                    in
                      Mag.max (fallbackMag, BigFloat.magUpper tot)
                    end
                  else fallbackMag
            end)

          val certVecs = BallLinAlg.realFromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j =>
              let
                val b = BallLinAlg.realSub (vMat, i, j)
                val bWid = RealBall.addError (b, Vector.sub (vecErrs, j))
              in
                RealBall.add prec (bWid, RealBall.zero)
              end)))
          val certVals = Vector.map (fn b => RealBall.add prec (b, RealBall.zero)) rawEigs
        in
          {values = certVals, vectors = certVecs}
        end
    end

  (* ---- Indefinite LLL (Denis Simon) ---- *)

  fun indefLllGram (gram : IntMat.t) : {redGram : IntMat.t, u : IntMat.t} =
    let
      val n = IntMat.rows gram
    in
      if n <= 1 then {redGram = gram, u = IntMat.identity n}
      else
        let
          val g = Array.tabulate (n, fn i => Array.tabulate (n, fn j => IntMat.sub (gram, i, j)))
          val u = Array.tabulate (n, fn i => Array.tabulate (n, fn j => if i = j then oneI else zeroI))
          fun gSub (i, j) = Array.sub (Array.sub (g, i), j)
          fun gSet (i, j, x) = Array.update (Array.sub (g, i), j, x)
          fun uSub (i, j) = Array.sub (Array.sub (u, i), j)
          fun uSet (i, j, x) = Array.update (Array.sub (u, i), j, x)

          fun redCol (k, l, q) =
            if q = zeroI then ()
            else
              let
                fun updU i =
                  if i >= n then ()
                  else (uSet (i, k, IntInf.- (uSub (i, k), IntInf.* (q, uSub (i, l)))); updU (i + 1))
                val gkk = gSub (k, k)
                val gkl = gSub (k, l)
                val gll = gSub (l, l)
                val newGkk = IntInf.+ (IntInf.- (gkk, IntInf.* (twoI, IntInf.* (q, gkl))),
                                       IntInf.* (IntInf.* (q, q), gll))
                fun updG j =
                  if j >= n then ()
                  else if j = k then updG (j + 1)
                  else
                    let val v = IntInf.- (gSub (k, j), IntInf.* (q, gSub (l, j))) in
                      gSet (k, j, v); gSet (j, k, v); updG (j + 1)
                    end
              in
                updU 0; updG 0; gSet (k, k, newGkk)
              end

          fun swapCols (k, l) =
            let
              fun swU i =
                if i >= n then ()
                else
                  let val t = uSub (i, k) in
                    uSet (i, k, uSub (i, l)); uSet (i, l, t); swU (i + 1)
                  end
              fun swR i =
                if i >= n then ()
                else
                  let val t = gSub (k, i) in
                    gSet (k, i, gSub (l, i)); gSet (l, i, t); swR (i + 1)
                  end
              fun swC i =
                if i >= n then ()
                else
                  let val t = gSub (i, k) in
                    gSet (i, k, gSub (i, l)); gSet (i, l, t); swC (i + 1)
                  end
            in
              swU 0; swR 0; swC 0
            end

          (* Compute LDL^T factors up to index k using Rational.t *)
          fun computeLDL () : Rational.t array * Rational.t array array * bool =
            let
              val d = Array.array (n, Rational.zero)
              val mu = Array.tabulate (n, fn _ => Array.array (n, Rational.zero))
              val hitZero = ref false
              fun loopI i =
                if i >= n then ()
                else
                  let
                    fun loopJ j =
                      if j >= i then ()
                      else
                        let
                          val dj = Array.sub (d, j)
                        in
                          if Rational.isZero dj then (hitZero := true; ())
                          else
                            let
                              fun sumL (l, acc) =
                                if l >= j then acc
                                else
                                  sumL (l + 1, Rational.+ (acc, Rational.* (Array.sub (d, l),
                                    Rational.* (Array.sub (Array.sub (mu, i), l),
                                                Array.sub (Array.sub (mu, j), l)))))
                              val num = Rational.- (Rational.fromIntInf (gSub (i, j)), sumL (0, Rational.zero))
                            in
                              Array.update (Array.sub (mu, i), j, Rational./ (num, dj));
                              loopJ (j + 1)
                            end
                        end
                    val () = loopJ 0
                    fun sumD (l, acc) =
                      if l >= i then acc
                      else
                        let val mul = Array.sub (Array.sub (mu, i), l) in
                          sumD (l + 1, Rational.+ (acc, Rational.* (Array.sub (d, l), Rational.* (mul, mul))))
                        end
                    val di = Rational.- (Rational.fromIntInf (gSub (i, i)), sumD (0, Rational.zero))
                  in
                    Array.update (d, i, di);
                    if Rational.isZero di then hitZero := true else ();
                    loopI (i + 1)
                  end
            in
              loopI 0;
              (d, mu, !hitZero)
            end

          val deltaQ = Rational.make (IntInf.fromInt 3, IntInf.fromInt 4)
          val maxSteps = 50 * n * n

          fun loop (k, steps) =
            if k >= n orelse steps >= maxSteps then ()
            else
              let
                fun hasDiagZero i =
                  if i >= n then false
                  else if gSub (i, i) = zeroI then true
                  else hasDiagZero (i + 1)
              in
                if hasDiagZero 0 then ()
                else
                  let
                    val (d, mu, hitZero) = computeLDL ()
                  in
                    if hitZero then ()
                    else
                      let
                        val muK = Array.sub (mu, k)
                        val q = roundRat (Array.sub (muK, k - 1))
                        val () = redCol (k, k - 1, q)
                        val (d2, mu2, hz2) = computeLDL ()
                      in
                        if hz2 then ()
                        else
                          let
                            val dk = Array.sub (d2, k)
                            val dkm1 = Array.sub (d2, k - 1)
                            val muVal = Array.sub (Array.sub (mu2, k), k - 1)
                            val lhs = Rational.abs (Rational.+ (dk, Rational.* (Rational.* (muVal, muVal), dkm1)))
                            val rhs = Rational.* (deltaQ, Rational.abs dkm1)
                          in
                            if Rational.< (lhs, rhs) then
                              (swapCols (k, k - 1);
                               loop (Int.max (1, k - 1), steps + 1))
                            else
                              let
                                fun redRest l =
                                  if l < 0 then ()
                                  else
                                    let
                                      val (_, muR, hzR) = computeLDL ()
                                    in
                                      if hzR then ()
                                      else
                                        (redCol (k, l, roundRat (Array.sub (Array.sub (muR, k), l)));
                                         redRest (l - 1))
                                    end
                              in
                                redRest (k - 2);
                                loop (k + 1, steps + 1)
                              end
                          end
                      end
                  end
              end
          val () = loop (1, 0)
          val gMat = IntMat.fromRows (Vector.tabulate (n, fn i => Array.vector (Array.sub (g, i))))
          val uMat = IntMat.fromRows (Vector.tabulate (n, fn i => Array.vector (Array.sub (u, i))))
        in
          {redGram = gMat, u = uMat}
        end
    end

  (* ---- Local F_p linear algebra helpers for `minimize` ---- *)

  (* Put columns `cols` (in Z^n, linearly independent mod p) as first columns of V in GL_n(Z). *)
  fun completeBasisModP (n : int, cols : IntInf.int vector list) : IntMat.t =
    case cols of
      [] => IntMat.identity n
    | _ =>
        let
          val wMat = IntMat.fromCols (Vector.fromList cols)
          val {u, ...} = IntMat.snfWithTransforms wMat
        in
          invUnimodular u
        end

  (* Compute kernel basis vectors (in Z^n) of m x n matrix A mod prime p. *)
  fun kerModPrime (a : IntMat.t, p : IntInf.int) : IntInf.int vector list =
    let
      val m = IntMat.rows a
      val n = IntMat.cols a
      val mat = Array.tabulate (m, fn i =>
        Array.tabulate (n, fn j => IntInf.mod (IntMat.sub (a, i, j), p)))
      val pivCols = Array.array (m, ~1)
      fun modP x = IntInf.mod (x, p)
      fun invModP x =
        let
          fun ext (r0, r1, s0, s1) =
            if r1 = zeroI then modP s0
            else
              let val (q, r2) = IntInf.quotRem (r0, r1) in
                ext (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)))
              end
        in
          ext (modP x, p, oneI, zeroI)
        end

      fun rref (row, col) =
        if row >= m orelse col >= n then ()
        else
          let
            fun findPiv r =
              if r >= m then NONE
              else if Array.sub (Array.sub (mat, r), col) <> zeroI then SOME r
              else findPiv (r + 1)
          in
            case findPiv row of
              NONE => rref (row, col + 1)
            | SOME pr =>
                let
                  val tmp = Array.sub (mat, row)
                  val () = Array.update (mat, row, Array.sub (mat, pr))
                  val () = Array.update (mat, pr, tmp)
                  val pivRow = Array.sub (mat, row)
                  val invP = invModP (Array.sub (pivRow, col))
                  fun scaleJ j =
                    if j >= n then ()
                    else (Array.update (pivRow, j, modP (IntInf.* (invP, Array.sub (pivRow, j)))); scaleJ (j + 1))
                  val () = scaleJ col
                  fun elimR r =
                    if r >= m then ()
                    else if r = row then elimR (r + 1)
                    else
                      let
                        val rr = Array.sub (mat, r)
                        val f = Array.sub (rr, col)
                      in
                        if f <> zeroI then
                          let
                            fun subJ j =
                              if j >= n then ()
                              else
                                (Array.update (rr, j, modP (IntInf.- (Array.sub (rr, j), IntInf.* (f, Array.sub (pivRow, j)))));
                                 subJ (j + 1))
                          in
                            subJ col
                          end
                        else ();
                        elimR (r + 1)
                      end
                in
                  elimR 0;
                  Array.update (pivCols, row, col);
                  rref (row + 1, col + 1)
                end
          end
      val () = rref (0, 0)
      val isPiv = Array.array (n, false)
      val pivRowForCol = Array.array (n, ~1)
      fun markPiv r =
        if r >= m then ()
        else
          let val pc = Array.sub (pivCols, r) in
            if pc >= 0 then (Array.update (isPiv, pc, true); Array.update (pivRowForCol, pc, r)) else ();
            markPiv (r + 1)
          end
      val () = markPiv 0

      fun buildBasis c =
        if c >= n then []
        else if Array.sub (isPiv, c) then buildBasis (c + 1)
        else
          let
            val vec = Vector.tabulate (n, fn i =>
              if i = c then oneI
              else if Array.sub (isPiv, i) then
                let val r = Array.sub (pivRowForCol, i) in
                  modP (IntInf.~ (Array.sub (Array.sub (mat, r), c)))
                end
              else zeroI)
          in
            vec :: buildBasis (c + 1)
          end
    in
      buildBasis 0
    end

  (* Modular square root mod odd prime p via Tonelli-Shanks *)
  fun sqrtModPrime (a : IntInf.int, p : IntInf.int) : IntInf.int option =
    let
      val a0 = IntInf.mod (a, p)
    in
      if a0 = zeroI then SOME zeroI
      else if p = twoI then SOME oneI
      else if ArithFn.kronecker (a0, p) <> 1 then NONE
      else
        let
          fun powMod (b, e) =
            let
              fun go (base, exp, acc) =
                if exp = zeroI then acc
                else
                  let
                    val acc' = if IntInf.rem (exp, twoI) = oneI then IntInf.mod (IntInf.* (acc, base), p) else acc
                  in
                    go (IntInf.mod (IntInf.* (base, base), p), IntInf.quot (exp, twoI), acc')
                  end
            in
              go (IntInf.mod (b, p), e, oneI)
            end
          fun split2 (q, s) =
            if IntInf.rem (q, twoI) = zeroI then split2 (IntInf.quot (q, twoI), s + 1)
            else (q, s)
          val (q, s) = split2 (IntInf.- (p, oneI), 0)
          fun findZ z =
            if ArithFn.kronecker (z, p) = ~1 then z
            else findZ (IntInf.+ (z, oneI))
          val z = findZ twoI
          val m0 = s
          val c0 = powMod (z, q)
          val t0 = powMod (a0, q)
          val r0 = powMod (a0, IntInf.quot (IntInf.+ (q, oneI), twoI))
          fun loop (m, c, t, r) =
            if t = oneI then SOME r
            else
              let
                fun findI (i, tt) =
                  if i >= m then m
                  else if tt = oneI then i
                  else findI (i + 1, IntInf.mod (IntInf.* (tt, tt), p))
                val i = findI (1, IntInf.mod (IntInf.* (t, t), p))
                val b = powMod (c, IntInf.pow (twoI, m - i - 1))
                val b2 = IntInf.mod (IntInf.* (b, b), p)
              in
                loop (i, b2, IntInf.mod (IntInf.* (t, b2), p), IntInf.mod (IntInf.* (r, b), p))
              end
        in
          loop (m0, c0, t0, r0)
        end
    end

  (* Find maximal totally isotropic subspace of non-degenerate symmetric C mod p *)
  fun findIsotropicSubspaceModP (cMat : IntMat.t, p : IntInf.int) : IntInf.int vector list =
    let
      val m = IntMat.rows cMat
      fun modP x = IntInf.mod (x, p)
      fun invModP x =
        let
          fun ext (r0, r1, s0, s1) =
            if r1 = zeroI then modP s0
            else
              let val (q, r2) = IntInf.quotRem (r0, r1) in
                ext (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)))
              end
        in
          ext (modP x, p, oneI, zeroI)
        end

      fun evalC (u, v) =
        let
          fun outer (i, acc) =
            if i >= m then modP acc
            else
              let
                val ui = Vector.sub (u, i)
                fun inner (j, s) =
                  if j >= m then s
                  else inner (j + 1, IntInf.+ (s, IntInf.* (IntMat.sub (cMat, i, j), Vector.sub (v, j))))
              in
                outer (i + 1, IntInf.+ (acc, IntInf.* (ui, inner (0, zeroI))))
              end
        in
          outer (0, zeroI)
        end

      fun findOneInSpace (basis : IntInf.int vector list) : IntInf.int vector option =
        let
          val d = List.length basis
        in
          if d <= 0 then NONE
          else if p = twoI then
            let
              (* Linear condition: sum_i (b_i^T C b_i mod 2) * x_i = 0 mod 2 *)
              val bArr = Vector.fromList basis
              val linRow = IntMat.tabulate (1, d, fn (_, j) => evalC (Vector.sub (bArr, j), Vector.sub (bArr, j)))
            in
              case kerModPrime (linRow, twoI) of
                [] => NONE
              | coeffs :: _ =>
                  let
                    val v = Vector.tabulate (m, fn r =>
                      let
                        fun s (j, acc) =
                          if j >= d then modP acc
                          else s (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (coeffs, j), Vector.sub (Vector.sub (bArr, j), r))))
                      in
                        s (0, zeroI)
                      end)
                  in
                    SOME v
                  end
            end
          else
            (* Odd prime p: build orthogonal basis of subspace and find isotropic vector *)
            let
              val bVec = Vector.fromList basis
              val subG = Array.tabulate (d, fn i =>
                Array.tabulate (d, fn j => evalC (Vector.sub (bVec, i), Vector.sub (bVec, j))))
              val trans = Array.tabulate (d, fn i =>
                Array.tabulate (d, fn j => if i = j then oneI else zeroI))

              fun sg (i, j) = Array.sub (Array.sub (subG, i), j)
              fun sgSet (i, j, x) = Array.update (Array.sub (subG, i), j, modP x)
              fun tr (i, j) = Array.sub (Array.sub (trans, i), j)
              fun trSet (i, j, x) = Array.update (Array.sub (trans, i), j, modP x)

              fun diagStep k =
                if k >= d then NONE
                else
                  let
                    val akk = sg (k, k)
                  in
                    if akk <> zeroI then
                      let
                        val invA = invModP akk
                        fun elim j =
                          if j >= d then ()
                          else
                            let val f = modP (IntInf.* (sg (k, j), invA)) in
                              if f <> zeroI then
                                let
                                  fun updT i =
                                    if i >= d then ()
                                    else (trSet (i, j, IntInf.- (tr (i, j), IntInf.* (f, tr (i, k)))); updT (i + 1))
                                  val newJ = modP (IntInf.- (sg (j, j), IntInf.* (f, sg (k, j))))
                                  fun updG i =
                                    if i >= d then ()
                                    else if i = j then updG (i + 1)
                                    else
                                      let val v = modP (IntInf.- (sg (j, i), IntInf.* (f, sg (k, i)))) in
                                        sgSet (j, i, v); sgSet (i, j, v); updG (i + 1)
                                      end
                                in
                                  updT 0; updG 0; sgSet (j, j, newJ)
                                end
                              else ();
                              elim (j + 1)
                            end
                      in
                        elim (k + 1);
                        diagStep (k + 1)
                      end
                    else
                      SOME (Vector.tabulate (m, fn r =>
                        let
                          fun s (i, acc) =
                            if i >= d then modP acc
                            else s (i + 1, IntInf.+ (acc, IntInf.* (tr (i, k), Vector.sub (Vector.sub (bVec, i), r))))
                        in
                          s (0, zeroI)
                        end))
                  end
            in
              case diagStep 0 of
                SOME v => SOME v
              | NONE =>
                  if d = 1 then NONE
                  else
                    let
                      val d0 = sg (0, 0)
                      val d1 = sg (1, 1)
                      val solCoeffsOpt =
                        case sqrtModPrime (modP (IntInf.~ (IntInf.* (d0, invModP d1))), p) of
                          SOME r =>
                            SOME (Vector.tabulate (d, fn i => if i = 0 then oneI else if i = 1 then r else zeroI))
                        | NONE =>
                            if d < 3 then NONE
                            else
                              let
                                val d2 = sg (2, 2)
                                val invD1 = invModP d1
                                fun searchX x =
                                  let
                                    val rhs = modP (IntInf.* (IntInf.~ (IntInf.+ (IntInf.* (d0, IntInf.* (x, x)), d2)), invD1))
                                  in
                                    case sqrtModPrime (rhs, p) of
                                      SOME y => SOME (Vector.tabulate (d, fn i =>
                                        if i = 0 then x else if i = 1 then y else if i = 2 then oneI else zeroI))
                                    | NONE => searchX (IntInf.+ (x, oneI))
                                  end
                              in
                                searchX zeroI
                              end
                    in
                      case solCoeffsOpt of
                        NONE => NONE
                      | SOME cs =>
                          let
                            val tCoeffs = Vector.tabulate (d, fn i =>
                              let
                                fun s (j, acc) =
                                  if j >= d then modP acc
                                  else s (j + 1, IntInf.+ (acc, IntInf.* (tr (i, j), Vector.sub (cs, j))))
                              in
                                s (0, zeroI)
                              end)
                          in
                            SOME (Vector.tabulate (m, fn r =>
                              let
                                fun s (i, acc) =
                                  if i >= d then modP acc
                                  else s (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (tCoeffs, i), Vector.sub (Vector.sub (bVec, i), r))))
                              in
                                s (0, zeroI)
                              end))
                          end
                    end
            end
        end

      fun extend (isoList : IntInf.int vector list) : IntInf.int vector list =
        let
          (* Orthogonal complement of isoList in F_p^m *)
          val orthEqs =
            case isoList of
              [] => List.tabulate (m, fn i => Vector.tabulate (m, fn j => if i = j then oneI else zeroI))
            | _ =>
                let
                  val eqMat = IntMat.fromRows (Vector.fromList (List.map (fn v =>
                    Vector.tabulate (m, fn j =>
                      let
                        fun s (i, acc) =
                          if i >= m then modP acc
                          else s (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (cMat, i, j))))
                      in
                        s (0, zeroI)
                      end)) isoList))
                  val orthAll = kerModPrime (eqMat, p)
                  (* Quotient out span(isoList) by picking orth vectors not in span(isoList) *)
                  val isoArr = Array.fromList isoList
                  val numIso = Array.length isoArr
                  fun filterIndep ([], cur) = List.rev cur
                    | filterIndep (w :: ws, cur) =
                        let
                          val testMat = IntMat.fromCols (Vector.fromList (isoList @ cur @ [w]))
                        in
                          if List.length (kerModPrime (testMat, p)) = 0 then
                            filterIndep (ws, w :: cur)
                          else
                            filterIndep (ws, cur)
                        end
                in
                  if numIso * 2 >= m then []
                  else filterIndep (orthAll, [])
                end
        in
          case findOneInSpace orthEqs of
            NONE => List.rev isoList
          | SOME v => extend (v :: isoList)
        end
    in
      extend []
    end

  (* ---- Determinant minimization (`minimize`) ---- *)

  fun minimize (g : IntMat.t) : {form : IntMat.t, transform : RatMat.t, scale : IntInf.int} =
    let
      val n = checkIntSym ("QuadForm.minimize", g)
      val det0 = IntMat.det g
      val () =
        if det0 = zeroI then
          MathError.raiseError (MathError.Singular, "QuadForm.minimize", "singular quadratic form")
        else ()
    in
      if n = 0 then
        {form = g, transform = RatMat.identity 0, scale = oneI}
      else
        let
          val curG = ref g
          val curU = ref (RatMat.identity n)
          val curScale = ref oneI

          fun stripContent () =
            let
              val mat = !curG
              fun gAll (i, j, acc) =
                if i >= n then acc
                else if j >= n then gAll (i + 1, i + 1, acc)
                else gAll (i, j + 1, gcdInf (acc, IntMat.sub (mat, i, j)))
              val c = gAll (0, 0, zeroI)
            in
              if IntInf.> (c, oneI) then
                let
                  val (sqFree, sqRoot) = ArithFn.core c
                in
                  if IntInf.> (sqRoot, oneI) then
                    let
                      val invSq = Rational.make (oneI, sqRoot)
                      val uScale = RatMat.scale (invSq, RatMat.identity n)
                    in
                      curU := RatMat.mul (!curU, uScale)
                    end
                  else ();
                  curScale := IntInf.* (!curScale, sqFree);
                  curG := IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (mat, i, j), c))
                end
              else ()
            end

          fun scaleColsRat (colsRat : Rational.t vector) : RatMat.t =
            RatMat.fromRows (Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j => if i = j then Vector.sub (colsRat, i) else Rational.zero)))

          fun reducePrime (p : IntInf.int) : unit =
            let
              val () = stripContent ()
              val detCur = IntMat.det (!curG)
            in
              if IntInf.rem (detCur, p) <> zeroI then ()
              else
                let
                  val kerVecs = kerModPrime (!curG, p)
                  val k = List.length kerVecs
                in
                  if k = 0 then ()
                  else
                    let
                      val vBasis = completeBasisModP (n, kerVecs)
                      val vT = IntMat.transpose vBasis
                      val gPrime = IntMat.mul (vT, IntMat.mul (!curG, vBasis))
                      val () = curG := gPrime
                      val () = curU := RatMat.mul (!curU, RatMat.fromIntMat vBasis)
                      (* Check top-left k x k block A/p *)
                      val aOverP = IntMat.tabulate (k, k, fn (i, j) =>
                        IntInf.quot (IntMat.sub (gPrime, i, j), p))
                      val subWOpt =
                        if p = twoI then
                          let
                            val lin = IntMat.tabulate (1, k, fn (_, j) => IntInf.mod (IntMat.sub (aOverP, j, j), twoI))
                          in
                            case kerModPrime (lin, twoI) of
                              [] => NONE
                            | w :: _ => SOME w
                          end
                        else
                          case kerModPrime (aOverP, p) of
                            w :: _ => SOME w
                          | [] =>
                              (case findIsotropicSubspaceModP (aOverP, p) of
                                 w :: _ => SOME w
                               | [] => NONE)
                    in
                      case subWOpt of
                        SOME w =>
                          let
                            val vK = completeBasisModP (k, [w])
                            val fullV = IntMat.tabulate (n, n, fn (i, j) =>
                              if i < k andalso j < k then IntMat.sub (vK, i, j)
                              else if i = j then oneI else zeroI)
                            val g2 = IntMat.mul (IntMat.transpose fullV, IntMat.mul (!curG, fullV))
                            val dRat = scaleColsRat (Vector.tabulate (n, fn i =>
                              if i = 0 then Rational.make (oneI, p) else Rational.one))
                            val g3 = IntMat.tabulate (n, n, fn (i, j) =>
                              let val x = IntMat.sub (g2, i, j) in
                                if i = 0 andalso j = 0 then IntInf.quot (x, IntInf.* (p, p))
                                else if i = 0 orelse j = 0 then IntInf.quot (x, p)
                                else x
                              end)
                          in
                            curG := g3;
                            curU := RatMat.mul (!curU, RatMat.mul (RatMat.fromIntMat fullV, dRat));
                            reducePrime p
                          end
                      | NONE =>
                          if 2 * k > n then
                            let
                              val dRat = scaleColsRat (Vector.tabulate (n, fn i =>
                                if i < k then Rational.one else Rational.fromIntInf p))
                              val gNext = IntMat.tabulate (n, n, fn (i, j) =>
                                let val x = IntMat.sub (gPrime, i, j) in
                                  if i < k andalso j < k then IntInf.quot (x, p)
                                  else if i >= k andalso j >= k then IntInf.* (x, p)
                                  else x
                                end)
                            in
                              curG := gNext;
                              curU := RatMat.mul (!curU, dRat);
                              curScale := IntInf.* (!curScale, p);
                              reducePrime p
                            end
                          else
                            let
                              val mC = n - k
                              val cBlock = IntMat.tabulate (mC, mC, fn (i, j) => IntMat.sub (gPrime, k + i, k + j))
                              val isoC = findIsotropicSubspaceModP (cBlock, p)
                              val s = List.length isoC
                            in
                              if 2 * (k + s) > n then
                                let
                                  val vC = completeBasisModP (mC, isoC)
                                  val fullV = IntMat.tabulate (n, n, fn (i, j) =>
                                    if i >= k andalso j >= k then IntMat.sub (vC, i - k, j - k)
                                    else if i = j then oneI else zeroI)
                                  val g2 = IntMat.mul (IntMat.transpose fullV, IntMat.mul (!curG, fullV))
                                  val ks = k + s
                                  val dRat = scaleColsRat (Vector.tabulate (n, fn i =>
                                    if i < ks then Rational.one else Rational.fromIntInf p))
                                  val g3 = IntMat.tabulate (n, n, fn (i, j) =>
                                    let val x = IntMat.sub (g2, i, j) in
                                      if i < ks andalso j < ks then IntInf.quot (x, p)
                                      else if i >= ks andalso j >= ks then IntInf.* (x, p)
                                      else x
                                    end)
                                in
                                  curG := g3;
                                  curU := RatMat.mul (!curU, RatMat.mul (RatMat.fromIntMat fullV, dRat));
                                  curScale := IntInf.* (!curScale, p);
                                  reducePrime p
                                end
                              else ()
                            end
                    end
                end
            end

          val () = stripContent ()
          val {factors, ...} = FactorInt.factorInt (IntInf.abs (IntMat.det (!curG)))
          val () = List.app (fn (p, _) => reducePrime p) factors
          val {redGram = gFinal, u = uLll} = indefLllGram (!curG)
        in
          {form = gFinal, transform = RatMat.mul (!curU, RatMat.fromIntMat uLll), scale = !curScale}
        end
    end

  (* ---- Denis Simon's `solve` (`qfsolve`) ---- *)

  fun solveDim2 (g : IntMat.t) : solve_result =
    let
      val a = IntMat.sub (g, 0, 0)
      val b = IntMat.sub (g, 0, 1)
      val c = IntMat.sub (g, 1, 1)
      val d = IntInf.- (IntInf.* (b, b), IntInf.* (a, c))
      val s = isqrtInf d
    in
      if IntInf.* (s, s) = d then
        let
          val v = if a <> zeroI then Vector.fromList [IntInf.+ (IntInf.~ b, s), a]
                  else Vector.fromList [oneI, zeroI]
        in
          Isotropic (normalizePrimVec v)
        end
      else
        let
          val {factors, ...} = FactorInt.factorInt d
          fun findOdd [] = IntInf.fromInt 2
            | findOdd ((p, e) :: rest) = if e mod 2 = 1 then p else findOdd rest
        in
          LocalObstruction (findOdd factors)
        end
    end

  fun isSquareQp (q : Rational.t, p : IntInf.int) : bool =
    let
      val num = Rational.num q
      val den = Rational.den q
      fun valOut (x, e) =
        if IntInf.rem (x, p) = zeroI then valOut (IntInf.quot (x, p), e + 1)
        else (x, e)
      val (u, eu) = valOut (num, 0)
      val (v, ev) = valOut (den, 0)
    in
      if (eu - ev) mod 2 <> 0 then false
      else
        let val prod = IntInf.* (u, v) in
          if p = twoI then IntInf.mod (prod, IntInf.fromInt 8) = oneI
          else ArithFn.kronecker (prod, p) = 1
        end
    end

  fun hasseInvariant (diag : Rational.t vector, p : IntInf.int) : int =
    let
      val n = Vector.length diag
      fun outer (i, acc) =
        if i >= n then acc
        else
          let
            fun inner (j, s) =
              if j >= n then s
              else
                let val h = ArithFn.hilbert (Vector.sub (diag, i), Vector.sub (diag, j), SOME p) in
                  inner (j + 1, s * h)
                end
          in
            outer (i + 1, inner (i + 1, acc))
          end
    in
      outer (0, 1)
    end

  fun searchSmallVec (g : IntMat.t, bound : int) : IntInf.int vector option =
    let
      val n = IntMat.rows g
      val arr = Array.array (n, zeroI)
      fun checkNz i =
        if i >= n then false
        else if Array.sub (arr, i) <> zeroI then true
        else checkNz (i + 1)
      fun go k =
        if k >= n then
          if checkNz 0 then
            let val v = Array.vector arr in
              if evalIntQuad (g, v) = zeroI then SOME (normalizePrimVec v) else NONE
            end
          else NONE
        else
          let
            fun loop i =
              if i > bound then NONE
              else
                (Array.update (arr, k, IntInf.fromInt i);
                 case go (k + 1) of
                   SOME v => SOME v
                 | NONE => loop (i + 1))
          in
            loop (~bound)
          end
    in
      go 0
    end

  (* Exact diagonal ternary solver a*x^2 + b*y^2 + c*z^2 = 0 (mixed signs, unobstructed) *)
  fun solveDiag3 (a0 : IntInf.int, b0 : IntInf.int, c0 : IntInf.int) : IntInf.int vector =
    let
      val g3 = IntMat.diagonal (Vector.fromList [a0, b0, c0])
      val {form = gMin, transform = uMin, ...} = minimize g3
      val {redGram = gRed, u = uIndef} = indefLllGram gMin
      val vRed =
        case searchSmallVec (gRed, 4) of
          SOME v => v
        | NONE =>
            (* Fallback: reduce 3D congruence lattice of a*x^2 + b*y^2 + c*z^2 = 0 *)
            case searchSmallVec (gRed, 12) of
              SOME v => v
            | NONE => MathError.raiseError (MathError.Domain, "QuadForm.solve", "unimodular ternary search exhausted")
      val uTotal = RatMat.mul (uMin, RatMat.fromIntMat uIndef)
      val vRat = Vector.tabulate (3, fn i =>
        let
          fun dot (j, acc) =
            if j >= 3 then acc
            else dot (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (uTotal, i, j), Rational.fromIntInf (Vector.sub (vRed, j)))))
        in
          dot (0, Rational.zero)
        end)
    in
      ratVecToPrimInt vRat
    end

  fun solve (g : IntMat.t) : solve_result =
    let
      val n = checkIntSym ("QuadForm.solve", g)
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, "QuadForm.solve", "empty quadratic form")
        else ()
    in
      if n = 1 then
        if IntMat.sub (g, 0, 0) = zeroI then Isotropic (Vector.fromList [oneI])
        else LocalObstruction negOneI
      else if IntMat.det g = zeroI then
        let val ker = IntMat.kerInt g in
          Isotropic (normalizePrimVec (Vector.tabulate (n, fn i => IntMat.sub (ker, i, 0))))
        end
      else
        let
          val (pos, neg) = sign (RatMat.fromIntMat g)
        in
          if pos = 0 orelse neg = 0 then LocalObstruction negOneI
          else if n = 2 then solveDim2 g
          else
            let
              val {form = gMin, transform = uMin, ...} = minimize g
              val {redGram = gRed, u = uIndef} = indefLllGram gMin
              val uTot = RatMat.mul (uMin, RatMat.fromIntMat uIndef)

              fun mapBack (vRed : IntInf.int vector) : IntInf.int vector =
                let
                  val vRat = Vector.tabulate (n, fn i =>
                    let
                      fun dot (j, acc) =
                        if j >= n then acc
                        else dot (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (uTot, i, j), Rational.fromIntInf (Vector.sub (vRed, j)))))
                    in
                      dot (0, Rational.zero)
                    end)
                in
                  ratVecToPrimInt vRat
                end

              (* Check diagonal zeros and 2x2 isotropic subforms in gRed *)
              fun checkQuick () =
                let
                  fun diagZero i =
                    if i >= n then NONE
                    else if IntMat.sub (gRed, i, i) = zeroI then
                      SOME (Vector.tabulate (n, fn j => if j = i then oneI else zeroI))
                    else diagZero (i + 1)
                  fun sub2 (i, j) =
                    if i >= n then NONE
                    else if j >= n then sub2 (i + 1, i + 2)
                    else
                      let
                        val a = IntMat.sub (gRed, i, i)
                        val b = IntMat.sub (gRed, i, j)
                        val c = IntMat.sub (gRed, j, j)
                        val d = IntInf.- (IntInf.* (b, b), IntInf.* (a, c))
                      in
                        if IntInf.>= (d, zeroI) then
                          let val s = isqrtInf d in
                            if IntInf.* (s, s) = d then
                              let val (xi, xj) = if a <> zeroI then (IntInf.+ (IntInf.~ b, s), a) else (oneI, zeroI) in
                                SOME (Vector.tabulate (n, fn k => if k = i then xi else if k = j then xj else zeroI))
                              end
                            else sub2 (i, j + 1)
                          end
                        else sub2 (i, j + 1)
                      end
                in
                  case diagZero 0 of
                    SOME v => SOME v
                  | NONE => sub2 (0, 1)
                end
            in
              case checkQuick () of
                SOME vRed => Isotropic (mapBack vRed)
              | NONE =>
                  if n = 3 then
                    let
                      val detMin = IntInf.abs (IntMat.det gMin)
                    in
                      if IntInf.> (detMin, oneI) then
                        let
                          val {diag, ...} = gaussRed (RatMat.fromIntMat gMin)
                          val d0 = Vector.sub (diag, 0)
                          val d1 = Vector.sub (diag, 1)
                          val d2 = Vector.sub (diag, 2)
                          val a = Rational.~ (Rational.* (d0, d2))
                          val b = Rational.~ (Rational.* (d1, d2))
                          val {factors, ...} = FactorInt.factorInt detMin
                          val primes = twoI :: List.map #1 factors
                          fun findObs [] =
                                MathError.raiseError (MathError.Domain, "QuadForm.solve", "no local obstruction found")
                            | findObs (p :: ps) =
                                if ArithFn.hilbert (a, b, SOME p) = ~1 then LocalObstruction p
                                else findObs ps
                        in
                          findObs primes
                        end
                      else
                        case searchSmallVec (gRed, 4) of
                          SOME vRed => Isotropic (mapBack vRed)
                        | NONE =>
                            let
                              val {transform = uG, diag} = gaussRed (RatMat.fromIntMat gRed)
                              val (dMat, lcmD) = RatMat.clearDenom (RatMat.fromRows (Vector.fromList [diag]))
                              val vDiag = solveDiag3 (IntMat.sub (dMat, 0, 0), IntMat.sub (dMat, 0, 1), IntMat.sub (dMat, 0, 2))
                              val _ = lcmD
                              val vG = Vector.tabulate (3, fn i =>
                                let
                                  fun dot (j, acc) =
                                    if j >= 3 then acc
                                    else dot (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (uG, i, j), Rational.fromIntInf (Vector.sub (vDiag, j)))))
                                in
                                  dot (0, Rational.zero)
                                end)
                            in
                              Isotropic (mapBack (ratVecToPrimInt vG))
                            end
                    end
                  else
                    let
                      val {transform = uG, diag} = gaussRed (RatMat.fromIntMat gMin)
                      val uAll = RatMat.mul (uMin, uG)
                      fun mapDiag (vD : Rational.t vector) : IntInf.int vector =
                        let
                          val vRat = Vector.tabulate (n, fn i =>
                            let
                              fun dot (j, acc) =
                                if j >= n then acc
                                else dot (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (uAll, i, j), Vector.sub (vD, j))))
                            in
                              dot (0, Rational.zero)
                            end)
                        in
                          ratVecToPrimInt vRat
                        end
                      val detMin = IntInf.abs (IntMat.det gMin)
                      val {factors, ...} = FactorInt.factorInt detMin
                      val primes = twoI :: List.filter (fn p => p <> twoI) (List.map #1 factors)
                      (* Check 4D Hasse-Minkowski local obstructions *)
                      val obsOpt =
                        if n <> 4 then NONE
                        else
                          let
                            val detProd = Vector.foldl Rational.* Rational.one diag
                            fun checkP [] = NONE
                              | checkP (p :: ps) =
                                  let
                                    val sq = isSquareQp (detProd, p)
                                    val h = hasseInvariant (diag, p)
                                    val target = ~(ArithFn.hilbert (Rational.~ Rational.one, Rational.~ Rational.one, SOME p))
                                  in
                                    if sq andalso h = target then SOME p else checkP ps
                                  end
                          in
                            checkP primes
                          end
                    in
                      case obsOpt of
                        SOME p => LocalObstruction p
                      | NONE =>
                          (case searchSmallVec (gRed, 2) of
                             SOME vRed => Isotropic (mapBack vRed)
                           | NONE =>
                               (* Reduce n >= 4 to n = 3 by specializing extra variables over Q *)
                               let
                                 val posIdx =
                                   let fun f i = if Rational.sign (Vector.sub (diag, i)) > 0 then i else f (i + 1) in f 0 end
                                 val negIdx =
                                   let fun f i = if Rational.sign (Vector.sub (diag, i)) < 0 then i else f (i + 1) in f 0 end
                                 val otherIdxs = List.filter (fn i => i <> posIdx andalso i <> negIdx) (List.tabulate (n, fn i => i))
                                 val idx2 = List.nth (otherIdxs, 0)
                                 val remIdxs = List.tl otherIdxs
                                 val d0 = Vector.sub (diag, posIdx)
                                 val d1 = Vector.sub (diag, negIdx)
                                 val d2 = Vector.sub (diag, idx2)
                                 val maxSearchSteps = 5000

                                 fun trySpecialize (uQ : Rational.t, zVals : Rational.t list) : IntInf.int vector option =
                                   let
                                     fun addExtra ([], [], acc) = acc
                                       | addExtra (i :: is, z :: zs, acc) =
                                           addExtra (is, zs, Rational.+ (acc, Rational.* (Vector.sub (diag, i), Rational.* (z, z))))
                                       | addExtra (_, _, acc) = acc
                                     val d2Eff = addExtra (remIdxs, zVals, Rational.* (d2, Rational.* (uQ, uQ)))
                                   in
                                     if Rational.isZero d2Eff then
                                       let
                                         val vD = Array.array (n, Rational.zero)
                                         val () = Array.update (vD, idx2, uQ)
                                         val () = ListPair.app (fn (i, z) => Array.update (vD, i, z)) (remIdxs, zVals)
                                       in
                                         SOME (mapDiag (Array.vector vD))
                                       end
                                     else
                                       let
                                         val subRat = RatMat.fromRows (Vector.fromList [
                                           Vector.fromList [d0, Rational.zero, Rational.zero],
                                           Vector.fromList [Rational.zero, d1, Rational.zero],
                                           Vector.fromList [Rational.zero, Rational.zero, d2Eff]])
                                         val (subInt, _) = RatMat.clearDenom subRat
                                       in
                                         case solve subInt of
                                           LocalObstruction _ => NONE
                                         | Isotropic v3 =>
                                             let
                                               val vD = Array.array (n, Rational.zero)
                                               val x2 = Rational.fromIntInf (Vector.sub (v3, 2))
                                               val () = Array.update (vD, posIdx, Rational.fromIntInf (Vector.sub (v3, 0)))
                                               val () = Array.update (vD, negIdx, Rational.fromIntInf (Vector.sub (v3, 1)))
                                               val () = Array.update (vD, idx2, Rational.* (uQ, x2))
                                               val () = ListPair.app (fn (i, z) =>
                                                 Array.update (vD, i, Rational.* (z, x2))) (remIdxs, zVals)
                                             in
                                               SOME (mapDiag (Array.vector vD))
                                             end
                                       end
                                   end

                                 (* Try setting all remIdxs to 0 first, then vary each remIdx with coprime (u, v), then mixed *)
                                 fun searchAll () : IntInf.int vector =
                                   case trySpecialize (Rational.one, List.map (fn _ => Rational.zero) remIdxs) of
                                     SOME res => res
                                   | NONE =>
                                       let
                                         val mRem = List.length remIdxs
                                         fun trySinglePairs (s : int, u : int, rIdx : int, steps : int) : IntInf.int vector =
                                           if steps >= maxSearchSteps then
                                             MathError.raiseError (MathError.Budget, "QuadForm.solve", "isotropic search budget exhausted")
                                           else if rIdx >= mRem then
                                             (* Also try small multi-coordinate tuples when mRem >= 2 *)
                                             if mRem >= 2 andalso s <= 8 then
                                               let
                                                 val zVals = List.tabulate (mRem, fn k =>
                                                   Rational.fromInt (1 + ((s + k) mod 3)))
                                               in
                                                 case trySpecialize (Rational.fromInt u, zVals) of
                                                   SOME res => res
                                                 | NONE =>
                                                     if u < s then trySinglePairs (s, u + 1, rIdx, steps + 1)
                                                     else trySinglePairs (s + 1, 1, 0, steps + 1)
                                               end
                                             else trySinglePairs (s + 1, 1, 0, steps)
                                           else if u >= s then
                                             trySinglePairs (s, 1, rIdx + 1, steps)
                                           else
                                             let
                                               val v = s - u
                                               val uI = IntInf.fromInt u
                                               val vI = IntInf.fromInt v
                                             in
                                               if gcdInf (uI, vI) <> oneI then
                                                 trySinglePairs (s, u + 1, rIdx, steps)
                                               else
                                                 let
                                                   val uQ = Rational.fromIntInf uI
                                                   val vQ = Rational.fromIntInf vI
                                                   val zVals = List.tabulate (mRem, fn k =>
                                                     if k = rIdx then vQ else Rational.zero)
                                                 in
                                                   case trySpecialize (uQ, zVals) of
                                                     SOME res => res
                                                   | NONE => trySinglePairs (s, u + 1, rIdx, steps + 1)
                                                 end
                                             end
                                       in
                                         trySinglePairs (2, 1, 0, 0)
                                       end
                               in
                                 Isotropic (searchAll ())
                               end)
                    end
            end
        end
    end

  (* ---- Conic parametrization (`param`) ---- *)

  fun param (g : IntMat.t, sol : IntInf.int vector, degFlag : bool) : IntPoly.t vector =
    let
      val n = checkIntSym ("QuadForm.param", g)
      val () =
        if n <> 3 orelse Vector.length sol <> 3 then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.param", "requires 3x3 matrix and length-3 vector")
        else if IntMat.det g = zeroI then
          MathError.raiseError (MathError.Singular, "QuadForm.param", "conic matrix is singular")
        else if evalIntQuad (g, sol) <> zeroI orelse Vector.all (fn x => x = zeroI) sol then
          MathError.raiseError (MathError.Domain, "QuadForm.param", "sol must be a nonzero isotropic vector")
        else ()
      val primSol = normalizePrimVec sol
      val {u, ...} = IntMat.snfWithTransforms (IntMat.fromCols (Vector.fromList [primSol]))
      val pMat = invUnimodular u
      val gPrime = IntMat.mul (IntMat.transpose pMat, IntMat.mul (g, pMat))
      (* In gPrime, entry (0, 0) = 0:
         [ 0  a  b ]
         [ a  c  d ]
         [ b  d  e ]
      *)
      val a = IntMat.sub (gPrime, 0, 1)
      val b = IntMat.sub (gPrime, 0, 2)
      val c = IntMat.sub (gPrime, 1, 1)
      val d = IntMat.sub (gPrime, 1, 2)
      val e = IntMat.sub (gPrime, 2, 2)

      (* Optionally optimize (v, w) coordinates by 2D LLL when degFlag is true *)
      val (pOpt, a', b', c', d', e') =
        if not degFlag then (pMat, a, b, c, d, e)
        else
          let
            val binGram = IntMat.fromRows (Vector.fromList [
              Vector.fromList [IntInf.+ (IntInf.* (c, c), IntInf.* (a, a)), IntInf.+ (IntInf.* (c, d), IntInf.* (a, b))],
              Vector.fromList [IntInf.+ (IntInf.* (c, d), IntInf.* (a, b)), IntInf.+ (IntInf.* (d, d), IntInf.* (b, b))]])
            val detBin = IntMat.det binGram
          in
            if detBin = zeroI then (pMat, a, b, c, d, e)
            else
              let
                val u2 = Lattice.lllGram {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)} binGram
                val pFull = IntMat.tabulate (3, 3, fn (i, j) =>
                  if i = 0 andalso j = 0 then oneI
                  else if i >= 1 andalso j >= 1 then IntMat.sub (u2, i - 1, j - 1)
                  else zeroI)
                val p2 = IntMat.mul (pMat, pFull)
                val g2 = IntMat.mul (IntMat.transpose p2, IntMat.mul (g, p2))
              in
                (p2, IntMat.sub (g2, 0, 1), IntMat.sub (g2, 0, 2),
                 IntMat.sub (g2, 1, 1), IntMat.sub (g2, 1, 2), IntMat.sub (g2, 2, 2))
              end
          end

      val uPoly = IntPoly.fromCoeffs (Vector.fromList [IntInf.~ e', IntInf.* (IntInf.fromInt ~2, d'), IntInf.~ c'])
      val vPoly = IntPoly.fromCoeffs (Vector.fromList [zeroI, IntInf.* (twoI, b'), IntInf.* (twoI, a')])
      val wPoly = IntPoly.fromCoeffs (Vector.fromList [IntInf.* (twoI, b'), IntInf.* (twoI, a')])
      val uvw = Vector.fromList [uPoly, vPoly, wPoly]
      val rawPolys = Vector.tabulate (3, fn i =>
        let
          fun sumJ (j, acc) =
            if j >= 3 then acc
            else sumJ (j + 1, IntPoly.add (acc, IntPoly.scale (IntMat.sub (pOpt, i, j), Vector.sub (uvw, j))))
        in
          sumJ (0, IntPoly.zero)
        end)
      val polyGcd = IntPoly.gcd (Vector.sub (rawPolys, 0),
                      IntPoly.gcd (Vector.sub (rawPolys, 1), Vector.sub (rawPolys, 2)))
      val reducedPolys =
        if IntPoly.degree polyGcd >= 1 then
          Vector.map (fn p => case IntPoly.exactDiv (p, polyGcd) of SOME q => q | NONE => p) rawPolys
        else rawPolys
      val totalContent = Vector.foldl (fn (p, acc) => gcdInf (acc, IntPoly.content p)) zeroI reducedPolys
      val divC = if totalContent = zeroI then oneI else totalContent
    in
      Vector.map (fn p =>
        IntPoly.fromCoeffs (Vector.map (fn cf => IntInf.quot (cf, divC)) (IntPoly.toCoeffs p))) reducedPolys
    end

  (* ---- Arbitrary-precision BallLinAlg wrappers ---- *)

  fun matQr (prec : int) (a : BallLinAlg.complex_mat)
      : {q : BallLinAlg.complex_mat, r : BallLinAlg.complex_mat} =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.matQr", "prec must be positive")
        else ()
    in
      BallLinAlg.complexQr prec a
    end

  fun matHouseholder (prec : int) (qFactor : BallLinAlg.complex_mat, rhs : BallLinAlg.complex_mat)
      : BallLinAlg.complex_mat =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.matHouseholder", "prec must be positive")
        else ()
      val qr = BallLinAlg.complexRows qFactor
      val qc = BallLinAlg.complexCols qFactor
      val rr = BallLinAlg.complexRows rhs
      val () =
        if qr <> qc orelse qc <> rr then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.matHouseholder", "dimension mismatch")
        else ()
    in
      BallLinAlg.complexMul prec (BallLinAlg.complexConjTranspose qFactor, rhs)
    end

  fun matEigen (prec : int) (a : BallLinAlg.complex_mat)
      : {values : ComplexBall.t list, vectors : BallLinAlg.complex_mat} =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.matEigen", "prec must be positive")
        else ()
      val n = BallLinAlg.complexRows a
      val c = BallLinAlg.complexCols a
      val () =
        if n <> c then
          MathError.raiseError (MathError.DimensionMismatch, "QuadForm.matEigen", "matrix must be square")
        else ()
      val values = BallLinAlg.complexEigenvalues prec a
    in
      if n = 1 then
        {values = values, vectors = BallLinAlg.complexIdentity 1}
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, prec + 64 + 4 * n))
          val valArr = Vector.fromList values

          (* Solve (A - lam * I) * v = 0 for a representative eigenvector via QR nullspace of (A - lam * I)^H *)
          fun eigVecFor (j : int, lam : ComplexBall.t) : ComplexBall.t vector =
            let
              val lamMid = ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re lam)),
                                            RealBall.fromBigFloat (RealBall.mid (ComplexBall.im lam)))
              val shifted = BallLinAlg.complexFromRows (Vector.tabulate (n, fn r =>
                Vector.tabulate (n, fn col =>
                  let val z = BallLinAlg.complexSub (a, r, col) in
                    if r = col then ComplexBall.sub wp (z, lamMid) else z
                  end)))
              val {q, ...} = BallLinAlg.complexQr wp (BallLinAlg.complexConjTranspose shifted)
              (* Last column of Q approximates the right nullspace vector *)
              val rawV = Vector.tabulate (n, fn r => BallLinAlg.complexSub (q, r, n - 1))
              (* Gap to nearest other eigenvalue for certified perturbation radius *)
              fun minGap (i, cur) =
                if i >= n then cur
                else if i = j then minGap (i + 1, cur)
                else
                  let
                    val d = ComplexBall.abs wp (ComplexBall.sub wp (lam, Vector.sub (valArr, i)))
                  in
                    if RealBall.containsZero d then SOME BigFloat.zero
                    else
                      let val dLo = RealBall.lower wp d in
                        case cur of
                          NONE => SOME dLo
                        | SOME m => SOME (BigFloat.min (m, dLo))
                      end
                  end
              val resNorm =
                let
                  fun sumR (r, acc) =
                    if r >= n then RealBall.sqrt wp acc
                    else
                      let
                        fun dot (col, s) =
                          if col >= n then s
                          else dot (col + 1, ComplexBall.add wp (s, ComplexBall.mul wp (
                            BallLinAlg.complexSub (a, r, col), Vector.sub (rawV, col))))
                        val diff = ComplexBall.sub wp (dot (0, ComplexBall.zero),
                                     ComplexBall.mul wp (lam, Vector.sub (rawV, r)))
                      in
                        sumR (r + 1, RealBall.add wp (acc, ComplexBall.absSq wp diff))
                      end
                in
                  sumR (0, RealBall.zero)
                end
              val fallback = Mag.from2Exp (IntInf.fromInt (~prec))
              val errMag =
                case minGap (0, NONE) of
                  NONE => fallback
                | SOME gLo =>
                    if BigFloat.gt (gLo, BigFloat.zero) then
                      Mag.max (fallback, BigFloat.magUpper (BigFloat.divide (wp, BigFloat.ToPosInf, RealBall.upper wp resNorm, gLo)))
                    else fallback
            in
              Vector.map (fn z =>
                let
                  val zw = ComplexBall.addError (z, errMag)
                in
                  ComplexBall.add prec (zw, ComplexBall.zero)
                end) rawV
            end

          val cols = Vector.tabulate (n, fn j => eigVecFor (j, Vector.sub (valArr, j)))
          val vecMat = BallLinAlg.complexFromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => Vector.sub (Vector.sub (cols, j), i))))
        in
          {values = values, vectors = vecMat}
        end
    end

  fun normL2 (prec : int) (xs : ComplexBall.t vector) : RealBall.t =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.normL2", "prec must be positive")
        else ()
      val n = Vector.length xs
      val wp = Int.max (prec + 16, 64)
      fun sumSq (i, acc) =
        if i >= n then acc
        else sumSq (i + 1, RealBall.add wp (acc, ComplexBall.absSq wp (Vector.sub (xs, i))))
    in
      if n = 0 then RealBall.zero
      else RealBall.add prec (sumSq (0, RealBall.zero), RealBall.zero)
    end

  fun normLp (prec : int) (xs : ComplexBall.t vector, pOpt : RealBall.t option) : RealBall.t =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "QuadForm.normLp", "prec must be positive")
        else ()
      val n = Vector.length xs
      val wp = Int.max (prec + 24, 64)
    in
      if n = 0 then RealBall.zero
      else
        case pOpt of
          NONE =>
            let
              fun maxAbs (i, acc) =
                if i >= n then acc
                else maxAbs (i + 1, RealBall.max wp (acc, ComplexBall.abs wp (Vector.sub (xs, i))))
            in
              RealBall.add prec (maxAbs (1, ComplexBall.abs wp (Vector.sub (xs, 0))), RealBall.zero)
            end
        | SOME p =>
            if not (RealBall.isFinite p) orelse not (RealBall.isPositive p) then
              MathError.raiseError (MathError.Domain, "QuadForm.normLp", "p must be strictly positive and finite")
            else if RealBall.eq (p, RealBall.one) = RealBall.SurelyTrue then
              let
                fun sumAbs (i, acc) =
                  if i >= n then acc
                  else sumAbs (i + 1, RealBall.add wp (acc, ComplexBall.abs wp (Vector.sub (xs, i))))
              in
                RealBall.add prec (sumAbs (0, RealBall.zero), RealBall.zero)
              end
            else if RealBall.eq (p, RealBall.fromInt 2) = RealBall.SurelyTrue then
              RealBall.sqrt prec (normL2 wp xs)
            else
              let
                val absVec = Vector.tabulate (n, fn i => ComplexBall.abs wp (Vector.sub (xs, i)))
                val maxA = Vector.foldl (fn (a, acc) => RealBall.max wp (acc, a)) RealBall.zero absVec
              in
                if RealBall.isZero maxA then RealBall.zero
                else
                  let
                    val invP = RealBall.inv wp p
                    fun powSafe a =
                      if RealBall.isZero a then RealBall.zero
                      else if RealBall.isPositive a then RealElem.pow wp (a, p)
                      else
                        let
                          val up = RealBall.fromBigFloat (RealBall.upper wp a)
                          val upPow = RealElem.pow wp (up, p)
                        in
                          RealBall.fromInterval wp (BigFloat.zero, RealBall.upper wp upPow)
                        end
                    val sumP =
                      if RealBall.isPositive maxA then
                        let
                          fun go (i, acc) =
                            if i >= n then acc
                            else
                              let val r = RealBall.divide wp (Vector.sub (absVec, i), maxA) in
                                go (i + 1, RealBall.add wp (acc, powSafe r))
                              end
                        in
                          RealBall.mul wp (maxA, RealElem.pow wp (go (0, RealBall.zero), invP))
                        end
                      else
                        let
                          fun go (i, acc) =
                            if i >= n then acc
                            else go (i + 1, RealBall.add wp (acc, powSafe (Vector.sub (absVec, i))))
                        in
                          RealElem.pow wp (go (0, RealBall.zero), invP)
                        end
                  in
                    RealBall.add prec (sumP, RealBall.zero)
                  end
              end
    end
end
