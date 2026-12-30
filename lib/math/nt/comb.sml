(* Exact combinatorics: factorials, binomials, Fibonacci, Stirling numbers,
   harmonic numbers, Bernoulli and Euler numbers, and integer partitions. *)

structure Comb :> COMB =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  type part_opts = {
    maxPart : int option,
    minPart : int option,
    maxLen : int option,
    minLen : int option
  }

  val unconstrainedPart : part_opts = {
    maxPart = NONE,
    minPart = NONE,
    maxLen = NONE,
    minLen = NONE
  }

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun prodRange (lo : int, hi : int) : IntInf.int =
    if lo > hi then oneI
    else if hi - lo <= 16 then
      let
        fun loop (i, acc) =
          if i > hi then acc else loop (i + 1, IntInf.* (acc, IntInf.fromInt i))
      in
        loop (lo, oneI)
      end
    else
      let
        val mid = lo + (hi - lo) div 2
      in
        IntInf.* (prodRange (lo, mid), prodRange (mid + 1, hi))
      end

  fun factorial (n : int) : IntInf.int =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Comb.factorial", "n must be >= 0")
    else prodRange (1, n)

  fun prodInfRange (start : IntInf.int, len : int) : IntInf.int =
    if len <= 0 then oneI
    else if len <= 16 then
      let
        fun loop (i, cur, acc) =
          if i >= len then acc
          else loop (i + 1, IntInf.+ (cur, oneI), IntInf.* (acc, cur))
      in
        loop (0, start, oneI)
      end
    else
      let
        val mid = len div 2
      in
        IntInf.* (prodInfRange (start, mid), prodInfRange (IntInf.+ (start, IntInf.fromInt mid), len - mid))
      end

  fun binomial (n : IntInf.int, k : int) : IntInf.int =
    if k < 0 then zeroI
    else if k = 0 then oneI
    else if IntInf.< (n, zeroI) then
      let
        val posN = IntInf.+ (IntInf.~ n, IntInf.fromInt (k - 1))
        val res = binomial (posN, k)
      in
        if k mod 2 = 1 then IntInf.~ res else res
      end
    else
      let
        val kI = IntInf.fromInt k
      in
        if IntInf.> (kI, n) then zeroI
        else
          let
            val kEff =
              if IntInf.> (kI, IntInf.quot (n, twoI)) then IntInf.toInt (IntInf.- (n, kI))
              else k
          in
            if kEff = 0 then oneI
            else if kEff <= 32 then
              let
                fun loop (i, acc) =
                  if i >= kEff then acc
                  else
                    let
                      val num = IntInf.* (acc, IntInf.- (n, IntInf.fromInt i))
                    in
                      loop (i + 1, IntInf.quot (num, IntInf.fromInt (i + 1)))
                    end
              in
                loop (0, oneI)
              end
            else
              let
                val num = prodInfRange (IntInf.+ (IntInf.- (n, IntInf.fromInt kEff), oneI), kEff)
                val den = factorial kEff
              in
                IntInf.quot (num, den)
              end
          end
      end

  fun binomialRow (n : int) : IntInf.int vector =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Comb.binomialRow", "n must be >= 0")
    else
      let
        val arr = Array.array (n + 1, oneI)
        val half = n div 2
        fun fill (k, cur) =
          if k > half then ()
          else
            let
              val next = IntInf.quot (IntInf.* (cur, IntInf.fromInt (n - k + 1)), IntInf.fromInt k)
            in
              Array.update (arr, k, next);
              Array.update (arr, n - k, next);
              fill (k + 1, next)
            end
      in
        fill (1, oneI);
        Array.vector arr
      end

  fun fibonacci (n : int) : IntInf.int =
    if n = 0 then zeroI
    else
      let
        val nI = IntInf.fromInt n
        val neg = IntInf.< (nI, zeroI)
        val m = if neg then IntInf.~ nI else nI
        fun fibPair (k : IntInf.int) : IntInf.int * IntInf.int =
          if k = zeroI then (zeroI, oneI)
          else
            let
              val (a, b) = fibPair (IntInf.~>> (k, 0w1))
              val c = IntInf.* (a, IntInf.- (IntInf.* (twoI, b), a))
              val d = IntInf.+ (IntInf.* (a, a), IntInf.* (b, b))
            in
              if IntInf.andb (k, oneI) = zeroI then (c, d)
              else (d, IntInf.+ (c, d))
            end
        val f = #1 (fibPair m)
      in
        if neg andalso IntInf.andb (m, oneI) = zeroI then IntInf.~ f else f
      end

  local
    fun polyMulTrunc (a : IntInf.int vector, b : IntInf.int vector, maxDeg : int) : IntInf.int vector =
      let
        val la = Vector.length a
        val lb = Vector.length b
        val outLen = Int.min (maxDeg + 1, la + lb - 1)
        val res = Array.array (outLen, zeroI)
        fun loopI i =
          if i >= Int.min (la, outLen) then ()
          else
            let
              val ai = Vector.sub (a, i)
              val jLim = Int.min (lb, outLen - i)
              fun loopJ j =
                if j >= jLim then ()
                else
                  (Array.update
                     (res, i + j,
                      IntInf.+ (Array.sub (res, i + j), IntInf.* (ai, Vector.sub (b, j))));
                   loopJ (j + 1))
            in
              if ai <> zeroI then loopJ 0 else ();
              loopI (i + 1)
            end
      in
        loopI 0;
        Array.vector res
      end

    (* Falling factorial product prod_{i=lo}^{hi} (x - i) truncated to degree maxDeg *)
    fun fallingProd (lo : int, hi : int, maxDeg : int) : IntInf.int vector =
      if lo > hi then Vector.fromList [oneI]
      else if lo = hi then Vector.fromList [IntInf.fromInt (~lo), oneI]
      else
        let
          val mid = lo + (hi - lo) div 2
          val pL = fallingProd (lo, mid, maxDeg)
          val pR = fallingProd (mid + 1, hi, maxDeg)
        in
          polyMulTrunc (pL, pR, maxDeg)
        end
  in
    fun stirling1 (n : int, k : int) : IntInf.int =
      if n < 0 then
        MathError.raiseError (MathError.Domain, "Comb.stirling1", "n must be >= 0")
      else if k < 0 orelse k > n then zeroI
      else if n = 0 then oneI
      else if k = 0 then zeroI
      else if k = n then oneI
      else
        let
          val poly = fallingProd (0, n - 1, k)
        in
          if k < Vector.length poly then Vector.sub (poly, k) else zeroI
        end
  end

  fun stirling2 (n : int, k : int) : IntInf.int =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Comb.stirling2", "n must be >= 0")
    else if k < 0 orelse k > n then zeroI
    else if n = 0 then oneI
    else if k = 0 then zeroI
    else if k = 1 orelse k = n then oneI
    else
      let
        (* S(n, k) = (1/k!) * sum_{j=0}^k (-1)^(k-j) C(k, j) j^n *)
        fun loop (j, ckj, acc) =
          if j > k then acc
          else
            let
              val jn = powInf (IntInf.fromInt j, n)
              val term = IntInf.* (ckj, jn)
              val acc' = if (k - j) mod 2 = 1 then IntInf.- (acc, term) else IntInf.+ (acc, term)
              val ckj' =
                if j = k then zeroI
                else IntInf.quot (IntInf.* (ckj, IntInf.fromInt (k - j)), IntInf.fromInt (j + 1))
            in
              loop (j + 1, ckj', acc')
            end
        val sum = loop (1, IntInf.fromInt k, zeroI)
      in
        IntInf.quot (sum, factorial k)
      end

  fun harmonic (n : int, r : int) : Rational.t =
    if n < 0 orelse r < 1 then
      MathError.raiseError (MathError.Domain, "Comb.harmonic", "expected n >= 0 and r >= 1")
    else if n = 0 then Rational.zero
    else
      let
        fun bs (a : int, b : int) : IntInf.int * IntInf.int =
          if b - a = 1 then (oneI, powInf (IntInf.fromInt a, r))
          else
            let
              val m = a + (b - a) div 2
              val (nL, dL) = bs (a, m)
              val (nR, dR) = bs (m, b)
            in
              (IntInf.+ (IntInf.* (nL, dR), IntInf.* (nR, dL)), IntInf.* (dL, dR))
            end
        val (num, den) = bs (1, n + 1)
      in
        Rational.make (num, den)
      end

  (* ---- Bernoulli and Euler numbers ---- *)

  fun bernFrac (n : int) : Rational.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Comb.bernFrac", "n must be >= 0")
    else
      SpecialBall.bernoulliRat n
      handle Domain => MathError.raiseError (MathError.Domain, "Comb.bernFrac", "n must be >= 0")
           | MathError.Error {kind = MathError.Budget, msg, ...} =>
               MathError.raiseError (MathError.Budget, "Comb.bernFrac", msg)

  fun bernReal (prec : int) (n : int) : RealBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "Comb.bernReal", "prec must be >= 1")
    else if n < 0 then
      MathError.raiseError (MathError.Domain, "Comb.bernReal", "n must be >= 0")
    else
      SpecialBall.bernoulli prec n
      handle Domain => MathError.raiseError (MathError.Domain, "Comb.bernReal", "n must be >= 0")
           | MathError.Error {kind = MathError.Budget, msg, ...} =>
               MathError.raiseError (MathError.Budget, "Comb.bernReal", msg)

  fun bernVec (n : int) : Rational.t vector =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Comb.bernVec", "n must be >= 0")
    else
      Vector.tabulate (n + 1, fn k => bernFrac (2 * k))

  local
    fun eulerVecAbs (n : int) : IntInf.int vector =
      if n = 0 then Vector.fromList [oneI]
      else
        let
          val arr = Array.array (2 * n + 1, zeroI)
          val () = Array.update (arr, 0, oneI)
          val out = Array.array (n + 1, oneI)
          fun step k =
            if k > 2 * n then ()
            else if k mod 2 = 1 then
              let
                fun sweepLR (j, prev) =
                  if j > k then Array.update (arr, k, prev)
                  else
                    let
                      val old = Array.sub (arr, j - 1)
                    in
                      Array.update (arr, j - 1, prev);
                      sweepLR (j + 1, IntInf.+ (prev, old))
                    end
              in
                sweepLR (1, zeroI);
                step (k + 1)
              end
            else
              let
                val () = Array.update (arr, k, zeroI)
                fun sweepRL j =
                  if j < 0 then ()
                  else
                    (Array.update (arr, j, IntInf.+ (Array.sub (arr, j), Array.sub (arr, j + 1)));
                     sweepRL (j - 1))
              in
                sweepRL (k - 1);
                Array.update (out, k div 2, Array.sub (arr, 0));
                step (k + 1)
              end
        in
          step 1;
          Array.vector out
        end

    fun estEulerBits (n : int) : int =
      let
        val nR = Real.fromInt n
      in
        Real.ceil (nR * Math.ln (Real.max (2.0, nR) / 4.2) / Math.ln 2.0) + 16
      end

    fun eulerBallEvenAbs (wp : int, m : int, targetBits : int) : RealBall.t =
      let
        (* |E_{2m}| = 2^(2m+2) * (2m)! / pi^(2m+1) * sum_{k>=0} (-1)^k / (2k+1)^(2m+1) *)
        val n = 2 * m
        val exp2m1 = IntInf.fromInt (n + 1)
        val piVal = RealConst.pi wp
        val piPow = RealBall.powInt wp (piVal, exp2m1)
        val fac = RealBall.fromIntInf (factorial n)
        val scale2 = RealBall.mul2Exp (fac, IntInf.fromInt (n + 2))
        val prefactor = RealBall.divide wp (scale2, piPow)
        (* Number of terms K so 1 / (2K+3)^(2m+1) < 2^(-targetBits) *)
        val kFloat =
          let
            val denom = Real.fromInt (n + 1)
            val neededBase = Math.exp (Real.fromInt (Int.max (1, targetBits)) * Math.ln 2.0 / denom)
          in
            Int.max (2, Real.ceil (neededBase * 0.5))
          end
        fun sumSeries (k, acc) =
          if k > kFloat then acc
          else
            let
              val odd = IntInf.fromInt (2 * k + 1)
              val term = RealBall.inv wp (RealBall.powInt wp (RealBall.fromIntInf odd, exp2m1))
              val acc' =
                if k mod 2 = 0 then RealBall.add wp (acc, term)
                else RealBall.sub wp (acc, term)
            in
              sumSeries (k + 1, acc')
            end
        val ser = sumSeries (0, RealBall.zero)
        val tailDen = powInf (IntInf.fromInt (2 * kFloat + 3), n + 1)
        val tailMag = Mag.inv (Mag.fromIntInfLower tailDen)
        val serCertified = RealBall.addError (ser, tailMag)
      in
        RealBall.mul wp (prefactor, serCertified)
      end
  in
    fun eulerFrac (n : int) : IntInf.int =
      if n < 0 then
        MathError.raiseError (MathError.Domain, "Comb.eulerFrac", "n must be >= 0")
      else if n mod 2 = 1 then zeroI
      else
        let
          val m = n div 2
          val sign = if m mod 2 = 1 then ~1 else 1
        in
          if m <= 120 then
            let
              val v = eulerVecAbs m
              val absE = Vector.sub (v, m)
            in
              if sign < 0 then IntInf.~ absE else absE
            end
          else
            let
              val estBits = estEulerBits n
              fun tryPrec extra =
                let
                  val wp = Int.max (96, estBits + 64 + extra)
                  val b = eulerBallEvenAbs (wp, m, estBits + 16 + extra)
                in
                  case RealBall.roundInt b of
                    SOME absE => if sign < 0 then IntInf.~ absE else absE
                  | NONE => tryPrec (extra + 128)
                end
            in
              tryPrec 0
            end
        end

    fun eulerReal (prec : int) (n : int) : RealBall.t =
      if prec < 1 then
        MathError.raiseError (MathError.Precision, "Comb.eulerReal", "prec must be >= 1")
      else if n < 0 then
        MathError.raiseError (MathError.Domain, "Comb.eulerReal", "n must be >= 0")
      else if n mod 2 = 1 then RealBall.zero
      else
        let
          val m = n div 2
        in
          if m <= 120 orelse prec >= estEulerBits n then
            RealBall.fromIntInf (eulerFrac n)
          else
            let
              val b = eulerBallEvenAbs (Int.max (64, prec + 48), m, prec + 12)
            in
              if m mod 2 = 1 then RealBall.neg b else b
            end
        end

    fun eulerVec (n : int) : IntInf.int vector =
      if n < 0 then
        MathError.raiseError (MathError.Domain, "Comb.eulerVec", "n must be >= 0")
      else
        let
          val absVec = eulerVecAbs n
        in
          Vector.tabulate (n + 1, fn m =>
            let
              val v = Vector.sub (absVec, m)
            in
              if m mod 2 = 1 then IntInf.~ v else v
            end)
        end
  end

  (* ---- Integer partitions ---- *)

  local
    fun kloostermanAk (prec : int, k : int, n : int) : RealBall.t =
      if k = 1 then RealBall.one
      else if k = 2 then if n mod 2 = 0 then RealBall.one else RealBall.negOne
      else
        let
          val kI = IntInf.fromInt k
          val nI = IntInf.fromInt n
          val halfK = k div 2
          fun loop (h, acc) =
            if h > halfK then acc
            else
              let
                val hI = IntInf.fromInt h
              in
                if FactorInt.gcd (hI, kI) <> oneI then loop (h + 1, acc)
                else
                  let
                    val s = ArithFn.sumDedekind (hI, kI)
                    val angleRat = Rational.- (s, Rational.make (IntInf.* (twoI, IntInf.* (nI, hI)), kI))
                    val c = RealElem.cosPi prec (RealBall.fromRational prec angleRat)
                    val term = RealBall.mul2Exp (c, oneI)
                  in
                    loop (h + 1, RealBall.add prec (acc, term))
                  end
              end
        in
          loop (1, RealBall.zero)
        end

    fun rademacherErrorMag (n : int, capN : int) : Mag.t =
      let
        val p = 64
        val pi = RealConst.pi p
        val pi2 = RealBall.sqr p pi
        val c1 =
          RealBall.divide p
            (RealBall.mul p (RealBall.fromInt 44, pi2),
             RealBall.mul p (RealBall.fromInt 225, RealBall.sqrt p (RealBall.fromInt 3)))
        val term1 = RealBall.divide p (c1, RealBall.sqrt p (RealBall.fromInt capN))
        val c2 =
          RealBall.divide p
            (RealBall.mul p (pi, RealBall.sqrt p (RealBall.fromInt 2)),
             RealBall.fromInt 75)
        val ratio = RealBall.sqrt p (RealBall.fromRational p (Rational.make (IntInf.fromInt capN, IntInf.fromInt (n - 1))))
        val arg =
          RealBall.divide p
            (RealBall.mul p (pi, RealBall.sqrt p (RealBall.fromRational p (Rational.make (IntInf.* (twoI, IntInf.fromInt n), threeI)))),
             RealBall.fromInt capN)
        val term2 = RealBall.mul p (RealBall.mul p (c2, ratio), RealElem.sinh p arg)
        val total = RealBall.add p (term1, term2)
      in
        BigFloat.magUpper (RealBall.upper p total)
      end
  in
    fun numbPart (n : int) : IntInf.int =
      if n < 0 then zeroI
      else if n = 0 orelse n = 1 then oneI
      else
        let
          val m24 = IntInf.- (IntInf.* (IntInf.fromInt 24, IntInf.fromInt n), oneI)
          val nReal = Real.fromInt n
          val muApprox = 2.565099660323728 * Math.sqrt nReal
          val estBits = Real.ceil (muApprox / Math.ln 2.0) + 64
          val initN = Int.max (30, Real.ceil (1.15 * muApprox))
          fun compute (wp, capN) =
            let
              val pi = RealConst.pi wp
              val m24Ball = RealBall.fromIntInf m24
              val sqrtM24 = RealBall.sqrt wp m24Ball
              val mu = RealBall.divide wp (RealBall.mul wp (pi, sqrtM24), RealBall.fromInt 6)
              val denomBase = RealBall.mul wp (pi, RealBall.mul wp (m24Ball, sqrtM24))
              fun sumTerms (k, acc) =
                if k > capN then acc
                else
                  let
                    val pk = Int.max (64, Int.min (wp, (wp * 2) div k + 64))
                    val ak = kloostermanAk (pk, k, n)
                  in
                    if RealBall.isZero ak then sumTerms (k + 1, acc)
                    else
                      let
                        val u = RealBall.divide pk (mu, RealBall.fromInt k)
                        val expU = RealElem.exp pk u
                        val expNegU = RealBall.inv pk expU
                        val uM1 = RealBall.sub pk (u, RealBall.one)
                        val uP1 = RealBall.add pk (u, RealBall.one)
                        val core =
                          RealBall.add pk
                            (RealBall.mul pk (uM1, expU),
                             RealBall.mul pk (uP1, expNegU))
                        val pre =
                          RealBall.divide pk
                            (RealBall.mul pk (RealBall.fromInt 12, RealBall.sqrt pk (RealBall.fromInt (3 * k))),
                             denomBase)
                        val term = RealBall.mul pk (ak, RealBall.mul pk (pre, core))
                      in
                        sumTerms (k + 1, RealBall.add wp (acc, term))
                      end
                  end
              val rawSum = sumTerms (1, RealBall.zero)
              val err = rademacherErrorMag (n, capN)
              val certified = RealBall.addError (rawSum, err)
            in
              case RealBall.roundInt certified of
                SOME ans => ans
              | NONE => compute (wp + 128, capN + 25)
            end
        in
          compute (Int.max (96, estBits), initN)
        end
  end

  fun partitions (opts : part_opts) (n : int) : int vector list =
    if n < 0 then []
    else
      let
        val minP =
          case #minPart opts of
            NONE => 1
          | SOME m =>
              if m < 1 then
                MathError.raiseError (MathError.Domain, "Comb.partitions", "minPart must be >= 1")
              else m
        val maxP =
          case #maxPart opts of
            NONE => n
          | SOME m =>
              if m < 0 then
                MathError.raiseError (MathError.Domain, "Comb.partitions", "maxPart must be >= 0")
              else Int.min (n, m)
        val minL =
          case #minLen opts of
            NONE => 0
          | SOME l =>
              if l < 0 then
                MathError.raiseError (MathError.Domain, "Comb.partitions", "minLen must be >= 0")
              else l
        val maxL =
          case #maxLen opts of
            NONE => n
          | SOME l =>
              if l < 0 then
                MathError.raiseError (MathError.Domain, "Comb.partitions", "maxLen must be >= 0")
              else l
        val cap = #maxIters MathBudget.default
        val count = ref 0
        fun emit (vec, acc) =
          (count := !count + 1;
           if !count > cap then
             MathError.raiseError
               (MathError.Budget, "Comb.partitions",
                "partition count exceeded budget (" ^ Int.toString cap ^ ")")
           else vec :: acc)
      in
        if n = 0 then
          if minL <= 0 andalso 0 <= maxL then [Vector.fromList []] else []
        else if minP > maxP orelse maxL = 0 orelse minL > n then []
        else
          let
            fun dfs (rem, minNext, len, revParts, acc) =
              if rem = 0 then
                if len >= minL andalso len <= maxL then
                  emit (Vector.fromList (List.rev revParts), acc)
                else acc
              else if len >= maxL orelse rem < minNext then acc
              else if len + 1 + (rem - 1) div maxP > maxL orelse len + rem div minNext < minL then acc
              else
                let
                  val hi = Int.min (rem, maxP)
                  fun loop (p, a) =
                    if p > hi then a
                    else loop (p + 1, dfs (rem - p, p, len + 1, p :: revParts, a))
                in
                  loop (minNext, acc)
                end
          in
            List.rev (dfs (n, minP, 0, [], []))
          end
      end
end
