(* Buchmann's subexponential class group and fundamental unit group engine
   (`bnf`), unconditional GRH-free certification (`bnfcertify`), principal ideal
   testing, S-units, norm equations, logarithmic class groups, and Dedekind
   zeta Dirichlet coefficients.

   Implements: BNF *)

structure Bnf :> BNF =
struct
  (* ---- Types ---- *)

  type relation = {
    alpha : Nf.elt,
    exps : IntInf.int vector,
    logEmb : RealBall.t vector
  }

  type t = {
    nf : Nf.t,
    kWp : Nf.t,
    prec : int,
    status : MathError.grh_status,
    fb : Nf.prime_ideal vector,
    hnfMat : IntMat.t,
    relations : relation vector,
    kerBasis : IntMat.t,
    clGroup : AbelianGroup.t,
    clGens : Ideal.t list,
    snfU : IntMat.t,
    reg : RealBall.t,
    tuOrder : int,
    tuGen : Nf.elt,
    fu : Nf.elt list,
    fuLogs : RealBall.t vector list,
    relSolver : (IntInf.int vector -> IntInf.int vector option) option ref
  }

  type sunit_data = {
    nf : Nf.t,
    primes : Nf.prime_ideal list,
    hnfS : IntMat.t,
    sGens : Nf.elt list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4

  fun lllCols (opts : {delta : Rational.t, removeDeps : bool}) (basisCols : IntMat.t) : IntMat.t =
    IntMat.transpose (Lattice.lll opts (IntMat.transpose basisCols))

  (* ---- Small integer, matrix, and RealBall helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base : IntInf.int, k : int, acc : IntInf.int) : IntInf.int =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x : IntInf.int, y : IntInf.int) : IntInf.int =
        if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun extGcdInf (a : IntInf.int, b : IntInf.int)
        : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let val (q, r2) = IntInf.quotRem (r0, r1) in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} =
        go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val {g, u, ...} = extGcdInf (IntInf.mod (a, m), m) in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "Bnf.invMod",
          "element not invertible modulo modulus")
      else IntInf.mod (u, pNormalize m)
    end
  and pNormalize (m : IntInf.int) : IntInf.int = m

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (base : IntInf.int, exp : IntInf.int, acc : IntInf.int) : IntInf.int =
          if exp <= zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (exp, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, base), m)
                else acc
              val base' = IntInf.mod (IntInf.* (base, base), m)
            in
              go (base', IntInf.~>> (exp, 0w1), acc')
            end
      in
        go (IntInf.mod (b, m), e, oneI)
      end

  fun bitLengthInf (n : IntInf.int) : int = MathBits.bitLength n

  fun fromIntElt (k : Nf.t, c : IntInf.int) : Nf.elt =
    let val n = Nf.degree k in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = 0 then Rational.fromIntInf c else Rational.zero))
    end

  fun isIntegralElt (x : Nf.elt) : bool =
    Vector.all (fn c => Rational.den c = oneI) (Nf.toCoords x)

  fun isZeroElt (x : Nf.elt) : bool =
    Vector.all Rational.isZero (Nf.toCoords x)

  fun invUnimodular (u : IntMat.t) : IntMat.t =
    let val n = IntMat.rows u in
      if n = 0 then IntMat.zero (0, 0)
      else
        case RatMat.invOpt (RatMat.fromIntMat u) of
          NONE => MathError.raiseError (MathError.Singular, "Bnf.invUnimodular",
                    "matrix is not invertible")
        | SOME invR =>
            let val (numM, den) = RatMat.clearDenom invR in
              if den = oneI then numM
              else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numM, i, j), den))
            end
    end

  fun solveUpperHnf (h : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    let
      val m = IntMat.rows h
      val n = IntMat.cols h
    in
      if m <> n orelse Vector.length rhs <> m then NONE
      else
        let
          val y = Array.array (m, zeroI)
          fun back i =
            if i < 0 then SOME (Array.vector y)
            else
              let
                fun sumRight (j, acc) =
                  if j >= m then acc
                  else sumRight (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (h, i, j), Array.sub (y, j))))
                val rem = IntInf.- (Vector.sub (rhs, i), sumRight (i + 1, zeroI))
                val diag = IntMat.sub (h, i, i)
              in
                if diag = zeroI then
                  if rem = zeroI then (Array.update (y, i, zeroI); back (i - 1))
                  else NONE
                else
                  let val (q, r) = IntInf.quotRem (rem, diag) in
                    if r <> zeroI then NONE
                    else (Array.update (y, i, q); back (i - 1))
                  end
              end
        in
          back (m - 1)
        end
    end

  fun prepareIntSolver (mMat : IntMat.t) : IntInf.int vector -> IntInf.int vector option =
    let
      val m = IntMat.rows mMat
      val c = IntMat.cols mMat
    in
      if m = 0 then (fn _ => SOME (Vector.tabulate (c, fn _ => zeroI)))
      else if c < m then (fn _ => NONE)
      else
        let
          val {h, u} = IntMat.colHnfWithTransform mMat
          val kRank = c - m
          val hSq = IntMat.tabulate (m, m, fn (i, j) => IntMat.sub (h, i, kRank + j))
          val kCols =
            if kRank = 0 then Array.array (0, Vector.fromList [])
            else
              let
                val kerRaw = IntMat.tabulate (c, kRank, fn (i, j) => IntMat.sub (u, i, j))
                val kerRed =
                  if kRank <= 1 then kerRaw
                  else IntMat.mul (kerRaw, lllCols {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100),
                                                    removeDeps = false} kerRaw)
              in
                Array.tabulate (kRank, fn j => Vector.tabulate (c, fn i => IntMat.sub (kerRed, i, j)))
              end
          fun dotV (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int =
            let
              fun go (i, acc) =
                if i >= c then acc
                else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (a, i), Vector.sub (b, i))))
            in
              go (0, zeroI)
            end
        in
          fn (rhs : IntInf.int vector) =>
            case solveUpperHnf (hSq, rhs) of
              NONE => NONE
            | SOME y =>
                let
                  val x0 = Array.tabulate (c, fn i =>
                    let
                      fun dot (j, acc) =
                        if j >= m then acc
                        else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (u, i, kRank + j),
                                                                  Vector.sub (y, j))))
                    in
                      dot (0, zeroI)
                    end)
                in
                  if kRank = 0 then SOME (Array.vector x0)
                  else
                    let
                      fun pass j =
                        if j < 0 then ()
                        else
                          let
                            val kj = Array.sub (kCols, j)
                            val nn = dotV (kj, kj)
                          in
                            if nn > zeroI then
                              let
                                val xCur = Array.vector x0
                                val dp = dotV (xCur, kj)
                                val q =
                                  let
                                    val twoDp = IntInf.* (twoI, dp)
                                  in
                                    if IntInf.>= (twoDp, zeroI) then
                                      IntInf.quot (IntInf.+ (twoDp, nn), IntInf.* (twoI, nn))
                                    else
                                      IntInf.~ (IntInf.quot (IntInf.+ (IntInf.~ twoDp, nn), IntInf.* (twoI, nn)))
                                  end
                              in
                                if q <> zeroI then
                                  let
                                    fun subI i =
                                      if i >= c then ()
                                      else (Array.update (x0, i, IntInf.- (Array.sub (x0, i),
                                              IntInf.* (q, Vector.sub (kj, i))));
                                            subI (i + 1))
                                  in
                                    subI 0
                                  end
                                else ()
                              end
                            else ();
                            pass (j - 1)
                          end
                      val () = (pass (kRank - 1); pass (kRank - 1))
                    in
                      SOME (Array.vector x0)
                    end
                end
        end
    end

  fun solveIntSystem (mMat : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    prepareIntSolver mMat rhs

  fun logEmbed (wp : int) (k : Nf.t, alpha : Nf.elt) : RealBall.t vector =
    let
      val (r1, r2) = Nf.sign k
      val embs = Nf.eltEmbed wp (k, alpha)
    in
      Vector.tabulate (r1 + r2, fn j =>
        let
          val z = Vector.sub (embs, j)
          val absZ = ComplexBall.abs wp z
          val lnZ = RealElem.ln wp absZ
        in
          if j < r1 then lnZ else RealBall.mul2Exp (lnZ, oneI)
        end)
    end

  fun combineLogVecs (wp : int) (vecs : RealBall.t vector vector, exps : IntInf.int vector) : RealBall.t vector =
    let
      val m = Vector.length vecs
    in
      if m = 0 then Vector.fromList []
      else
        let
          val d = Vector.length (Vector.sub (vecs, 0))
        in
          Vector.tabulate (d, fn i =>
            let
              fun sumJ (j, acc) =
                if j >= m then acc
                else
                  let val e = Vector.sub (exps, j) in
                    if e = zeroI then sumJ (j + 1, acc)
                    else
                      let val term = RealBall.mul wp (RealBall.fromIntInf e, Vector.sub (Vector.sub (vecs, j), i)) in
                        sumJ (j + 1, RealBall.add wp (acc, term))
                      end
                  end
            in
              sumJ (0, RealBall.zero)
            end)
        end
    end

  fun roundBallNearest (b : RealBall.t) : IntInf.int option =
    case RealBall.roundInt b of
      SOME n => SOME n
    | NONE =>
        if not (RealBall.isFinite b) then NONE
        else
          let
            val m = RealBall.mid b
          in
            case BigFloat.classOf m of
              BigFloat.ClassZero => SOME zeroI
            | BigFloat.ClassFinite => SOME (BigFloat.roundInt m)
            | _ => NONE
          end

  (* ---- Modified LLL (MLLL) on RealBall vectors with integer transform ---- *)

  (* Given d x s real ball columns, returns (rIndep, reducedLogCols, transformZ[s x rIndep])
     where zero / linearly-dependent columns (torsion units) are dropped. *)
  fun mlllRealBalls (wp : int, d : int, cols : RealBall.t vector vector)
        : RealBall.t vector list * IntInf.int vector list =
    let
      val s = Vector.length cols
      val zeroThresh = RealBall.fromRational wp (Rational.make (oneI, IntInf.fromInt 100000000))
    in
      if s = 0 orelse d = 0 then ([], [])
      else
        let
          val bArr = Array.tabulate (s, fn j =>
            Array.tabulate (d, fn i => Vector.sub (Vector.sub (cols, j), i)))
          val tArr = Array.tabulate (s, fn j =>
            Array.tabulate (s, fn i => if i = j then oneI else zeroI))
          val active = ref s
          fun dotB (u : RealBall.t array, v : RealBall.t array) : RealBall.t =
            let
              fun go (i, acc) =
                if i >= d then acc
                else go (i + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (u, i), Array.sub (v, i))))
            in
              go (0, RealBall.zero)
            end
          fun normSqAt j = dotB (Array.sub (bArr, j), Array.sub (bArr, j))
          fun isEffectivelyZero j =
            let val ns = normSqAt j in
              RealBall.isFinite ns andalso not (RealBall.provablyGt (ns, zeroThresh))
            end
          fun swapCols (j1, j2) =
            if j1 = j2 then ()
            else
              let
                val tmpB = Array.sub (bArr, j1)
                val tmpT = Array.sub (tArr, j1)
              in
                Array.update (bArr, j1, Array.sub (bArr, j2));
                Array.update (bArr, j2, tmpB);
                Array.update (tArr, j1, Array.sub (tArr, j2));
                Array.update (tArr, j2, tmpT)
              end
          fun subMulCol (dst, src, q : IntInf.int) =
            if q = zeroI then ()
            else
              let
                val bd = Array.sub (bArr, dst)
                val bs = Array.sub (bArr, src)
                val qB = RealBall.fromIntInf q
                fun goB i =
                  if i >= d then ()
                  else (Array.update (bd, i, RealBall.sub wp (Array.sub (bd, i),
                          RealBall.mul wp (qB, Array.sub (bs, i))));
                        goB (i + 1))
                val td = Array.sub (tArr, dst)
                val ts = Array.sub (tArr, src)
                fun goT i =
                  if i >= s then ()
                  else (Array.update (td, i, IntInf.- (Array.sub (td, i),
                          IntInf.* (q, Array.sub (ts, i))));
                        goT (i + 1))
              in
                goB 0;
                goT 0
              end
          (* Gram-Schmidt orthogonalization up to lim *)
          val bStar = Array.tabulate (s, fn _ => Array.array (d, RealBall.zero))
          val mu = Array.tabulate (s, fn _ => Array.array (s, RealBall.zero))
          val bNormSq = Array.array (s, RealBall.zero)
          fun recomputeGS (startK, curLen) =
            let
              fun loopK k =
                if k >= curLen then ()
                else
                  let
                    val bk = Array.sub (bArr, k)
                    val bsk = Array.sub (bStar, k)
                    val () =
                      let fun copy i = if i >= d then () else (Array.update (bsk, i, Array.sub (bk, i)); copy (i + 1))
                      in copy 0 end
                    val muk = Array.sub (mu, k)
                    fun loopJ j =
                      if j >= k then ()
                      else
                        let
                          val bjNorm = Array.sub (bNormSq, j)
                          val bsj = Array.sub (bStar, j)
                          val m =
                            if not (RealBall.isFinite bjNorm) orelse
                               not (RealBall.provablyGt (bjNorm, zeroThresh)) then
                              RealBall.zero
                            else
                              RealBall.divide wp (dotB (bk, bsj), bjNorm)
                          val () = Array.update (muk, j, m)
                          fun subS i =
                            if i >= d then ()
                            else (Array.update (bsk, i, RealBall.sub wp (Array.sub (bsk, i),
                                    RealBall.mul wp (m, Array.sub (bsj, i))));
                                  subS (i + 1))
                        in
                          subS 0;
                          loopJ (j + 1)
                        end
                    val () = loopJ 0
                    val ns = dotB (bsk, bsk)
                  in
                    Array.update (bNormSq, k, ns);
                    loopK (k + 1)
                  end
            in
              loopK startK
            end
          val delta = RealBall.fromRational wp (Rational.make (IntInf.fromInt 99, IntInf.fromInt 100))
          fun dropZeroAt (k, curLen) =
            let
              val last = curLen - 1
            in
              if k <> last then swapCols (k, last) else ();
              active := last;
              recomputeGS (k, last)
            end
          val () = recomputeGS (0, s)
          fun lllLoop (k : int, steps : int) : unit =
            let val curLen = !active in
              if k >= curLen orelse steps > 20000 then ()
              else if isEffectivelyZero k then
                (dropZeroAt (k, curLen);
                 lllLoop (Int.max (0, k - 1), steps + 1))
              else
                let
                  (* Size reduce k against j = k - 1 .. 0 *)
                  fun sizeReduce j =
                    if j < 0 then ()
                    else
                      let
                        val m = Array.sub (Array.sub (mu, k), j)
                        val qOpt = roundBallNearest m
                      in
                        (case qOpt of
                           SOME q =>
                             if q <> zeroI then
                               (subMulCol (k, j, q);
                                recomputeGS (k, curLen))
                             else ()
                         | NONE => ());
                        sizeReduce (j - 1)
                      end
                  val () = sizeReduce (k - 1)
                in
                  if isEffectivelyZero k then
                    (dropZeroAt (k, curLen);
                     lllLoop (Int.max (0, k - 1), steps + 1))
                  else if k = 0 then
                    lllLoop (1, steps + 1)
                  else
                    let
                      val bKm1 = Array.sub (bNormSq, k - 1)
                      val bK = Array.sub (bNormSq, k)
                      val muKKm1 = Array.sub (Array.sub (mu, k), k - 1)
                      val lhs = RealBall.add wp (bK, RealBall.mul wp (RealBall.sqr wp muKKm1, bKm1))
                      val rhs = RealBall.mul wp (delta, bKm1)
                      val doSwap =
                        (not (RealBall.provablyGt (bKm1, zeroThresh))) orelse
                        RealBall.provablyLt (lhs, rhs)
                    in
                      if doSwap then
                        (swapCols (k, k - 1);
                         recomputeGS (Int.max (0, k - 1), curLen);
                         lllLoop (Int.max (0, k - 1), steps + 1))
                      else
                        lllLoop (k + 1, steps + 1)
                    end
                end
            end
          val () = lllLoop (0, 0)
          val finalLen = !active
          fun collect (j, bs, ts) =
            if j >= finalLen then (List.rev bs, List.rev ts)
            else if isEffectivelyZero j then collect (j + 1, bs, ts)
            else
              let
                val bVec = Array.vector (Array.sub (bArr, j))
                val tVec = Array.vector (Array.sub (tArr, j))
              in
                collect (j + 1, bVec :: bs, tVec :: ts)
              end
        in
          collect (0, [], [])
        end
    end

  fun regulatorFromLogs (wp : int, r1 : int, r2 : int, logCols : RealBall.t vector list) : RealBall.t =
    let
      val r = r1 + r2 - 1
    in
      if r <= 0 then RealBall.one
      else if List.length logCols <> r then
        MathError.raiseError (MathError.DimensionMismatch, "Bnf.regulatorFromLogs",
          "unit log rank mismatch")
      else
        let
          val cols = Vector.fromList logCols
          val gram = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
            Vector.tabulate (r, fn j =>
              let
                val ci = Vector.sub (cols, i)
                val cj = Vector.sub (cols, j)
                fun dot (m, acc) =
                  if m > r then acc
                  else dot (m + 1, RealBall.add wp (acc, RealBall.mul wp (Vector.sub (ci, m), Vector.sub (cj, m))))
              in
                dot (0, RealBall.zero)
              end)))
          val detG = BallLinAlg.realDet wp gram
          val rSq = RealBall.divide wp (detG, RealBall.fromInt (r1 + r2))
        in
          RealBall.sqrt wp rSq
        end
    end

  (* ---- Distinct-degree factorization mod p for fast Euler product ---- *)

  local
    fun polyModPTrim (a : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
      let
        fun findTop i =
          if i < 0 then Vector.fromList []
          else if IntInf.mod (Vector.sub (a, i), p) <> zeroI then
            Vector.tabulate (i + 1, fn j => IntInf.mod (Vector.sub (a, j), p))
          else findTop (i - 1)
      in
        findTop (Vector.length a - 1)
      end

    fun polyModPMul (a : IntInf.int vector, b : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
      let
        val na = Vector.length a
        val nb = Vector.length b
      in
        if na = 0 orelse nb = 0 then Vector.fromList []
        else
          let
            val out = Array.array (na + nb - 1, zeroI)
            fun li i =
              if i >= na then ()
              else
                let val ai = Vector.sub (a, i) in
                  if ai = zeroI then li (i + 1)
                  else
                    let
                      fun lj j =
                        if j >= nb then ()
                        else
                          (Array.update (out, i + j,
                             IntInf.mod (IntInf.+ (Array.sub (out, i + j),
                               IntInf.* (ai, Vector.sub (b, j))), p));
                           lj (j + 1))
                    in
                      lj 0;
                      li (i + 1)
                    end
                end
            val () = li 0
          in
            polyModPTrim (Array.vector out, p)
          end
      end

    fun polyModPRem (a : IntInf.int vector, m : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
      let
        val dm = Vector.length m - 1
      in
        if dm < 0 then Vector.fromList []
        else if Vector.length a - 1 < dm then polyModPTrim (a, p)
        else
          let
            val arr = Array.tabulate (Vector.length a, fn i => IntInf.mod (Vector.sub (a, i), p))
            val lmInv = invMod (Vector.sub (m, dm), p)
            fun step i =
              if i < dm then ()
              else
                let val c = IntInf.mod (Array.sub (arr, i), p) in
                  if c <> zeroI then
                    let
                      val q = IntInf.mod (IntInf.* (c, lmInv), p)
                      fun subJ j =
                        if j > dm then ()
                        else
                          (Array.update (arr, i - dm + j,
                             IntInf.mod (IntInf.- (Array.sub (arr, i - dm + j),
                               IntInf.* (q, Vector.sub (m, j))), p));
                           subJ (j + 1))
                    in
                      subJ 0
                    end
                  else ();
                  step (i - 1)
                end
            val () = step (Vector.length a - 1)
          in
            polyModPTrim (Array.vector arr, p)
          end
      end

    fun polyModPDivExact (a : IntInf.int vector, b : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
      let
        val da = Vector.length a - 1
        val db = Vector.length b - 1
      in
        if da < db then Vector.fromList []
        else
          let
            val arr = Array.tabulate (da + 1, fn i => IntInf.mod (Vector.sub (a, i), p))
            val q = Array.array (da - db + 1, zeroI)
            val lbInv = invMod (Vector.sub (b, db), p)
            fun step i =
              if i < db then ()
              else
                let val c = IntInf.mod (Array.sub (arr, i), p) in
                  if c <> zeroI then
                    let
                      val qi = IntInf.mod (IntInf.* (c, lbInv), p)
                      val () = Array.update (q, i - db, qi)
                      fun subJ j =
                        if j > db then ()
                        else
                          (Array.update (arr, i - db + j,
                             IntInf.mod (IntInf.- (Array.sub (arr, i - db + j),
                               IntInf.* (qi, Vector.sub (b, j))), p));
                           subJ (j + 1))
                    in
                      subJ 0
                    end
                  else ();
                  step (i - 1)
                end
            val () = step da
          in
            polyModPTrim (Array.vector q, p)
          end
      end

    fun polyModPGcd (a : IntInf.int vector, b : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
      let
        fun go (x, y) =
          if Vector.length y = 0 then
            if Vector.length x = 0 then x
            else
              let val lcInv = invMod (Vector.sub (x, Vector.length x - 1), p) in
                Vector.map (fn c => IntInf.mod (IntInf.* (c, lcInv), p)) x
              end
          else go (y, polyModPRem (x, y, p))
      in
        go (polyModPTrim (a, p), polyModPTrim (b, p))
      end

    fun polyModPPow (base : IntInf.int vector, exp : IntInf.int,
                     modulus : IntInf.int vector, p : IntInf.int) : IntInf.int vector =
      let
        fun go (b, e, acc) =
          if e <= zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (e, oneI) <> zeroI then polyModPRem (polyModPMul (acc, b, p), modulus, p)
                else acc
              val e' = IntInf.~>> (e, 0w1)
              val b' = if e' <= zeroI then b else polyModPRem (polyModPMul (b, b, p), modulus, p)
            in
              go (b', e', acc')
            end
      in
        go (polyModPRem (base, modulus, p), exp, Vector.fromList [oneI])
      end
  in
    fun distinctDegModP (poly : IntPoly.t, p : IntInf.int) : int list =
      let
        val f0 = polyModPTrim (IntPoly.toCoeffs poly, p)
        val xPol = Vector.fromList [zeroI, oneI]
        fun loop (f : IntInf.int vector, h : IntInf.int vector, d : int, acc : int list) : int list =
          let val df = Vector.length f - 1 in
            if df <= 0 then acc
            else if df < 2 * d then df :: acc
            else
              let
                val hNext = polyModPPow (h, p, f, p)
                val hMinusX =
                  let
                    val len = Int.max (Vector.length hNext, 2)
                    val v = Vector.tabulate (len, fn i =>
                      let
                        val hi = if i < Vector.length hNext then Vector.sub (hNext, i) else zeroI
                        val xi = if i = 1 then oneI else zeroI
                      in
                        IntInf.mod (IntInf.- (hi, xi), p)
                      end)
                  in
                    polyModPTrim (v, p)
                  end
                val g = polyModPGcd (f, hMinusX, p)
                val dg = Vector.length g - 1
              in
                if dg > 0 then
                  let
                    val cnt = dg div d
                    fun addCopies (c, a) = if c <= 0 then a else addCopies (c - 1, d :: a)
                    val fNext = polyModPDivExact (f, g, p)
                    val hMod = polyModPRem (hNext, fNext, p)
                  in
                    loop (fNext, hMod, d + 1, addCopies (cnt, acc))
                  end
                else
                  loop (f, hNext, d + 1, acc)
              end
          end
      in
        loop (f0, xPol, 1, [])
      end
  end

  fun estimateHR (k : Nf.t, w : int, eulerBound : int) : real =
    let
      val dK = Nf.fieldDisc k
      val (r1, r2) = Nf.sign k
      val pol = Nf.pol k
      val discPol = IntPoly.disc pol
      val primes = Prime.primesInRange (twoI, IntInf.fromInt eulerBound)
      val kappa = Vector.foldl (fn (p, acc) =>
        let
          val fs =
            if IntInf.rem (discPol, p) = zeroI orelse IntInf.rem (dK, p) = zeroI then
              List.map #f (Ideal.primeDec (k, p, NONE))
            else
              distinctDegModP (pol, p)
          val pReal = Real.fromLargeInt (IntInf.toLarge p)
          val num = 1.0 - 1.0 / pReal
          val den = List.foldl (fn (f, dAcc) =>
            let val pf = Math.pow (pReal, Real.fromInt f) in
              dAcc * (1.0 - 1.0 / pf)
            end) 1.0 fs
        in
          acc * (num / den)
        end) 1.0 primes
      val pi = 3.14159265358979323846
      val sqrtAbsD = Math.sqrt (Real.fromLargeInt (IntInf.toLarge (IntInf.abs dK)))
      val denom = Math.pow (2.0, Real.fromInt r1) * Math.pow (2.0 * pi, Real.fromInt r2)
    in
      (Real.fromInt w * sqrtAbsD / denom) * kappa
    end

  fun minkowskiBound (k : Nf.t) : IntInf.int =
    let
      val n = Nf.degree k
      val (_, r2) = Nf.sign k
      val dK = Nf.fieldDisc k
      val wp = 96
      fun fact (i, acc) = if i <= 1 then acc else fact (i - 1, IntInf.* (acc, IntInf.fromInt i))
      val nFact = RealBall.fromIntInf (fact (n, oneI))
      val nPowN = RealBall.fromIntInf (powInf (IntInf.fromInt n, n))
      val fourOverPi = RealBall.divide wp (RealBall.fromInt 4, RealConst.pi wp)
      val piTerm = RealBall.powInt wp (fourOverPi, IntInf.fromInt r2)
      val sqrtD = RealBall.sqrt wp (RealBall.fromIntInf (IntInf.abs dK))
      val mk = RealBall.mul wp (RealBall.divide wp (nFact, nPowN), RealBall.mul wp (piTerm, sqrtD))
    in
      case RealBall.ceil mk of
        SOME c => IntInf.max (oneI, c)
      | NONE =>
          let val r = RealBall.toReal mk in
            IntInf.max (oneI, IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_POSINF r))
          end
    end

  (* ---- Factor base and smoothness testing ---- *)

  type fb_group = IntInf.int * (int * Nf.prime_ideal * int) list

  fun buildFactorBase (k : Nf.t, bound : IntInf.int)
        : Nf.prime_ideal vector * fb_group list =
    let
      val primes = Prime.primesInRange (twoI, bound)
      val raw = Vector.foldl (fn (p, acc) =>
        let
          val prs = Ideal.primeDec (k, p, NONE)
          val okPrs = List.filter (fn pr => IntInf.<= (powInf (p, #f pr), bound)) prs
        in
          acc @ List.map (fn pr => (powInf (p, #f pr), pr)) okPrs
        end) [] primes
      fun cmp ((n1, pr1), (n2, pr2)) =
        case IntInf.compare (n1, n2) of
          EQUAL => IntInf.compare (#p pr1, #p pr2)
        | ord => ord
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [x] = [x]
        | msort l = let val (a, b) = split l in merge (msort a, msort b) end
      val sorted = msort raw
      val fbVec = Vector.fromList (List.map #2 sorted)
      val m = Vector.length fbVec
      fun insertGroup (idx : int, pr : Nf.prime_ideal, groups : fb_group list) : fb_group list =
        let
          val p = #p pr
          val f = #f pr
          fun go [] = [(p, [(idx, pr, f)])]
            | go ((gp, lst) :: rest) =
                if gp = p then (gp, (idx, pr, f) :: lst) :: rest
                else (gp, lst) :: go rest
        in
          go groups
        end
      fun buildGroups (i, acc) =
        if i >= m then acc
        else buildGroups (i + 1, insertGroup (i, Vector.sub (fbVec, i), acc))
    in
      (fbVec, buildGroups (0, []))
    end

  (* Test if integral ideal J of norm nJ factors completely over fbGroups.
     If so, returns valuation vector (length m) for J. *)
  fun factorIdealOverFB (k : Nf.t, jIdl : Ideal.t, nJ : IntInf.int,
                         m : int, fbGroups : fb_group list) : IntInf.int vector option =
    if nJ = oneI then SOME (Vector.tabulate (m, fn _ => zeroI))
    else if IntInf.<= (nJ, zeroI) then NONE
    else
      let
        fun trialDiv (rem : IntInf.int, grps : fb_group list,
                      active : (IntInf.int * int * (int * Nf.prime_ideal * int) list) list) =
          case grps of
            [] => if rem <> oneI then NONE else SOME active
          | (p, grp) :: rest =>
              if IntInf.rem (rem, p) <> zeroI then trialDiv (rem, rest, active)
              else
                let
                  val (vp, rem') = Option.valOf (MathBits.valuation (rem, p))
                in
                  trialDiv (rem', rest, (p, vp, grp) :: active)
                end
      in
        case trialDiv (nJ, fbGroups, []) of
          NONE => NONE
        | SOME activeGroups =>
            let
              val exps = Array.array (m, zeroI)
              fun checkGroup (_, vp, grp) =
                let
                  fun sumGrp ([], fSum) = fSum = vp
                    | sumGrp ((idx, pr, f) :: rest, fSum) =
                        let val v = Ideal.valAt (k, jIdl, pr) in
                          if v < 0 then false
                          else
                            (Array.update (exps, idx, IntInf.fromInt v);
                             sumGrp (rest, fSum + f * v))
                        end
                in
                  sumGrp (grp, 0)
                end
              fun checkAll [] = SOME (Array.vector exps)
                | checkAll (g :: rest) =
                    if checkGroup g then checkAll rest else NONE
            in
              checkAll activeGroups
            end
      end

  (* Test if nonzero alpha in O_K or K^x is FB-smooth when divided by I = prod FB^baseExps.
     Here alpha * O_K = J * I where J is integral of norm nAlpha / nBase. *)
  fun factorEltOverFB (k : Nf.t, alpha : Nf.elt, nJ : IntInf.int,
                       m : int, baseExps : IntInf.int vector,
                       fbGroups : fb_group list) : IntInf.int vector option =
    if nJ = oneI then SOME baseExps
    else if IntInf.<= (nJ, zeroI) then NONE
    else
      let
        fun trialDiv (rem : IntInf.int, grps : fb_group list,
                      active : (IntInf.int * int * (int * Nf.prime_ideal * int) list) list) =
          case grps of
            [] => if rem <> oneI then NONE else SOME active
          | (p, grp) :: rest =>
              if IntInf.rem (rem, p) <> zeroI then trialDiv (rem, rest, active)
              else
                let val (vp, rem') = Option.valOf (MathBits.valuation (rem, p)) in
                  trialDiv (rem', rest, (p, vp, grp) :: active)
                end
      in
        case trialDiv (nJ, fbGroups, []) of
          NONE => NONE
        | SOME activeGroups =>
            let
              val exps = Array.tabulate (m, fn i => Vector.sub (baseExps, i))
              fun checkGroup (_, vp, grp) =
                let
                  fun sumGrp ([], fSum) = fSum = vp
                    | sumGrp ((idx, pr, f) :: rest, fSum) =
                        (case Nf.eltVal (k, alpha, pr) of
                           NONE => false
                         | SOME vTotal =>
                             let val vJ = vTotal - IntInf.toInt (Vector.sub (baseExps, idx)) in
                               if vJ < 0 then false
                               else
                                 (Array.update (exps, idx, IntInf.fromInt vTotal);
                                  sumGrp (rest, fSum + f * vJ))
                             end)
                in
                  sumGrp (grp, 0)
                end
              fun checkAll [] = SOME (Array.vector exps)
                | checkAll (g :: rest) =
                    if checkGroup g then checkAll rest else NONE
            in
              checkAll activeGroups
            end
      end

  (* ---- Core Buchmann relation collection and solving ---- *)

  fun solveFromRelations (k : Nf.t, kWp : Nf.t, wp : int, prec : int,
                          fb : Nf.prime_ideal vector,
                          rels : relation list,
                          hrEst : real,
                          status : MathError.grh_status)
        : (t * real) option =
    let
      val m = Vector.length fb
      val c = List.length rels
      val (r1, r2) = Nf.sign k
      val r = r1 + r2 - 1
    in
      if c < m + r then NONE
      else
        let
          val relVec = Vector.fromList rels
          val matCols = Vector.map #exps relVec
          val mMat = IntMat.fromCols matCols
        in
          if IntMat.rank mMat < m then NONE
          else
            let
              val {h, u} = IntMat.colHnfWithTransform mMat
              val kRank = c - m
              val hSq = IntMat.tabulate (m, m, fn (i, j) => IntMat.sub (h, i, kRank + j))
              fun prodDiag (i, acc) =
                if i >= m then acc
                else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (hSq, i, i)))
              val hEstInt = prodDiag (0, oneI)
              val kerRaw = IntMat.tabulate (c, kRank, fn (i, j) => IntMat.sub (u, i, j))
              val kerRed =
                if kRank <= 1 then kerRaw
                else
                  let
                    val lllU = lllCols {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100),
                                        removeDeps = false} kerRaw
                  in
                    IntMat.mul (kerRaw, lllU)
                  end
              val logVecs = Vector.map #logEmb relVec
              val (fuLogCols, fuKerCombos) =
                if r = 0 then ([], [])
                else
                  let
                    val kerLogCols = Vector.tabulate (kRank, fn j =>
                      let val kj = Vector.tabulate (c, fn i => IntMat.sub (kerRed, i, j)) in
                        combineLogVecs wp (logVecs, kj)
                      end)
                    val (bCols, tCols) = mlllRealBalls (wp, r1 + r2, kerLogCols)
                    val zCols = List.map (fn tVec =>
                      Vector.tabulate (c, fn i =>
                        let
                          fun dot (j, acc) =
                            if j >= kRank then acc
                            else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (kerRed, i, j),
                                                                      Vector.sub (tVec, j))))
                        in
                          dot (0, zeroI)
                        end)) tCols
                  in
                    (bCols, zCols)
                  end
            in
              if List.length fuLogCols <> r then NONE
              else
                let
                  val regBall = regulatorFromLogs (wp, r1, r2, fuLogCols)
                  val regReal = RealBall.toReal regBall
                  val hReal = Real.fromLargeInt (IntInf.toLarge hEstInt)
                  val ratio = (hReal * regReal) / hrEst
                in
                  if ratio >= 1.5 then NONE
                  else
                    let
                      val {u = snfU, d = snfD, ...} = IntMat.snfWithTransforms hSq
                      val snfUInv = invUnimodular snfU
                      val keptPairs =
                        let
                          fun collect (i, acc) =
                            if i >= m then List.rev acc
                            else
                              let val di = Vector.sub (snfD, i) in
                                if IntInf.> (di, oneI) then collect (i + 1, (i, di) :: acc)
                                else collect (i + 1, acc)
                              end
                        in
                          collect (0, [])
                        end
                      val keptIdx = Vector.fromList (List.map #1 keptPairs)
                      val cycList = List.map #2 keptPairs
                      val clGroup = AbelianGroup.fromInvariants (0, cycList)
                      val tRank = List.length cycList
                      val snfUSliced = IntMat.tabulate (tRank, m, fn (rIdx, j) =>
                        IntMat.sub (snfU, Vector.sub (keptIdx, rIdx), j))
                      val ok = Ideal.fromInt (k, oneI)
                      val fbIdls = Vector.map (fn pr => Ideal.fromPrime (k, pr)) fb
                      val expCl = if List.null cycList then oneI else List.last cycList
                      val clGens = List.tabulate (tRank, fn cIdx =>
                        let
                          val colIdx = Vector.sub (keptIdx, cIdx)
                          fun mulRow (i, acc) =
                            if i >= m then acc
                            else
                              let
                                val e = IntInf.mod (IntMat.sub (snfUInv, i, colIdx), expCl)
                              in
                                if e = zeroI then mulRow (i + 1, acc)
                                else
                                  let
                                    val pPow = Ideal.pow (k, Vector.sub (fbIdls, i), e)
                                  in
                                    mulRow (i + 1, Ideal.mul (k, acc, pPow))
                                  end
                              end
                          val rawGen = mulRow (0, ok)
                        in
                          #1 (Ideal.red (k, rawGen, NONE))
                        end)
                      val (tuOrder, tuGen) = Nf.rootsOf1 k
                      (* Expand fundamental units in O_K *)
                      fun expandUnit (zVec : IntInf.int vector, logVec : RealBall.t vector) : Nf.elt =
                        let
                          val n = Nf.degree k
                          val sumAbs = Vector.foldl (fn (e, acc) => IntInf.+ (acc, IntInf.abs e)) zeroI zVec
                          val maxL = Vector.foldl (fn (b, acc) =>
                            let
                              val ab = RealBall.toReal (RealBall.abs b)
                            in
                              Real.max (acc, ab)
                            end) 0.0 logVec
                          val estBits =
                            if Real.isFinite maxL andalso maxL >= 0.0 andalso maxL < 10000.0 then
                              Real.ceil (maxL / 0.69314718) + 128
                            else 512
                          val maxTryPrec = Int.min (16384, Int.max (4096, estBits * 2))
                          fun directExpand () =
                            let
                              fun loop (j, acc) =
                                if j >= c then acc
                                else
                                  let val ej = Vector.sub (zVec, j) in
                                    if ej = zeroI then loop (j + 1, acc)
                                    else
                                      let val aj = #alpha (Vector.sub (relVec, j)) in
                                        loop (j + 1, Nf.eltMul (k, acc, Nf.eltPow (k, aj, ej)))
                                      end
                                  end
                            in
                              loop (0, Nf.one k)
                            end
                          fun approxExpand tryPrec =
                            let
                              val curK = if tryPrec <= wp then kWp else Nf.newPrec (k, tryPrec)
                              val rts = Nf.roots curK
                              val zk = Nf.zk curK
                              val embsRel = Vector.tabulate (c, fn j =>
                                Nf.eltEmbed tryPrec (curK, #alpha (Vector.sub (relVec, j))))
                              val uEmbs = Vector.tabulate (r1 + r2, fn pIdx =>
                                let
                                  fun prodJ (j, acc) =
                                    if j >= c then acc
                                    else
                                      let val ej = Vector.sub (zVec, j) in
                                        if ej = zeroI then prodJ (j + 1, acc)
                                        else
                                          let
                                            val ajP = Vector.sub (Vector.sub (embsRel, j), pIdx)
                                            val powP = ComplexBall.powInt tryPrec (ajP, ej)
                                          in
                                            prodJ (j + 1, ComplexBall.mul tryPrec (acc, powP))
                                          end
                                      end
                                in
                                  prodJ (0, ComplexBall.one)
                                end)
                              (* Build real n x n matrix of embeddings of Z_K and RHS *)
                              val sqrt2 = RealBall.sqrt tryPrec (RealBall.fromInt 2)
                              fun evalZk (p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
                                let
                                  val dp = RatPoly.degree p
                                  fun horner (i, acc) =
                                    if i < 0 then acc
                                    else
                                      let val ci = ComplexBall.fromRational tryPrec (RatPoly.coeff (p, i)) in
                                        horner (i - 1, ComplexBall.add tryPrec (ComplexBall.mul tryPrec (acc, z), ci))
                                      end
                                in
                                  if dp < 0 then ComplexBall.zero else horner (dp, ComplexBall.zero)
                                end
                              val zkEmbs = Vector.tabulate (n, fn col =>
                                let val wCol = Vector.sub (zk, col) in
                                  Vector.tabulate (r1 + r2, fn pIdx => evalZk (wCol, Vector.sub (rts, pIdx)))
                                end)
                              val matA = BallLinAlg.realFromRows (Vector.tabulate (n, fn row =>
                                Vector.tabulate (n, fn col =>
                                  let val embs = Vector.sub (zkEmbs, col) in
                                    if row < r1 then ComplexBall.re (Vector.sub (embs, row))
                                    else
                                      let
                                        val pIdx = (row - r1) div 2
                                        val z = Vector.sub (embs, r1 + pIdx)
                                      in
                                        if (row - r1) mod 2 = 0 then
                                          RealBall.mul tryPrec (sqrt2, ComplexBall.re z)
                                        else
                                          RealBall.mul tryPrec (sqrt2, ComplexBall.im z)
                                      end
                                  end)))
                              val rhsB = BallLinAlg.realFromRows (Vector.tabulate (n, fn row =>
                                Vector.fromList [
                                  if row < r1 then ComplexBall.re (Vector.sub (uEmbs, row))
                                  else
                                    let
                                      val pIdx = (row - r1) div 2
                                      val z = Vector.sub (uEmbs, r1 + pIdx)
                                    in
                                      if (row - r1) mod 2 = 0 then
                                        RealBall.mul tryPrec (sqrt2, ComplexBall.re z)
                                      else
                                        RealBall.mul tryPrec (sqrt2, ComplexBall.im z)
                                    end
                                ]))
                            in
                              case BallLinAlg.realSolve tryPrec (matA, rhsB) of
                                NONE =>
                                  if tryPrec >= maxTryPrec then directExpand ()
                                  else approxExpand (tryPrec * 2)
                              | SOME solMat =>
                                  let
                                    fun roundCols (i, acc) =
                                      if i >= n then SOME (Vector.fromList (List.rev acc))
                                      else
                                        case RealBall.roundInt (BallLinAlg.realSub (solMat, i, 0)) of
                                          SOME ci => roundCols (i + 1, Rational.fromIntInf ci :: acc)
                                        | NONE => NONE
                                  in
                                    case roundCols (0, []) of
                                      NONE =>
                                        if tryPrec >= maxTryPrec then directExpand ()
                                        else approxExpand (tryPrec * 2)
                                    | SOME coords =>
                                        let
                                          val cand = Nf.fromCoords coords
                                          val nm = Nf.eltNorm (k, cand)
                                          val logsMatch =
                                            if nm <> Rational.one andalso nm <> Rational.fromInt ~1 then false
                                            else
                                              let
                                                val candLog = logEmbed tryPrec (curK, cand)
                                                fun chk i =
                                                  if i >= Vector.length logVec then true
                                                  else if RealBall.overlaps (Vector.sub (candLog, i), Vector.sub (logVec, i)) then
                                                    chk (i + 1)
                                                  else false
                                              in
                                                chk 0
                                              end
                                        in
                                          if logsMatch then cand
                                          else if tryPrec >= maxTryPrec then directExpand ()
                                          else approxExpand (tryPrec * 2)
                                        end
                                  end
                            end
                        in
                          if IntInf.<= (sumAbs, IntInf.fromInt 32) andalso estBits <= 512 then
                            directExpand ()
                          else
                            approxExpand (Int.max (wp, estBits))
                        end
                      val fuElts = ListPair.map expandUnit (fuKerCombos, fuLogCols)
                      val fuLogsClean = List.map (fn u => logEmbed wp (kWp, u)) fuElts
                      val regClean =
                        if r = 0 then RealBall.one
                        else regulatorFromLogs (wp, r1, r2, fuLogsClean)
                      val bnfVal : t = {
                        nf = k,
                        kWp = kWp,
                        prec = prec,
                        status = status,
                        fb = fb,
                        hnfMat = hSq,
                        relations = relVec,
                        kerBasis = kerRed,
                        clGroup = clGroup,
                        clGens = clGens,
                        snfU = snfUSliced,
                        reg = regClean,
                        tuOrder = tuOrder,
                        tuGen = tuGen,
                        fu = fuElts,
                        fuLogs = fuLogsClean,
                        relSolver = ref NONE
                      }
                    in
                      SOME (bnfVal, ratio)
                    end
                end
            end
        end
    end

  fun init {poly : IntPoly.t, prec : int, tech : {c1 : real, c2 : real} option} : t =
    let
      val () =
        case tech of
          NONE => ()
        | SOME t =>
            if not (Real.isFinite (#c1 t)) orelse #c1 t <= 0.0 orelse
               not (Real.isFinite (#c2 t)) orelse #c2 t <= 0.0 then
              MathError.raiseError (MathError.Domain, "Bnf.init",
                "tech parameters c1 and c2 must be finite and positive")
            else ()
      val k = Nf.init {poly = poly, prec = Int.max (prec, 128), partialMaxOrder = false}
      val n = Nf.degree k
      val wp = Int.max (prec + 64, 192)
    in
      if n = 1 then
        {
          nf = k,
          kWp = k,
          prec = prec,
          status = MathError.AssumedGRH,
          fb = Vector.fromList [],
          hnfMat = IntMat.zero (0, 0),
          relations = Vector.fromList [],
          kerBasis = IntMat.zero (0, 0),
          clGroup = AbelianGroup.fromInvariants (0, []),
          clGens = [],
          snfU = IntMat.zero (0, 0),
          reg = RealBall.one,
          tuOrder = 2,
          tuGen = Nf.eltSub (k, Nf.zero k, Nf.one k),
          fu = [],
          fuLogs = [],
          relSolver = ref NONE
        }
      else
        let
          val kWp = if wp <= 128 then k else Nf.newPrec (k, wp)
          val dK = Nf.fieldDisc k
          val (r1, r2) = Nf.sign k
          val r = r1 + r2 - 1
          val (w, _) = Nf.rootsOf1 k
          val bMink = minkowskiBound k
          val absD = IntInf.abs dK
          val logD =
            if MathBits.bitLength absD > 900 then
              Real.fromInt (MathBits.bitLength absD) * 0.6931471805599453
            else
              Math.ln (Real.fromLargeInt (IntInf.toLarge absD))
          val c1 = case tech of SOME t => #c1 t | NONE => 0.4
          val bachVal = c1 * logD * logD
          val bachRaw =
            if Real.isFinite bachVal andalso bachVal > 0.0 andalso bachVal < 1.0e7 then
              IntInf.fromInt (Real.ceil bachVal)
            else IntInf.fromInt 200
          val bInit0 =
            if IntInf.<= (bMink, IntInf.fromInt 80) then
              IntInf.max (IntInf.fromInt 25, bMink)
            else
              IntInf.max (IntInf.fromInt 30, bachRaw)
          fun findNonEmptyFB b =
            let val (fb, grps) = buildFactorBase (k, b) in
              if Vector.length fb > 0 then (fb, grps, b)
              else findNonEmptyFB (IntInf.* (b, twoI))
            end
          val (fb0, fbGroups0, _) = findNonEmptyFB bInit0
          val hrEst = estimateHR (k, w, 800)

          fun runWithFB (fb : Nf.prime_ideal vector, fbGroups : fb_group list) : t =
            let
              val m = Vector.length fb
              val fbNorms = Vector.map (fn pr => powInf (#p pr, #f pr)) fb
              val fbIdls = Vector.map (fn pr => Ideal.fromPrime (k, pr)) fb
              val rels : relation list ref = ref []
              val seenExps : IntInf.int vector list ref = ref []
              fun addRel (alpha : Nf.elt, exps : IntInf.int vector) : unit =
                if isZeroElt alpha then ()
                else if List.exists (fn e => e = exps) (!seenExps) andalso
                        List.exists (fn rl => #exps rl = exps andalso #alpha rl = alpha) (!rels)
                then ()
                else
                  let val lVec = logEmbed wp (kWp, alpha) in
                    seenExps := exps :: (!seenExps);
                    rels := {alpha = alpha, exps = exps, logEmb = lVec} :: (!rels)
                  end

              val zeroExps = Vector.tabulate (m, fn _ => zeroI)
              val ok = Ideal.fromInt (k, oneI)

              (* Phase 1: small Z_K combinations *)
              val () =
                let
                  val basisElts = Vector.tabulate (n, fn i =>
                    Nf.fromCoords (Vector.tabulate (n, fn j => if i = j then Rational.one else Rational.zero)))
                  fun tryElt e =
                    let
                      val nm = IntInf.abs (Rational.num (Nf.eltNorm (k, e)))
                    in
                      case factorEltOverFB (k, e, nm, m, zeroExps, fbGroups) of
                        SOME exps => addRel (e, exps)
                      | NONE => ()
                    end
                  fun pairs i =
                    if i >= n then ()
                    else
                      let val ei = Vector.sub (basisElts, i) in
                        tryElt ei;
                        let
                          fun inner j =
                            if j >= n then ()
                            else
                              let
                                val ej = Vector.sub (basisElts, j)
                                fun tryC c =
                                  if c > 3 then ()
                                  else
                                    (if c <> 0 then
                                       tryElt (Nf.eltAdd (k, ei, Nf.eltMul (k, fromIntElt (k, IntInf.fromInt c), ej)))
                                     else ();
                                     tryC (c + 1))
                              in
                                tryC ~3;
                                inner (j + 1)
                              end
                        in
                          inner (i + 1)
                        end;
                        pairs (i + 1)
                      end
                in
                  pairs 0
                end

              (* Phase 2: reduce each FB prime and O_K with varied archimedean weights *)
              fun mkPlaceWeight (placeIdx : int, strength : real) : RealBall.t vector =
                Vector.tabulate (r1 + r2, fn i =>
                  if i = placeIdx then RealBall.fromRealExact strength else RealBall.zero)
              fun mkRandWeight (rng : Random.gen) : RealBall.t vector * Random.gen =
                let
                  fun build (i, g, acc) =
                    if i >= r1 + r2 then (Vector.fromList (List.rev acc), g)
                    else
                      let val (v, g') = Random.int (~4, 4) g in
                        build (i + 1, g', RealBall.fromRealExact (Real.fromInt v * 0.75) :: acc)
                      end
                in
                  build (0, rng, [])
                end
              fun tryReduceIdeal (idl : Ideal.t, baseExps : IntInf.int vector,
                                  wOpt : RealBall.t vector option) : unit =
                let
                  val (redIdl, gamma) = Ideal.red (k, idl, wOpt)
                  val nRed = Rational.num (Ideal.norm (k, redIdl))
                in
                  case factorIdealOverFB (k, redIdl, nRed, m, fbGroups) of
                    NONE => ()
                  | SOME uExps =>
                      let
                        val relExps = Vector.tabulate (m, fn i =>
                          IntInf.- (Vector.sub (uExps, i), Vector.sub (baseExps, i)))
                      in
                        addRel (gamma, relExps)
                      end
                end
              fun tryBaseElements (i : int) : unit =
                if i >= m then ()
                else
                  let
                    val prIdl = Vector.sub (fbIdls, i)
                    val pNorm = Vector.sub (fbNorms, i)
                    val baseExps = Vector.tabulate (m, fn j => if j = i then oneI else zeroI)
                    val (hMat, _) = Ideal.toMatrix prIdl
                    fun tryCol colIdx =
                      if colIdx >= n then ()
                      else
                        let
                          val alpha = Nf.fromCoords (Vector.tabulate (n, fn row =>
                            Rational.fromIntInf (IntMat.sub (hMat, row, colIdx))))
                          val nAlpha = IntInf.abs (Rational.num (Nf.eltNorm (k, alpha)))
                          val nJ = IntInf.quot (nAlpha, pNorm)
                        in
                          (case factorEltOverFB (k, alpha, nJ, m, baseExps, fbGroups) of
                             SOME exps => addRel (alpha, exps)
                           | NONE => ());
                          tryCol (colIdx + 1)
                        end
                  in
                    tryCol 0;
                    tryReduceIdeal (prIdl, baseExps, NONE);
                    tryBaseElements (i + 1)
                  end
              val () = tryBaseElements 0

              (* Also reduce O_K with all place weights to discover fundamental units *)
              val () =
                if r > 0 then
                  let
                    fun loopPlace t =
                      if t >= r1 + r2 then ()
                      else (tryReduceIdeal (ok, zeroExps, SOME (mkPlaceWeight (t, 4.0)));
                            tryReduceIdeal (ok, zeroExps, SOME (mkPlaceWeight (t, ~4.0)));
                            loopPlace (t + 1))
                  in
                    loopPlace 0
                  end
                else ()

              (* Phase 3: randomized Buchmann ideal-walk loop until analytic stopping criterion holds *)
              fun missingRowIndices () : int list =
                let
                  val relList = !rels
                in
                  if List.null relList then List.tabulate (m, fn i => i)
                  else
                    let
                      val mat = IntMat.fromCols (Vector.fromList (List.map #exps relList))
                      fun scan (i, acc) =
                        if i >= m then List.rev acc
                        else
                          let
                            fun hasNz j =
                              if j >= IntMat.cols mat then false
                              else if IntMat.sub (mat, i, j) <> zeroI then true
                              else hasNz (j + 1)
                          in
                            if hasNz 0 then scan (i + 1, acc) else scan (i + 1, i :: acc)
                          end
                    in
                      scan (0, [])
                    end
                end

              fun walkLoop (round : int, curHr : real, rng : Random.gen) : t =
                case solveFromRelations (k, kWp, wp, prec, fb, !rels, curHr, MathError.AssumedGRH) of
                  SOME (bnfRes, _) => bnfRes
                | NONE =>
                    if round > 120 then
                      (* If still missing rank or index > 1 after 120 rounds, check if partial solve exists *)
                      MathError.raiseError (MathError.Budget, "Bnf.init",
                        "Buchmann relation search exceeded iteration budget")
                    else
                      let
                        val nextHr =
                          if round = 40 then estimateHR (k, w, 2500)
                          else if round = 80 then estimateHR (k, w, 6000)
                          else curHr
                        val miss = missingRowIndices ()
                        val nextRng =
                          let
                            fun step (iter : int, g : Random.gen) : Random.gen =
                              if iter >= Int.max (6, m div 3 + 2) then g
                              else
                                let
                                  val (usePlace, g1) = Random.int (0, 2) g
                                  val (wVec, g2) =
                                    if r > 0 andalso usePlace = 0 then
                                      let
                                        val (pIdx, ga) = Random.int (0, r1 + r2 - 1) g1
                                        val (sgn, gb) = Random.int (0, 1) ga
                                        val str = if sgn = 0 then 5.0 else ~5.0
                                      in
                                        (mkPlaceWeight (pIdx, str), gb)
                                      end
                                    else mkRandWeight g1
                                  (* Pick 1..3 FB primes, biasing toward missing indices *)
                                  val (numTerms, g3) = Random.int (1, Int.min (3, m)) g2
                                  val expArr = Array.array (m, zeroI)
                                  val (firstIdx, g4) =
                                    if not (List.null miss) then
                                      let val (mi, ga) = Random.int (0, List.length miss - 1) g3 in
                                        (List.nth (miss, mi), ga)
                                      end
                                    else Random.int (0, m - 1) g3
                                  val () = Array.update (expArr, firstIdx, oneI)
                                  fun pickMore (t, gg, accIdl) =
                                    if t >= numTerms then (gg, accIdl)
                                    else
                                      let
                                        val (idx, ga) = Random.int (0, m - 1) gg
                                        val (eVal, gb) = Random.int (1, 2) ga
                                        val curE = Array.sub (expArr, idx)
                                        val () = Array.update (expArr, idx, IntInf.+ (curE, IntInf.fromInt eVal))
                                        val prod = Ideal.mul (k, accIdl,
                                          Ideal.pow (k, Vector.sub (fbIdls, idx), IntInf.fromInt eVal))
                                      in
                                        pickMore (t + 1, gb, prod)
                                      end
                                  val (g5, targetIdl) = pickMore (1, g4, Vector.sub (fbIdls, firstIdx))
                                in
                                  tryReduceIdeal (targetIdl, Array.vector expArr, SOME wVec);
                                  if r > 0 andalso iter mod 4 = 0 then
                                    tryReduceIdeal (ok, zeroExps, SOME wVec)
                                  else ();
                                  step (iter + 1, g5)
                                end
                          in
                            step (0, rng)
                          end
                      in
                        walkLoop (round + 1, nextHr, nextRng)
                      end
            in
              walkLoop (0, hrEst, Random.fromSeed 0w2026)
            end
        in
          runWithFB (fb0, fbGroups0)
        end
    end

  (* ---- Principal ideal test and relation smoothing ---- *)

  fun smoothIdealOverFB (b : t, idlIn : Ideal.t) : Nf.elt * IntInf.int vector =
    let
      val k = #nf b
      val fb = #fb b
      val m = Vector.length fb
      val fbIdls = Vector.map (fn pr => Ideal.fromPrime (k, pr)) fb
      fun buildGroups (i, acc : fb_group list) =
        if i >= m then acc
        else
          let
            val pr = Vector.sub (fb, i)
            val p = #p pr
            val f = #f pr
            fun ins [] = [(p, [(i, pr, f)])]
              | ins ((gp, lst) :: rest) =
                  if gp = p then (gp, (i, pr, f) :: lst) :: rest
                  else (gp, lst) :: ins rest
          in
            buildGroups (i + 1, ins acc)
          end
      val fbGroups = buildGroups (0, [])
      val (_, denIdl) = Ideal.numDen (k, idlIn)
      val denRat = Ideal.down (k, denIdl)
      val denInt = Rational.num denRat
      val scaleElt = fromIntElt (k, denInt)
      val intIdl = Ideal.mul (k, idlIn, Ideal.fromInt (k, denInt))
      val zeroExps = Vector.tabulate (m, fn _ => zeroI)
      fun tryOne (baseIdl : Ideal.t, baseExps : IntInf.int vector, wOpt : RealBall.t vector option)
            : (Nf.elt * IntInf.int vector) option =
        let
          val (redIdl, gamma) = Ideal.red (k, baseIdl, wOpt)
          val nRed = Rational.num (Ideal.norm (k, redIdl))
        in
          case factorIdealOverFB (k, redIdl, nRed, m, fbGroups) of
            NONE => NONE
          | SOME uExps =>
              let
                val wVec = Vector.tabulate (m, fn i =>
                  IntInf.- (Vector.sub (uExps, i), Vector.sub (baseExps, i)))
                (* redIdl = gamma * intIdl * prod FB^baseExps => intIdl = gamma^(-1) * prod FB^wVec *)
                val beta = Nf.eltDiv (k, Nf.one k, Nf.eltMul (k, gamma, scaleElt))
              in
                SOME (beta, wVec)
              end
        end
    in
      case tryOne (intIdl, zeroExps, NONE) of
        SOME res => res
      | NONE =>
          let
            val (r1, r2) = Nf.sign k
            fun loop (step : int, rng : Random.gen) : Nf.elt * IntInf.int vector =
              if step > 500 then
                MathError.raiseError (MathError.Budget, "Bnf.isPrincipal",
                  "failed to smooth ideal over factor base")
              else if m = 0 then
                MathError.raiseError (MathError.Budget, "Bnf.isPrincipal",
                  "empty factor base")
              else
                let
                  val (numTerms, g1) = Random.int (1, Int.min (3, m)) rng
                  val expArr = Array.array (m, zeroI)
                  fun build (t, gg, accI) =
                    if t >= numTerms then (gg, accI)
                    else
                      let
                        val (idx, ga) = Random.int (0, m - 1) gg
                        val (ev, gb) = Random.int (1, 2) ga
                        val () = Array.update (expArr, idx, IntInf.+ (Array.sub (expArr, idx), IntInf.fromInt ev))
                        val nextI = Ideal.mul (k, accI,
                          Ideal.pow (k, Vector.sub (fbIdls, idx), IntInf.fromInt ev))
                      in
                        build (t + 1, gb, nextI)
                      end
                  val (g2, multIdl) = build (0, g1, intIdl)
                  val wOpt =
                    if step mod 3 = 0 then NONE
                    else
                      let
                        fun mkW (i, gg, acc) =
                          if i >= r1 + r2 then (Vector.fromList (List.rev acc), gg)
                          else
                            let val (v, g') = Random.int (~3, 3) gg in
                              mkW (i + 1, g', RealBall.fromRealExact (Real.fromInt v) :: acc)
                            end
                        val (wv, _) = mkW (0, g2, [])
                      in
                        SOME wv
                      end
                in
                  case tryOne (multIdl, Array.vector expArr, wOpt) of
                    SOME res => res
                  | NONE => loop (step + 1, g2)
                end
          in
            loop (0, Random.fromSeed 0w777)
          end
    end

  fun reduceByUnits (b : t, alpha0 : Nf.elt) : Nf.elt =
    let
      val k = #nf b
      val kWp = #kWp b
      val (r1, r2) = Nf.sign k
      val r = r1 + r2 - 1
      val fus = #fu b
    in
      if r <= 0 orelse List.null fus then alpha0
      else
        let
          val wp = Int.max (#prec b + 64, 192)
          val fuLogs = #fuLogs b
          val aLog = logEmbed wp (kWp, alpha0)
          (* Build r x r real matrix from first r rows of fuLogs and first r rows of aLog *)
          val matL = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => Vector.sub (List.nth (fuLogs, j), i))))
          val rhs = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
            Vector.fromList [Vector.sub (aLog, i)]))
        in
          case BallLinAlg.realSolve wp (matL, rhs) of
            NONE => alpha0
          | SOME sol =>
              let
                fun mulInv (j, acc) =
                  if j >= r then acc
                  else
                    case RealBall.roundInt (BallLinAlg.realSub (sol, j, 0)) of
                      NONE => acc
                    | SOME q =>
                        if q = zeroI orelse IntInf.> (IntInf.abs q, IntInf.fromInt 100000) then
                          mulInv (j + 1, acc)
                        else
                          let val uPow = Nf.eltPow (k, List.nth (fus, j), IntInf.~ q) in
                            mulInv (j + 1, Nf.eltMul (k, acc, uPow))
                          end
              in
                mulInv (0, alpha0)
              end
        end
    end

  fun isPrincipal (b : t, idl : Ideal.t) : {classCoords : IntInf.int list, generator : Nf.elt option} =
    let
      val k = #nf b
      val n = Nf.degree k
      val cyc = AbelianGroup.invariants (#clGroup b)
      val (hIdl, _) = Ideal.toMatrix idl
      val () =
        if IntMat.rows hIdl <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Bnf.isPrincipal",
            "ideal does not belong to this number field")
        else ()
      val () =
        if IntMat.sub (hIdl, 0, 0) = zeroI then
          MathError.raiseError (MathError.Domain, "Bnf.isPrincipal", "ideal cannot be zero")
        else ()
    in
      if n = 1 then
        let val g = Nf.fromCoords (Vector.fromList [Ideal.down (k, idl)]) in
          {classCoords = [], generator = SOME g}
        end
      else
        let
          val (beta, wVec) = smoothIdealOverFB (b, idl)
          val m = Vector.length (#fb b)
          val snfU = #snfU b
          val tRank = List.length cyc
          val coords = List.tabulate (tRank, fn rowIdx =>
            let
              val di = List.nth (cyc, rowIdx)
              fun dot (j, acc) =
                if j >= m then IntInf.mod (acc, di)
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (snfU, rowIdx, j),
                                                          Vector.sub (wVec, j))))
            in
              dot (0, zeroI)
            end)
          val isTrivial = List.all (fn c => c = zeroI) coords
        in
          if not isTrivial then
            {classCoords = coords, generator = NONE}
          else
            let
              val solver =
                case !(#relSolver b) of
                  SOME s => s
                | NONE =>
                    let
                      val relMat = IntMat.fromCols (Vector.map #exps (#relations b))
                      val s = prepareIntSolver relMat
                    in
                      #relSolver b := SOME s;
                      s
                    end
            in
              case solver wVec of
                NONE =>
                  MathError.raiseError (MathError.Precision, "Bnf.isPrincipal",
                    "ideal in trivial class failed relation solve")
              | SOME x =>
                  let
                    val rels = #relations b
                    val cLen = Vector.length rels
                    fun evalProd (j, acc) =
                      if j >= cLen then acc
                      else
                        let val xj = Vector.sub (x, j) in
                          if xj = zeroI then evalProd (j + 1, acc)
                          else
                            evalProd (j + 1, Nf.eltMul (k, acc,
                              Nf.eltPow (k, #alpha (Vector.sub (rels, j)), xj)))
                        end
                    val rawGen = evalProd (0, beta)
                    val redGen = reduceByUnits (b, rawGen)
                  in
                    {classCoords = coords, generator = SOME redGen}
                  end
            end
        end
    end

  (* ---- Unconditional GRH-free certification ---- *)

  fun zimmertRegulatorMin (r1 : int, r2 : int, w : int) : real =
    let
      val z = 0.02 * Real.fromInt w * Math.exp (0.46 * Real.fromInt r1 + 0.1 * Real.fromInt r2)
    in
      if r1 + r2 - 1 >= 1 then Real.max (z, 0.205) else 1.0
    end

  fun certify (b : t) : t =
    let
      val k = #nf b
      val n = Nf.degree k
    in
      if #status b = MathError.Unconditional then b
      else if n = 1 then
        {
          nf = #nf b, kWp = #kWp b, prec = #prec b, status = MathError.Unconditional,
          fb = #fb b, hnfMat = #hnfMat b, relations = #relations b,
          kerBasis = #kerBasis b, clGroup = #clGroup b, clGens = #clGens b,
          snfU = #snfU b, reg = #reg b, tuOrder = #tuOrder b, tuGen = #tuGen b,
          fu = #fu b, fuLogs = #fuLogs b, relSolver = ref NONE
        }
      else
        let
          val bMink = minkowskiBound k
          val fb = #fb b
          val m = Vector.length fb
          val maxFbNorm = if m = 0 then oneI else powInf (#p (Vector.sub (fb, m - 1)), #f (Vector.sub (fb, m - 1)))
          (* 1. Verify every prime ideal q with N(q) <= bMink lies in <FB> (or expand if needed) *)
          val () =
            if IntInf.> (bMink, oneI) then
              let
                val primes = Prime.primesInRange (twoI, bMink)
                val pol = Nf.pol k
                val discPol = IntPoly.disc pol
                val dK = Nf.fieldDisc k
                fun checkPrime p =
                  let
                    val pSq = IntInf.* (p, p)
                    val needFull =
                      IntInf.<= (pSq, bMink) orelse
                      IntInf.rem (discPol, p) = zeroI orelse
                      IntInf.rem (dK, p) = zeroI
                    val hasLinearOrSmall =
                      if needFull then true
                      else not (List.null (List.filter (fn f => f = 1) (distinctDegModP (pol, p))))
                  in
                    if not hasLinearOrSmall then ()
                    else
                      let
                        val prs = Ideal.primeDec (k, p, NONE)
                        fun checkPr (pr : Nf.prime_ideal) =
                          let val nm = powInf (p, #f pr) in
                            if IntInf.> (nm, bMink) then ()
                            else if IntInf.<= (nm, maxFbNorm) andalso
                                    Vector.exists (fn fp => fp = pr) fb then ()
                            else
                              (* Smooth pr over FB to certify [pr] in <FB> *)
                              ignore (smoothIdealOverFB (b, Ideal.fromPrime (k, pr)))
                          end
                      in
                        List.app checkPr prs
                      end
                  end
              in
                Vector.app checkPrime primes
              end
            else ()

          (* 2. Prove no index-p obstruction in V_p for p | h' or p <= floor(R' / R_min) *)
          val (r1, r2) = Nf.sign k
          val r = r1 + r2 - 1
          val hOrder = AbelianGroup.order (#clGroup b)
          val {factors = hFacs, ...} = FactorInt.factorInt hOrder
          val hPrimes = List.map #1 hFacs
          val regMin = zimmertRegulatorMin (r1, r2, #tuOrder b)
          val regUpper = RealBall.toReal (RealBall.fromBigFloat (RealBall.upper 64 (#reg b)))
          val maxUnitP =
            if r = 0 then oneI
            else if Real.isFinite regUpper andalso regUpper > 0.0 andalso regUpper / regMin < 1.0e7 then
              IntInf.fromInt (Real.floor (regUpper / regMin + 1.0e~9))
            else
              MathError.raiseError (MathError.Budget, "Bnf.certify",
                "regulator too large for unconditional certification")
          val unitPrimes =
            if IntInf.< (maxUnitP, twoI) then []
            else Vector.foldr (op ::) [] (Prime.primesInRange (twoI, maxUnitP))
          fun mergeSortedUnique (xs : IntInf.int list, ys : IntInf.int list) : IntInf.int list =
            let
              fun add (p, acc) = if List.exists (fn q => q = p) acc then acc else p :: acc
            in
              List.foldl add xs ys
            end
          val checkPrimes = mergeSortedUnique (hPrimes, unitPrimes)
          val cyc = AbelianGroup.invariants (#clGroup b)
          val gens = #clGens b
          val fus = #fu b
          val w = #tuOrder b
          val zeta = #tuGen b

          (* Build p-th power certificate test: check F_p-rank of V_p mod split primes l = 1 (mod p) *)
          fun provePrimeAbsent (curB : t, p : IntInf.int) : t =
            let
              val curW = #tuOrder curB
              val curZeta = #tuGen curB
              val curFus = #fu curB
              val curCyc = AbelianGroup.invariants (#clGroup curB)
              val curGens = #clGens curB
              val pInt = IntInf.toInt p
              val pTor = if IntInf.rem (IntInf.fromInt curW, p) = zeroI then [curZeta] else []
              val clVirtual =
                List.foldl (fn ((di, gi), acc) =>
                  if IntInf.rem (di, p) <> zeroI then acc
                  else
                    let
                      val giOrd = Ideal.pow (k, gi, di)
                    in
                      case #generator (isPrincipal (curB, giOrd)) of
                        SOME gamma => gamma :: acc
                      | NONE => acc
                    end) [] (ListPair.zip (curCyc, curGens))
              val vpGens = pTor @ curFus @ clVirtual
              val kDim = List.length vpGens
            in
              if kDim = 0 then curB
              else
                let
                  val pVec = Vector.fromList vpGens
                  (* Compute F_p-valued discrete log of p-th power character mod split primes l = 1 (mod p) *)
                  fun fpPowerVector (pr : Nf.prime_ideal) : IntInf.int array option =
                    let
                      val pBase = #p pr
                      val fDeg = #f pr
                      val q = powInf (pBase, fDeg)
                      val (qm1, rem) = IntInf.quotRem (IntInf.- (q, oneI), p)
                    in
                      if rem <> zeroI then NONE
                      else
                        let
                          val mp = Nf.modPrInit (k, pr)
                          val ok = ref true
                          val powElts = Array.tabulate (kDim, fn j =>
                            let val g = Vector.sub (pVec, j) in
                              case Nf.eltVal (k, g, pr) of
                                SOME 0 => Nf.modPr (k, Nf.eltPowModPr (k, g, qm1, mp), mp)
                              | _ => (ok := false; Nf.modPr (k, Nf.one k, mp))
                            end)
                        in
                          if not (!ok) then NONE
                          else
                            (* Find first non-1 element as generator of mu_p <= F_q^* *)
                            let
                              val oneFF = Nf.modPr (k, Nf.one k, mp)
                              fun findGen j =
                                if j >= kDim then ~1
                                else if Array.sub (powElts, j) <> oneFF then j
                                else findGen (j + 1)
                              val gIdx = findGen 0
                            in
                              if gIdx < 0 then SOME (Array.array (kDim, zeroI))
                              else if p = twoI then
                                SOME (Array.tabulate (kDim, fn j =>
                                  if Array.sub (powElts, j) = oneFF then zeroI else oneI))
                              else
                                let
                                  val genFF = Array.sub (powElts, gIdx)
                                  (* Multiply genFF repeatedly using Nf.eltMulModPr *)
                                  val genElt = Nf.modPrLift (k, genFF, mp)
                                  fun buildPows (e, curElt, acc) =
                                    if e >= pInt then acc
                                    else
                                      let val curFF = Nf.modPr (k, curElt, mp) in
                                        buildPows (e + 1, Nf.eltMulModPr (k, curElt, genElt, mp),
                                          (curFF, IntInf.fromInt e) :: acc)
                                      end
                                  val table = buildPows (1, genElt, [(oneFF, zeroI)])
                                  fun lookup xFF =
                                    case List.find (fn (y, _) => y = xFF) table of
                                      SOME (_, e) => e
                                    | NONE => zeroI
                                in
                                  SOME (Array.tabulate (kDim, fn j => lookup (Array.sub (powElts, j))))
                                end
                            end
                        end
                    end

                  (* Gaussian elimination over F_p incrementally until rank = kDim *)
                  val pivs : IntInf.int array option array = Array.array (kDim, NONE)
                  val rankRef = ref 0
                  fun insertFpRow (row : IntInf.int array) : unit =
                    let
                      fun loop c =
                        if c >= kDim then ()
                        else
                          let val v = IntInf.mod (Array.sub (row, c), p) in
                            Array.update (row, c, v);
                            if v = zeroI then loop (c + 1)
                            else
                              case Array.sub (pivs, c) of
                                SOME pRow =>
                                  let
                                    fun subC j =
                                      if j >= kDim then ()
                                      else (Array.update (row, j,
                                              IntInf.mod (IntInf.- (Array.sub (row, j),
                                                IntInf.* (v, Array.sub (pRow, j))), p));
                                            subC (j + 1))
                                  in
                                    subC c;
                                    loop (c + 1)
                                  end
                              | NONE =>
                                  let
                                    val inv = invMod (v, p)
                                    fun normC j =
                                      if j >= kDim then ()
                                      else (Array.update (row, j,
                                              IntInf.mod (IntInf.* (Array.sub (row, j), inv), p));
                                            normC (j + 1))
                                  in
                                    normC c;
                                    Array.update (pivs, c, SOME row);
                                    rankRef := !rankRef + 1
                                  end
                          end
                    in
                      loop 0
                    end
                  val startL = Prime.nextPrime (IntInf.+ (p, oneI))
                  (* Run initial 120-prime batch, then check kernel if incomplete, then continue up to 2000 primes *)
                  fun searchLoop (curL : IntInf.int, tries : int, batchEnd : int) : t option * IntInf.int =
                    if !rankRef >= kDim then (SOME curB, curL)
                    else if tries > batchEnd then (NONE, curL)
                    else
                      let
                        val prs = Ideal.primeDec (k, curL, NONE)
                        val () = List.app (fn pr =>
                          if !rankRef >= kDim then ()
                          else
                            case fpPowerVector pr of
                              SOME row => insertFpRow row
                            | NONE => ()) prs
                      in
                        if !rankRef >= kDim then (SOME curB, curL)
                        else searchLoop (Prime.nextPrime (IntInf.+ (curL, oneI)), tries + 1, batchEnd)
                      end
                  val (firstDone, resumeL) = searchLoop (startL, 0, 120)
                in
                  case firstDone of
                    SOME resB => resB
                  | NONE =>
                      (* Kernel is non-empty: check if a nontrivial element in ker is a p-th power! *)
                      let
                      val kerRows =
                        let
                          fun build j =
                            if j >= kDim then []
                            else
                              case Array.sub (pivs, j) of
                                SOME r => r :: build (j + 1)
                              | NONE => build (j + 1)
                        in
                          build 0
                        end
                      val _ = kerRows
                      (* Back-substitute free variables to test candidate p-th power *)
                      fun testFree (c : int) : t option =
                        if c >= kDim then NONE
                        else
                          case Array.sub (pivs, c) of
                            SOME _ => testFree (c + 1)
                          | NONE =>
                              let
                                val expVec = Array.array (kDim, zeroI)
                                val () = Array.update (expVec, c, oneI)
                                fun back i =
                                  if i < 0 then ()
                                  else
                                    (case Array.sub (pivs, i) of
                                       NONE => ()
                                     | SOME pRow =>
                                         let
                                           fun dot (j, acc) =
                                             if j >= kDim then acc
                                             else dot (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (pRow, j),
                                                                                       Array.sub (expVec, j))))
                                         in
                                           Array.update (expVec, i, IntInf.mod (IntInf.~ (dot (i + 1, zeroI)), p))
                                         end;
                                     back (i - 1))
                                val () = back (kDim - 1)
                                fun prodCand (j, acc) =
                                  if j >= kDim then acc
                                  else
                                    let val ej = Array.sub (expVec, j) in
                                      if ej = zeroI then prodCand (j + 1, acc)
                                      else prodCand (j + 1, Nf.eltMul (k, acc, Nf.eltPow (k, Vector.sub (pVec, j), ej)))
                                    end
                                val cand = prodCand (0, Nf.one k)
                              in
                                case Nf.eltIsPower (k, cand, pInt) of
                                  NONE => testFree (c + 1)
                                | SOME root =>
                                    (* Saturated! Add root as a new relation over FB and recompute Bnf *)
                                    let
                                      val rootIdl = Ideal.hnf (k, [root])
                                      val nRoot = Rational.num (Ideal.norm (k, rootIdl))
                                      fun buildGroups (i, acc : fb_group list) =
                                        if i >= m then acc
                                        else
                                          let
                                            val pr = Vector.sub (fb, i)
                                            val pp = #p pr
                                            val ff = #f pr
                                            fun ins [] = [(pp, [(i, pr, ff)])]
                                              | ins ((gp, lst) :: rest) =
                                                  if gp = pp then (gp, (i, pr, ff) :: lst) :: rest
                                                  else (gp, lst) :: ins rest
                                          in
                                            buildGroups (i + 1, ins acc)
                                          end
                                      val fbGrps = buildGroups (0, [])
                                      val wpCur = Int.max (#prec curB + 64, 192)
                                      val (alphaNew, expsNew) =
                                        case factorIdealOverFB (k, rootIdl, nRoot, m, fbGrps) of
                                          SOME rootExps => (root, rootExps)
                                        | NONE =>
                                            let val (betaS, wS) = smoothIdealOverFB (curB, rootIdl) in
                                              (Nf.eltDiv (k, root, betaS), wS)
                                            end
                                      val newRel = {
                                        alpha = alphaNew,
                                        exps = expsNew,
                                        logEmb = logEmbed wpCur (#kWp curB, alphaNew)
                                      }
                                      val allRels = newRel :: Vector.foldr (op ::) [] (#relations curB)
                                      val hrEst = estimateHR (k, #tuOrder curB, 800)
                                    in
                                      case solveFromRelations (k, #kWp curB, wpCur,
                                                               #prec curB, fb, allRels, hrEst,
                                                               MathError.Unconditional) of
                                        SOME (updated, _) => SOME updated
                                      | NONE => testFree (c + 1)
                                    end
                              end
                    in
                      case testFree 0 of
                        SOME updated => provePrimeAbsent (updated, p)
                      | NONE =>
                          (* Continue searching primes until full F_p-rank is proven; never stamp Unconditional without proof *)
                          (case #1 (searchLoop (resumeL, 121, 2000)) of
                             SOME resB => resB
                           | NONE =>
                               (case testFree 0 of
                                  SOME updated => provePrimeAbsent (updated, p)
                                | NONE =>
                                    MathError.raiseError (MathError.Precision, "Bnf.certify",
                                      "failed to prove full F_p-rank in p-th power certificate")))
                    end
                end
            end
          val certifiedB = List.foldl (fn (p, accB) => provePrimeAbsent (accB, p)) b checkPrimes
        in
          {
            nf = #nf certifiedB,
            kWp = #kWp certifiedB,
            prec = #prec certifiedB,
            status = MathError.Unconditional,
            fb = #fb certifiedB,
            hnfMat = #hnfMat certifiedB,
            relations = #relations certifiedB,
            kerBasis = #kerBasis certifiedB,
            clGroup = #clGroup certifiedB,
            clGens = #clGens certifiedB,
            snfU = #snfU certifiedB,
            reg = #reg certifiedB,
            tuOrder = #tuOrder certifiedB,
            tuGen = #tuGen certifiedB,
            fu = #fu certifiedB,
            fuLogs = #fuLogs certifiedB,
            relSolver = ref NONE
          }
        end
    end

  (* ---- Accessors ---- *)

  fun status (b : t) : MathError.grh_status = #status b
  fun nf (b : t) : Nf.t = #nf b
  fun classGroup (b : t) : {group : AbelianGroup.t, gens : Ideal.t list} =
    {group = #clGroup b, gens = #clGens b}
  fun regulator (b : t) : RealBall.t = #reg b
  fun torsionUnit (b : t) : int * Nf.elt = (#tuOrder b, #tuGen b)
  fun fundUnits (b : t) : Nf.elt list = #fu b

  (* ---- isUnit, sUnits, isSUnit ---- *)

  fun isUnit (b : t, x : Nf.elt) : IntInf.int list option =
    let
      val k = #nf b
      val kWp = #kWp b
      val () =
        if Vector.length (Nf.toCoords x) <> Nf.degree k then
          MathError.raiseError (MathError.DimensionMismatch, "Bnf.isUnit",
            "element vector length does not match field degree")
        else ()
    in
      if isZeroElt x orelse not (isIntegralElt x) then NONE
      else
        let
          val nm = Nf.eltNorm (k, x)
        in
          if nm <> Rational.one andalso nm <> Rational.fromInt ~1 then NONE
          else
            let
              val (r1, r2) = Nf.sign k
              val r = r1 + r2 - 1
              val w = #tuOrder b
              val zeta = #tuGen b
              val fus = #fu b
              fun findTorsion (uRem : Nf.elt) : int option =
                let
                  fun loop (e0 : int, cur : Nf.elt) =
                    if e0 >= w then NONE
                    else if cur = uRem then SOME e0
                    else loop (e0 + 1, Nf.eltMul (k, cur, zeta))
                in
                  loop (0, Nf.one k)
                end
            in
              if r = 0 then
                (case findTorsion x of
                   SOME e0 => SOME [IntInf.fromInt e0]
                 | NONE => NONE)
              else
                let
                  val baseWp = Int.max (#prec b + 64, 192)
                  fun solveAt (curWp : int, curK : Nf.t, curFuLogs : RealBall.t vector list)
                        : IntInf.int list option =
                    let
                      val xLog = logEmbed curWp (curK, x)
                      val matL = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
                        Vector.tabulate (r, fn j => Vector.sub (List.nth (curFuLogs, j), i))))
                      val rhs = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
                        Vector.fromList [Vector.sub (xLog, i)]))
                      fun retryOrNone () =
                        if curWp >= 2048 then NONE
                        else
                          let
                            val nxtWp = curWp * 2
                            val nxtK = Nf.newPrec (k, nxtWp)
                            val nxtFuLogs = List.map (fn u => logEmbed nxtWp (nxtK, u)) fus
                          in
                            solveAt (nxtWp, nxtK, nxtFuLogs)
                          end
                    in
                      case BallLinAlg.realSolve curWp (matL, rhs) of
                        NONE => retryOrNone ()
                      | SOME sol =>
                          let
                            fun getExps (j, acc) =
                              if j >= r then SOME (List.rev acc)
                              else
                                case RealBall.roundInt (BallLinAlg.realSub (sol, j, 0)) of
                                  NONE => NONE
                                | SOME ej => getExps (j + 1, ej :: acc)
                          in
                            case getExps (0, []) of
                              NONE => retryOrNone ()
                            | SOME uExps =>
                                let
                                  val () =
                                    if List.exists (fn e => IntInf.> (IntInf.abs e, IntInf.fromInt 100000)) uExps then
                                      MathError.raiseError (MathError.Budget, "Bnf.isUnit",
                                        "unit exponent exceeds verification budget")
                                    else ()
                                  fun remProd ([], [], acc) = acc
                                    | remProd (u :: us, e :: es, acc) =
                                        remProd (us, es,
                                          if e = zeroI then acc
                                          else Nf.eltMul (k, acc, Nf.eltPow (k, u, IntInf.~ e)))
                                    | remProd _ = Nf.zero k
                                  val rem = remProd (fus, uExps, x)
                                in
                                  case findTorsion rem of
                                    SOME e0 => SOME (uExps @ [IntInf.fromInt e0])
                                  | NONE => NONE
                                end
                          end
                    end
                in
                  solveAt (baseWp, kWp, #fuLogs b)
                end
            end
        end
    end

  fun sUnits (b : t, primes : Nf.prime_ideal list) : sunit_data =
    let
      val k = #nf b
      val kLen = List.length primes
      fun hasDup [] = false
        | hasDup (p :: ps) = List.exists (fn q => q = p) ps orelse hasDup ps
      val () =
        if hasDup primes then
          MathError.raiseError (MathError.Domain, "Bnf.sUnits",
            "prime ideal list must not contain duplicates")
        else ()
    in
      if kLen = 0 then
        {nf = k, primes = [], hnfS = IntMat.zero (0, 0), sGens = []}
      else
        let
          val cyc = AbelianGroup.invariants (#clGroup b)
          val sLen = List.length cyc
          val hnfS =
            if sLen = 0 then IntMat.identity kLen
            else
              let
                val coordsList = List.map (fn pr =>
                  #classCoords (isPrincipal (b, Ideal.fromPrime (k, pr)))) primes
                val mat = IntMat.tabulate (sLen, kLen + sLen, fn (i, j) =>
                  if j < kLen then List.nth (List.nth (coordsList, j), i)
                  else if j - kLen = i then List.nth (cyc, i)
                  else zeroI)
                val ker = IntMat.rightKerInt mat
                val proj = IntMat.tabulate (kLen, IntMat.cols ker, fn (i, j) => IntMat.sub (ker, i, j))
              in
                IntMat.colHnf proj
              end
          val prIdls = Vector.fromList (List.map (fn pr => Ideal.fromPrime (k, pr)) primes)
          val sGens = List.tabulate (kLen, fn colIdx =>
            let
              fun mulCol (i, acc) =
                if i >= kLen then acc
                else
                  let val e = IntMat.sub (hnfS, i, colIdx) in
                    if e = zeroI then mulCol (i + 1, acc)
                    else mulCol (i + 1, Ideal.mul (k, acc, Ideal.pow (k, Vector.sub (prIdls, i), e)))
                  end
              val idl = mulCol (0, Ideal.fromInt (k, oneI))
            in
              case #generator (isPrincipal (b, idl)) of
                SOME g => g
              | NONE => MathError.raiseError (MathError.Singular, "Bnf.sUnits",
                          "S-unit kernel ideal failed to be principal")
            end)
        in
          {nf = k, primes = primes, hnfS = hnfS, sGens = sGens}
        end
    end

  fun isSUnit (b : t, su : sunit_data, x : Nf.elt) : IntInf.int list option =
    let
      val k = #nf b
    in
      if Nf.degree k <> Nf.degree (#nf su) then
        MathError.raiseError (MathError.DimensionMismatch, "Bnf.isSUnit",
          "S-unit data belongs to a different number field")
      else if isZeroElt x then NONE
      else
        let
          val primes = #primes su
          val kLen = List.length primes
        in
          if kLen = 0 then isUnit (b, x)
          else
            let
              val vVec = Vector.fromList (List.map (fn pr =>
                case Nf.eltVal (k, x, pr) of
                  SOME v => IntInf.fromInt v
                | NONE => zeroI) primes)
              val targetIdl = List.foldl (fn ((pr, v), acc) =>
                if v = zeroI then acc
                else Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), v)))
                (Ideal.fromInt (k, oneI)) (ListPair.zip (primes, Vector.foldr (op ::) [] vVec))
            in
              if Ideal.hnf (k, [x]) <> targetIdl then NONE
              else
                case solveUpperHnf (#hnfS su, vVec) of
                  NONE => NONE
                | SOME aVec =>
                    let
                      val sGensVec = Vector.fromList (#sGens su)
                      fun remS (j, acc) =
                        if j >= kLen then acc
                        else
                          let val aj = Vector.sub (aVec, j) in
                            if aj = zeroI then remS (j + 1, acc)
                            else remS (j + 1, Nf.eltMul (k, acc,
                              Nf.eltPow (k, Vector.sub (sGensVec, j), IntInf.~ aj)))
                          end
                      val uPart = remS (0, x)
                    in
                      case isUnit (b, uPart) of
                        NONE => NONE
                      | SOME uExps => SOME (uExps @ Vector.foldr (op ::) [] aVec)
                    end
            end
        end
    end

  (* ---- signUnit and narrow ---- *)

  fun signUnit (b : t) : int vector vector =
    let
      val k = #nf b
      val (r1, _) = Nf.sign k
      val fus = #fu b
      val r = List.length fus
      val unitSigns = Vector.fromList (List.map (fn u => Nf.eltSign (k, u)) fus)
    in
      Vector.tabulate (r1, fn i =>
        Vector.tabulate (r, fn j => Vector.sub (Vector.sub (unitSigns, j), i)))
    end

  fun narrow (b : t) : {group : AbelianGroup.t, gens : Ideal.t list} =
    let
      val k = #nf b
      val (r1, _) = Nf.sign k
      val {group = clGrp, gens = clGens} = classGroup b
    in
      if r1 = 0 then {group = clGrp, gens = clGens}
      else
        let
          val cyc = AbelianGroup.invariants clGrp
          val s = List.length cyc
          val fus = #fu b
          val allUnits = #tuGen b :: fus
          val uLen = List.length allUnits
          fun signBitVec (x : Nf.elt) : IntInf.int vector =
            let val sgns = Nf.eltSign (k, x) in
              Vector.map (fn sg => if sg < 0 then oneI else zeroI) sgns
            end
          val clRelSigns = Vector.fromList (ListPair.map (fn (di, gi) =>
            let
              val gPow = Ideal.pow (k, gi, di)
              val alpha =
                case #generator (isPrincipal (b, gPow)) of
                  SOME a => a
                | NONE => Nf.one k
            in
              signBitVec alpha
            end) (cyc, clGens))
          val unitRelSigns = Vector.fromList (List.map signBitVec allUnits)
          val nCols = s + uLen + r1
          val relMat = IntMat.tabulate (s + r1, nCols, fn (row, col) =>
            if row < s then
              if col < s andalso row = col then List.nth (cyc, row) else zeroI
            else
              let val aIdx = row - s in
                if col < s then IntInf.~ (Vector.sub (Vector.sub (clRelSigns, col), aIdx))
                else if col < s + uLen then Vector.sub (Vector.sub (unitRelSigns, col - s), aIdx)
                else if col - s - uLen = aIdx then twoI
                else zeroI
              end)
          val {u = snfU, d = snfD, ...} = IntMat.snfWithTransforms relMat
          val snfUInv = invUnimodular snfU
          val keptPairs =
            let
              fun collect (i, acc) =
                if i >= Vector.length snfD then List.rev acc
                else
                  let val di = Vector.sub (snfD, i) in
                    if IntInf.> (di, oneI) then collect (i + 1, (i, di) :: acc)
                    else collect (i + 1, acc)
                  end
            in
              collect (0, [])
            end
          val keptIdx = Vector.fromList (List.map #1 keptPairs)
          val cycPlus = List.map #2 keptPairs
          val ok = Ideal.fromInt (k, oneI)
          val archIdls = Vector.tabulate (r1, fn j =>
            let
              val signs = Vector.tabulate (r1, fn i => if i = j then ~1 else 1)
              val piJ = Ideal.chinese (k, [], SOME signs)
            in
              Ideal.hnf (k, [piJ])
            end)
          (* Build F_2 echelon basis of unit sign vectors for narrow-class-preserving reduction *)
          val unitSignBasis : bool array option array = Array.array (r1, NONE)
          val () =
            let
              fun insertVec (v : bool array) : unit =
                let
                  fun go i =
                    if i >= r1 then ()
                    else if not (Array.sub (v, i)) then go (i + 1)
                    else
                      case Array.sub (unitSignBasis, i) of
                        NONE => Array.update (unitSignBasis, i, SOME v)
                      | SOME piv =>
                          (let
                             fun xorL j =
                               if j >= r1 then ()
                               else (Array.update (v, j, Array.sub (v, j) <> Array.sub (piv, j));
                                     xorL (j + 1))
                           in
                             xorL i
                           end;
                           go (i + 1))
                in
                  go 0
                end
            in
              Vector.app (fn uBits =>
                insertVec (Array.tabulate (r1, fn i => Vector.sub (uBits, i) <> zeroI))) unitRelSigns
            end
          fun inUnitSignSpan (sg : int vector) : bool =
            let
              val target = Array.tabulate (r1, fn i => Vector.sub (sg, i) < 0)
              fun reduceTarget i =
                if i >= r1 then true
                else if not (Array.sub (target, i)) then reduceTarget (i + 1)
                else
                  case Array.sub (unitSignBasis, i) of
                    NONE => false
                  | SOME piv =>
                      (let
                         fun xorL j =
                           if j >= r1 then ()
                           else (Array.update (target, j, Array.sub (target, j) <> Array.sub (piv, j));
                                 xorL (j + 1))
                       in
                         xorL i
                       end;
                       reduceTarget (i + 1))
            in
              reduceTarget 0
            end
          fun narrowRed (rawIdl : Ideal.t) : Ideal.t =
            let
              val (redIdl, gamma) = Ideal.red (k, rawIdl, NONE)
              val sg = Nf.eltSign (k, gamma)
            in
              if inUnitSignSpan sg then redIdl
              else
                let val t = Ideal.chinese (k, [], SOME sg) in
                  Ideal.mul (k, Ideal.hnf (k, [t]), redIdl)
                end
            end
          val clGensVec = Vector.fromList clGens
          val expPlus = if List.null cycPlus then oneI else List.last cycPlus
          val gensPlus = List.tabulate (List.length cycPlus, fn cIdx =>
            let
              val colIdx = Vector.sub (keptIdx, cIdx)
              fun mulRows (i, acc) =
                if i >= s + r1 then acc
                else
                  let val e = IntInf.mod (IntMat.sub (snfUInv, i, colIdx), expPlus) in
                    if e = zeroI then mulRows (i + 1, acc)
                    else
                      let
                        val baseIdl =
                          if i < s then Vector.sub (clGensVec, i)
                          else Vector.sub (archIdls, i - s)
                      in
                        mulRows (i + 1, Ideal.mul (k, acc, Ideal.pow (k, baseIdl, e)))
                      end
                  end
            in
              narrowRed (mulRows (0, ok))
            end)
        in
          {group = AbelianGroup.fromInvariants (0, cycPlus), gens = gensPlus}
        end
    end

  (* ---- Norm equations: isNorm, isIntNorm ---- *)

  fun isNorm (bIn : t, x : Rational.t, prove : bool) : {solution : Nf.elt, obstruction : IntInf.int} =
    let
      val b = if prove andalso #status bIn = MathError.AssumedGRH then certify bIn else bIn
      val k = #nf b
      val n = Nf.degree k
    in
      if Rational.isZero x then {solution = Nf.zero k, obstruction = oneI}
      else if x = Rational.one then {solution = Nf.one k, obstruction = oneI}
      else if n = 1 then
        {solution = Nf.fromCoords (Vector.fromList [x]), obstruction = oneI}
      else
        let
          val {sign = sgnX, factors = xFacs, ...} = FactorInt.factorRational FactorInt.defaultOpts x
          val xPrimes = List.map #1 xFacs
          val fb = #fb b
          (* Collect primes from FB to cover norm-1 ideal classes *)
          val auxPrimes =
            let
              fun addUnique ([], acc) = List.rev acc
                | addUnique (p :: rest, acc) =
                    if List.exists (fn q => q = p) acc then addUnique (rest, acc)
                    else addUnique (rest, p :: acc)
              val fbRatPrimes = Vector.foldl (fn (pr, acc) =>
                let val p = #p pr in
                  if List.exists (fn q => q = p) acc then acc else p :: acc
                end) [] fb
            in
              addUnique (xPrimes @ fbRatPrimes, [])
            end
          val sPrimes = List.concat (List.map (fn p => Ideal.primeDec (k, p, NONE)) auxPrimes)
          val su = sUnits (b, sPrimes)
          val allElts = #tuGen b :: (#fu b @ #sGens su)
          val nElts = List.length allElts
          val pVec = Vector.fromList auxPrimes
          val nP = Vector.length pVec
          val norms = List.map (fn g => Nf.eltNorm (k, g)) allElts
          (* Build norm exponent matrix: rows 0..nP-1 are prime valuations, row nP is sign mod 2 *)
          val normMat = IntMat.tabulate (nP + 1, nElts + 1, fn (row, col) =>
            if col = nElts then
              if row = nP then twoI else zeroI
            else
              let val nm = List.nth (norms, col) in
                if row = nP then
                  if Rational.< (nm, Rational.zero) then oneI else zeroI
                else
                  case MathBits.valuationRat (nm, Vector.sub (pVec, row)) of
                    SOME v => IntInf.fromInt v
                  | NONE => zeroI
              end)
          val targetVec = Vector.tabulate (nP + 1, fn row =>
            if row = nP then
              if sgnX < 0 then oneI else zeroI
            else
              let val p = Vector.sub (pVec, row) in
                case List.find (fn (q, _) => q = p) xFacs of
                  SOME (_, e) => IntInf.fromInt e
                | NONE => zeroI
              end)
          val allEltsVec = Vector.fromList allElts
          fun evalFromExps (yVec : IntInf.int vector) : Nf.elt =
            let
              fun go (j, acc) =
                if j >= nElts then acc
                else
                  let val yj = Vector.sub (yVec, j) in
                    if yj = zeroI then go (j + 1, acc)
                    else go (j + 1, Nf.eltMul (k, acc, Nf.eltPow (k, Vector.sub (allEltsVec, j), yj)))
                  end
            in
              go (0, Nf.one k)
            end
        in
          case solveIntSystem (normMat, targetVec) of
            SOME y => {solution = evalFromExps y, obstruction = oneI}
          | NONE =>
              (* Solve without the sign constraint or prime-by-prime to isolate obstruction *)
              let
                val normMatNoSign = IntMat.tabulate (nP, nElts, fn (r, c) => IntMat.sub (normMat, r, c))
                val targetNoSign = Vector.tabulate (nP, fn r => Vector.sub (targetVec, r))
              in
                case solveIntSystem (normMatNoSign, targetNoSign) of
                  SOME y =>
                    (* Only sign failed (e.g. totally complex field with x < 0, or all units positive norm) *)
                    let
                      val sol = evalFromExps y
                      val nm = Nf.eltNorm (k, sol)
                      val obs = Rational.num (Rational./ (x, nm))
                    in
                      {solution = sol, obstruction = obs}
                    end
                | NONE =>
                    (* Reduce target modulo upper-triangular column HNF of normMatNoSign *)
                    let
                      val h = IntMat.colHnf normMatNoSign
                      val rH = IntMat.rows h
                      val cH = IntMat.cols h
                      val remArr = Array.tabulate (nP, fn r => Vector.sub (targetNoSign, r))
                      val nInf = IntInf.fromInt n
                      fun reduceCols j =
                        if j < 0 then ()
                        else
                          let
                            fun findPivot i =
                              if i < 0 then ~1
                              else if IntMat.sub (h, i, j) <> zeroI then i
                              else findPivot (i - 1)
                            val piv = findPivot (rH - 1)
                          in
                            if piv >= 0 then
                              let
                                val d = IntMat.sub (h, piv, j)
                                val cur = Array.sub (remArr, piv)
                                val q = IntInf.div (cur, d)
                              in
                                if q <> zeroI then
                                  let
                                    fun subR i =
                                      if i > piv then ()
                                      else (Array.update (remArr, i,
                                              IntInf.- (Array.sub (remArr, i),
                                                IntInf.* (q, IntMat.sub (h, i, j))));
                                            subR (i + 1))
                                  in
                                    subR 0
                                  end
                                else ()
                              end
                            else ();
                            reduceCols (j - 1)
                          end
                      val () = reduceCols (cH - 1)
                      val adjTargetDirect = Vector.tabulate (nP, fn i =>
                        IntInf.- (Vector.sub (targetNoSign, i), Array.sub (remArr, i)))
                      val sol =
                        case solveIntSystem (normMatNoSign, adjTargetDirect) of
                          SOME y => evalFromExps y
                        | NONE =>
                            let
                              val adjTarget = Vector.tabulate (nP, fn i =>
                                let
                                  val ri = IntInf.mod (Array.sub (remArr, i), nInf)
                                  val ti = Vector.sub (targetNoSign, i)
                                in
                                  IntInf.- (ti, ri)
                                end)
                            in
                              case solveIntSystem (normMatNoSign, adjTarget) of
                                SOME y => evalFromExps y
                              | NONE => Nf.one k
                            end
                      val nm = Nf.eltNorm (k, sol)
                      val ratio = Rational./ (x, nm)
                      val obs =
                        if Rational.den ratio = oneI then Rational.num ratio
                        else
                          (* Clear denominator with norm of rational integer *)
                          let
                            val den = Rational.den ratio
                            val solAdj = Nf.eltDiv (k, sol, fromIntElt (k, den))
                          in
                            Rational.num (Rational./ (x, Nf.eltNorm (k, solAdj)))
                          end
                      val finalSol =
                        if Rational.den (Rational./ (x, nm)) = oneI then sol
                        else Nf.eltDiv (k, sol, fromIntElt (k, Rational.den (Rational./ (x, nm))))
                    in
                      {solution = finalSol, obstruction = obs}
                    end
              end
        end
    end

  fun isIntNorm (b : t, nTarget : IntInf.int) : Nf.elt list =
    let
      val k = #nf b
      val degK = Nf.degree k
      val (r1, _) = Nf.sign k
    in
      if nTarget = zeroI then [Nf.zero k]
      else if r1 = 0 andalso IntInf.< (nTarget, zeroI) then []
      else if degK = 1 then [fromIntElt (k, nTarget)]
      else if nTarget = oneI then [Nf.one k]
      else if nTarget = IntInf.fromInt ~1 then
        let
          val fus = #fu b
          val negUnits = List.filter (fn u => Nf.eltNorm (k, u) = Rational.fromInt ~1) (#tuGen b :: fus)
        in
          case negUnits of
            uNeg :: _ => [uNeg]
          | [] => []
        end
      else
        let
          val absN = IntInf.abs nTarget
          val {factors = nFacs, ...} = FactorInt.factorInt absN
          val negUnitOpt =
            let val negUnits = List.filter (fn u => Nf.eltNorm (k, u) = Rational.fromInt ~1) (#tuGen b :: #fu b) in
              case negUnits of
                u :: _ => SOME u
              | [] => NONE
            end
          val ok = Ideal.fromInt (k, oneI)
          fun idealsForPrimePower (p : IntInf.int, e : int) : Ideal.t list =
            let
              val prs = Ideal.primeDec (k, p, NONE)
              val prArr = Vector.fromList (List.map (fn pr => (Ideal.fromPrime (k, pr), #f pr)) prs)
              val np = Vector.length prArr
              fun search (idx : int, remE : int, accIdl : Ideal.t, out : Ideal.t list) : Ideal.t list =
                if remE = 0 then accIdl :: out
                else if idx >= np then out
                else
                  let
                    val (prIdl, f) = Vector.sub (prArr, idx)
                    val maxK = remE div f
                    fun tryK (c, curIdl, accOut) =
                      if c > maxK then accOut
                      else
                        let
                          val nextOut = search (idx + 1, remE - c * f, curIdl, accOut)
                        in
                          if c < maxK then tryK (c + 1, Ideal.mul (k, curIdl, prIdl), nextOut)
                          else nextOut
                        end
                  in
                    tryK (0, accIdl, out)
                  end
            in
              search (0, e, ok, [])
            end
          val idlLists = List.map idealsForPrimePower nFacs
          fun combine ([], curIdls) = curIdls
            | combine (lst :: rest, curIdls) =
                let
                  val () =
                    if IntInf.> (IntInf.* (IntInf.fromInt (List.length lst),
                                           IntInf.fromInt (List.length curIdls)),
                                 IntInf.fromInt 100000) then
                      MathError.raiseError (MathError.Budget, "Bnf.isIntNorm",
                        "candidate norm ideal count exceeds budget")
                    else ()
                  val next = List.concat (List.map (fn i1 =>
                    List.map (fn i2 => Ideal.mul (k, i1, i2)) lst) curIdls)
                in
                  combine (rest, next)
                end
          val candIdeals = combine (idlLists, [ok])
          fun checkIdeal (idl : Ideal.t, acc : Nf.elt list) : Nf.elt list =
            case #generator (isPrincipal (b, idl)) of
              NONE => acc
            | SOME alpha =>
                let val nm = Rational.num (Nf.eltNorm (k, alpha)) in
                  if nm = nTarget then alpha :: acc
                  else
                    case negUnitOpt of
                      SOME uNeg => Nf.eltMul (k, alpha, uNeg) :: acc
                    | NONE => acc
                end
        in
          List.rev (List.foldl checkIdeal [] candIdeals)
        end
    end

  (* ---- decodeModule ---- *)

  fun decodeModule (k : Nf.t, encoded : IntInf.int) : Ideal.modulus =
    let
      val n = Nf.degree k
      val (r1, _) = Nf.sign k
      val n2 = IntInf.fromInt (n * n)
      val falseArch = Vector.tabulate (r1, fn _ => false)
      val ok = Ideal.fromInt (k, oneI)
    in
      if encoded = zeroI orelse encoded = oneI then (ok, falseArch)
      else if IntInf.< (encoded, zeroI) then
        let
          val maskInt = IntInf.~ encoded
          val mask = Vector.tabulate (r1, fn i => MathBits.bitTest (maskInt, i))
        in
          (ok, mask)
        end
      else if IntInf.>= (encoded, IntInf.* (twoI, n2)) then
        let
          val (p, rem) = IntInf.quotRem (encoded, n2)
          val nInf = IntInf.fromInt n
          val f = IntInf.toInt (IntInf.quot (rem, nInf)) + 1
          val idx = IntInf.toInt (IntInf.rem (rem, nInf))
        in
          if Prime.isPrime p andalso f >= 1 andalso f <= n then
            let
              val prs = Ideal.primeDec (k, p, NONE)
              val fPrs = List.filter (fn pr => #f pr = f) prs
            in
              if idx < List.length fPrs then
                (Ideal.fromPrime (k, List.nth (fPrs, idx)), falseArch)
              else
                (Ideal.fromInt (k, encoded), falseArch)
            end
          else
            (Ideal.fromInt (k, encoded), falseArch)
        end
      else
        (Ideal.fromInt (k, encoded), falseArch)
    end

  (* ---- Jaulent l-adic logarithmic class group: logEf, logDegree, logClassGroup ---- *)

  fun logLSeriesMod (a : IntInf.int, l : IntInf.int, mPow : IntInf.int, maxTerms : int) : IntInf.int =
    (* Compute log_l(a) mod mPow for a = 1 (mod q_l), where mPow = l^M *)
    let
      val t = IntInf.mod (IntInf.- (a, oneI), mPow)
      fun loop (j : int, tPow : IntInf.int, acc : IntInf.int) : IntInf.int =
        if j > maxTerms orelse tPow = zeroI then acc
        else
          let
            val (vJ, jRed) =
              case MathBits.valuation (IntInf.fromInt j, l) of
                SOME (v, u) => (v, u)
              | NONE => (0, IntInf.fromInt j)
            val lVJ = powInf (l, vJ)
            val jInv = invMod (jRed, mPow)
            val termRaw = IntInf.quot (tPow, lVJ)
            val term = IntInf.mod (IntInf.* (termRaw, jInv), mPow)
            val acc' =
              if j mod 2 = 1 then IntInf.mod (IntInf.+ (acc, term), mPow)
              else IntInf.mod (IntInf.- (acc, term), mPow)
            val tPowNext = IntInf.mod (IntInf.* (tPow, t), mPow)
          in
            loop (j + 1, tPowNext, acc')
          end
    in
      loop (1, t, zeroI)
    end

  (* Compute v_l(log_l(a)) for a in Z_l^* (not divisible by l) up to precision l^precPow *)
  fun logValMod (a : IntInf.int, l : IntInf.int, precPow : IntInf.int, maxTerms : int) : int =
    let
      val expW = if l = twoI then twoI else IntInf.- (l, oneI)
      val w = modPowInf (a, expW, precPow)
    in
      if w = oneI then maxTerms
      else
        let
          val lv = logLSeriesMod (w, l, precPow, maxTerms)
        in
          case MathBits.valuation (lv, l) of
            NONE => maxTerms
          | SOME (v, _) => if l = twoI then v - 1 else v
        end
    end

  (* Compute log_l(a) / log_l(1 + q_l) mod l^M *)
  fun normalizedLogMod (a : IntInf.int, l : IntInf.int, mPow : IntInf.int, precPow : IntInf.int,
                        baseLogDivQ : IntInf.int, qL : IntInf.int, maxTerms : int) : IntInf.int =
    let
      val expW = if l = twoI then twoI else IntInf.- (l, oneI)
      val w = modPowInf (a, expW, precPow)
      val rawLog = logLSeriesMod (w, l, precPow, maxTerms)
      val scaled =
        if l = twoI then IntInf.mod (IntInf.quot (rawLog, IntInf.fromInt 8), mPow)
        else IntInf.mod (IntInf.* (IntInf.quot (rawLog, qL), invMod (expW, mPow)), mPow)
      val invBase = invMod (baseLogDivQ, mPow)
    in
      IntInf.mod (IntInf.* (scaled, invBase), mPow)
    end

  fun logEf (k : Nf.t, pr : Nf.prime_ideal, l : IntInf.int) : int * int =
    let
      val () =
        if IntInf.< (l, twoI) orelse not (Prime.isPrime l) then
          MathError.raiseError (MathError.NotPrime, "Bnf.logEf", "l must be prime")
        else ()
      val p = #p pr
      val e = #e pr
      val f = #f pr
    in
      if p <> l then (e, f)
      else
        let
          val nLoc = e * f
          val vN =
            case MathBits.valuation (IntInf.fromInt nLoc, l) of
              SOME (v, _) => v
            | NONE => 0
        in
          if vN = 0 then (nLoc, 1)
          else
            let
              val mPrec = vN + 8
              val lM = powInf (l, mPrec)
              val prs = Ideal.primeDec (k, l, NONE)
              val n = Nf.degree k
              val basisElts = List.tabulate (n, fn j =>
                Nf.fromCoords (Vector.tabulate (n, fn i => if i = j then Rational.one else Rational.zero)))
              val otherCongs = List.mapPartial (fn pr2 =>
                if pr2 = pr then NONE
                else SOME (pr2, #e pr2 * mPrec, Nf.one k)) prs
              val eMod = e * mPrec
              val baseV = if l = twoI then 2 else 1
              val baseG = if l = twoI then IntInf.fromInt 5 else IntInf.+ (oneI, l)
              val qL = if l = twoI then fourI else l
              val _ = baseG
              val _ = qL
              fun checkElt (uLocal : Nf.elt, curMin : int) : int =
                let
                  val gElt =
                    if List.null otherCongs then uLocal
                    else Ideal.chinese (k, (pr, eMod, uLocal) :: otherCongs, NONE)
                  val nm = Rational.num (Nf.eltNorm (k, gElt))
                  val uPart =
                    case MathBits.valuation (nm, l) of
                      SOME (_, u) => u
                    | NONE => oneI
                  val v = logValMod (uPart, l, lM, mPrec + 4)
                in
                  Int.min (curMin, v)
                end
              val candList =
                let
                  val lElt = fromIntElt (k, l)
                  val piOpt =
                    let
                      val pi =
                        let
                          val twoGen = #2 (Ideal.twoElt (k, Ideal.fromPrime (k, pr)))
                        in
                          if Nf.eltVal (k, twoGen, pr) = SOME 1 then twoGen
                          else fromIntElt (k, l)
                        end
                    in
                      pi
                    end
                  val oneElt = Nf.one k
                  val lUnits = List.map (fn w => Nf.eltAdd (k, oneElt, Nf.eltMul (k, lElt, w))) basisElts
                  val piUnits =
                    if e > 1 then
                      List.map (fn w => Nf.eltAdd (k, oneElt, Nf.eltMul (k, piOpt, w))) basisElts
                    else []
                  val powUnits =
                    if e >= 2 then
                      [Nf.eltAdd (k, oneElt, Nf.eltPow (k, piOpt, IntInf.fromInt 2))]
                    else []
                in
                  (if List.length prs = 1 then basisElts else []) @ lUnits @ piUnits @ powUnits
                end
              val mMin = List.foldl (fn (u, acc) =>
                case Nf.eltVal (k, u, pr) of
                  SOME 0 => checkElt (u, acc)
                | _ => acc) (baseV + vN) candList
              val kPow = Int.max (0, Int.min (vN, mMin - baseV))
              val fTilde = IntInf.toInt (powInf (l, kPow))
              val eTilde = nLoc div fTilde
            in
              (eTilde, fTilde)
            end
        end
    end

  fun logDegree (k : Nf.t, pr : Nf.prime_ideal, l : IntInf.int) : int =
    let
      val () =
        if IntInf.< (l, twoI) orelse not (Prime.isPrime l) then
          MathError.raiseError (MathError.NotPrime, "Bnf.logDegree", "l must be prime")
        else ()
      val p = #p pr
      val f = #f pr
    in
      if p <> l then
        IntInf.toInt (powInf (p, f))
      else
        let
          val (_, fTilde) = logEf (k, pr, l)
          val base = if l = twoI then IntInf.fromInt 5 else IntInf.+ (oneI, l)
        in
          IntInf.toInt (powInf (base, fTilde))
        end
    end

  fun logClassGroup (b : t, l : IntInf.int) : AbelianGroup.t =
    let
      val () =
        if IntInf.< (l, twoI) orelse not (Prime.isPrime l) then
          MathError.raiseError (MathError.NotPrime, "Bnf.logClassGroup", "l must be prime")
        else ()
      val k = #nf b
      val n = Nf.degree k
    in
      if n = 1 then AbelianGroup.fromInvariants (0, [])
      else
        let
          val prsL = Ideal.primeDec (k, l, NONE)
          val gCount = List.length prsL
          val fTildes = Vector.fromList (List.map (fn pr => #2 (logEf (k, pr, l))) prsL)
          val su = sUnits (b, prsL)
          val sElts = #fu b @ #sGens su
          val {group = clGrp, gens = clGens} = classGroup b
          val cyc = AbelianGroup.invariants clGrp
          fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
            if a = zeroI orelse b = zeroI then zeroI
            else IntInf.* (IntInf.quot (a, FactorInt.gcd (a, b)), b)
          val mPrime = List.foldl (fn (di, acc) =>
            let
              val qPart =
                case MathBits.valuation (di, l) of
                  SOME (_, q) => q
                | NONE => di
            in
              lcmInf (acc, qPart)
            end) oneI cyc
          val indexedSylow = List.mapPartial (fn (jIdx, (di, gi)) =>
            case MathBits.valuation (di, l) of
              SOME (v, qPow) =>
                if v = 0 then NONE
                else
                  let
                    val lPow = powInf (l, v)
                    val jIdl = if qPow = oneI then gi else Ideal.pow (k, gi, qPow)
                    val lIdl = Ideal.fromInt (k, l)
                    (* Make jIdl coprime to l *)
                    val cop = Ideal.coprime (k, jIdl, lIdl)
                    val jCop = Ideal.mul (k, Ideal.hnf (k, [cop]), jIdl)
                    val jOrderPow = Ideal.pow (k, jCop, lPow)
                    val beta = Option.valOf (#generator (isPrincipal (b, jOrderPow)))
                  in
                    SOME (jIdx, lPow, qPow, jCop, beta)
                  end
            | NONE => NONE) (List.tabulate (List.length cyc, fn i => (i, (List.nth (cyc, i), List.nth (clGens, i)))))
          val lSylowPairs = List.map (fn (_, lPow, _, jCop, beta) => (lPow, jCop, beta)) indexedSylow
          val tCount = List.length lSylowPairs
          (* Principal-divisor relations expressing each pr_i | l in Cl(K)[l^oo]:
             pr_i^mPrime * prod_r J_r^{c'_{i,r}} = (gamma_i) *)
          val prRelData = List.map (fn pr =>
            let
              val prIdl = Ideal.fromPrime (k, pr)
              val prPowM = if mPrime = oneI then prIdl else Ideal.pow (k, prIdl, mPrime)
              val {classCoords = coords, generator = genOpt} = isPrincipal (b, prPowM)
            in
              if tCount = 0 then
                (Option.valOf genOpt, Vector.fromList [])
              else
                let
                  val cPrimes = List.map (fn (jIdx, lPow, qPow, _, _) =>
                    let
                      val ej = List.nth (coords, jIdx)
                      val cr = IntInf.mod (IntInf.* (ej, invMod (qPow, lPow)), lPow)
                    in
                      IntInf.mod (IntInf.- (lPow, cr), lPow)
                    end) indexedSylow
                  val combIdl = ListPair.foldl (fn ((_, _, _, jCop, _), cp, acc) =>
                    if cp = zeroI then acc
                    else Ideal.mul (k, acc, Ideal.pow (k, jCop, cp))) prPowM (indexedSylow, cPrimes)
                  val gamma = Option.valOf (#generator (isPrincipal (b, combIdl)))
                in
                  (gamma, Vector.fromList cPrimes)
                end
            end) prsL
          val totalDim = gCount + tCount
        in
          if totalDim <= 1 then AbelianGroup.fromInvariants (0, [])
          else
            let
              val maxKF = Vector.foldl (fn (ft, acc) =>
                case MathBits.valuation (IntInf.fromInt ft, l) of
                  SOME (v, _) => Int.max (acc, v)
                | NONE => acc) 0 fTildes
              fun tryPrec (mPrec : int) : AbelianGroup.t =
                let
                  val mPow = powInf (l, mPrec)
                  val mPowExt = powInf (l, mPrec + maxKF)
                  val vM = case MathBits.valuation (IntInf.fromInt (mPrec + maxKF), l) of SOME (v, _) => v | NONE => 0
                  val extraPrec = vM + 6
                  val precPow = powInf (l, mPrec + maxKF + extraPrec)
                  val qL = if l = twoI then fourI else l
                  val baseG = if l = twoI then IntInf.fromInt 5 else IntInf.+ (oneI, l)
                  val maxTerms = mPrec + maxKF + extraPrec + 6
                  val baseLogDivQ =
                    let
                      val expW = if l = twoI then twoI else IntInf.- (l, oneI)
                      val wBase = modPowInf (baseG, expW, precPow)
                      val rawL = logLSeriesMod (wBase, l, precPow, maxTerms)
                    in
                      if l = twoI then IntInf.mod (IntInf.quot (rawL, IntInf.fromInt 8), mPowExt)
                      else IntInf.mod (IntInf.* (IntInf.quot (rawL, qL), invMod (expW, mPowExt)), mPowExt)
                    end
                  (* Compute local norm unit part of x at each pr_i | l modulo mPow *)
                  fun localNormLog (x : Nf.elt, prIdx : int) : IntInf.int =
                    let
                      val pr = List.nth (prsL, prIdx)
                      val fTilde = IntInf.fromInt (Vector.sub (fTildes, prIdx))
                      val zElt =
                        if gCount = 1 then x
                        else
                          let
                            val minV = List.foldl (fn (pr2, acc) =>
                              case Nf.eltVal (k, x, pr2) of
                                SOME v => if v < acc then v else acc
                              | NONE => acc) 0 prsL
                            val xInt =
                              if minV >= 0 then x
                              else Nf.eltMul (k, x, fromIntElt (k, powInf (l, (~minV) + 1)))
                            val congs = List.map (fn pr2 =>
                              let val expReq = #e pr2 * (mPrec + maxKF + extraPrec + 3) in
                                if pr2 = pr then
                                  let val vx = case Nf.eltVal (k, xInt, pr2) of SOME v => v | NONE => 0 in
                                    (pr2, expReq + vx, xInt)
                                  end
                                else (pr2, expReq, Nf.one k)
                              end) prsL
                          in
                            Ideal.chinese (k, congs, NONE)
                          end
                      val nm = Rational.num (Nf.eltNorm (k, zElt))
                      val uPart =
                        case MathBits.valuation (nm, l) of
                          SOME (_, u) => u
                        | NONE => oneI
                      val nLog = normalizedLogMod (uPart, l, mPowExt, precPow, baseLogDivQ, qL, maxTerms)
                    in
                      IntInf.mod (IntInf.quot (IntInf.~ nLog, fTilde), mPow)
                    end
                  (* Compute logarithmic degree of prime-to-l ideal J_r *)
                  fun idealLogDeg (idl : Ideal.t) : IntInf.int =
                    let
                      val nIdl = Rational.num (Ideal.norm (k, idl))
                    in
                      normalizedLogMod (nIdl, l, mPow, precPow, baseLogDivQ, qL, maxTerms)
                    end
                  val degVec = Vector.tabulate (totalDim, fn idx =>
                    if idx < gCount then IntInf.fromInt (Vector.sub (fTildes, idx))
                    else idealLogDeg (#2 (List.nth (lSylowPairs, idx - gCount))))
                  (* Find pivot coordinate k with minimal l-adic valuation in degVec;
                     projection omitting k is an isomorphism D^0_l -> Z_l^(totalDim - 1) *)
                  val pivotK =
                    let
                      fun valOfD d =
                        if d = zeroI then mPrec + 1
                        else case MathBits.valuation (d, l) of SOME (v, _) => v | NONE => 0
                      fun findMin (i, bestI, bestV) =
                        if i >= totalDim then bestI
                        else
                          let val vi = valOfD (Vector.sub (degVec, i)) in
                            if vi < bestV then findMin (i + 1, i, vi)
                            else findMin (i + 1, bestI, bestV)
                          end
                    in
                      findMin (1, 0, valOfD (Vector.sub (degVec, 0)))
                    end
                  (* Build relation columns in Z^totalDim:
                     (1) S_l-units sElts,
                     (2) l-Sylow ideal relations (beta_r) = J_r^{l^v},
                     (3) pr_i | l relations (gamma_i) = pr_i^mPrime * prod_r J_r^{c'_{i,r}} *)
                  val sCols = List.map (fn sElt =>
                    Vector.tabulate (totalDim, fn idx =>
                      if idx < gCount then localNormLog (sElt, idx)
                      else zeroI)) sElts
                  val clCols = List.tabulate (tCount, fn rIdx =>
                    let val (lPow, _, beta) = List.nth (lSylowPairs, rIdx) in
                      Vector.tabulate (totalDim, fn idx =>
                        if idx < gCount then localNormLog (beta, idx)
                        else if idx = gCount + rIdx then lPow
                        else zeroI)
                    end)
                  val gammaCols = List.map (fn (gamma, cPrimesVec) =>
                    Vector.tabulate (totalDim, fn idx =>
                      if idx < gCount then localNormLog (gamma, idx)
                      else Vector.sub (cPrimesVec, idx - gCount))) prRelData
                  val allRelCols = sCols @ clCols @ gammaCols
                  val d0Dim = totalDim - 1
                  val projCols = List.map (fn col =>
                    Vector.tabulate (d0Dim, fn i =>
                      let val srcIdx = if i < pivotK then i else i + 1 in
                        IntInf.mod (Vector.sub (col, srcIdx), mPow)
                      end)) allRelCols
                  val relInD0 =
                    if List.null projCols then IntMat.scale (mPow, IntMat.identity d0Dim)
                    else IntMat.hnfModId (IntMat.fromRows (Vector.fromList projCols), mPow)
                  val snfD = IntMat.snf relInD0
                  val thresh = powInf (l, mPrec - 2)
                  val cycOut =
                    let
                      fun collect (i, acc) =
                        if i >= Vector.length snfD then List.rev acc
                        else
                          let val di = Vector.sub (snfD, i) in
                            if IntInf.> (di, oneI) andalso IntInf.< (di, thresh) then
                              collect (i + 1, di :: acc)
                            else collect (i + 1, acc)
                          end
                    in
                      collect (0, [])
                    end
                  val hasTruncated = Vector.exists (fn di => IntInf.>= (di, thresh)) snfD
                in
                  if hasTruncated andalso mPrec < 36 then tryPrec (mPrec + 12)
                  else AbelianGroup.fromInvariants (0, cycOut)
                end
            in
              tryPrec 14
            end
        end
    end

  (* ---- Dedekind zeta Dirichlet coefficients: dirZetaK ---- *)

  fun dirZetaK (k : Nf.t, maxN : int) : IntInf.int vector =
    if maxN < 0 then
      MathError.raiseError (MathError.Domain, "Bnf.dirZetaK", "maxN must be >= 0")
    else if maxN > 5000000 then
      MathError.raiseError (MathError.Budget, "Bnf.dirZetaK", "maxN exceeds enumeration budget")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val n = Nf.degree k
      in
        if n = 1 then Vector.tabulate (maxN, fn _ => oneI)
        else
          let
            val pol = Nf.pol k
            val discPol = IntPoly.disc pol
            val dK = Nf.fieldDisc k
            val arr = Array.array (maxN + 1, zeroI)
            val () = Array.update (arr, 1, oneI)
            val primes = Prime.primesInRange (twoI, IntInf.fromInt maxN)
            val maxNInf = IntInf.fromInt maxN
            fun processPrime (p : IntInf.int) : unit =
              let
                val pInt = IntInf.toInt p
                val maxE = #1 (MathBits.logInt (maxNInf, p))
                val fs =
                  if maxE >= 2 orelse IntInf.rem (discPol, p) = zeroI orelse IntInf.rem (dK, p) = zeroI then
                    List.map #f (Ideal.primeDec (k, p, NONE))
                  else
                    distinctDegModP (pol, p)
                (* Build truncated local Euler factor prod_{f in fs} 1 / (1 - T^f) mod T^{maxE + 1} *)
                val localCoeffs = Array.array (maxE + 1, zeroI)
                val () = Array.update (localCoeffs, 0, oneI)
                val () = List.app (fn f =>
                  if f > maxE then ()
                  else
                    let
                      fun upd j =
                        if j > maxE then ()
                        else (Array.update (localCoeffs, j,
                                IntInf.+ (Array.sub (localCoeffs, j), Array.sub (localCoeffs, j - f)));
                              upd (j + 1))
                    in
                      upd f
                    end) fs
                (* Multiply into Dirichlet array arr[1..maxN] *)
                val pPows =
                  let
                    fun build (e, cur, acc) =
                      if e > maxE then Vector.fromList (List.rev acc)
                      else
                        let val c = Array.sub (localCoeffs, e) in
                          build (e + 1, IntInf.* (cur, p), (IntInf.toInt cur, c) :: acc)
                        end
                  in
                    build (1, p, [])
                  end
                fun loopM m =
                  if m < 1 then ()
                  else
                    let val am = Array.sub (arr, m) in
                      if am <> zeroI then
                        Vector.app (fn (pe, ce) =>
                          if ce <> zeroI andalso m <= maxN div pe then
                            Array.update (arr, m * pe, IntInf.+ (Array.sub (arr, m * pe), IntInf.* (am, ce)))
                          else ()) pPows
                      else ();
                      loopM (m - 1)
                    end
              in
                loopM (maxN div pInt)
              end
            val () = Vector.app processPrime primes
          in
            Vector.tabulate (maxN, fn i => Array.sub (arr, i + 1))
          end
      end
end
