(* Rigorous real and complex special mathematical functions on RealBall.t and
   ComplexBall.t with proven truncation and asymptotic error bounds
   (docs/plans/lib/realinf.md, Section 7). *)

structure SpecialBall :> SPECIAL_BALL =
struct
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z4 : IntInf.int = IntInf.fromInt 4

  val maxBernoulliRatN : int = 100000
  val maxBernoulliN : int = 1000000
  val maxPolygammaN : int = 5000
  val maxSeriesTerms : int = 100000
  val maxShiftSteps : int = 50000

  val ln2Upper : real = 0.6931471805599454
  val ln2Lower : real = 0.6931471805599452
  val piUpper : real = 3.1415926535897936
  val halfPiUpper : real = 1.5707963267948968

  val twoBall : RealBall.t = RealBall.fromInt 2
  val halfBall : RealBall.t = RealBall.fromMidRad (BigFloat.from2Exp (IntInf.~ z1), Mag.zero)
  val twoCBall : ComplexBall.t = ComplexBall.fromInt 2
  val halfCBall : ComplexBall.t = ComplexBall.fromRealBall halfBall

  fun checkPrec (prec : int) : unit =
    ignore (BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero))

  fun guardBits (prec : int) : int =
    let
      val lg = IntInf.log2 (IntInf.fromInt (Int.max (2, prec)))
    in
      Int.max (40, Int.* (2, Int.+ (lg, 12)))
    end

  fun workPrec (prec : int, extra : int) : int =
    Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (guardBits prec, Int.max (0, extra))))

  fun realMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun realAbsLower (x : RealBall.t) : Mag.t =
    let
      val mx = RealBall.mid x
      val rx = RealBall.rad x
      val lo0 = Mag.subLower (BigFloat.magLower mx, rx)
    in
      if not (Mag.isZero lo0) then lo0
      else if not (RealBall.isNonzero x) orelse not (RealBall.isFinite x) then Mag.zero
      else
        let
          val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength mx, 64)))
        in
          BigFloat.magLower (RealBall.lower p (RealBall.abs x))
        end
    end

  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    let
      val rx = realMagUpper (ComplexBall.re z)
      val ry = realMagUpper (ComplexBall.im z)
    in
      Mag.sqrt (Mag.add (Mag.sqr rx, Mag.sqr ry))
    end

  fun complexAbsLower (z : ComplexBall.t) : Mag.t =
    let
      val lx = realAbsLower (ComplexBall.re z)
      val ly = realAbsLower (ComplexBall.im z)
    in
      Mag.sqrtLower (Mag.add (Mag.sqr lx, Mag.sqr ly))
    end

  fun magToUpperCeilInt (m : Mag.t) : int option =
    case Mag.toManExp m of
      NONE => if Mag.isZero m then SOME 0 else NONE
    | SOME {man = _, exp} =>
        if IntInf.compare (exp, IntInf.fromInt 28) = GREATER then NONE
        else if IntInf.compare (exp, z0) = LESS then SOME 1
        else SOME (IntInf.toInt (IntInf.+ (IntInf.pow (z2, IntInf.toInt exp), z1)))

  fun magApproxBits (m : Mag.t) : int =
    case Mag.toManExp m of
      NONE => if Mag.isZero m then 0 else 1000000
    | SOME {exp, ...} =>
        if IntInf.compare (exp, IntInf.fromInt 24) = GREATER then 1000000
        else if IntInf.compare (exp, IntInf.fromInt ~24) = LESS then 0
        else IntInf.toInt (IntInf.+ (IntInf.fromInt 1, IntInf.pow (z2, IntInf.toInt (IntInf.max (z0, exp)))))

  fun realApproxBits (x : RealBall.t) : int =
    let
      val m = realMagUpper x
    in
      if not (Mag.isFinite m) then 1000000
      else
        let
          val r = Mag.toReal m
        in
          if r >= 1000000.0 then 1000000
          else Real.ceil (r / ln2Lower)
        end
    end

  fun negCeilLog2Mag (m : Mag.t) : int =
    case Mag.toManExp m of
      NONE => if Mag.isZero m then 1000000 else 0
    | SOME {man, exp} =>
        let
          val top = if man = 536870912 then IntInf.- (exp, z1) else exp
          val negTop = IntInf.~ top
        in
          if IntInf.compare (negTop, IntInf.fromInt 1000000) = GREATER then 1000000
          else if IntInf.compare (negTop, z0) = LESS then 0
          else IntInf.toInt negTop
        end

  fun factIntInf (n : int) : IntInf.int =
    let
      fun prodRange (a, b) =
        if Int.> (a, b) then z1
        else if a = b then IntInf.fromInt a
        else
          let
            val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
          in
            IntInf.* (prodRange (a, m), prodRange (Int.+ (m, 1), b))
          end
    in
      prodRange (1, n)
    end

  fun subPreserving (wp : int, a : RealBall.t, b : RealBall.t) : RealBall.t =
    let
      val pSub = Int.min (BigFloat.maxPrecBits,
                   Int.max (wp, Int.+ (Int.max (BigFloat.bitLength (RealBall.mid a),
                                                BigFloat.bitLength (RealBall.mid b)), 64)))
    in
      RealBall.sub pSub (a, b)
    end

  fun subComplexPreserving (wp : int, a : ComplexBall.t, b : ComplexBall.t) : ComplexBall.t =
    ComplexBall.rect (subPreserving (wp, ComplexBall.re a, ComplexBall.re b),
                      subPreserving (wp, ComplexBall.im a, ComplexBall.im b))

  fun ballExactInt (x : RealBall.t) : IntInf.int option =
    if not (RealBall.isExact x) then NONE
    else
      case BigFloat.toManExp (RealBall.mid x) of
        NONE => SOME z0
      | SOME {exp, ...} =>
          if IntInf.compare (exp, z0) <> LESS then SOME (BigFloat.trunc (RealBall.mid x))
          else NONE

  fun ballContainsNonPosInt (x : RealBall.t) : bool =
    if not (RealBall.isFinite x) then true
    else if RealBall.isPositive x then false
    else
      let
        val mx = RealBall.mid x
        val p = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (BigFloat.bitLength mx, 64)))
        val lo = RealBall.lower p x
        val hi = RealBall.upper p x
      in
        if BigFloat.isInf lo orelse BigFloat.isInf hi then true
        else
          let
            val cLo = BigFloat.ceil lo
            val fHi = BigFloat.floor hi
          in
            IntInf.<= (cLo, fHi) andalso IntInf.<= (cLo, z0)
          end
      end

  fun ballContainsIntAbove0 (x : RealBall.t) : IntInf.int option =
    if not (RealBall.isFinite x) then NONE
    else ballExactInt x

  fun complexContainsNonPosInt (z : ComplexBall.t) : bool =
    RealBall.containsZero (ComplexBall.im z) andalso ballContainsNonPosInt (ComplexBall.re z)

  fun complexIntersectsNegReal (z : ComplexBall.t) : bool =
    RealBall.containsZero (ComplexBall.im z) andalso not (RealBall.isPositive (ComplexBall.re z))

  fun complexExactRealInt (z : ComplexBall.t) : IntInf.int option =
    if ComplexBall.isReal z then ballExactInt (ComplexBall.re z) else NONE

  fun realLower64 (x : RealBall.t) : BigFloat.t = RealBall.lower 64 x
  fun realUpper64 (x : RealBall.t) : BigFloat.t = RealBall.upper 64 x

  fun realLowerFull (x : RealBall.t) : BigFloat.t =
    let
      val p = Int.min (BigFloat.maxPrecBits, Int.max (96, Int.+ (BigFloat.bitLength (RealBall.mid x), 32)))
    in
      RealBall.lower p x
    end

  fun realUpperFull (x : RealBall.t) : BigFloat.t =
    let
      val p = Int.min (BigFloat.maxPrecBits, Int.max (96, Int.+ (BigFloat.bitLength (RealBall.mid x), 32)))
    in
      RealBall.upper p x
    end

  (* ---- Bernoulli numbers ---- *)

  val bernoulliEvenCache : Rational.t array ref = ref (Array.fromList [Rational.one])
  val maxTangentCacheM : int = 512

  fun ensureBernoulliCache (m : int) : unit =
    let
      val cur = Array.length (!bernoulliEvenCache) - 1
    in
      if Int.<= (m, cur) then ()
      else
        let
          val targetM = Int.min (maxTangentCacheM, Int.max (m, Int.* (2, Int.max (8, cur))))
          val tArr = Array.array (Int.+ (targetM, 1), z0)
          fun initFact k =
            if Int.> (k, targetM) then ()
            else
              (Array.update (tArr, k,
                 if k = 1 then z1
                 else IntInf.* (IntInf.fromInt (Int.- (k, 1)), Array.sub (tArr, Int.- (k, 1))));
               initFact (Int.+ (k, 1)))
          fun outer k =
            if Int.> (k, targetM) then ()
            else
              let
                fun inner j =
                  if Int.> (j, targetM) then ()
                  else
                    let
                      val v = IntInf.+ (IntInf.* (IntInf.fromInt (Int.- (j, k)), Array.sub (tArr, Int.- (j, 1))),
                                        IntInf.* (IntInf.fromInt (Int.+ (Int.- (j, k), 2)), Array.sub (tArr, j)))
                    in
                      Array.update (tArr, j, v);
                      inner (Int.+ (j, 1))
                    end
              in
                inner k;
                outer (Int.+ (k, 1))
              end
          val () = initFact 1
          val () = outer 2
          val outArr = Array.array (Int.+ (targetM, 1), Rational.one)
          fun fillRat (k, pow4) =
            if Int.> (k, targetM) then ()
            else
              let
                val num0 = IntInf.* (IntInf.fromInt (Int.* (2, k)), Array.sub (tArr, k))
                val num = if Int.rem (k, 2) = 1 then num0 else IntInf.~ num0
                val den = IntInf.* (pow4, IntInf.- (pow4, z1))
              in
                Array.update (outArr, k, Rational.make (num, den));
                fillRat (Int.+ (k, 1), IntInf.* (pow4, z4))
              end
        in
          fillRat (1, z4);
          bernoulliEvenCache := outArr
        end
    end

  fun isPrimeInt (n : int) : bool =
    if Int.< (n, 2) then false
    else if n = 2 then true
    else if Int.rem (n, 2) = 0 then false
    else
      let
        fun loop d =
          if Int.> (Int.* (d, d), n) then true
          else if Int.rem (n, d) = 0 then false
          else loop (Int.+ (d, 2))
      in
        loop 3
      end

  fun vonStaudtDen (n : int) : IntInf.int =
    let
      fun collectDivs (m, p, acc) =
        if Int.> (Int.* (p, p), m) then
          if Int.> (m, 1) then
            let
              val more = List.map (fn d => Int.* (d, m)) acc
            in
              acc @ more
            end
          else acc
        else if Int.rem (m, p) = 0 then
          let
            fun factorOut (x, pk, mults) =
              if Int.rem (x, p) = 0 then
                factorOut (Int.quot (x, p), Int.* (pk, p), (Int.* (pk, p)) :: mults)
              else (x, mults)
            val (mNext, pPows) = factorOut (m, 1, [])
            val newAcc =
              acc @ List.concat (List.map (fn pk => List.map (fn d => Int.* (d, pk)) acc) pPows)
          in
            collectDivs (mNext, Int.+ (p, 1), newAcc)
          end
        else collectDivs (m, Int.+ (p, 1), acc)
      val divs = collectDivs (n, 2, [1])
    in
      List.foldl (fn (d, prod) =>
        if isPrimeInt (Int.+ (d, 1)) then IntInf.* (prod, IntInf.fromInt (Int.+ (d, 1)))
        else prod) z1 divs
    end

  fun zetaEvenUpper (wp : int, n : int) : RealBall.t =
    let
      val targetExp = IntInf.fromInt (Int.~ (Int.+ (wp, 12)))
      fun loop (j, acc) =
        let
          val jBall = RealBall.fromInt j
          val term = RealBall.powInt wp (jBall, IntInf.fromInt (Int.~ n))
          val tail =
            if Int.>= (j, 2) then
              let
                val jm = Mag.fromInt j
                val jPow = Mag.pow (Mag.inv jm, n)
                val intBound = Mag.divide (Mag.mul (Mag.fromInt j, jPow), Mag.fromInt (Int.- (n, 1)))
              in
                Mag.add (jPow, intBound)
              end
            else Mag.posInf
        in
          if Int.>= (j, 2) andalso Mag.compare (tail, Mag.from2Exp targetExp) <> GREATER then
            RealBall.add wp (acc, RealBall.fromMidRad (BigFloat.zero, tail))
          else if Int.>= (j, 2000) then
            RealBall.add wp (acc, RealBall.fromMidRad (BigFloat.zero, tail))
          else
            loop (Int.+ (j, 1), RealBall.add wp (acc, term))
        end
    in
      if Int.>= (n, Int.+ (wp, 16)) then
        let
          val tail = Mag.mul2Exp (Mag.from2Exp (IntInf.fromInt (Int.~ n)), z1)
        in
          RealBall.fromMidRad (BigFloat.one, tail)
        end
      else
        loop (2, RealBall.one)
    end

  fun bernoulliBallEvenLarge (prec : int, n : int) : RealBall.t =
    let
      val k = Int.quot (n, 2)
      val wp = workPrec (prec, Int.+ (n, 32))
      val twoPi = RealConst.tau wp
      val twoPiInv = RealBall.inv wp twoPi
      (* 2 * n! / (2*pi)^n * zeta(n) computed via exp(lgamma(n+1) - n*ln(2*pi)) *)
      fun prodExp (a, b) =
        if Int.> (a, b) then RealBall.one
        else if a = b then RealBall.mul wp (RealBall.fromInt a, twoPiInv)
        else
          let
            val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
          in
            RealBall.mul wp (prodExp (a, m), prodExp (Int.+ (m, 1), b))
          end
      val ratio =
        if Int.<= (n, 4000) then prodExp (1, n)
        else
          let
            val nReal = RealBall.fromInt n
            val n1 = RealBall.fromInt (Int.+ (n, 1))
            val l2pi = RealElem.ln wp twoPi
            val stirling =
              RealBall.sub wp
                (RealBall.add wp (RealBall.mul wp (RealBall.sub wp (n1, halfBall), RealElem.ln wp n1),
                                  RealBall.mul2Exp (l2pi, IntInf.~ z1)),
                 n1)
            val nInv = RealBall.inv wp n1
            val b2Term = RealBall.mul wp (RealBall.fromRational wp (Rational.make (z1, IntInf.fromInt 12)), nInv)
            val err = Mag.divide (Mag.fromInt 1, Mag.mulLower (Mag.fromInt 360, Mag.pow (Mag.fromInt n, 3)))
            val lnf = RealBall.addError (RealBall.add wp (stirling, b2Term), err)
          in
            RealElem.exp wp (RealBall.sub wp (lnf, RealBall.mul wp (nReal, l2pi)))
          end
      val zVal = zetaEvenUpper (wp, n)
      val magVal = RealBall.mul2Exp (RealBall.mul prec (ratio, zVal), z1)
    in
      if Int.rem (k, 2) = 1 then magVal else RealBall.neg magVal
    end

  fun bernoulliRat (n : int) : Rational.t =
    if Int.< (n, 0) then raise Domain
    else if Int.> (n, maxBernoulliRatN) then
      raise BigFloat.BudgetError ("SpecialBall.bernoulliRat: index exceeds maximum: " ^ Int.toString n)
    else if n = 0 then Rational.one
    else if n = 1 then Rational.make (IntInf.fromInt ~1, z2)
    else if Int.rem (n, 2) = 1 then Rational.zero
    else
      let
        val k = Int.quot (n, 2)
      in
        if Int.<= (k, maxTangentCacheM) then
          (ensureBernoulliCache k; Array.sub (!bernoulliEvenCache, k))
        else
          let
            val den = vonStaudtDen n
            val denBits = IntInf.log2 den + 1
            (* Approximate log2(|B_n|) <= n * log2(n / (2*pi*e)) + log2(n) + 10 *)
            val nReal = Real.fromInt n
            val estBits = Real.ceil (nReal * Math.ln (nReal / 17.0) / ln2Lower) + denBits + 128
            val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, estBits))
            val bBall = bernoulliBallEvenLarge (wp, n)
            val scaled = RealBall.mul wp (bBall, RealBall.fromIntInf den)
          in
            case RealBall.roundInt scaled of
              SOME num => Rational.make (num, den)
            | NONE =>
                let
                  val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 256))
                  val bBall2 = bernoulliBallEvenLarge (wp2, n)
                  val scaled2 = RealBall.mul wp2 (bBall2, RealBall.fromIntInf den)
                in
                  case RealBall.roundInt scaled2 of
                    SOME num => Rational.make (num, den)
                  | NONE => raise BigFloat.BudgetError "SpecialBall.bernoulliRat: insufficient precision for numerator rounding"
                end
          end
      end

  fun bernoulli (prec : int) (n : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) then raise Domain
      else if Int.> (n, maxBernoulliN) then
        raise BigFloat.BudgetError ("SpecialBall.bernoulli: index exceeds maximum: " ^ Int.toString n)
      else if n = 0 then RealBall.one
      else if n = 1 then RealBall.neg (RealBall.fromMidRad (BigFloat.from2Exp (IntInf.~ z1), Mag.zero))
      else if Int.rem (n, 2) = 1 then RealBall.zero
      else if Int.<= (n, Int.* (2, maxTangentCacheM)) then
        RealBall.fromRational prec (bernoulliRat n)
      else
        bernoulliBallEvenLarge (prec, n)
    end

  fun bernoulliMagUpper (k : int) : Mag.t =
    if Int.<= (k, maxTangentCacheM) then
      let
        val q = bernoulliRat (Int.* (2, k))
      in
        Mag.divide (Mag.fromIntInf (Rational.num q), Mag.fromIntInfLower (Rational.den q))
      end
    else
      realMagUpper (bernoulliBallEvenLarge (64, Int.* (2, k)))

  (* ---- Gamma, rgamma, lgamma, digamma, polygamma ---- *)

  fun stirlingChooseR (wp : int) : int =
    Int.min (maxShiftSteps, Int.+ (Real.ceil (0.4 * Real.fromInt wp), 8))

  fun spiraRemBound (k : int, wAbsLo : Mag.t, c2Lo : Mag.t) : Mag.t =
    let
      val b2k = bernoulliMagUpper k
      val den1 = Mag.mulLower (Mag.fromInt (Int.* (2, k)), Mag.fromInt (Int.- (Int.* (2, k), 1)))
      val den2 = Mag.mulLower (Mag.pow (wAbsLo, Int.- (Int.* (2, k), 1)), Mag.pow (c2Lo, k))
      val den = Mag.mulLower (den1, den2)
    in
      Mag.divide (b2k, den)
    end

  fun stirlingLogGammaComplex (wp : int, w : ComplexBall.t) : ComplexBall.t =
    if not (ComplexBall.isFinite w) then ComplexBall.indeterminate
    else
      let
        val xLo = realLowerFull (ComplexBall.re w)
      in
        if not (BigFloat.isFinite xLo) orelse BigFloat.le (xLo, BigFloat.zero) then
          ComplexBall.indeterminate
        else
          let
            val wAbsLo = complexAbsLower w
            val wAbsHi = complexMagUpper w
            val xAbsLo = BigFloat.magLower xLo
            val c2Safe = Mag.max (Mag.fromReal 0.499999, Mag.divideLower (Mag.add (Mag.one, Mag.divideLower (xAbsLo, wAbsHi)), Mag.fromInt 2))
            val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
            fun pickK (k, bestK, bestRem) =
              if Int.> (k, 1200) then (bestK, bestRem)
              else
                let
                  val rem = spiraRemBound (k, wAbsLo, c2Safe)
                in
                  if Mag.compare (rem, target) <> GREATER then (k, rem)
                  else if Int.> (k, 2) andalso Mag.compare (rem, bestRem) = GREATER then (bestK, bestRem)
                  else pickK (Int.+ (k, 1), k, rem)
                end
            val (kMax, remBound) = pickK (1, 1, Mag.posInf)
            val lnw = ComplexElem.ln wp w
            val halfLn2Pi =
              ComplexBall.fromRealBall
                (RealBall.mul2Exp (RealElem.ln wp (RealConst.tau wp), IntInf.~ z1))
            val mainTerm =
              ComplexBall.add wp
                (ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.sub wp (w, halfCBall), lnw), w),
                 halfLn2Pi)
            val wInv = ComplexBall.inv wp w
            val wInv2 = ComplexBall.sqr wp wInv
            (* Horner evaluation of sum_{k=1}^{kMax-1} B_{2k}/(2k(2k-1)) * (w^-2)^(k-1) *)
            fun sumSeries (k, acc) =
              if Int.< (k, 1) then acc
              else
                let
                  val coeffRat =
                    if Int.<= (k, maxTangentCacheM) then
                      let
                        val b2k = bernoulliRat (Int.* (2, k))
                        val d = Rational.make (z1, IntInf.fromInt (Int.* (Int.* (2, k), Int.- (Int.* (2, k), 1))))
                      in
                        ComplexBall.fromRational wp (Rational.* (b2k, d))
                      end
                    else
                      let
                        val b = bernoulliBallEvenLarge (wp, Int.* (2, k))
                        val d = RealBall.inv wp (RealBall.fromInt (Int.* (Int.* (2, k), Int.- (Int.* (2, k), 1))))
                      in
                        ComplexBall.fromRealBall (RealBall.mul wp (b, d))
                      end
                  val next =
                    if k = Int.- (kMax, 1) then coeffRat
                    else ComplexBall.add wp (coeffRat, ComplexBall.mul wp (acc, wInv2))
                in
                  sumSeries (Int.- (k, 1), next)
                end
            val tailSum =
              if Int.<= (kMax, 1) then ComplexBall.zero
              else ComplexBall.mul wp (wInv, sumSeries (Int.- (kMax, 1), ComplexBall.zero))
          in
            ComplexBall.addError (ComplexBall.add wp (mainTerm, tailSum), remBound)
          end
      end

  fun stirlingLogGammaReal (wp : int, w : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite w) orelse not (RealBall.isPositive w) then RealBall.indeterminate
    else
      let
        val wAbsLo = realAbsLower w
        val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
        fun pickK (k, bestK, bestRem) =
          if Int.> (k, 1200) then (bestK, bestRem)
          else
            let
              val rem = spiraRemBound (k, wAbsLo, Mag.one)
            in
              if Mag.compare (rem, target) <> GREATER then (k, rem)
              else if Int.> (k, 2) andalso Mag.compare (rem, bestRem) = GREATER then (bestK, bestRem)
              else pickK (Int.+ (k, 1), k, rem)
            end
        val (kMax, remBound) = pickK (1, 1, Mag.posInf)
        val lnw = RealElem.ln wp w
        val halfLn2Pi = RealBall.mul2Exp (RealElem.ln wp (RealConst.tau wp), IntInf.~ z1)
        val mainTerm =
          RealBall.add wp
            (RealBall.sub wp (RealBall.mul wp (RealBall.sub wp (w, halfBall), lnw), w),
             halfLn2Pi)
        val wInv = RealBall.inv wp w
        val wInv2 = RealBall.sqr wp wInv
        fun sumSeries (k, acc) =
          if Int.< (k, 1) then acc
          else
            let
              val coeff =
                if Int.<= (k, maxTangentCacheM) then
                  let
                    val b2k = bernoulliRat (Int.* (2, k))
                    val d = Rational.make (z1, IntInf.fromInt (Int.* (Int.* (2, k), Int.- (Int.* (2, k), 1))))
                  in
                    RealBall.fromRational wp (Rational.* (b2k, d))
                  end
                else
                  let
                    val b = bernoulliBallEvenLarge (wp, Int.* (2, k))
                    val d = RealBall.inv wp (RealBall.fromInt (Int.* (Int.* (2, k), Int.- (Int.* (2, k), 1))))
                  in
                    RealBall.mul wp (b, d)
                  end
              val next =
                if k = Int.- (kMax, 1) then coeff
                else RealBall.add wp (coeff, RealBall.mul wp (acc, wInv2))
            in
              sumSeries (Int.- (k, 1), next)
            end
        val tailSum =
          if Int.<= (kMax, 1) then RealBall.zero
          else RealBall.mul wp (wInv, sumSeries (Int.- (kMax, 1), RealBall.zero))
      in
        RealBall.addError (RealBall.add wp (mainTerm, tailSum), remBound)
      end

  fun realRisingProdTree (wp : int, x : RealBall.t, a : int, b : int) : RealBall.t =
    if Int.> (a, b) then RealBall.one
    else if a = b then RealBall.add wp (x, RealBall.fromInt a)
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
      in
        RealBall.mul wp (realRisingProdTree (wp, x, a, m), realRisingProdTree (wp, x, Int.+ (m, 1), b))
      end

  fun complexRisingProdTree (wp : int, z : ComplexBall.t, a : int, b : int) : ComplexBall.t =
    if Int.> (a, b) then ComplexBall.one
    else if a = b then ComplexBall.add wp (z, ComplexBall.fromInt a)
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
      in
        ComplexBall.mul wp (complexRisingProdTree (wp, z, a, m), complexRisingProdTree (wp, z, Int.+ (m, 1), b))
      end

  fun shiftStepsForReal (wp : int, x : RealBall.t) : int =
    let
      val r = stirlingChooseR wp
      val lo = realLower64 x
    in
      if BigFloat.ge (lo, BigFloat.fromInt r) then 0
      else
        let
          val need = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.fromInt r, lo))
        in
          if IntInf.compare (need, z0) <> GREATER then 0
          else if IntInf.compare (need, IntInf.fromInt maxShiftSteps) = GREATER then maxShiftSteps
          else IntInf.toInt need
        end
    end

  fun shiftStepsForComplex (wp : int, z : ComplexBall.t) : int =
    let
      val r = stirlingChooseR wp
      val xLo = realLower64 (ComplexBall.re z)
      val absLo = complexAbsLower z
    in
      if BigFloat.gt (xLo, BigFloat.zero) andalso Mag.compare (absLo, Mag.fromInt r) <> LESS then 0
      else if BigFloat.ge (xLo, BigFloat.fromInt r) then 0
      else
        let
          val need = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.fromInt r, xLo))
        in
          if IntInf.compare (need, z0) <> GREATER then 0
          else if IntInf.compare (need, IntInf.fromInt maxShiftSteps) = GREATER then maxShiftSteps
          else IntInf.toInt need
        end
    end

  fun lgammaReal (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) orelse not (RealBall.isPositive x) then RealBall.indeterminate
      else
        case ballExactInt x of
          SOME n =>
            if n = z1 orelse n = z2 then RealBall.zero
            else
              let
                val wp = workPrec (prec, 0)
                val r = shiftStepsForReal (wp, x)
                val xr = RealBall.add wp (x, RealBall.fromInt r)
                val lgShifted = stirlingLogGammaReal (wp, xr)
              in
                if r = 0 then RealBall.add prec (lgShifted, RealBall.zero)
                else
                  let
                    val prod = realRisingProdTree (wp, x, 0, Int.- (r, 1))
                  in
                    RealBall.sub prec (lgShifted, RealElem.ln wp prod)
                  end
              end
        | NONE =>
            let
              val d1 = negCeilLog2Mag (realMagUpper (subPreserving (64, x, RealBall.one)))
              val d2 = negCeilLog2Mag (realMagUpper (subPreserving (64, x, twoBall)))
              val prox = Int.min (prec, Int.max (d1, d2))
              val wp = workPrec (prec, prox)
              val r = shiftStepsForReal (wp, x)
              val xr = RealBall.add wp (x, RealBall.fromInt r)
              val lgShifted = stirlingLogGammaReal (wp, xr)
            in
              if r = 0 then RealBall.add prec (lgShifted, RealBall.zero)
              else
                let
                  val prod = realRisingProdTree (wp, x, 0, Int.- (r, 1))
                in
                  RealBall.sub prec (lgShifted, RealElem.ln wp prod)
                end
            end
    end

  fun gammaReal (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if ballContainsNonPosInt x then RealBall.indeterminate
      else
        case ballExactInt x of
          SOME n =>
            if IntInf.<= (n, IntInf.fromInt 200) andalso IntInf.>= (n, z1) then
              RealBall.add prec (RealBall.fromIntInf (factIntInf (IntInf.toInt (IntInf.- (n, z1)))), RealBall.zero)
            else
              let
                val wp = workPrec (prec, 0)
              in
                RealElem.exp prec (lgammaReal wp x)
              end
        | NONE =>
            let
              val wp = workPrec (prec, 0)
              val xLo = realLower64 x
            in
              if BigFloat.ge (xLo, BigFloat.fromInt ~200) then
                let
                  val r = shiftStepsForReal (wp, x)
                  val xr = RealBall.add wp (x, RealBall.fromInt r)
                  val gShifted = RealElem.exp wp (stirlingLogGammaReal (wp, xr))
                in
                  if r = 0 then RealBall.add prec (gShifted, RealBall.zero)
                  else
                    let
                      val prod = realRisingProdTree (wp, x, 0, Int.- (r, 1))
                    in
                      RealBall.divide prec (gShifted, prod)
                    end
                end
              else
                let
                  val oneMinusX = subPreserving (wp, RealBall.one, x)
                  val g1mx = gammaReal wp oneMinusX
                  val s = RealElem.sinPi wp x
                  val den = RealBall.mul wp (s, g1mx)
                in
                  RealBall.divide prec (RealConst.pi wp, den)
                end
            end
    end

  fun rgammaReal (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else
        case ballExactInt x of
          SOME n =>
            if IntInf.<= (n, z0) then RealBall.zero
            else
              let
                val wp = workPrec (prec, 0)
              in
                RealBall.inv prec (gammaReal wp x)
              end
        | NONE =>
            let
              val wp = workPrec (prec, 0)
              val xLo = realLower64 x
            in
              if BigFloat.ge (xLo, RealBall.mid halfBall) then
                let
                  val r = shiftStepsForReal (wp, x)
                  val xr = RealBall.add wp (x, RealBall.fromInt r)
                  val rgShifted = RealElem.exp wp (RealBall.neg (stirlingLogGammaReal (wp, xr)))
                in
                  if r = 0 then RealBall.add prec (rgShifted, RealBall.zero)
                  else
                    let
                      val prod = realRisingProdTree (wp, x, 0, Int.- (r, 1))
                    in
                      RealBall.mul prec (rgShifted, prod)
                    end
                end
              else
                let
                  val oneMinusX = subPreserving (wp, RealBall.one, x)
                  val g1mx = gammaReal wp oneMinusX
                  val s = RealElem.sinPi wp x
                  val num = RealBall.mul wp (s, g1mx)
                in
                  RealBall.divide prec (num, RealConst.pi wp)
                end
            end
    end

  (* Sum_{k=0}^{r-1} Ln(z + k) without spurious branch-cut wrapping *)
  fun sumLogPochhammer (wp : int, z : ComplexBall.t, r : int) : ComplexBall.t =
    let
      fun loop (k, acc, prod, hasProd) =
        if Int.>= (k, r) then
          if hasProd then ComplexBall.add wp (acc, ComplexElem.ln wp prod) else acc
        else
          let
            val zk = ComplexBall.add wp (z, ComplexBall.fromInt k)
          in
            if RealBall.isPositive (ComplexBall.re zk) then
              if not hasProd then
                loop (Int.+ (k, 1), acc, zk, true)
              else
                let
                  val nextProd = ComplexBall.mul wp (prod, zk)
                in
                  if RealBall.isPositive (ComplexBall.re nextProd) then
                    loop (Int.+ (k, 1), acc, nextProd, true)
                  else
                    loop (Int.+ (k, 1), ComplexBall.add wp (acc, ComplexElem.ln wp prod), zk, true)
                end
            else
              let
                val acc1 = if hasProd then ComplexBall.add wp (acc, ComplexElem.ln wp prod) else acc
              in
                loop (Int.+ (k, 1), ComplexBall.add wp (acc1, ComplexElem.ln wp zk), ComplexBall.one, false)
              end
          end
    in
      loop (0, ComplexBall.zero, ComplexBall.one, false)
    end

  fun logSinPiBranch (wp : int, z : ComplexBall.t, upperHalf : bool) : ComplexBall.t =
    let
      val x = ComplexBall.re z
      val nRound = BigFloat.roundInt (RealBall.mid x)
      val zRed = subComplexPreserving (wp, z, ComplexBall.fromIntInf nRound)
      val twoPiI = ComplexBall.rect (RealBall.zero, RealConst.tau wp)
      val piI = ComplexBall.rect (RealBall.zero, RealConst.pi wp)
      val zMinusHalf = ComplexBall.sub wp (z, halfCBall)
      val ln2 = ComplexBall.fromRealBall (RealConst.ln2 wp)
    in
      if upperHalf then
        let
          val t1 = ComplexBall.neg (ComplexBall.mul wp (piI, zMinusHalf))
          val arg = ComplexBall.mul wp (twoPiI, zRed)
          val corr = ComplexElem.ln wp (ComplexBall.neg (ComplexElem.expm1 wp arg))
        in
          ComplexBall.add wp (ComplexBall.sub wp (t1, ln2), corr)
        end
      else
        let
          val t1 = ComplexBall.mul wp (piI, zMinusHalf)
          val arg = ComplexBall.neg (ComplexBall.mul wp (twoPiI, zRed))
          val corr = ComplexElem.ln wp (ComplexBall.neg (ComplexElem.expm1 wp arg))
        in
          ComplexBall.add wp (ComplexBall.sub wp (t1, ln2), corr)
        end
    end

  fun lgammaComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if complexContainsNonPosInt z then ComplexBall.indeterminate
      else if ComplexBall.isReal z andalso RealBall.isPositive (ComplexBall.re z) then
        ComplexBall.fromRealBall (lgammaReal prec (ComplexBall.re z))
      else
        let
          val d1 = negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, z, ComplexBall.one)))
          val d2 = negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, z, twoCBall)))
          val prox = Int.min (prec, Int.max (d1, d2))
          val wp = workPrec (prec, prox)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val xLo = realLower64 x
          val xHi = realUpper64 x
        in
          if BigFloat.ge (xLo, BigFloat.fromInt ~200) andalso
             not (RealBall.containsZero y andalso not (RealBall.isPositive x)) then
            let
              val r = shiftStepsForComplex (wp, z)
              val zr = ComplexBall.add wp (z, ComplexBall.fromInt r)
              val lgShifted = stirlingLogGammaComplex (wp, zr)
            in
              if r = 0 then ComplexBall.add prec (lgShifted, ComplexBall.zero)
              else
                let
                  val sumLogs = sumLogPochhammer (wp, z, r)
                in
                  ComplexBall.sub prec (lgShifted, sumLogs)
                end
            end
          else if BigFloat.lt (xHi, BigFloat.zero) then
            let
              val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
              val lg1mz = lgammaComplex wp oneMinusZ
              val lnPi = ComplexBall.fromRealBall (RealConst.lnPi wp)
            in
              if RealBall.isPositive y then
                let
                  val ls = logSinPiBranch (wp, z, true)
                in
                  ComplexBall.sub prec (ComplexBall.sub wp (lnPi, lg1mz), ls)
                end
              else if RealBall.isNegative y then
                let
                  val ls = logSinPiBranch (wp, z, false)
                in
                  ComplexBall.sub prec (ComplexBall.sub wp (lnPi, lg1mz), ls)
                end
              else
                (* Branch-cut straddling between two negative integers *)
                let
                  val yLo = RealBall.lower wp y
                  val yHi = RealBall.upper wp y
                  val zPlus = ComplexBall.rect (x, RealBall.fromInterval wp (BigFloat.zero, yHi))
                  val zMinus = ComplexBall.rect (x, RealBall.fromInterval wp (yLo, BigFloat.zero))
                  val resPlus = ComplexBall.sub wp (ComplexBall.sub wp (lnPi, lg1mz), logSinPiBranch (wp, zPlus, true))
                  val resMinus = ComplexBall.sub wp (ComplexBall.sub wp (lnPi, lg1mz), logSinPiBranch (wp, zMinus, false))
                in
                  ComplexBall.union prec (resPlus, resMinus)
                end
            end
          else
            (* Re(z) straddles 0 with Re(z) >= -200, or intersects (-inf, 0] *)
            let
              val r = shiftStepsForComplex (wp, z)
              val zr = ComplexBall.add wp (z, ComplexBall.fromInt r)
              val lgShifted = stirlingLogGammaComplex (wp, zr)
              val sumLogs = sumLogPochhammer (wp, z, r)
            in
              ComplexBall.sub prec (lgShifted, sumLogs)
            end
        end
    end

  fun gammaComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if complexContainsNonPosInt z then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (gammaReal prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val xLo = realLower64 (ComplexBall.re z)
        in
          if BigFloat.ge (xLo, BigFloat.fromInt ~200) then
            let
              val r = shiftStepsForComplex (wp, z)
              val zr = ComplexBall.add wp (z, ComplexBall.fromInt r)
              val gShifted = ComplexElem.exp wp (stirlingLogGammaComplex (wp, zr))
            in
              if r = 0 then ComplexBall.add prec (gShifted, ComplexBall.zero)
              else
                let
                  val prod = complexRisingProdTree (wp, z, 0, Int.- (r, 1))
                in
                  ComplexBall.divide prec (gShifted, prod)
                end
            end
          else
            let
              val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
              val g1mz = gammaComplex wp oneMinusZ
              val s = ComplexElem.sinPi wp z
              val den = ComplexBall.mul wp (s, g1mz)
              val piC = ComplexBall.fromRealBall (RealConst.pi wp)
            in
              ComplexBall.divide prec (piC, den)
            end
        end
    end

  fun rgammaComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (rgammaReal prec (ComplexBall.re z))
      else
        case complexExactRealInt z of
          SOME n =>
            if IntInf.<= (n, z0) then ComplexBall.zero
            else
              let
                val wp = workPrec (prec, 0)
              in
                ComplexBall.inv prec (gammaComplex wp z)
              end
        | NONE =>
            let
              val wp = workPrec (prec, 0)
              val xLo = realLower64 (ComplexBall.re z)
            in
              if BigFloat.ge (xLo, BigFloat.from2Exp (IntInf.~ z1)) then
                let
                  val r = shiftStepsForComplex (wp, z)
                  val zr = ComplexBall.add wp (z, ComplexBall.fromInt r)
                  val rgShifted = ComplexElem.exp wp (ComplexBall.neg (stirlingLogGammaComplex (wp, zr)))
                in
                  if r = 0 then ComplexBall.add prec (rgShifted, ComplexBall.zero)
                  else
                    let
                      val prod = complexRisingProdTree (wp, z, 0, Int.- (r, 1))
                    in
                      ComplexBall.mul prec (rgShifted, prod)
                    end
                end
              else
                let
                  val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
                  val g1mz = gammaComplex wp oneMinusZ
                  val s = ComplexElem.sinPi wp z
                  val piC = ComplexBall.fromRealBall (RealConst.pi wp)
                in
                  ComplexBall.divide prec (ComplexBall.mul wp (s, g1mz), piC)
                end
            end
    end

  (* Digamma / Polygamma asymptotic remainder bounds:
     |R_{psi, K}(w)| <= F * |B_{2K}| / (2K * |w|_lo^(2K))
     where F = 1 if x_lo >= y_hi else (x_lo^2 + y_hi^2) / (2 * x_lo * y_hi). *)
  fun digammaRemBound (k : int, xLo : Mag.t, yHi : Mag.t, wAbsLo : Mag.t) : Mag.t =
    let
      val b2k = bernoulliMagUpper k
      val factor =
        if Mag.compare (xLo, yHi) <> LESS then Mag.one
        else
          let
            val num = Mag.add (Mag.sqr xLo, Mag.sqr yHi)
            val den = Mag.mul2Exp (Mag.mulLower (xLo, yHi), z1)
          in
            Mag.max (Mag.one, Mag.divide (num, den))
          end
      val den = Mag.mulLower (Mag.fromInt (Int.* (2, k)), Mag.pow (wAbsLo, Int.* (2, k)))
    in
      Mag.mul (factor, Mag.divide (b2k, den))
    end

  fun stirlingDigammaComplex (wp : int, w : ComplexBall.t) : ComplexBall.t =
    let
      val xLo = realAbsLower (ComplexBall.re w)
      val yHi = realMagUpper (ComplexBall.im w)
      val wAbsLo = complexAbsLower w
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
      fun pickK (k, bestK, bestRem) =
        if Int.> (k, 1200) then (bestK, bestRem)
        else
          let
            val rem = digammaRemBound (k, xLo, yHi, wAbsLo)
          in
            if Mag.compare (rem, target) <> GREATER then (k, rem)
            else if Int.> (k, 2) andalso Mag.compare (rem, bestRem) = GREATER then (bestK, bestRem)
            else pickK (Int.+ (k, 1), k, rem)
          end
      val (kMax, remBound) = pickK (1, 1, Mag.posInf)
      val lnw = ComplexElem.ln wp w
      val wInv = ComplexBall.inv wp w
      val wInv2 = ComplexBall.sqr wp wInv
      val halfWInv = ComplexBall.mul2Exp (wInv, IntInf.~ z1)
      fun sumSeries (k, acc) =
        if Int.< (k, 1) then acc
        else
          let
            val coeff =
              if Int.<= (k, maxTangentCacheM) then
                let
                  val b2k = bernoulliRat (Int.* (2, k))
                  val d = Rational.make (z1, IntInf.fromInt (Int.* (2, k)))
                in
                  ComplexBall.fromRational wp (Rational.* (b2k, d))
                end
              else
                let
                  val b = bernoulliBallEvenLarge (wp, Int.* (2, k))
                  val d = RealBall.inv wp (RealBall.fromInt (Int.* (2, k)))
                in
                  ComplexBall.fromRealBall (RealBall.mul wp (b, d))
                end
            val next =
              if k = Int.- (kMax, 1) then coeff
              else ComplexBall.add wp (coeff, ComplexBall.mul wp (acc, wInv2))
          in
            sumSeries (Int.- (k, 1), next)
          end
      val tailSum =
        if Int.<= (kMax, 1) then ComplexBall.zero
        else ComplexBall.mul wp (wInv2, sumSeries (Int.- (kMax, 1), ComplexBall.zero))
      val res = ComplexBall.sub wp (ComplexBall.sub wp (lnw, halfWInv), tailSum)
    in
      ComplexBall.addError (res, remBound)
    end

  fun stirlingPolygammaComplex (wp : int, n : int, w : ComplexBall.t) : ComplexBall.t =
    if n = 0 then stirlingDigammaComplex (wp, w)
    else
      let
        val xLoMag = realAbsLower (ComplexBall.re w)
        val yHiMag = realMagUpper (ComplexBall.im w)
        val wAbsLo = complexAbsLower w
        (* Cauchy circle |u - w| = rho with rho = x_lo / 2 *)
        val rho = Mag.mul2Exp (xLoMag, IntInf.~ z1)
        val uXLo = rho
        val uYHi = Mag.add (yHiMag, rho)
        val uAbsLo = Mag.subLower (wAbsLo, rho)
        val nFactMag = Mag.fromIntInf (factIntInf n)
        val cauchyFactor = Mag.divide (nFactMag, Mag.pow (rho, n))
        val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
        fun pickK (k, bestK, bestRem) =
          if Int.> (k, 1200) then (bestK, bestRem)
          else
            let
              val rem = Mag.mul (cauchyFactor, digammaRemBound (k, uXLo, uYHi, uAbsLo))
            in
              if Mag.compare (rem, target) <> GREATER then (k, rem)
              else if Int.> (k, 2) andalso Mag.compare (rem, bestRem) = GREATER then (bestK, bestRem)
              else pickK (Int.+ (k, 1), k, rem)
            end
        val (kMax, remBound) = pickK (1, 1, Mag.posInf)
        val wInv = ComplexBall.inv wp w
        val wInv2 = ComplexBall.sqr wp wInv
        val wInvN = ComplexBall.powInt wp (wInv, IntInf.fromInt n)
        val main1 = ComplexBall.divide wp (wInvN, ComplexBall.fromInt n)
        val main2 = ComplexBall.mul2Exp (ComplexBall.mul wp (wInvN, wInv), IntInf.~ z1)
        val nFact = factIntInf n
        val sgn = if Int.rem (n, 2) = 1 then RealBall.one else RealBall.negOne
        fun coeffAt k =
          let
            val twoK = Int.* (2, k)
            val pochNum =
              let
                fun prod (j, acc) =
                  if Int.> (j, Int.- (Int.+ (twoK, n), 1)) then acc
                  else prod (Int.+ (j, 1), IntInf.* (acc, IntInf.fromInt j))
              in
                prod (Int.+ (twoK, 1), z1)
              end
          in
            if Int.<= (k, maxTangentCacheM) then
              let
                val b2k = bernoulliRat twoK
                val q = Rational.* (b2k, Rational.fromIntInf pochNum)
              in
                ComplexBall.fromRational wp q
              end
            else
              let
                val b = bernoulliBallEvenLarge (wp, twoK)
                val q = RealBall.fromIntInf pochNum
              in
                ComplexBall.fromRealBall (RealBall.mul wp (b, q))
              end
          end
        fun sumSeries (k, acc) =
          if Int.< (k, 1) then acc
          else
            let
              val c = coeffAt k
              val next =
                if k = Int.- (kMax, 1) then c
                else ComplexBall.add wp (c, ComplexBall.mul wp (acc, wInv2))
            in
              sumSeries (Int.- (k, 1), next)
            end
        val tailSum =
          if Int.<= (kMax, 1) then ComplexBall.zero
          else ComplexBall.mul wp (ComplexBall.mul wp (wInvN, wInv2), sumSeries (Int.- (kMax, 1), ComplexBall.zero))
        val scale = if Int.rem (n, 2) = 1 then nFact else IntInf.~ nFact
        val mainScaled = ComplexBall.scale wp (RealBall.fromIntInf scale, ComplexBall.add wp (main1, main2))
        val tailScaled = ComplexBall.scale wp (sgn, tailSum)
        val res = ComplexBall.add wp (mainScaled, tailScaled)
      in
        ComplexBall.addError (res, remBound)
      end

  fun polygammaComplex (prec : int) (n : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) then raise Domain
      else if Int.> (n, maxPolygammaN) then
        raise BigFloat.BudgetError ("SpecialBall.polygammaComplex: order exceeds maximum: " ^ Int.toString n)
      else if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if complexContainsNonPosInt z then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, Int.* (2, n))
          val xLo = realLower64 (ComplexBall.re z)
        in
          if BigFloat.ge (xLo, BigFloat.fromInt ~200) then
            let
              val rBase = stirlingChooseR wp
              val rMin = Int.max (rBase, Int.+ (n, 10))
              val need = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.fromInt rMin, xLo))
              val r =
                if IntInf.compare (need, z0) <> GREATER then 0
                else if IntInf.compare (need, IntInf.fromInt maxShiftSteps) = GREATER then maxShiftSteps
                else IntInf.toInt need
              val zr = ComplexBall.add wp (z, ComplexBall.fromInt r)
              val pShifted = stirlingPolygammaComplex (wp, n, zr)
            in
              if r = 0 then ComplexBall.add prec (pShifted, ComplexBall.zero)
              else
                let
                  val powExp = IntInf.fromInt (Int.- (~1, n))
                  fun sumShift (a, b) =
                    if Int.> (a, b) then ComplexBall.zero
                    else if a = b then
                      ComplexBall.powInt wp (ComplexBall.add wp (z, ComplexBall.fromInt a), powExp)
                    else
                      let
                        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
                      in
                        ComplexBall.add wp (sumShift (a, m), sumShift (Int.+ (m, 1), b))
                      end
                  val shiftSum = sumShift (0, Int.- (r, 1))
                in
                  if n = 0 then ComplexBall.sub prec (pShifted, shiftSum)
                  else
                    let
                      val nFact = factIntInf n
                      val coeff = if Int.rem (n, 2) = 1 then nFact else IntInf.~ nFact
                    in
                      ComplexBall.add prec (pShifted, ComplexBall.scale wp (RealBall.fromIntInf coeff, shiftSum))
                    end
                end
            end
          else
            let
              val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
              val p1mz = polygammaComplex wp (n, oneMinusZ)
              val piC = ComplexBall.fromRealBall (RealConst.pi wp)
              (* d^n/dz^n (pi * cot(pi * z)) via BallSeries after integer reduction *)
              val nRound = BigFloat.roundInt (RealBall.mid (ComplexBall.re z))
              val zRed = subComplexPreserving (wp, z, ComplexBall.fromIntInf nRound)
              val jet = BallSeries.complexFromList [ComplexBall.mul wp (piC, zRed), piC]
              val (sJet, cJet) = BallSeries.complexSinCos wp (Int.+ (n, 1), jet)
              val cotJet = BallSeries.complexDivide wp (Int.+ (n, 1), cJet, sJet)
              val dCot = ComplexBall.mul wp (piC,
                           ComplexBall.scale wp (RealBall.fromIntInf (factIntInf n),
                             BallSeries.complexCoeff (cotJet, n)))
              val reflected = if Int.rem (n, 2) = 0 then p1mz else ComplexBall.neg p1mz
            in
              ComplexBall.sub prec (reflected, dCot)
            end
        end
    end

  fun polygammaReal (prec : int) (n : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) then raise Domain
      else if Int.> (n, maxPolygammaN) then
        raise BigFloat.BudgetError ("SpecialBall.polygammaReal: order exceeds maximum: " ^ Int.toString n)
      else if not (RealBall.isFinite x) orelse ballContainsNonPosInt x then RealBall.indeterminate
      else ComplexBall.re (polygammaComplex prec (n, ComplexBall.fromRealBall x))
    end

  fun digammaReal (prec : int) (x : RealBall.t) : RealBall.t =
    polygammaReal prec (0, x)

  fun digammaComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    polygammaComplex prec (0, z)

  (* ---- Factorial, Pochhammer, Binomial, Beta ---- *)

  fun factorial (prec : int) (n : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) then raise Domain
      else if Int.<= (n, 2000) then
        RealBall.add prec (RealBall.fromIntInf (factIntInf n), RealBall.zero)
      else
        gammaReal prec (RealBall.fromIntInf (IntInf.+ (IntInf.fromInt n, z1)))
    end

  fun risingFactorialReal (prec : int) (x : RealBall.t, n : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if n = 0 then RealBall.one
      else if Int.> (n, 0) then
        if Int.<= (n, 2000) then
          RealBall.add prec (realRisingProdTree (workPrec (prec, 0), x, 0, Int.- (n, 1)), RealBall.zero)
        else
          let
            val wp = workPrec (prec, 0)
            val xn = RealBall.add wp (x, RealBall.fromInt n)
          in
            if ballContainsNonPosInt xn then
              if ballContainsNonPosInt x then
                let
                  val g1 = RealBall.mul wp (gammaReal wp (subPreserving (wp, RealBall.one, x)),
                                           rgammaReal wp (subPreserving (wp, RealBall.one, xn)))
                in
                  if Int.rem (n, 2) = 0 then RealBall.add prec (g1, RealBall.zero) else RealBall.neg (RealBall.add prec (g1, RealBall.zero))
                end
              else RealBall.zero
            else
              RealBall.mul prec (gammaReal wp xn, rgammaReal wp x)
          end
      else
        let
          val m = Int.~ n
          val wp = workPrec (prec, 0)
          val xn = RealBall.add wp (x, RealBall.fromInt n)
        in
          RealBall.inv prec (risingFactorialReal wp (xn, m))
        end
    end

  fun risingFactorialComplex (prec : int) (z : ComplexBall.t, n : int) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if n = 0 then ComplexBall.one
      else if Int.> (n, 0) then
        if Int.<= (n, 2000) then
          ComplexBall.add prec (complexRisingProdTree (workPrec (prec, 0), z, 0, Int.- (n, 1)), ComplexBall.zero)
        else
          let
            val wp = workPrec (prec, 0)
            val zn = ComplexBall.add wp (z, ComplexBall.fromInt n)
          in
            if complexContainsNonPosInt zn then
              if complexContainsNonPosInt z then
                let
                  val g1 = ComplexBall.mul wp (gammaComplex wp (subComplexPreserving (wp, ComplexBall.one, z)),
                                              rgammaComplex wp (subComplexPreserving (wp, ComplexBall.one, zn)))
                in
                  if Int.rem (n, 2) = 0 then ComplexBall.add prec (g1, ComplexBall.zero) else ComplexBall.neg (ComplexBall.add prec (g1, ComplexBall.zero))
                end
              else ComplexBall.zero
            else
              ComplexBall.mul prec (gammaComplex wp zn, rgammaComplex wp z)
          end
      else
        let
          val m = Int.~ n
          val wp = workPrec (prec, 0)
          val zn = ComplexBall.add wp (z, ComplexBall.fromInt n)
        in
          ComplexBall.inv prec (risingFactorialComplex wp (zn, m))
        end
    end

  fun binomialReal (prec : int) (x : RealBall.t, k : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (k, 0) then raise Domain
      else if not (RealBall.isFinite x) then RealBall.indeterminate
      else if k = 0 then RealBall.one
      else if Int.<= (k, 2000) then
        let
          val wp = workPrec (prec, 0)
          fun fallingTree (a, b) =
            if Int.> (a, b) then RealBall.one
            else if a = b then RealBall.sub wp (x, RealBall.fromInt a)
            else
              let
                val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
              in
                RealBall.mul wp (fallingTree (a, m), fallingTree (Int.+ (m, 1), b))
              end
          val num = fallingTree (0, Int.- (k, 1))
          val den = RealBall.fromIntInf (factIntInf k)
        in
          RealBall.divide prec (num, den)
        end
      else
        let
          val wp = workPrec (prec, 0)
          val negX = RealBall.neg x
          val poch = risingFactorialReal wp (negX, k)
          val res = RealBall.mul wp (poch, rgammaReal wp (RealBall.fromInt (Int.+ (k, 1))))
        in
          if Int.rem (k, 2) = 0 then RealBall.add prec (res, RealBall.zero)
          else RealBall.neg (RealBall.add prec (res, RealBall.zero))
        end
    end

  fun lbetaReal (prec : int) (a : RealBall.t, b : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) orelse
         not (RealBall.isPositive a) orelse not (RealBall.isPositive b) then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val ab = RealBall.add wp (a, b)
        in
          RealBall.sub prec (RealBall.add wp (lgammaReal wp a, lgammaReal wp b), lgammaReal wp ab)
        end
    end

  fun betaReal (prec : int) (a : RealBall.t, b : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) then RealBall.indeterminate
      else if RealBall.isPositive a andalso RealBall.isPositive b andalso
              (BigFloat.gt (realLower64 a, BigFloat.fromInt 500) orelse
               BigFloat.gt (realLower64 b, BigFloat.fromInt 500)) then
        RealElem.exp prec (lbetaReal (workPrec (prec, 0)) (a, b))
      else
        let
          val wp = workPrec (prec, 0)
          val ab = RealBall.add wp (a, b)
          val ga = gammaReal wp a
          val gb = gammaReal wp b
          val rgab = rgammaReal wp ab
        in
          RealBall.mul prec (RealBall.mul wp (ga, gb), rgab)
        end
    end

  fun betaComplex (prec : int) (a : ComplexBall.t, b : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite a) orelse not (ComplexBall.isFinite b) then ComplexBall.indeterminate
      else if ComplexBall.isReal a andalso ComplexBall.isReal b then
        ComplexBall.fromRealBall (betaReal prec (ComplexBall.re a, ComplexBall.re b))
      else if BigFloat.gt (realLower64 (ComplexBall.re a), BigFloat.fromInt 500) andalso
              BigFloat.gt (realLower64 (ComplexBall.re b), BigFloat.fromInt 500) then
        let
          val wp = workPrec (prec, 0)
          val ab = ComplexBall.add wp (a, b)
          val lb = ComplexBall.sub wp (ComplexBall.add wp (lgammaComplex wp a, lgammaComplex wp b), lgammaComplex wp ab)
        in
          ComplexElem.exp prec lb
        end
      else
        let
          val wp = workPrec (prec, 0)
          val ab = ComplexBall.add wp (a, b)
        in
          ComplexBall.mul prec (ComplexBall.mul wp (gammaComplex wp a, gammaComplex wp b), rgammaComplex wp ab)
        end
    end

  (* ---- Incomplete Gamma & Beta ---- *)

  (* Computes sum_{k=0}^inf z^k / (s+1)_k with rigorous geometric tail bound *)
  fun lowerGammaStarSeries (wp : int, s : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val sMag = complexMagUpper s
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      fun loop (k, term, sum) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val sk1 = ComplexBall.add wp (s, ComplexBall.fromInt (Int.+ (k, 1)))
          in
            if ComplexBall.containsZero sk1 then ComplexBall.indeterminate
            else
              let
                val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, z), sk1)
                val nextSum = ComplexBall.add wp (sum, nextTerm)
                val denomLo = Mag.subLower (Mag.fromInt (Int.+ (k, 2)), sMag)
              in
                if Int.> (k, 2) andalso Mag.compare (denomLo, Mag.mul2Exp (zMag, z1)) = GREATER then
                  let
                    val termMag = complexMagUpper nextTerm
                    val ratio = Mag.divide (zMag, denomLo)
                    val tail = Mag.divide (Mag.mul (termMag, ratio), Mag.subLower (Mag.one, ratio))
                    val sumMag = Mag.max (Mag.one, complexMagUpper nextSum)
                  in
                    if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                      ComplexBall.addError (nextSum, tail)
                    else
                      loop (Int.+ (k, 1), nextTerm, nextSum)
                  end
                else
                  loop (Int.+ (k, 1), nextTerm, nextSum)
              end
          end
    in
      if ComplexBall.isZero z then ComplexBall.one
      else loop (0, ComplexBall.one, ComplexBall.one)
    end

  (* Asymptotic series for Gamma(s, z) / (z^(s-1) * e^-z) = sum_{k=0}^{K-1} (1-s)_k / (-z)^k.
     Valid for z not on (-inf, 0]. Returns SOME result if remainder <= 2^-(wp+8). *)
  fun upperGammaAsympRatio (wp : int, s : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t option =
    let
      val zAbsLo = complexAbsLower z
      val xLo = realLowerFull (ComplexBall.re z)
      val yLo = realAbsLower (ComplexBall.im z)
      val sReHi = realUpperFull (ComplexBall.re s)
      val sImHi = realMagUpper (ComplexBall.im s)
    in
      if Mag.isZero zAbsLo orelse not (BigFloat.isFinite xLo) orelse not (BigFloat.isFinite sReHi) then NONE
      else if BigFloat.le (xLo, BigFloat.zero) andalso Mag.isZero yLo then NONE
      else
        let
          val minSinTheta =
            if BigFloat.ge (xLo, BigFloat.zero) then Mag.one
            else Mag.divideLower (yLo, complexMagUpper z)
          val expIm =
            let
              val thetaHi =
                if BigFloat.ge (xLo, BigFloat.zero) then Mag.fromReal halfPiUpper
                else Mag.fromReal piUpper
            in
              Mag.exp (Mag.mul (sImHi, thetaHi))
            end
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
          val sReCeil =
            let
              val c = BigFloat.ceil sReHi
            in
              if IntInf.compare (c, z0) = LESS then 0
              else if IntInf.compare (c, IntInf.fromInt 100000) = GREATER then 100000
              else IntInf.toInt c
            end
          val zInv = ComplexBall.inv wp z
          val maxK = Int.min (2000, Int.+ (magApproxBits zAbsLo, 64))
          fun loop (k, term, sum, prevErr) =
            if Int.> (k, maxK) then NONE
            else
              let
                val factor = ComplexBall.sub wp (s, ComplexBall.fromInt (Int.+ (k, 1)))
                val nextTerm = ComplexBall.mul wp (ComplexBall.mul wp (term, factor), zInv)
                val termMag = complexMagUpper nextTerm
                val kNext = Int.+ (k, 1)
                val angleFactor =
                  if BigFloat.ge (xLo, BigFloat.zero) then Mag.one
                  else
                    let
                      val powExp = Int.max (1, Int.- (Int.+ (kNext, 1), sReCeil))
                    in
                      Mag.inv (Mag.pow (minSinTheta, powExp))
                    end
                val errBound = Mag.mul (termMag, Mag.mul (angleFactor, expIm))
              in
                if Int.>= (kNext, sReCeil) andalso Mag.compare (errBound, target) <> GREATER then
                  SOME (ComplexBall.addError (sum, errBound))
                else if Int.> (kNext, sReCeil) andalso Int.> (k, 4) andalso Mag.compare (errBound, prevErr) = GREATER then
                  NONE
                else
                  loop (kNext, nextTerm, ComplexBall.add wp (sum, nextTerm), errBound)
              end
        in
          loop (0, ComplexBall.one, ComplexBall.one, Mag.posInf)
        end
    end

  fun lowerGammaComplex (prec : int) (s : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite s) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if complexContainsNonPosInt s then ComplexBall.indeterminate
      else if ComplexBall.isZero z then
        if RealBall.isPositive (ComplexBall.re s) then ComplexBall.zero
        else ComplexBall.indeterminate
      else if ComplexBall.containsZero z then ComplexBall.indeterminate
      else
        let
          val xRePos = RealBall.isPositive (ComplexBall.re z)
          val zMagReal = Mag.toReal (complexMagUpper z)
          val xReLo = Real.max (0.0, BigFloat.toReal (BigFloat.ToNegInf, realLower64 (ComplexBall.re z)))
          val cancelReal = if xRePos then Real.max (0.0, zMagReal - xReLo) else 2.0 * zMagReal
          val extra = Int.min (Int.* (3, prec), Real.ceil (1.5 * cancelReal / ln2Lower))
          val wp = workPrec (prec, extra)
          val series = lowerGammaStarSeries (wp, s, z)
          val pref =
            ComplexElem.exp wp
              (ComplexBall.sub wp (ComplexBall.mul wp (s, ComplexElem.ln wp z), z))
        in
          ComplexBall.divide prec (ComplexBall.mul wp (pref, series), s)
        end
    end

  fun lowerGammaReal (prec : int) (s : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if ballContainsNonPosInt s then RealBall.indeterminate
      else if RealBall.isZero x then
        if RealBall.isPositive s then RealBall.zero
        else RealBall.indeterminate
      else if RealBall.isPositive x then
        let
          val wp = workPrec (prec, 0)
          val cRes = lowerGammaComplex wp (ComplexBall.fromRealBall s, ComplexBall.fromRealBall x)
        in
          RealBall.add prec (ComplexBall.re cRes, RealBall.zero)
        end
      else
        case ballExactInt s of
          SOME n =>
            if IntInf.<= (n, z0) then RealBall.indeterminate
            else
              let
                val wp = workPrec (prec, Int.min (prec, realApproxBits x))
                val cRes = lowerGammaComplex wp (ComplexBall.fromRealBall s, ComplexBall.fromRealBall x)
              in
                RealBall.add prec (ComplexBall.re cRes, RealBall.zero)
              end
        | NONE => RealBall.indeterminate
    end

  (* Forward declaration style mutual helper: expIntEn needed for upperGamma at negative integers *)
  fun expIntSeriesSum (wp : int, n : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      val negZ = ComplexBall.neg z
      fun loop (k, termPow, sum) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val kNext = Int.+ (k, 1)
            val nextPow = ComplexBall.divide wp (ComplexBall.mul wp (termPow, negZ), ComplexBall.fromInt kNext)
            val addSum =
              if kNext = Int.- (n, 1) then sum
              else ComplexBall.add wp (sum, ComplexBall.divide wp (nextPow, ComplexBall.fromInt (Int.- (kNext, Int.- (n, 1)))))
            val powMag = complexMagUpper nextPow
            val denom = Int.- (kNext, Int.- (n, 1))
          in
            if Int.> (kNext, n) andalso Int.> (kNext, Int.* (2, magApproxBits zMag)) andalso
               Mag.compare (Mag.mul2Exp (Mag.divide (powMag, Mag.fromInt denom), z1),
                            Mag.mul (Mag.max (Mag.one, complexMagUpper addSum), target)) <> GREATER then
              let
                val tail = Mag.mul2Exp (Mag.divide (powMag, Mag.fromInt denom), z1)
              in
                ComplexBall.addError (addSum, tail)
              end
            else if Int.< (kNext, Int.- (n, 1)) andalso Int.> (kNext, Int.* (2, magApproxBits zMag)) andalso
                    Mag.compare (Mag.mul2Exp (powMag, z1), target) <> GREATER then
              let
                val lnZMag =
                  let
                    val zm = complexMagUpper z
                    val lm = Mag.add (Mag.fromReal piUpper, Mag.fromReal (Math.ln (Real.max (1.0, Mag.toReal zm)) + 100.0))
                  in
                    lm
                  end
                val tail = Mag.add (Mag.mul2Exp (powMag, z1), Mag.mul (powMag, lnZMag))
              in
                ComplexBall.addError (addSum, tail)
              end
            else
              loop (kNext, nextPow, addSum)
          end
      val c0 =
        if n = 1 then ComplexBall.zero
        else ComplexBall.divide wp (ComplexBall.one, ComplexBall.fromInt (Int.- (1, n)))
    in
      loop (0, ComplexBall.one, c0)
    end

  fun psiPositiveInt (wp : int, n : int) : RealBall.t =
    let
      fun harm (k, acc) =
        if Int.>= (k, n) then acc
        else harm (Int.+ (k, 1), Rational.+ (acc, Rational.make (z1, IntInf.fromInt k)))
      val h = RealBall.fromRational wp (harm (1, Rational.zero))
    in
      RealBall.sub wp (h, RealConst.eulerGamma wp)
    end

  fun expIntE1PowerSeries (wp : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val negZ = ComplexBall.neg z
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      fun loop (k, termPow, sum) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val kNext = Int.+ (k, 1)
            val nextPow = ComplexBall.divide wp (ComplexBall.mul wp (termPow, negZ), ComplexBall.fromInt kNext)
            val term = ComplexBall.divide wp (nextPow, ComplexBall.fromInt kNext)
            val nextSum = ComplexBall.add wp (sum, term)
            val termMag = complexMagUpper term
          in
            if Int.> (kNext, Int.* (2, magApproxBits zMag)) andalso
               Mag.compare (Mag.mul2Exp (termMag, z1),
                            Mag.mul (Mag.max (Mag.one, complexMagUpper nextSum), target)) <> GREATER then
              ComplexBall.addError (nextSum, Mag.mul2Exp (termMag, z1))
            else
              loop (kNext, nextPow, nextSum)
          end
      val g = ComplexBall.fromRealBall (RealConst.eulerGamma wp)
      val lnz = ComplexElem.ln wp z
      val s = loop (0, ComplexBall.one, ComplexBall.zero)
    in
      ComplexBall.sub wp (ComplexBall.neg (ComplexBall.add wp (g, lnz)), s)
    end

  fun expIntEiAsympPos (wp : int, x : RealBall.t) : RealBall.t option =
    let
      val xLo = realAbsLower x
    in
      if Mag.isZero xLo then NONE
      else
        let
          val xApprox = Mag.toReal xLo
          val maxK = Real.floor (0.3 * xApprox) - 1
        in
          if Int.< (maxK, 2) orelse xApprox < 3.0 * Real.fromInt wp * ln2Lower + 24.0 then NONE
          else
            let
              val xInv = RealBall.inv wp x
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
              fun loop (k, term, sum) =
                if Int.> (k, maxK) then NONE
                else
                  let
                    val rem = Mag.mul2Exp (complexMagUpper (ComplexBall.fromRealBall term), z1)
                    val exp04 = Real.~ (0.4 * xApprox)
                    val boundaryRem =
                      if exp04 < ~700.0 then Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 20))))
                      else Mag.fromReal (Real.fromInt (Int.+ (k, 2)) * Math.exp exp04)
                    val totRem = Mag.add (rem, boundaryRem)
                  in
                    if Int.>= (k, 2) andalso Mag.compare (totRem, target) <> GREATER then
                      SOME (RealBall.addError (sum, totRem))
                    else
                      let
                        val nextTerm = RealBall.mul wp (RealBall.mul wp (term, RealBall.fromInt k), xInv)
                      in
                        loop (Int.+ (k, 1), nextTerm, RealBall.add wp (sum, nextTerm))
                      end
                  end
            in
              loop (1, RealBall.one, RealBall.one)
            end
        end
    end

  fun expIntE1 (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse ComplexBall.containsZero z then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          case upperGammaAsympRatio (wp, ComplexBall.zero, z) of
            SOME ratio =>
              let
                val pref = ComplexBall.divide wp (ComplexElem.exp wp (ComplexBall.neg z), z)
              in
                ComplexBall.mul prec (pref, ratio)
              end
          | NONE =>
              let
                val x = ComplexBall.re z
                val y = ComplexBall.im z
                val xAbsLo = realAbsLower x
                val yHi = realMagUpper y
              in
                if ComplexBall.isReal z andalso RealBall.isNegative x andalso
                   Mag.compare (xAbsLo, Mag.fromReal (3.0 * Real.fromInt wp * ln2Lower + 24.0)) = GREATER then
                  (* Near negative real axis: E1(-x +- i0) = -Ei(x) -+ i*pi *)
                  case expIntEiAsympPos (wp, RealBall.neg x) of
                    SOME ratio =>
                      let
                        val negX = RealBall.neg x
                        val eiVal = RealBall.mul wp (RealBall.divide wp (RealElem.exp wp negX, negX), ratio)
                        val imPart = RealBall.fromMidRad (BigFloat.zero, Mag.fromReal piUpper)
                      in
                        ComplexBall.rect (RealBall.neg (RealBall.add prec (eiVal, RealBall.zero)), imPart)
                      end
                  | NONE =>
                      let
                        val extra = Int.min (prec, Int.max (0, Real.ceil (1.5 * Mag.toReal (realMagUpper x) / ln2Lower)))
                      in
                        ComplexBall.add prec (expIntE1PowerSeries (workPrec (prec, extra), z), ComplexBall.zero)
                      end
                else if BigFloat.lt (realUpper64 x, BigFloat.zero) andalso
                        Mag.compare (yHi, Mag.mul (xAbsLo, Mag.fromReal 0.55)) <> GREATER andalso
                        Mag.compare (xAbsLo, Mag.fromReal (3.0 * Real.fromInt wp * ln2Lower + 24.0)) = GREATER then
                  (* Complex Stokes-ray asymptotic around negative real axis: w = -z *)
                  let
                    val w = ComplexBall.neg z
                    val wAbsLo = complexAbsLower w
                    val rApprox = Mag.toReal wAbsLo
                    val maxK = Real.floor (0.3 * rApprox) - 1
                    val wInv = ComplexBall.inv wp w
                    val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
                    fun loop (k, term, sum) =
                      if Int.> (k, maxK) then NONE
                      else
                        let
                          val rem = Mag.mul2Exp (complexMagUpper term, z1)
                          val cosPhiLo = 0.866
                          val expDiff = Real.~ ((cosPhiLo - 0.6) * rApprox)
                          val bnd =
                            if expDiff < ~700.0 then Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 20))))
                            else Mag.fromReal (Real.fromInt (Int.+ (k, 3)) * Math.exp expDiff)
                          val totRem = Mag.add (rem, bnd)
                        in
                          if Int.>= (k, 2) andalso Mag.compare (totRem, target) <> GREATER then
                            SOME (ComplexBall.addError (sum, totRem))
                          else
                            let
                              val nextTerm = ComplexBall.mul wp (ComplexBall.mul wp (term, ComplexBall.fromInt k), wInv)
                            in
                              loop (Int.+ (k, 1), nextTerm, ComplexBall.add wp (sum, nextTerm))
                            end
                        end
                  in
                    case loop (1, ComplexBall.one, ComplexBall.one) of
                      SOME ratio =>
                        let
                          val eiC = ComplexBall.mul wp (ComplexBall.divide wp (ComplexElem.exp wp w, w), ratio)
                          val piIm =
                            if RealBall.isPositive y then ComplexBall.rect (RealBall.zero, RealBall.neg (RealConst.pi wp))
                            else if RealBall.isNegative y then ComplexBall.rect (RealBall.zero, RealConst.pi wp)
                            else ComplexBall.rect (RealBall.zero, RealBall.fromMidRad (BigFloat.zero, Mag.fromReal piUpper))
                        in
                          ComplexBall.sub prec (piIm, eiC)
                        end
                    | NONE =>
                        ComplexBall.add prec (expIntE1PowerSeries (wp, z), ComplexBall.zero)
                  end
                else
                  let
                    val rePos = RealBall.isPositive x
                    val extra =
                      if not rePos then 0
                      else Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal (realMagUpper x) / ln2Lower))
                  in
                    ComplexBall.add prec (expIntE1PowerSeries (workPrec (prec, extra), z), ComplexBall.zero)
                  end
              end
        end
    end

  fun expIntEn (prec : int) (n : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) then raise Domain
      else if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if n = 0 then
        if ComplexBall.containsZero z then ComplexBall.indeterminate
        else
          let
            val wp = workPrec (prec, 0)
          in
            ComplexBall.divide prec (ComplexElem.exp wp (ComplexBall.neg z), z)
          end
      else if n = 1 then expIntE1 prec z
      else if ComplexBall.isZero z then
        ComplexBall.fromRational prec (Rational.make (z1, IntInf.fromInt (Int.- (n, 1))))
      else if ComplexBall.containsZero z then
        (* Bounded near 0 for n >= 2 *)
        let
          val wp = workPrec (prec, 0)
          val zMag = complexMagUpper z
        in
          if Mag.compare (zMag, Mag.fromReal 0.5) = GREATER then ComplexBall.indeterminate
          else
            let
              val c0 = ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt (Int.- (n, 1))))
              val err1 =
                if n = 2 then
                  let
                    val r = Mag.toReal zMag
                    val logR = if r <= 0.0 then 0.0 else Real.Math.ln (1.0 / r) + piUpper
                  in
                    Mag.add (Mag.mul (zMag, Mag.fromReal (logR + 2.0)), Mag.mul2Exp (zMag, z1))
                  end
                else
                  Mag.divide (zMag, Mag.fromInt (Int.- (n, 2)))
            in
              ComplexBall.add prec (ComplexBall.addError (c0, err1), ComplexBall.zero)
            end
        end
      else
        let
          val wp = workPrec (prec, 0)
        in
          case upperGammaAsympRatio (wp, ComplexBall.fromInt (Int.- (1, n)), z) of
            SOME ratio =>
              let
                val pref = ComplexBall.divide wp (ComplexElem.exp wp (ComplexBall.neg z), z)
              in
                ComplexBall.mul prec (pref, ratio)
              end
          | NONE =>
              let
                val zMagReal = Mag.toReal (complexMagUpper z)
                val extra = Int.min (Int.* (3, prec), Real.ceil (2.2 * zMagReal / ln2Lower))
                val wp2 = workPrec (prec, extra)
                val sum = expIntSeriesSum (wp2, n, z)
                val nm1 = Int.- (n, 1)
              in
                if Int.> (nm1, 5000) andalso
                   Mag.compare (complexMagUpper z, Mag.mul2Exp (Mag.fromInt nm1, IntInf.~ z1)) = LESS then
                  ComplexBall.add prec (sum, ComplexBall.zero)
                else
                  let
                    val prefPow = ComplexBall.powInt wp2 (ComplexBall.neg z, IntInf.fromInt nm1)
                    val prefFact = ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf nm1))
                    val logFactor = ComplexBall.sub wp2 (ComplexBall.fromRealBall (psiPositiveInt (wp2, n)), ComplexElem.ln wp2 z)
                    val logTerm = ComplexBall.mul wp2 (ComplexBall.divide wp2 (prefPow, prefFact), logFactor)
                  in
                    ComplexBall.sub prec (logTerm, sum)
                  end
              end
        end
    end

  fun upperGammaComplex (prec : int) (s : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite s) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then
        if RealBall.isPositive (ComplexBall.re s) then gammaComplex prec s
        else ComplexBall.indeterminate
      else if ComplexBall.containsZero z then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          case upperGammaAsympRatio (wp, s, z) of
            SOME ratio =>
              let
                val pref =
                  ComplexElem.exp wp
                    (ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.sub wp (s, ComplexBall.one), ComplexElem.ln wp z), z))
              in
                ComplexBall.mul prec (pref, ratio)
              end
          | NONE =>
              case complexExactRealInt s of
                SOME n =>
                  if IntInf.<= (n, z0) then
                    let
                      val m = IntInf.toInt (IntInf.- (z1, n))
                    in
                      if Int.<= (m, 20000) then
                        let
                          val en = expIntEn wp (m, z)
                          val zn = ComplexElem.pow wp (z, s)
                        in
                          ComplexBall.mul prec (zn, en)
                        end
                      else ComplexBall.indeterminate
                    end
                  else
                    let
                      val zMagReal = Mag.toReal (complexMagUpper z)
                      val extra = Int.min (Int.* (3, prec), Real.ceil (2.2 * zMagReal / ln2Lower))
                      val wp2 = workPrec (prec, extra)
                    in
                      ComplexBall.sub prec (gammaComplex wp2 s, lowerGammaComplex wp2 (s, z))
                    end
              | NONE =>
                  if complexContainsNonPosInt s then ComplexBall.indeterminate
                  else
                    let
                      val zMagReal = Mag.toReal (complexMagUpper z)
                      val extra = Int.min (Int.* (3, prec), Real.ceil (2.2 * zMagReal / ln2Lower))
                      val wp2 = workPrec (prec, extra)
                    in
                      ComplexBall.sub prec (gammaComplex wp2 s, lowerGammaComplex wp2 (s, z))
                    end
        end
    end

  fun upperGammaReal (prec : int) (s : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then
        if RealBall.isPositive s then gammaReal prec s
        else RealBall.indeterminate
      else if RealBall.isPositive x then
        let
          val wp = workPrec (prec, 0)
        in
          RealBall.add prec (ComplexBall.re (upperGammaComplex wp (ComplexBall.fromRealBall s, ComplexBall.fromRealBall x)),
                             RealBall.zero)
        end
      else
        case ballExactInt s of
          SOME n =>
            if IntInf.<= (n, z0) then RealBall.indeterminate
            else
              let
                val wp = workPrec (prec, Int.min (prec, realApproxBits x))
              in
                RealBall.add prec (ComplexBall.re (upperGammaComplex wp (ComplexBall.fromRealBall s, ComplexBall.fromRealBall x)),
                                   RealBall.zero)
              end
        | NONE => RealBall.indeterminate
    end

  fun regGammaP (prec : int) (a : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if not (RealBall.isNonNegative x) then RealBall.indeterminate
      else if RealBall.isZero x then
        if RealBall.isPositive a then RealBall.zero
        else RealBall.indeterminate
      else if ballContainsNonPosInt a then
        case ballExactInt a of
          SOME _ => RealBall.one
        | NONE => RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val aC = ComplexBall.fromRealBall a
          val xC = ComplexBall.fromRealBall x
        in
          case upperGammaAsympRatio (wp, aC, xC) of
            SOME ratio =>
              let
                val pref =
                  RealElem.exp wp
                    (RealBall.sub wp
                      (RealBall.sub wp (RealBall.mul wp (RealBall.sub wp (a, RealBall.one), RealElem.ln wp x), x),
                       lgammaReal wp a))
                val q = RealBall.mul wp (pref, ComplexBall.re ratio)
              in
                RealBall.sub prec (RealBall.one, q)
              end
          | NONE =>
              if RealBall.isPositive a then
                let
                  val extra =
                    if RealBall.gt (x, a) = RealBall.SurelyTrue then
                      Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal (realMagUpper x) / ln2Lower))
                    else 0
                  val wp2 = workPrec (prec, extra)
                  val series = ComplexBall.re (lowerGammaStarSeries (wp2, ComplexBall.fromRealBall a, ComplexBall.fromRealBall x))
                  val pref =
                    RealElem.exp wp2
                      (RealBall.sub wp2 (RealBall.sub wp2 (RealBall.mul wp2 (a, RealElem.ln wp2 x), x),
                                         lgammaReal wp2 (RealBall.add wp2 (a, RealBall.one))))
                in
                  RealBall.mul prec (pref, series)
                end
              else
                let
                  val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal (realMagUpper x) / ln2Lower))
                  val wp2 = workPrec (prec, extra)
                in
                  RealBall.mul prec (lowerGammaReal wp2 (a, x), rgammaReal wp2 a)
                end
        end
    end

  fun regGammaQ (prec : int) (a : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if not (RealBall.isNonNegative x) then RealBall.indeterminate
      else if RealBall.isZero x then
        if RealBall.isPositive a then RealBall.one
        else RealBall.indeterminate
      else if ballContainsNonPosInt a then
        case ballExactInt a of
          SOME _ => RealBall.zero
        | NONE => RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val aC = ComplexBall.fromRealBall a
          val xC = ComplexBall.fromRealBall x
        in
          case upperGammaAsympRatio (wp, aC, xC) of
            SOME ratio =>
              let
                val pref =
                  RealElem.exp wp
                    (RealBall.sub wp
                      (RealBall.sub wp (RealBall.mul wp (RealBall.sub wp (a, RealBall.one), RealElem.ln wp x), x),
                       lgammaReal wp a))
              in
                RealBall.mul prec (pref, ComplexBall.re ratio)
              end
          | NONE =>
              if RealBall.isPositive a then
                let
                  val extra =
                    if RealBall.gt (x, a) = RealBall.SurelyTrue then
                      Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal (realMagUpper x) / ln2Lower))
                    else 0
                  val wp2 = workPrec (prec, extra)
                  val p = regGammaP wp2 (a, x)
                in
                  RealBall.sub prec (RealBall.one, p)
                end
              else
                let
                  val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal (realMagUpper x) / ln2Lower))
                  val wp2 = workPrec (prec, extra)
                in
                  RealBall.mul prec (upperGammaReal wp2 (a, x), rgammaReal wp2 a)
                end
        end
    end

  fun regBetaISeries (wp : int, a : RealBall.t, b : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val aLo = realAbsLower a
      val aHi = realMagUpper a
      val bHi = realMagUpper b
      val xHi = realMagUpper x
      val ab = RealBall.add wp (a, b)
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      fun loop (k, term, sum) =
        if Int.> (k, maxSeriesTerms) then RealBall.indeterminate
        else
          let
            val kBall = RealBall.fromInt k
            val num = RealBall.add wp (ab, kBall)
            val den = RealBall.add wp (RealBall.add wp (a, RealBall.one), kBall)
            val nextTerm = RealBall.mul wp (RealBall.divide wp (RealBall.mul wp (term, num), den), x)
            val nextSum = RealBall.add wp (sum, nextTerm)
            val ratMax =
              Mag.max (Mag.one,
                       Mag.divide (Mag.add (Mag.add (aHi, bHi), Mag.fromInt k),
                                   Mag.add (Mag.add (aLo, Mag.one), Mag.fromInt k)))
            val ratioHi = Mag.mul (ratMax, xHi)
          in
            if Mag.compare (ratioHi, Mag.one) = LESS then
              let
                val tail = Mag.divide (Mag.mul (realMagUpper nextTerm, ratioHi),
                                       Mag.subLower (Mag.one, ratioHi))
                val sumMag = Mag.max (Mag.one, realMagUpper nextSum)
              in
                if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                  RealBall.addError (nextSum, tail)
                else
                  loop (Int.+ (k, 1), nextTerm, nextSum)
              end
            else
              loop (Int.+ (k, 1), nextTerm, nextSum)
          end
      val s = loop (0, RealBall.one, RealBall.one)
      val oneMinusX = subPreserving (wp, RealBall.one, x)
      val logPref =
        RealBall.sub wp
          (RealBall.add wp (RealBall.mul wp (a, RealElem.ln wp x),
                            RealBall.mul wp (b, RealElem.ln wp oneMinusX)),
           RealBall.add wp (RealElem.ln wp a, lbetaReal wp (a, b)))
    in
      RealBall.mul wp (RealElem.exp wp logPref, s)
    end

  fun regBetaI (prec : int) (a : RealBall.t, b : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if not (RealBall.isPositive a) orelse not (RealBall.isPositive b) then
        RealBall.indeterminate
      else if RealBall.lt (x, RealBall.zero) <> RealBall.SurelyFalse orelse
              RealBall.gt (x, RealBall.one) <> RealBall.SurelyFalse then
        RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.one
      else if RealBall.containsZero x orelse RealBall.containsBigFloat (x, BigFloat.one) then
        (* Boundary-straddling inside [0, 1] *)
        let
          val wp = workPrec (prec, 0)
          val lo = realLowerFull x
          val hi = realUpperFull x
          val bLo = if BigFloat.le (lo, BigFloat.zero) then RealBall.zero else regBetaI wp (a, b, RealBall.fromBigFloat lo)
          val bHi = if BigFloat.ge (hi, BigFloat.one) then RealBall.one else regBetaI wp (a, b, RealBall.fromBigFloat hi)
        in
          RealBall.fromInterval prec (RealBall.lower wp bLo, RealBall.upper wp bHi)
        end
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.le (x, halfBall) <> RealBall.SurelyFalse then
            if RealBall.gt (x, halfBall) <> RealBall.SurelyTrue then
              RealBall.add prec (regBetaISeries (wp, a, b, x), RealBall.zero)
            else
              (* Straddles 0.5 *)
              let
                val bLo = regBetaI wp (a, b, RealBall.fromBigFloat (realLowerFull x))
                val bHi = regBetaI wp (a, b, RealBall.fromBigFloat (realUpperFull x))
              in
                RealBall.fromInterval prec (RealBall.lower wp bLo, RealBall.upper wp bHi)
              end
          else
            let
              val oneMinusX = subPreserving (wp, RealBall.one, x)
              val res0 = RealBall.sub wp (RealBall.one, regBetaISeries (wp, b, a, oneMinusX))
              val acc = RealBall.relAccuracyBits res0
            in
              if Int.>= (acc, prec) then RealBall.add prec (res0, RealBall.zero)
              else
                let
                  val extra = Int.min (Int.* (2, prec), Int.+ (Int.- (prec, acc), 32))
                  val wp2 = workPrec (prec, extra)
                  val oneMinusX2 = subPreserving (wp2, RealBall.one, x)
                in
                  RealBall.sub prec (RealBall.one, regBetaISeries (wp2, b, a, oneMinusX2))
                end
            end
        end
    end

  (* ---- Error, Fresnel, Exponential & Trigonometric Integrals ---- *)

  fun erfKummerSeries (wp : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val z2 = ComplexBall.sqr wp z
      val twoZ2 = ComplexBall.mul2Exp (z2, z1)
      val twoZ2Mag = complexMagUpper twoZ2
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      fun loop (k, term, sum) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val kNext = Int.+ (k, 1)
            val den = Int.+ (Int.* (2, kNext), 1)
            val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, twoZ2), ComplexBall.fromInt den)
            val nextSum = ComplexBall.add wp (sum, nextTerm)
            val termMag = complexMagUpper nextTerm
          in
            if Int.> (den, Int.* (2, magApproxBits twoZ2Mag)) andalso
               Mag.compare (Mag.mul2Exp (termMag, z1),
                            Mag.mul (Mag.max (Mag.one, complexMagUpper nextSum), target)) <> GREATER then
              ComplexBall.addError (nextSum, Mag.mul2Exp (termMag, z1))
            else
              loop (kNext, nextTerm, nextSum)
          end
      val s = loop (0, ComplexBall.one, ComplexBall.one)
      val emz2 = ComplexElem.exp wp (ComplexBall.neg z2)
      val pref = ComplexBall.divide wp (ComplexBall.mul2Exp (ComplexBall.mul wp (z, emz2), z1),
                                    ComplexBall.fromRealBall (RealConst.sqrtPi wp))
    in
      ComplexBall.mul wp (pref, s)
    end

  fun erfDirectSeries (wp : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val mz2 = ComplexBall.neg (ComplexBall.sqr wp z)
      val z2Mag = complexMagUpper mz2
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      fun loop (k, powTerm, sum) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val kNext = Int.+ (k, 1)
            val nextPow = ComplexBall.divide wp (ComplexBall.mul wp (powTerm, mz2), ComplexBall.fromInt kNext)
            val term = ComplexBall.divide wp (nextPow, ComplexBall.fromInt (Int.+ (Int.* (2, kNext), 1)))
            val nextSum = ComplexBall.add wp (sum, term)
            val termMag = complexMagUpper term
          in
            if Int.> (kNext, Int.* (2, magApproxBits z2Mag)) andalso
               Mag.compare (Mag.mul2Exp (termMag, z1),
                            Mag.mul (Mag.max (Mag.one, complexMagUpper nextSum), target)) <> GREATER then
              ComplexBall.addError (nextSum, Mag.mul2Exp (termMag, z1))
            else
              loop (kNext, nextPow, nextSum)
          end
      val s = loop (0, ComplexBall.one, ComplexBall.one)
      val pref = ComplexBall.divide wp (ComplexBall.mul2Exp (z, z1),
                                    ComplexBall.fromRealBall (RealConst.sqrtPi wp))
    in
      ComplexBall.mul wp (pref, s)
    end

  (* Asymptotic series for erfc(z) = exp(-z^2)/(sqrt(pi)*z) * sum (-1)^k (2k-1)!!/(2z^2)^k *)
  fun erfcAsymp (wp : int, z : ComplexBall.t) : ComplexBall.t option =
    let
      val xLo = realAbsLower (ComplexBall.re z)
      val yLo = realAbsLower (ComplexBall.im z)
      val yHi = realMagUpper (ComplexBall.im z)
      val zAbsLo = complexAbsLower z
    in
      if Mag.isZero xLo then NONE
      else
        let
          val xApprox = Mag.toReal xLo
          val yApprox = Mag.toReal yLo
          val minSin2 =
            if Mag.compare (xLo, yHi) <> LESS then Mag.one
            else
              let
                val num = Mag.mul2Exp (Mag.mulLower (xLo, yLo), z1)
                val den = Mag.add (Mag.sqr xLo, Mag.sqr yHi)
              in
                Mag.divideLower (num, den)
              end
          val effZ2 = Mag.mul (Mag.sqr zAbsLo, minSin2)
        in
          if Mag.compare (effZ2, Mag.fromReal (1.2 * Real.fromInt wp * ln2Lower + 12.0)) = LESS then NONE
          else if xApprox < 0.0 orelse yApprox < 0.0 then NONE
          else
            let
              val z2InvHalf = ComplexBall.neg (ComplexBall.inv wp (ComplexBall.mul2Exp (ComplexBall.sqr wp z, z1)))
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
              val maxK = Int.min (2000, Int.+ (magApproxBits effZ2, 32))
              fun loop (k, term, sum, prevErr) =
                if Int.> (k, maxK) then NONE
                else
                  let
                    val kNext = Int.+ (k, 1)
                    val nextTerm = ComplexBall.mul wp (term, ComplexBall.mul wp (ComplexBall.fromInt (Int.- (Int.* (2, kNext), 1)), z2InvHalf))
                    val err =
                      if Mag.compare (xLo, yHi) <> LESS then complexMagUpper nextTerm
                      else
                        let
                          val sf = Mag.inv (Mag.sqrtLower (Mag.pow (minSin2, Int.+ (Int.* (2, kNext), 1))))
                        in
                          Mag.mul (complexMagUpper nextTerm, sf)
                        end
                  in
                    if Mag.compare (err, target) <> GREATER then
                      let
                        val sumWithErr = ComplexBall.addError (sum, err)
                        val emz2 = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.sqr wp z))
                        val pref = ComplexBall.divide wp (emz2, ComplexBall.mul wp (ComplexBall.fromRealBall (RealConst.sqrtPi wp), z))
                      in
                        SOME (ComplexBall.mul wp (pref, sumWithErr))
                      end
                    else if Int.> (k, 4) andalso Mag.compare (err, prevErr) = GREATER then
                      NONE
                    else
                      loop (kNext, nextTerm, ComplexBall.add wp (sum, nextTerm), err)
                  end
            in
              loop (0, ComplexBall.one, ComplexBall.one, Mag.posInf)
            end
        end
    end

  fun erfiAsympComplex (wp : int, w : ComplexBall.t) : ComplexBall.t option =
    let
      val xLo = realAbsLower (ComplexBall.re w)
      val yHi = realMagUpper (ComplexBall.im w)
      val wAbsLo = complexAbsLower w
      val w2 = ComplexBall.sqr wp w
      val reW2Lo = realLower64 (ComplexBall.re w2)
    in
      if Mag.isZero xLo orelse Mag.compare (yHi, Mag.mul (xLo, Mag.fromReal 0.55)) = GREATER then NONE
      else if not (BigFloat.isFinite reW2Lo) orelse
              BigFloat.lt (reW2Lo, BigFloat.fromRealExact (3.0 * Real.fromInt wp * ln2Lower + 32.0)) then NONE
      else
        let
          val r2Approx = Mag.toReal (Mag.sqr wAbsLo)
          val maxK = Int.min (2000, Real.floor (0.15 * r2Approx) - 1)
          val w2InvHalf = ComplexBall.inv wp (ComplexBall.mul2Exp (w2, z1))
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
          fun loop (k, term, sum) =
            if Int.> (k, maxK) then NONE
            else
              let
                val kNext = Int.+ (k, 1)
                val nextTerm = ComplexBall.mul wp (term, ComplexBall.mul wp (ComplexBall.fromInt (Int.- (Int.* (2, kNext), 1)), w2InvHalf))
                val rem = Mag.mul2Exp (complexMagUpper nextTerm, z1)
                val reW2Real = BigFloat.toReal (BigFloat.ToNegInf, reW2Lo)
                val expDiff = Real.~ (0.51 * reW2Real)
                val bnd =
                  if expDiff < ~700.0 then Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 20))))
                  else Mag.fromReal (Real.fromInt (Int.+ (kNext, 4)) * Math.exp expDiff)
                val totRem = Mag.add (rem, bnd)
              in
                if Int.>= (kNext, 2) andalso Mag.compare (totRem, target) <> GREATER then
                  let
                    val sumErr = ComplexBall.addError (sum, totRem)
                    val ew2 = ComplexElem.exp wp w2
                    val pref = ComplexBall.divide wp (ew2, ComplexBall.mul wp (ComplexBall.fromRealBall (RealConst.sqrtPi wp), w))
                  in
                    SOME (ComplexBall.mul wp (pref, sumErr))
                  end
                else
                  loop (kNext, nextTerm, ComplexBall.add wp (sum, nextTerm))
              end
        in
          if Int.< (maxK, 2) then NONE else loop (0, ComplexBall.one, ComplexBall.one)
        end
    end

  fun erfReal (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if RealBall.isNegative x then RealBall.neg (erfReal prec (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x then
            case erfcAsymp (wp, ComplexBall.fromRealBall x) of
              SOME cRes => RealBall.sub prec (RealBall.one, ComplexBall.re cRes)
            | NONE => RealBall.add prec (ComplexBall.re (erfKummerSeries (wp, ComplexBall.fromRealBall x)), RealBall.zero)
          else
            RealBall.add prec (ComplexBall.re (erfKummerSeries (wp, ComplexBall.fromRealBall x)), RealBall.zero)
        end
    end

  fun erfcReal (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.one
      else if RealBall.isNegative x then RealBall.sub prec (twoBall, erfcReal (workPrec (prec, 0)) (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x then
            case erfcAsymp (wp, ComplexBall.fromRealBall x) of
              SOME cRes => RealBall.add prec (ComplexBall.re cRes, RealBall.zero)
            | NONE =>
                let
                  val xMag = Mag.toReal (realMagUpper x)
                  val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * xMag * xMag / ln2Lower))
                  val wp2 = workPrec (prec, extra)
                in
                  RealBall.sub prec (RealBall.one, ComplexBall.re (erfKummerSeries (wp2, ComplexBall.fromRealBall x)))
                end
          else
            RealBall.sub prec (RealBall.one, ComplexBall.re (erfKummerSeries (wp, ComplexBall.fromRealBall x)))
        end
    end

  fun erfiReal (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if RealBall.isNegative x then RealBall.neg (erfiReal prec (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
          val z = ComplexBall.fromRealBall x
        in
          if RealBall.isPositive x then
            case erfiAsympComplex (wp, z) of
              SOME cRes => RealBall.add prec (ComplexBall.re cRes, RealBall.zero)
            | NONE =>
                let
                  val iz = ComplexBall.mulI z
                in
                  RealBall.add prec (ComplexBall.im (erfDirectSeries (wp, iz)), RealBall.zero)
                end
          else
            RealBall.add prec (ComplexBall.im (erfDirectSeries (wp, ComplexBall.mulI z)), RealBall.zero)
        end
    end

  fun erfcComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then ComplexBall.fromRealBall (erfcReal prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if RealBall.isNegative x then
            ComplexBall.sub prec (twoCBall, erfcComplex (workPrec (prec, 0)) (ComplexBall.neg z))
          else
            case (if RealBall.isPositive x then erfcAsymp (wp, z) else NONE) of
              SOME cRes => ComplexBall.add prec (cRes, ComplexBall.zero)
            | NONE =>
                if RealBall.isPositive y then
                  let
                    val w = ComplexBall.neg (ComplexBall.mulI z)
                  in
                    case erfiAsympComplex (wp, w) of
                      SOME erfiVal => ComplexBall.sub prec (ComplexBall.one, ComplexBall.mulI erfiVal)
                    | NONE =>
                        let
                          val xMag = Mag.toReal (realMagUpper x)
                          val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * xMag * xMag / ln2Lower))
                          val wp2 = workPrec (prec, extra)
                          val erfVal =
                            if Mag.compare (realMagUpper x, realAbsLower y) <> LESS then
                              erfKummerSeries (wp2, z)
                            else
                              erfDirectSeries (wp2, z)
                        in
                          ComplexBall.sub prec (ComplexBall.one, erfVal)
                        end
                  end
                else if RealBall.isNegative y then
                  ComplexBall.conj (erfcComplex prec (ComplexBall.conj z))
                else
                  let
                    val xMag = Mag.toReal (realMagUpper x)
                    val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * xMag * xMag / ln2Lower))
                    val wp2 = workPrec (prec, extra)
                  in
                    ComplexBall.sub prec (ComplexBall.one, erfKummerSeries (wp2, z))
                  end
        end
    end

  fun erfComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then ComplexBall.fromRealBall (erfReal prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if RealBall.isNegative x then ComplexBall.neg (erfComplex prec (ComplexBall.neg z))
          else
            case (if RealBall.isPositive x then erfcAsymp (wp, z) else NONE) of
              SOME cRes => ComplexBall.sub prec (ComplexBall.one, cRes)
            | NONE =>
                if RealBall.isPositive y then
                  let
                    val w = ComplexBall.neg (ComplexBall.mulI z)
                  in
                    case erfiAsympComplex (wp, w) of
                      SOME erfiVal => ComplexBall.mul prec (ComplexBall.i, erfiVal)
                    | NONE =>
                        if Mag.compare (realMagUpper x, realAbsLower y) <> LESS then
                          ComplexBall.add prec (erfKummerSeries (wp, z), ComplexBall.zero)
                        else
                          let
                            val xMag = Mag.toReal (realMagUpper x)
                            val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * xMag * xMag / ln2Lower))
                          in
                            ComplexBall.add prec (erfDirectSeries (workPrec (prec, extra), z), ComplexBall.zero)
                          end
                  end
                else if RealBall.isNegative y then
                  ComplexBall.conj (erfComplex prec (ComplexBall.conj z))
                else
                  ComplexBall.add prec (erfKummerSeries (wp, z), ComplexBall.zero)
        end
    end

  fun erfiComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then ComplexBall.fromRealBall (erfiReal prec (ComplexBall.re z))
      else ComplexBall.divI (erfComplex prec (ComplexBall.mulI z))
    end

  fun erfinvSeed (y : real) : real =
    let
      val ay = Real.abs y
      val w = Real.~ (Math.ln (Real.max (1e~300, (1.0 - ay) * (1.0 + ay))))
      val x0 =
        if w < 5.0 then
          let
            val w1 = w - 2.5
            val p = (((((((2.81022636e~8 * w1 + 3.43273939e~7) * w1 - 3.5233877e~6) * w1
                       - 4.39150654e~6) * w1 + 0.00021858087) * w1 - 0.00125372503) * w1
                     - 0.00417768164) * w1 + 0.246640727) * w1 + 1.50140941
          in
            y * p
          end
        else
          let
            val s = Math.sqrt w - 3.0
            val p = (((((((~0.000200214257 * s + 0.000100950558) * s + 0.00134934322) * s
                       - 0.00367342844) * s + 0.00573950773) * s - 0.0076224613) * s
                     + 0.00943887047) * s + 1.00167406) * s + 2.83297682
          in
            (if y < 0.0 then ~1.0 else 1.0) * p
          end
    in
      if Real.isFinite x0 then x0 else (if y < 0.0 then ~0.5 else 0.5)
    end

  fun erfcinvSeed (y : real) : real =
    if y >= 0.1 then erfinvSeed (1.0 - y)
    else if y > 0.0 then
      let
        val l = Real.~ (Math.ln y) - 0.5 * Math.ln (piUpper)
        val x0 = if l > 2.0 then Math.sqrt (l - 0.5 * Math.ln l) else 1.5
      in
        if Real.isFinite x0 then x0 else 10.0
      end
    else 20.0

  (* Certified inverse of erfc(x) = y for BigFloat y in (0, 1] *)
  fun erfcinvPoint (wp : int, y : BigFloat.t) : RealBall.t =
    let
      val yBall = RealBall.fromBigFloat y
      val seed =
        let
          val yReal = BigFloat.toReal (BigFloat.ToNearestEven, y)
        in
          if yReal > 1e~290 then BigFloat.fromRealExact (erfcinvSeed yReal)
          else
            (* Huge x from -ln(y) *)
            let
              val lnY = RealElem.ln 64 yBall
              val negL = RealBall.neg (RealBall.add 64 (lnY, RealBall.mul2Exp (RealElem.ln 64 (RealConst.pi 64), IntInf.~ z1)))
              val xApprox = RealBall.sqrt 64 (RealBall.sub 64 (negL, RealBall.mul2Exp (RealElem.ln 64 negL, IntInf.~ z1)))
            in
              RealBall.mid xApprox
            end
        end
      fun refineStep (p, xMid) =
        let
          val pWork = Int.min (BigFloat.maxPrecBits, Int.+ (p, 24))
          val xBall = RealBall.fromBigFloat xMid
          val halfSqrtPi = RealBall.mul2Exp (RealConst.sqrtPi pWork, IntInf.~ z1)
          (* Solve ln(erfc(x)) = ln(y) if |y| < 2^(-100), else erfc(x) = y *)
          val useLog =
            case Mag.toManExp (BigFloat.magUpper y) of
              SOME {exp, ...} => IntInf.compare (exp, IntInf.fromInt ~100) = LESS
            | NONE => false
          val delta =
            if useLog then
              let
                val ex = erfcReal pWork xBall
                val f = RealBall.sub pWork (RealElem.ln pWork ex, RealElem.ln pWork yBall)
                val deriv = RealBall.neg (RealBall.divide pWork (RealElem.exp pWork (RealBall.neg (RealBall.sqr pWork xBall)),
                                                                  RealBall.mul pWork (halfSqrtPi, ex)))
                val d = RealBall.divide pWork (f, deriv)
              in
                RealBall.mid d
              end
            else
              let
                val ex = erfcReal pWork xBall
                val f = RealBall.sub pWork (ex, yBall)
                val ex2 = RealElem.exp pWork (RealBall.sqr pWork xBall)
                val d = RealBall.neg (RealBall.mul pWork (f, RealBall.mul pWork (halfSqrtPi, ex2)))
                val denom = RealBall.add pWork (RealBall.one, RealBall.mul pWork (xBall, d))
              in
                RealBall.mid (RealBall.divide pWork (d, denom))
              end
        in
          (BigFloat.sub (pWork, BigFloat.ToNearestEven, xMid, delta), BigFloat.magUpper delta)
        end
      val useLogTop =
        case Mag.toManExp (BigFloat.magUpper y) of
          SOME {exp, ...} => IntInf.compare (exp, IntInf.fromInt ~100) = LESS
        | NONE => false
      fun iter (p, stepK, xMid) =
        let
          val (xNext, dMag) = refineStep (p, xMid)
          val xScale = Mag.max (Mag.one, BigFloat.magUpper xNext)
          val targetShift = if Int.>= (p, wp) then Int.max (16, Int.- (wp, 16))
                            else Int.max (16, Int.- (Int.quot (p, 2), 4))
          val tol = Mag.mul (xScale, Mag.from2Exp (IntInf.fromInt (Int.~ targetShift)))
        in
          if Mag.compare (dMag, tol) <> GREATER orelse Int.>= (stepK, 8) then
            if Int.>= (p, wp) then xNext
            else iter (Int.min (wp, Int.* (if useLogTop then 2 else 3, p)), 0, xNext)
          else
            iter (p, Int.+ (stepK, 1), xNext)
        end
      val xEst = iter (48, 0, seed)
      (* Certified bracketing around xEst *)
      fun certify (shiftBits, tries) =
        if Int.> (tries, 36) orelse Int.< (shiftBits, 4) then RealBall.indeterminate
        else
          let
            val eps =
              let
                val b0 = BigFloat.magUpper xEst
                val e0 = case Mag.toManExp b0 of SOME {exp, ...} => exp | NONE => z0
              in
                BigFloat.from2Exp (IntInf.- (e0, IntInf.fromInt shiftBits))
              end
            val xLo = BigFloat.sub (wp, BigFloat.ToNegInf, xEst, eps)
            val xHi = BigFloat.add (wp, BigFloat.ToPosInf, xEst, eps)
            val cLo = erfcReal wp (RealBall.fromBigFloat xLo)
            val cHi = erfcReal wp (RealBall.fromBigFloat xHi)
          in
            (* erfc is strictly decreasing, so need erfc(xLo) > y > erfc(xHi) *)
            if RealBall.gt (cLo, yBall) = RealBall.SurelyTrue andalso
               RealBall.lt (cHi, yBall) = RealBall.SurelyTrue then
              RealBall.fromInterval wp (xLo, xHi)
            else
              certify (Int.- (shiftBits, 6), Int.+ (tries, 1))
          end
    in
      if BigFloat.equal (y, BigFloat.one) then RealBall.zero
      else certify (Int.- (wp, 12), 0)
    end

  fun erfinvPoint (wp : int, y : BigFloat.t) : RealBall.t =
    if BigFloat.isZero y then RealBall.zero
    else if BigFloat.lt (y, BigFloat.zero) then
      RealBall.neg (erfinvPoint (wp, BigFloat.neg y))
    else if BigFloat.gt (y, BigFloat.from2Exp (IntInf.~ z1)) then
      let
        val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength y, 64)))
        val omY = RealBall.sub pSub (RealBall.one, RealBall.fromBigFloat y)
        val lo = erfcinvPoint (wp, realUpperFull omY)
        val hi = erfcinvPoint (wp, realLowerFull omY)
      in
        RealBall.fromInterval wp (RealBall.lower wp lo, RealBall.upper wp hi)
      end
    else
      let
        val yBall = RealBall.fromBigFloat y
        val seed =
          let
            val yReal = BigFloat.toReal (BigFloat.ToNearestEven, y)
          in
            if yReal > 1e~290 then BigFloat.fromRealExact (erfinvSeed yReal)
            else RealBall.mid (RealBall.mul 64 (RealBall.mul2Exp (RealConst.sqrtPi 64, IntInf.~ z1), yBall))
          end
        fun refineStep (p, xMid) =
          let
            val pWork = Int.min (BigFloat.maxPrecBits, Int.+ (p, 24))
            val xBall = RealBall.fromBigFloat xMid
            val halfSqrtPi = RealBall.mul2Exp (RealConst.sqrtPi pWork, IntInf.~ z1)
            val f = RealBall.sub pWork (erfReal pWork xBall, yBall)
            val ex2 = RealElem.exp pWork (RealBall.sqr pWork xBall)
            val d = RealBall.mul pWork (f, RealBall.mul pWork (halfSqrtPi, ex2))
            val denom = RealBall.sub pWork (RealBall.one, RealBall.mul pWork (xBall, d))
            val delta = RealBall.mid (RealBall.divide pWork (d, denom))
          in
            (BigFloat.sub (pWork, BigFloat.ToNearestEven, xMid, delta), BigFloat.magUpper delta)
          end
        fun iter (p, stepK, xMid) =
          let
            val (xNext, dMag) = refineStep (p, xMid)
            val xScale = BigFloat.magUpper xNext
            val targetShift = if Int.>= (p, wp) then Int.max (16, Int.- (wp, 16))
                              else Int.max (16, Int.- (Int.quot (p, 2), 4))
            val tol = Mag.mul (xScale, Mag.from2Exp (IntInf.fromInt (Int.~ targetShift)))
          in
            if Mag.compare (dMag, tol) <> GREATER orelse Int.>= (stepK, 8) then
              if Int.>= (p, wp) then xNext
              else iter (Int.min (wp, Int.* (3, p)), 0, xNext)
            else
              iter (p, Int.+ (stepK, 1), xNext)
          end
        val xEst = iter (48, 0, seed)
        fun certify (shiftBits, tries) =
          if Int.> (tries, 36) orelse Int.< (shiftBits, 4) then RealBall.indeterminate
          else
            let
              val e0 = case Mag.toManExp (BigFloat.magUpper xEst) of SOME {exp, ...} => exp | NONE => z0
              val eps = BigFloat.from2Exp (IntInf.- (e0, IntInf.fromInt shiftBits))
              val xLo = BigFloat.sub (wp, BigFloat.ToNegInf, xEst, eps)
              val xHi = BigFloat.add (wp, BigFloat.ToPosInf, xEst, eps)
              val eLo = erfReal wp (RealBall.fromBigFloat xLo)
              val eHi = erfReal wp (RealBall.fromBigFloat xHi)
            in
              if RealBall.lt (eLo, yBall) = RealBall.SurelyTrue andalso
                 RealBall.gt (eHi, yBall) = RealBall.SurelyTrue then
                RealBall.fromInterval wp (xLo, xHi)
              else
                certify (Int.- (shiftBits, 6), Int.+ (tries, 1))
            end
      in
        certify (Int.- (wp, 12), 0)
      end

  fun erfinv (prec : int) (y : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite y) then RealBall.indeterminate
      else if RealBall.le (y, RealBall.negOne) <> RealBall.SurelyFalse orelse
              RealBall.ge (y, RealBall.one) <> RealBall.SurelyFalse then
        RealBall.indeterminate
      else if RealBall.isZero y then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isExact y then
            RealBall.add prec (erfinvPoint (wp, RealBall.mid y), RealBall.zero)
          else
            let
              val xLo = erfinvPoint (wp, realLowerFull y)
              val xHi = erfinvPoint (wp, realUpperFull y)
            in
              RealBall.fromInterval prec (RealBall.lower wp xLo, RealBall.upper wp xHi)
            end
        end
    end

  fun erfcinv (prec : int) (y : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite y) then RealBall.indeterminate
      else if RealBall.le (y, RealBall.zero) <> RealBall.SurelyFalse orelse
              RealBall.ge (y, twoBall) <> RealBall.SurelyFalse then
        RealBall.indeterminate
      else if RealBall.eq (y, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
          fun evalPoint pt =
            if BigFloat.le (pt, BigFloat.one) then erfcinvPoint (wp, pt)
            else
              let
                val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength pt, 64)))
                val twoMinus = RealBall.sub pSub (twoBall, RealBall.fromBigFloat pt)
                val r1 = erfcinvPoint (wp, realUpperFull twoMinus)
                val r2 = erfcinvPoint (wp, realLowerFull twoMinus)
              in
                RealBall.neg (RealBall.fromInterval wp (RealBall.lower wp r1, RealBall.upper wp r2))
              end
        in
          if RealBall.isExact y then
            RealBall.add prec (evalPoint (RealBall.mid y), RealBall.zero)
          else
            let
              val xHi = evalPoint (realLowerFull y)
              val xLo = evalPoint (realUpperFull y)
            in
              RealBall.fromInterval prec (RealBall.lower wp xLo, RealBall.upper wp xHi)
            end
        end
    end

  (* ---- Fresnel S(x) and C(x) ---- *)

  fun fresnelSC (prec : int) (x : RealBall.t) : RealBall.t * RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then (RealBall.indeterminate, RealBall.indeterminate)
      else if RealBall.isZero x then (RealBall.zero, RealBall.zero)
      else if RealBall.isNegative x then
        let
          val (s, c) = fresnelSC prec (RealBall.neg x)
        in
          (RealBall.neg s, RealBall.neg c)
        end
      else
        let
          val wp = workPrec (prec, 0)
          val xMag = realMagUpper x
          val uApprox = halfPiUpper * (let val r = Mag.toReal xMag in r * r end)
        in
          if RealBall.isPositive x andalso Mag.isFinite xMag andalso
             uApprox > 1.2 * Real.fromInt wp * ln2Lower + 16.0 then
            let
              val xLo = realAbsLower x
              val piX2 = RealBall.mul wp (RealConst.pi wp, RealBall.sqr wp x)
              val piX2Inv = RealBall.inv wp piX2
              val piX2Lo = Mag.mul (Mag.fromReal piUpper, Mag.sqr xLo)
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
              val maxM = Int.min (2000, Int.+ (magApproxBits piX2Lo, 32))
              fun loop (m, term, sumF, sumG) =
                if Int.> (m, maxM) then NONE
                else
                  let
                    val termMag = realMagUpper term
                  in
                    if Int.>= (m, 2) andalso Int.rem (m, 2) = 0 andalso
                       Mag.compare (termMag, target) <> GREATER then
                      SOME (RealBall.addError (sumF, termMag), RealBall.addError (sumG, termMag))
                    else
                      let
                        val kNext = Int.+ (m, 1)
                        val factor = RealBall.fromInt (Int.- (Int.* (2, kNext), 1))
                        val nextTerm = RealBall.divide wp (RealBall.mul wp (term, factor), piX2)
                        val isEven = Int.rem (kNext, 2) = 0
                        val sgnTerm =
                          if isEven then
                            if Int.rem (Int.quot (kNext, 2), 2) = 0 then nextTerm else RealBall.neg nextTerm
                          else
                            if Int.rem (Int.quot (Int.- (kNext, 1), 2), 2) = 0 then nextTerm else RealBall.neg nextTerm
                      in
                        if isEven then loop (kNext, nextTerm, RealBall.add wp (sumF, sgnTerm), sumG)
                        else loop (kNext, nextTerm, sumF, RealBall.add wp (sumG, sgnTerm))
                      end
                  end
            in
              case loop (0, RealBall.one, RealBall.one, RealBall.zero) of
                SOME (fSum, gSum) =>
                  let
                    val piXInv = RealBall.inv wp (RealBall.mul wp (RealConst.pi wp, x))
                    val f = RealBall.mul wp (piXInv, fSum)
                    val g = RealBall.mul wp (piXInv, gSum)
                    val halfX2 = RealBall.mul2Exp (RealBall.sqr wp x, IntInf.~ z1)
                    val (sArg, cArg) = RealElem.sinCosPi wp halfX2
                    val sRes = RealBall.sub prec (halfBall,
                                 RealBall.add wp (RealBall.mul wp (f, cArg), RealBall.mul wp (g, sArg)))
                    val cRes = RealBall.add prec (halfBall,
                                 RealBall.sub wp (RealBall.mul wp (f, sArg), RealBall.mul wp (g, cArg)))
                  in
                    (sRes, cRes)
                  end
              | NONE =>
                  let
                    val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * uApprox / ln2Lower))
                  in
                    fresnelSC (workPrec (prec, extra)) x
                  end
            end
          else
            let
              val extra =
                if uApprox > 10000.0 then Int.* (2, prec)
                else Int.min (Int.* (2, prec), Real.ceil (1.5 * uApprox / ln2Lower))
              val wp2 = workPrec (prec, extra)
              val x2 = RealBall.sqr wp2 x
              val u = RealBall.mul wp2 (RealConst.halfPi wp2, x2)
              val u2 = RealBall.sqr wp2 u
              val uMag = realMagUpper u
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp2, 12))))
              (* S(x) = x * u * sum (-1)^k u^(2k) / ((2k+1)! * (4k+3))
                 C(x) = x * sum (-1)^k u^(2k) / ((2k)! * (4k+1)) *)
              fun loop (k, uPow, sSum, cSum) =
                if Int.> (k, maxSeriesTerms) then (RealBall.indeterminate, RealBall.indeterminate)
                else
                  let
                    val kNext = Int.+ (k, 1)
                    val m2 = Int.* (2, kNext)
                    val nextUPow =
                      RealBall.neg (RealBall.divide wp2 (RealBall.mul wp2 (uPow, u2),
                                                        RealBall.fromInt (Int.* (Int.- (m2, 1), m2))))
                    val cTerm = RealBall.divide wp2 (nextUPow, RealBall.fromInt (Int.+ (Int.* (4, kNext), 1)))
                    val sTerm = RealBall.divide wp2 (nextUPow,
                                  RealBall.fromInt (Int.* (Int.+ (m2, 1), Int.+ (Int.* (4, kNext), 3))))
                    val nextCSum = RealBall.add wp2 (cSum, cTerm)
                    val nextSSum = RealBall.add wp2 (sSum, sTerm)
                    val boundS = Mag.mul2Exp (realMagUpper sTerm, z1)
                    val boundC = Mag.mul2Exp (realMagUpper cTerm, z1)
                  in
                    if Int.> (m2, Int.* (2, magApproxBits uMag)) andalso
                       Mag.compare (boundS, Mag.mul (Mag.max (Mag.one, realMagUpper nextSSum), target)) <> GREATER andalso
                       Mag.compare (boundC, Mag.mul (Mag.max (Mag.one, realMagUpper nextCSum), target)) <> GREATER then
                      (RealBall.addError (nextSSum, boundS), RealBall.addError (nextCSum, boundC))
                    else
                      loop (kNext, nextUPow, nextSSum, nextCSum)
                  end
              val third = RealBall.fromRational wp2 (Rational.make (z1, IntInf.fromInt 3))
              val (sSeries, cSeries) = loop (0, RealBall.one, third, RealBall.one)
              val sRes = RealBall.mul prec (RealBall.mul wp2 (x, u), sSeries)
              val cRes = RealBall.mul prec (x, cSeries)
            in
              (sRes, cRes)
            end
        end
    end

  fun fresnelS (prec : int) (x : RealBall.t) : RealBall.t = #1 (fresnelSC prec x)
  fun fresnelC (prec : int) (x : RealBall.t) : RealBall.t = #2 (fresnelSC prec x)

  (* ---- Exponential, Logarithmic & Trigonometric Integrals ---- *)

  fun expIntEi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) orelse RealBall.containsZero x then RealBall.indeterminate
      else if RealBall.isNegative x then
        RealBall.neg (RealBall.add prec (ComplexBall.re (expIntE1 (workPrec (prec, 0)) (ComplexBall.fromRealBall (RealBall.neg x))),
                                        RealBall.zero))
      else
        let
          val wp = workPrec (prec, 0)
        in
          case expIntEiAsympPos (wp, x) of
            SOME ratio =>
              RealBall.mul prec (RealBall.divide wp (RealElem.exp wp x, x), ratio)
          | NONE =>
              let
                val xMag = realMagUpper x
                val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
                fun loop (k, powTerm, sum) =
                  if Int.> (k, maxSeriesTerms) then RealBall.indeterminate
                  else
                    let
                      val kNext = Int.+ (k, 1)
                      val nextPow = RealBall.divide wp (RealBall.mul wp (powTerm, x), RealBall.fromInt kNext)
                      val term = RealBall.divide wp (nextPow, RealBall.fromInt kNext)
                      val nextSum = RealBall.add wp (sum, term)
                      val tMag = realMagUpper term
                    in
                      if Int.> (kNext, Int.* (2, magApproxBits xMag)) andalso
                         Mag.compare (Mag.mul2Exp (tMag, z1),
                                      Mag.mul (Mag.max (Mag.one, realMagUpper nextSum), target)) <> GREATER then
                        RealBall.addError (nextSum, Mag.mul2Exp (tMag, z1))
                      else
                        loop (kNext, nextPow, nextSum)
                    end
                val base = RealBall.add wp (RealConst.eulerGamma wp, RealElem.ln wp x)
              in
                RealBall.add prec (base, loop (0, RealBall.one, RealBall.zero))
              end
        end
    end

  fun logIntLi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) orelse not (RealBall.isPositive x) orelse
         RealBall.containsBigFloat (x, BigFloat.one) then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val dx = subPreserving (wp, x, RealBall.one)
          val lnx =
            if Mag.compare (realMagUpper dx, Mag.fromReal 0.25) <> GREATER then
              RealElem.log1p wp dx
            else
              RealElem.ln wp x
        in
          expIntEi prec lnx
        end
    end

  fun siCiAsymp (wp : int, x : RealBall.t) : (RealBall.t * RealBall.t) option =
    let
      val xLo = realAbsLower x
    in
      if Mag.compare (xLo, Mag.fromReal (1.2 * Real.fromInt wp * ln2Lower + 16.0)) = LESS then NONE
      else
        let
          val xInv = RealBall.inv wp x
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
          val maxM = Int.min (2000, Int.+ (magApproxBits xLo, 32))
          fun loop (m, term, fSum, gSum) =
            if Int.> (m, maxM) then NONE
            else
              let
                val tMag = realMagUpper term
              in
                if Int.>= (m, 2) andalso Int.rem (m, 2) = 0 andalso
                   Mag.compare (tMag, target) <> GREATER then
                  SOME (RealBall.addError (fSum, tMag), RealBall.addError (gSum, tMag))
                else
                  let
                    val mNext = Int.+ (m, 1)
                    val nextTerm = RealBall.mul wp (RealBall.mul wp (term, RealBall.fromInt mNext), xInv)
                    val isEven = Int.rem (mNext, 2) = 0
                    val sgnTerm =
                      if isEven then
                        if Int.rem (Int.quot (mNext, 2), 2) = 0 then nextTerm else RealBall.neg nextTerm
                      else
                        if Int.rem (Int.quot (Int.- (mNext, 1), 2), 2) = 0 then nextTerm else RealBall.neg nextTerm
                  in
                    if isEven then loop (mNext, nextTerm, RealBall.add wp (fSum, sgnTerm), gSum)
                    else loop (mNext, nextTerm, fSum, RealBall.add wp (gSum, sgnTerm))
                  end
              end
          in
            case loop (0, xInv, xInv, RealBall.zero) of
            SOME (f, g) =>
              let
                val (sx, cx) = RealElem.sinCos wp x
                val si = RealBall.sub wp (RealConst.halfPi wp,
                           RealBall.add wp (RealBall.mul wp (f, cx), RealBall.mul wp (g, sx)))
                val ci = RealBall.sub wp (RealBall.mul wp (f, sx), RealBall.mul wp (g, cx))
              in
                SOME (si, ci)
              end
          | NONE => NONE
        end
    end

  fun sinIntSi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if RealBall.isNegative x then RealBall.neg (sinIntSi prec (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
        in
          case (if RealBall.isPositive x then siCiAsymp (wp, x) else NONE) of
            SOME (si, _) => RealBall.add prec (si, RealBall.zero)
          | NONE =>
              let
                val xMag = realMagUpper x
                val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal xMag / ln2Lower))
                val wp2 = workPrec (prec, extra)
                val mx2 = RealBall.neg (RealBall.sqr wp2 x)
                val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp2, 12))))
                fun loop (k, powTerm, sum) =
                  if Int.> (k, maxSeriesTerms) then RealBall.indeterminate
                  else
                    let
                      val kNext = Int.+ (k, 1)
                      val d1 = Int.* (2, kNext)
                      val d2 = Int.+ (d1, 1)
                      val nextPow = RealBall.divide wp2 (RealBall.mul wp2 (powTerm, mx2), RealBall.fromInt (Int.* (d1, d2)))
                      val term = RealBall.divide wp2 (nextPow, RealBall.fromInt d2)
                      val nextSum = RealBall.add wp2 (sum, term)
                      val tMag = realMagUpper term
                    in
                      if Int.> (d2, Int.* (2, magApproxBits xMag)) andalso
                         Mag.compare (Mag.mul2Exp (tMag, z1),
                                      Mag.mul (Mag.max (Mag.one, realMagUpper nextSum), target)) <> GREATER then
                        RealBall.addError (nextSum, Mag.mul2Exp (tMag, z1))
                      else
                        loop (kNext, nextPow, nextSum)
                    end
              in
                RealBall.add prec (loop (0, x, x), RealBall.zero)
              end
        end
    end

  fun cosIntCi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) orelse not (RealBall.isPositive x) then RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          case siCiAsymp (wp, x) of
            SOME (_, ci) => RealBall.add prec (ci, RealBall.zero)
          | NONE =>
              let
                val xMag = realMagUpper x
                val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * Mag.toReal xMag / ln2Lower))
                val wp2 = workPrec (prec, extra)
                val mx2 = RealBall.neg (RealBall.sqr wp2 x)
                val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp2, 12))))
                fun loop (k, powTerm, sum) =
                  if Int.> (k, maxSeriesTerms) then RealBall.indeterminate
                  else
                    let
                      val kNext = Int.+ (k, 1)
                      val d1 = Int.- (Int.* (2, kNext), 1)
                      val d2 = Int.* (2, kNext)
                      val nextPow = RealBall.divide wp2 (RealBall.mul wp2 (powTerm, mx2), RealBall.fromInt (Int.* (d1, d2)))
                      val term = RealBall.divide wp2 (nextPow, RealBall.fromInt d2)
                      val nextSum = RealBall.add wp2 (sum, term)
                      val tMag = realMagUpper term
                    in
                      if Int.> (d2, Int.* (2, magApproxBits xMag)) andalso
                         Mag.compare (Mag.mul2Exp (tMag, z1),
                                      Mag.mul (Mag.max (Mag.one, realMagUpper nextSum), target)) <> GREATER then
                        RealBall.addError (nextSum, Mag.mul2Exp (tMag, z1))
                      else
                        loop (kNext, nextPow, nextSum)
                    end
                val base = RealBall.add wp2 (RealConst.eulerGamma wp2, RealElem.ln wp2 x)
              in
                RealBall.add prec (base, loop (0, RealBall.one, RealBall.zero))
              end
        end
    end

  fun sinhIntShi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if RealBall.isNegative x then RealBall.neg (sinhIntShi prec (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
        in
          case (if RealBall.isPositive x then expIntEiAsympPos (wp, x) else NONE) of
            SOME _ =>
              let
                val eiPos = expIntEi wp x
                val e1Pos = ComplexBall.re (expIntE1 wp (ComplexBall.fromRealBall x))
              in
                RealBall.mul2Exp (RealBall.add prec (eiPos, e1Pos), IntInf.~ z1)
              end
          | NONE =>
              let
                val xMag = realMagUpper x
                val x2 = RealBall.sqr wp x
                val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
                fun loop (k, powTerm, sum) =
                  if Int.> (k, maxSeriesTerms) then RealBall.indeterminate
                  else
                    let
                      val kNext = Int.+ (k, 1)
                      val d1 = Int.* (2, kNext)
                      val d2 = Int.+ (d1, 1)
                      val nextPow = RealBall.divide wp (RealBall.mul wp (powTerm, x2), RealBall.fromInt (Int.* (d1, d2)))
                      val term = RealBall.divide wp (nextPow, RealBall.fromInt d2)
                      val nextSum = RealBall.add wp (sum, term)
                      val tMag = realMagUpper term
                    in
                      if Int.> (d2, Int.* (2, magApproxBits xMag)) andalso
                         Mag.compare (Mag.mul2Exp (tMag, z1),
                                      Mag.mul (Mag.max (Mag.one, realMagUpper nextSum), target)) <> GREATER then
                        RealBall.addError (nextSum, Mag.mul2Exp (tMag, z1))
                      else
                        loop (kNext, nextPow, nextSum)
                    end
              in
                RealBall.add prec (loop (0, x, x), RealBall.zero)
              end
        end
    end

  fun coshIntChi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) orelse not (RealBall.isPositive x) then RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          case expIntEiAsympPos (wp, x) of
            SOME _ =>
              let
                val eiPos = expIntEi wp x
                val e1Pos = ComplexBall.re (expIntE1 wp (ComplexBall.fromRealBall x))
              in
                RealBall.mul2Exp (RealBall.sub prec (eiPos, e1Pos), IntInf.~ z1)
              end
          | NONE =>
              let
                val xMag = realMagUpper x
                val x2 = RealBall.sqr wp x
                val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
                fun loop (k, powTerm, sum) =
                  if Int.> (k, maxSeriesTerms) then RealBall.indeterminate
                  else
                    let
                      val kNext = Int.+ (k, 1)
                      val d1 = Int.- (Int.* (2, kNext), 1)
                      val d2 = Int.* (2, kNext)
                      val nextPow = RealBall.divide wp (RealBall.mul wp (powTerm, x2), RealBall.fromInt (Int.* (d1, d2)))
                      val term = RealBall.divide wp (nextPow, RealBall.fromInt d2)
                      val nextSum = RealBall.add wp (sum, term)
                      val tMag = realMagUpper term
                    in
                      if Int.> (d2, Int.* (2, magApproxBits xMag)) andalso
                         Mag.compare (Mag.mul2Exp (tMag, z1),
                                      Mag.mul (Mag.max (Mag.one, realMagUpper nextSum), target)) <> GREATER then
                        RealBall.addError (nextSum, Mag.mul2Exp (tMag, z1))
                      else
                        loop (kNext, nextPow, nextSum)
                    end
                val base = RealBall.add wp (RealConst.eulerGamma wp, RealElem.ln wp x)
              in
                RealBall.add prec (base, loop (0, RealBall.one, RealBall.zero))
              end
        end
    end

  (* ---- M8: Zeta, Hurwitz Zeta, Dirichlet Eta, Polylogarithm, Clausen ---- *)

  fun ballHasAnyInt (x : RealBall.t) : bool =
    if not (RealBall.isFinite x) then true
    else
      let
        val mx = RealBall.mid x
        val p = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (BigFloat.bitLength mx, 64)))
        val lo = RealBall.lower p x
        val hi = RealBall.upper p x
      in
        if BigFloat.isInf lo orelse BigFloat.isInf hi then true
        else IntInf.<= (BigFloat.ceil lo, BigFloat.floor hi)
      end

  fun ballHasPosInt (x : RealBall.t) : bool =
    if not (RealBall.isFinite x) then true
    else if RealBall.isNonPositive x then false
    else
      let
        val mx = RealBall.mid x
        val p = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (BigFloat.bitLength mx, 64)))
        val lo = RealBall.lower p x
        val hi = RealBall.upper p x
      in
        if BigFloat.isInf lo orelse BigFloat.isInf hi then true
        else
          let
            val cLo = BigFloat.ceil lo
            val fHi = BigFloat.floor hi
          in
            IntInf.<= (cLo, fHi) andalso IntInf.>= (fHi, z1)
          end
      end

  fun complexContainsAnyInt (z : ComplexBall.t) : bool =
    RealBall.containsZero (ComplexBall.im z) andalso ballHasAnyInt (ComplexBall.re z)

  fun complexContainsPosInt (z : ComplexBall.t) : bool =
    RealBall.containsZero (ComplexBall.im z) andalso ballHasPosInt (ComplexBall.re z)

  fun complexContainsOne (z : ComplexBall.t) : bool =
    ComplexBall.contains (z, ComplexBall.one)

  (* Johansson (2015) Euler-Maclaurin remainder bound for Hurwitz zeta:
     |R_{N, M}(s, a)| <= 2*pi / (2*pi)^(2M) * |(s)_{2M}| / |U|_lo^(sigma + 2M - 1) * exp(|t| * theta_0)
     where U = a + N has Re(U) > 0 and sigma + 2M >= 2. *)
  fun hurwitzRemBound (s : ComplexBall.t, u : ComplexBall.t, mOrder : int) : Mag.t =
    let
      val uReLo = realAbsLower (ComplexBall.re u)
      val uImHi = realMagUpper (ComplexBall.im u)
      val uAbsLo = complexAbsLower u
      val sReLo = realLowerFull (ComplexBall.re s)
      val sMagHi = complexMagUpper s
      val tHi = realMagUpper (ComplexBall.im s)
    in
      if Mag.isZero uReLo orelse Mag.isZero uAbsLo orelse not (BigFloat.isFinite sReLo) then
        Mag.posInf
      else
        let
          val twoM = Int.* (2, mOrder)
          val alphaFloor = IntInf.+ (BigFloat.floor sReLo, IntInf.fromInt (Int.- (twoM, 1)))
        in
          if IntInf.compare (alphaFloor, z1) = LESS then Mag.posInf
          else
            let
              (* |(s)_{2M}| <= prod_{j=0}^{2M-1} (|s| + j) *)
              fun pochMag (j, acc) =
                if Int.>= (j, twoM) then acc
                else pochMag (Int.+ (j, 1), Mag.mul (acc, Mag.add (sMagHi, Mag.fromInt j)))
              val sPoch = pochMag (0, Mag.one)
              (* theta_0 <= min(pi/2, uImHi / uReLo) *)
              val theta0 = Mag.min (Mag.fromReal halfPiUpper, Mag.divide (uImHi, uReLo))
              val expIm = Mag.exp (Mag.mul (tHi, theta0))
              val twoPiLo = Mag.fromReal 6.283185307179586
              val twoPi2M = Mag.pow (twoPiLo, twoM)
              val uPow =
                if IntInf.compare (alphaFloor, IntInf.fromInt 100000) = GREATER then
                  Mag.pow (uAbsLo, 100000)
                else
                  Mag.pow (uAbsLo, IntInf.toInt alphaFloor)
              val uExtra =
                if Mag.compare (uAbsLo, Mag.one) <> LESS then Mag.one
                else uAbsLo
              val num = Mag.mul (Mag.fromReal 6.283185307179587, Mag.mul (sPoch, expIm))
              val den = Mag.mulLower (twoPi2M, Mag.mulLower (uPow, uExtra))
            in
              Mag.divide (num, den)
            end
        end
    end

  fun hurwitzZetaEM (wp : int, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    if ComplexBall.contains (s, ComplexBall.one) then ComplexBall.indeterminate
    else if not (ComplexBall.isFinite s) orelse not (ComplexBall.isFinite a) then ComplexBall.indeterminate
    else
      let
        val aReLo = realLower64 (ComplexBall.re a)
        val sReLo = realLower64 (ComplexBall.re s)
        val sMag = Mag.toReal (complexMagUpper s)
        val tMag = Mag.toReal (realMagUpper (ComplexBall.im s))
        val aImMag = Mag.toReal (realMagUpper (ComplexBall.im a))
        val nShiftMin =
          if BigFloat.ge (aReLo, BigFloat.one) then 0
          else
            let
              val need = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, aReLo))
            in
              if IntInf.compare (need, z0) <> GREATER then 0
              else if IntInf.compare (need, IntInf.fromInt maxSeriesTerms) = GREATER then maxSeriesTerms
              else IntInf.toInt need
            end
        val mMin =
          let
            val req = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, RealBall.mid twoBall, sReLo))
            val reqInt =
              if IntInf.compare (req, z0) <> GREATER then 1
              else if IntInf.compare (req, IntInf.fromInt 10000) = GREATER then 10000
              else IntInf.toInt req
          in
            Int.max (1, Int.quot (Int.+ (reqInt, 1), 2))
          end
        val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
        val mGuess = Int.min (400, Int.max (mMin, Int.+ (Real.ceil (0.20 * Real.fromInt wp), 4)))
        val nGuess0 =
          let
            val imTerm =
              if aImMag > 0.0 andalso tMag > 0.0 then
                Real.ceil (tMag * aImMag / 1.0)
              else 0
            val base = Real.ceil (1.45 * (sMag + Real.fromInt (Int.* (2, mGuess))) / 6.283185307) + 6
            val b2 = Real.ceil (Real.fromInt wp * ln2Lower / 4.0) + 4
          in
            Int.max (Int.+ (nShiftMin, 2), Int.max (base, Int.max (b2, imTerm)))
          end
        (* Fast path for huge real s > wp + 16 *)
        val fastNM =
          if BigFloat.gt (sReLo, BigFloat.fromInt (Int.+ (wp, 16))) andalso BigFloat.ge (aReLo, BigFloat.one) then
            let
              val rem2 = hurwitzRemBound (s, ComplexBall.add wp (a, ComplexBall.fromInt 2), 1)
            in
              if Mag.compare (rem2, target) <> GREATER then SOME (2, 1) else NONE
            end
          else NONE
        fun tuneNM (nCur, mCur, tries) =
          if Int.> (tries, 16) orelse Int.> (nCur, maxSeriesTerms) then (nCur, mCur, Mag.posInf)
          else
            let
              val u = ComplexBall.add wp (a, ComplexBall.fromInt nCur)
              val rem = hurwitzRemBound (s, u, mCur)
            in
              if Mag.compare (rem, target) <> GREATER then (nCur, mCur, rem)
              else
                let
                  val mNext = Int.min (maxTangentCacheM, Int.+ (mCur, 8))
                  val nNext = Int.min (maxSeriesTerms, Int.max (Int.+ (nCur, 8), Real.ceil (1.5 * Real.fromInt nCur)))
                in
                  tuneNM (nNext, mNext, Int.+ (tries, 1))
                end
            end
        val (nUse, mUse, remBound) =
          case fastNM of
            SOME (n0, m0) => (n0, m0, hurwitzRemBound (s, ComplexBall.add wp (a, ComplexBall.fromInt n0), m0))
          | NONE => tuneNM (Int.min (maxSeriesTerms, nGuess0), Int.min (maxTangentCacheM, mGuess), 0)
      in
        if Mag.isInf remBound orelse Int.> (nUse, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val negS = ComplexBall.neg s
            fun sumPow (n, acc) =
              if Int.>= (n, nUse) then acc
              else
                let
                  val an = ComplexBall.add wp (a, ComplexBall.fromInt n)
                  val term = ComplexElem.pow wp (an, negS)
                in
                  sumPow (Int.+ (n, 1), ComplexBall.add wp (acc, term))
                end
            val directSum = sumPow (0, ComplexBall.zero)
            val u = ComplexBall.add wp (a, ComplexBall.fromInt nUse)
            val uPowNegS = ComplexElem.pow wp (u, negS)
            val intTerm = ComplexBall.divide wp (ComplexBall.mul wp (u, uPowNegS),
                            ComplexBall.sub wp (s, ComplexBall.one))
            val halfTerm = ComplexBall.mul2Exp (uPowNegS, IntInf.~ z1)
            val uInv = ComplexBall.inv wp u
            val uInv2 = ComplexBall.sqr wp uInv
            (* sum_{k=1}^{mUse} B_{2k}/(2k)! * (s)_{2k-1} * U^(-s - 2k + 1) *)
            fun emTail (k, sPoch, uPow, acc) =
              if Int.> (k, mUse) then acc
              else
                let
                  val twoK = Int.* (2, k)
                  val sPochNext =
                    if k = 1 then s
                    else
                      let
                        val f1 = ComplexBall.add wp (s, ComplexBall.fromInt (Int.- (twoK, 3)))
                        val f2 = ComplexBall.add wp (s, ComplexBall.fromInt (Int.- (twoK, 2)))
                      in
                        ComplexBall.mul wp (sPoch, ComplexBall.mul wp (f1, f2))
                      end
                  val b2k = bernoulliRat twoK
                  val invFact = Rational.make (z1, factIntInf twoK)
                  val coeff = ComplexBall.fromRational wp (Rational.* (b2k, invFact))
                  val uPowNext =
                    if k = 1 then ComplexBall.mul wp (uPowNegS, uInv)
                    else ComplexBall.mul wp (uPow, uInv2)
                  val term = ComplexBall.mul wp (coeff, ComplexBall.mul wp (sPochNext, uPowNext))
                in
                  emTail (Int.+ (k, 1), sPochNext, uPowNext, ComplexBall.add wp (acc, term))
                end
            val emSum = emTail (1, ComplexBall.one, ComplexBall.one, ComplexBall.zero)
            val total = ComplexBall.add wp (ComplexBall.add wp (directSum, intTerm),
                          ComplexBall.add wp (halfTerm, emSum))
          in
            ComplexBall.addError (total, remBound)
          end
      end

  fun hurwitzZetaComplex (prec : int) (s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite s) orelse not (ComplexBall.isFinite a) then ComplexBall.indeterminate
      else if complexContainsOne s then ComplexBall.indeterminate
      else if complexContainsNonPosInt a then ComplexBall.indeterminate
      else
        let
          val d1 = negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, s, ComplexBall.one)))
          val prox = Int.min (prec, d1)
          val wp = workPrec (prec, prox)
        in
          ComplexBall.add prec (hurwitzZetaEM (wp, s, a), ComplexBall.zero)
        end
    end

  fun hurwitzZetaReal (prec : int) (s : RealBall.t, a : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite a) then RealBall.indeterminate
      else if RealBall.containsInt (s, z1) then RealBall.indeterminate
      else if not (RealBall.isPositive a) then
        case ballExactInt s of
          SOME _ =>
            if ballContainsNonPosInt a then RealBall.indeterminate
            else
              let
                val wp = workPrec (prec, 0)
              in
                RealBall.add prec (ComplexBall.re (hurwitzZetaComplex wp (ComplexBall.fromRealBall s, ComplexBall.fromRealBall a)),
                                   RealBall.zero)
              end
        | NONE => RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          RealBall.add prec (ComplexBall.re (hurwitzZetaComplex wp (ComplexBall.fromRealBall s, ComplexBall.fromRealBall a)),
                             RealBall.zero)
        end
    end

  fun zetaComplex (prec : int) (s : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite s) then ComplexBall.indeterminate
      else if complexContainsOne s then ComplexBall.indeterminate
      else
        case complexExactRealInt s of
          SOME n =>
            if n = z0 then ComplexBall.neg halfCBall
            else if IntInf.< (n, z0) andalso IntInf.rem (n, z2) = z0 then ComplexBall.zero
            else if IntInf.< (n, z0) andalso IntInf.>= (n, IntInf.fromInt (Int.~ maxBernoulliRatN)) then
              let
                val m = IntInf.toInt (IntInf.- (z1, n))
                val q = Rational./ (Rational.~ (bernoulliRat m), Rational.fromInt m)
              in
                ComplexBall.fromRational prec q
              end
            else
              let
                val wp = workPrec (prec, 0)
              in
                if IntInf.>= (n, IntInf.fromInt ~5) then
                  ComplexBall.add prec (hurwitzZetaEM (wp, s, ComplexBall.one), ComplexBall.zero)
                else
                  let
                    val oneMinusS = subComplexPreserving (wp, ComplexBall.one, s)
                    val z1ms = hurwitzZetaEM (wp, oneMinusS, ComplexBall.one)
                    val g1ms = gammaComplex wp oneMinusS
                    val piC = ComplexBall.fromRealBall (RealConst.pi wp)
                    val pow2 = ComplexElem.pow wp (twoCBall, s)
                    val powPi = ComplexElem.pow wp (piC, ComplexBall.sub wp (s, ComplexBall.one))
                    val sinTerm = ComplexElem.sinPi wp (ComplexBall.mul2Exp (s, IntInf.~ z1))
                  in
                    ComplexBall.mul prec
                      (ComplexBall.mul wp (pow2, powPi),
                       ComplexBall.mul wp (sinTerm, ComplexBall.mul wp (g1ms, z1ms)))
                  end
              end
        | NONE =>
            let
              val d1 = negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, s, ComplexBall.one)))
              val prox = Int.min (prec, d1)
              val wp = workPrec (prec, prox)
              val sReLo = realLower64 (ComplexBall.re s)
            in
              if BigFloat.ge (sReLo, BigFloat.fromInt ~5) then
                ComplexBall.add prec (hurwitzZetaEM (wp, s, ComplexBall.one), ComplexBall.zero)
              else
                let
                  val oneMinusS = subComplexPreserving (wp, ComplexBall.one, s)
                  val z1ms = hurwitzZetaEM (wp, oneMinusS, ComplexBall.one)
                  val g1ms = gammaComplex wp oneMinusS
                  val piC = ComplexBall.fromRealBall (RealConst.pi wp)
                  val pow2 = ComplexElem.pow wp (twoCBall, s)
                  val powPi = ComplexElem.pow wp (piC, ComplexBall.sub wp (s, ComplexBall.one))
                  val sinTerm = ComplexElem.sinPi wp (ComplexBall.mul2Exp (s, IntInf.~ z1))
                in
                  ComplexBall.mul prec
                    (ComplexBall.mul wp (pow2, powPi),
                     ComplexBall.mul wp (sinTerm, ComplexBall.mul wp (g1ms, z1ms)))
                end
            end
    end

  fun zetaReal (prec : int) (s : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite s) orelse RealBall.containsInt (s, z1) then RealBall.indeterminate
      else RealBall.add prec (ComplexBall.re (zetaComplex (workPrec (prec, 0)) (ComplexBall.fromRealBall s)),
                              RealBall.zero)
    end

  (* Eta(1 + t) near t = 0 via BallSeries Euler-Maclaurin without 0/0 cancellation *)
  fun etaNearOneComplex (prec : int, s : ComplexBall.t) : ComplexBall.t =
    let
      val delta = subComplexPreserving (workPrec (prec, 0), s, ComplexBall.one)
      val dMag = complexMagUpper delta
      val wp = workPrec (prec, 16)
      val r0 = 0.25
      val dReal = Mag.toReal dMag
      val bitsPerTerm =
        if dReal <= 0.0 then 1000.0
        else Real.max (1.5, Real.~ (Math.ln (dReal / r0) / ln2Lower))
      val kSeries = Int.min (256, Int.max (4, Real.ceil (Real.fromInt (Int.+ (wp, 16)) / bitsPerTerm) + 2))
      val len = Int.+ (kSeries, 1)
      val nEM = Int.max (12, Real.ceil (0.3 * Real.fromInt wp) + 6)
      val mEM = Int.max (10, Real.ceil (0.25 * Real.fromInt wp) + 4)
      val ln2 = ComplexBall.fromRealBall (RealConst.ln2 wp)
      val tVar = BallSeries.complexFromList [ComplexBall.zero, ComplexBall.one]
      (* (1 - 2^-t) / t = ln(2) * sum_{j=0}^{len-1} (-t * ln(2))^j / (j+1)! *)
      val oneMinus2NegT_over_t =
        let
          val mLn2 = ComplexBall.neg ln2
          fun build (j, coeff, acc) =
            if Int.>= (j, len) then BallSeries.complexFromList (List.rev acc)
            else
              let
                val nextCoeff =
                  if j = 0 then ln2
                  else ComplexBall.divide wp (ComplexBall.mul wp (coeff, mLn2), ComplexBall.fromInt (Int.+ (j, 1)))
              in
                build (Int.+ (j, 1), nextCoeff, nextCoeff :: acc)
              end
        in
          build (0, ln2, [])
        end
      val oneMinus2NegT =
        BallSeries.complexMul wp (len, tVar, oneMinus2NegT_over_t)
      (* Sum_{n=1}^{nEM-1} (1/n) * exp(-t * ln(n)) *)
      val sumJet =
        let
          fun loop (n, acc) =
            if Int.>= (n, nEM) then acc
            else
              let
                val lnN = ComplexBall.fromRealBall (RealElem.ln wp (RealBall.fromInt n))
                val arg = BallSeries.complexFromList [ComplexBall.zero, ComplexBall.neg lnN]
                val expJet = BallSeries.complexExp wp (len, arg)
                val scaled = BallSeries.complexScale wp (ComplexBall.inv wp (ComplexBall.fromInt n), expJet)
              in
                loop (Int.+ (n, 1), BallSeries.complexAdd wp (acc, scaled))
              end
        in
          loop (1, BallSeries.complexZero)
        end
      val nBall = ComplexBall.fromInt nEM
      val lnN = ComplexBall.fromRealBall (RealElem.ln wp (RealBall.fromInt nEM))
      val nNegT = BallSeries.complexExp wp (len, BallSeries.complexFromList [ComplexBall.zero, ComplexBall.neg lnN])
      val nNegT1 = BallSeries.complexScale wp (ComplexBall.inv wp nBall, nNegT)
      val intJet = BallSeries.complexMul wp (len, nNegT, oneMinus2NegT_over_t)
      val halfJet = BallSeries.complexScale wp (halfCBall, nNegT1)
      (* Euler-Maclaurin tail jet *)
      val nInv = ComplexBall.inv wp nBall
      val nInv2 = ComplexBall.sqr wp nInv
      val onePlusT = BallSeries.complexFromList [ComplexBall.one, ComplexBall.one]
      fun emJetLoop (k, pochJet, nPow, acc) =
        if Int.> (k, mEM) then acc
        else
          let
            val twoK = Int.* (2, k)
            val pochNext =
              if k = 1 then onePlusT
              else
                let
                  val f1 = BallSeries.complexFromList [ComplexBall.fromInt (Int.- (twoK, 2)), ComplexBall.one]
                  val f2 = BallSeries.complexFromList [ComplexBall.fromInt (Int.- (twoK, 1)), ComplexBall.one]
                in
                  BallSeries.complexMul wp (len, pochJet, BallSeries.complexMul wp (len, f1, f2))
                end
            val b2k = bernoulliRat twoK
            val cRat = ComplexBall.fromRational wp (Rational.* (b2k, Rational.make (z1, factIntInf twoK)))
            val nPowNext = if k = 1 then nInv else ComplexBall.mul wp (nPow, nInv2)
            val term = BallSeries.complexScale wp (ComplexBall.mul wp (cRat, nPowNext), pochNext)
          in
            emJetLoop (Int.+ (k, 1), pochNext, nPowNext, BallSeries.complexAdd wp (acc, term))
          end
      val emSumJet = emJetLoop (1, BallSeries.complexConst ComplexBall.one, ComplexBall.one, BallSeries.complexZero)
      val restJet = BallSeries.complexAdd wp (sumJet, BallSeries.complexAdd wp (halfJet,
                      BallSeries.complexMul wp (len, nNegT1, emSumJet)))
      val etaJet = BallSeries.complexAdd wp (intJet, BallSeries.complexMul wp (len, oneMinus2NegT, restJet))
      val approx = BallSeries.complexEval wp (etaJet, delta)
      (* Rigorous Cauchy tail bound on |t| <= 0.25:
         On |t| = 0.25, |eta(1+t)| <= 4.0 and |1 - 2^-t| <= 1.2 *)
      val ratio = Mag.divide (dMag, Mag.fromReal r0)
      val taylorTail =
        if Mag.compare (ratio, Mag.one) <> LESS then Mag.posInf
        else Mag.mul (Mag.fromReal 4.0, Mag.divide (Mag.pow (ratio, len), Mag.subLower (Mag.one, ratio)))
      val sDisk = ComplexBall.rect (RealBall.fromMidRad (BigFloat.one, Mag.fromReal r0),
                                    RealBall.fromMidRad (BigFloat.zero, Mag.fromReal r0))
      val emRem = Mag.mul (Mag.fromReal 2.4, hurwitzRemBound (sDisk, nBall, mEM))
    in
      ComplexBall.add prec (ComplexBall.addError (approx, Mag.add (taylorTail, emRem)), ComplexBall.zero)
    end

  fun dirichletEtaComplex (prec : int) (s : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite s) then ComplexBall.indeterminate
      else if ComplexBall.eq (s, ComplexBall.one) = RealBall.SurelyTrue then
        ComplexBall.fromRealBall (RealConst.ln2 prec)
      else
        let
          val delta = subComplexPreserving (64, s, ComplexBall.one)
          val dMag = complexMagUpper delta
        in
          if Mag.compare (dMag, Mag.fromReal 0.125) <> GREATER then
            etaNearOneComplex (prec, s)
          else
            let
              val wp = workPrec (prec, 0)
              val oneMinusS = subComplexPreserving (wp, ComplexBall.one, s)
              val factor = ComplexBall.neg (ComplexElem.expm1 wp (ComplexBall.mul wp (oneMinusS, ComplexBall.fromRealBall (RealConst.ln2 wp))))
            in
              ComplexBall.mul prec (factor, zetaComplex wp s)
            end
        end
    end

  fun dirichletEtaReal (prec : int) (s : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite s) then RealBall.indeterminate
      else if RealBall.eq (s, RealBall.one) = RealBall.SurelyTrue then RealConst.ln2 prec
      else RealBall.add prec (ComplexBall.re (dirichletEtaComplex (workPrec (prec, 0)) (ComplexBall.fromRealBall s)),
                              RealBall.zero)
    end

  (* Polylogarithm Li_s(z) *)
  fun polylogUnitDisk (wp : int, s : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val sReLo = realLowerFull (ComplexBall.re s)
    in
      if ComplexBall.isZero z then ComplexBall.zero
      else if Mag.compare (zMag, Mag.one) <> LESS orelse not (BigFloat.isFinite sReLo) then
        ComplexBall.indeterminate
      else
        let
          val negS = ComplexBall.neg s
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
          val mNeg =
            if BigFloat.ge (sReLo, BigFloat.zero) then 0
            else
              let
                val c = BigFloat.ceil (BigFloat.neg sReLo)
              in
                if IntInf.compare (c, IntInf.fromInt 100000) = GREATER then 100000
                else IntInf.toInt c
              end
          fun loop (k, zPow, sum) =
            if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
            else
              let
                val kNext = Int.+ (k, 1)
                val zPowNext = ComplexBall.mul wp (zPow, z)
                val kBall = ComplexBall.fromInt kNext
                val kNegS = ComplexElem.pow wp (kBall, negS)
                val term = ComplexBall.mul wp (zPowNext, kNegS)
                val nextSum = ComplexBall.add wp (sum, term)
                val sumMag = Mag.max (Mag.one, complexMagUpper nextSum)
                val tail =
                  if mNeg = 0 then
                    let
                      val zN = Mag.pow (zMag, Int.+ (kNext, 1))
                    in
                      Mag.divide (zN, Mag.subLower (Mag.one, zMag))
                    end
                  else
                    let
                      val ratio = Mag.mul (zMag, Mag.pow (Mag.add (Mag.one, Mag.inv (Mag.fromInt kNext)), mNeg))
                    in
                      if Mag.compare (ratio, Mag.one) <> LESS then Mag.posInf
                      else
                        let
                          val tMag = Mag.mul (Mag.pow (zMag, kNext), Mag.pow (Mag.fromInt kNext, mNeg))
                        in
                          Mag.divide (Mag.mul (tMag, ratio), Mag.subLower (Mag.one, ratio))
                        end
                    end
              in
                if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                  ComplexBall.addError (nextSum, tail)
                else
                  loop (kNext, zPowNext, nextSum)
              end
        in
          loop (0, ComplexBall.one, ComplexBall.zero)
        end
    end

  fun harmonicRealBall (wp : int, m : int) : RealBall.t =
    let
      fun loop (k, acc) =
        if Int.> (k, m) then acc
        else loop (Int.+ (k, 1), Rational.+ (acc, Rational.make (z1, IntInf.fromInt k)))
    in
      RealBall.fromRational wp (loop (1, Rational.zero))
    end

  fun polylogCrandall (wp : int, s : ComplexBall.t, w : ComplexBall.t) : ComplexBall.t =
    let
      val wMag = complexMagUpper w
      val sReLo = realLowerFull (ComplexBall.re s)
      val sReHi = realUpperFull (ComplexBall.re s)
      val sImHi = realMagUpper (ComplexBall.im s)
      val twoPi = 6.283185307179586
    in
      if Mag.compare (wMag, Mag.fromReal 5.8) = GREATER orelse
         not (BigFloat.isFinite sReLo) orelse not (BigFloat.isFinite sReHi) then
        ComplexBall.indeterminate
      else
        let
          val mIntOpt = complexExactRealInt s
          val isPosInt =
            case mIntOpt of
              SOME m => IntInf.>= (m, z1)
            | NONE => false
        in
          if not isPosInt andalso complexContainsPosInt s then
            ComplexBall.indeterminate
          else
            let
              val mPos =
                case mIntOpt of
                  SOME m => if IntInf.>= (m, z1) andalso IntInf.<= (m, IntInf.fromInt 10000) then IntInf.toInt m else ~1
                | NONE => ~1
              val negW = ComplexBall.neg w
              val singularPart =
                if mPos >= 1 then
                  let
                    val hm1 = ComplexBall.fromRealBall (harmonicRealBall (wp, Int.- (mPos, 1)))
                    val lnMW = ComplexElem.ln wp negW
                    val wPow = ComplexBall.powInt wp (w, IntInf.fromInt (Int.- (mPos, 1)))
                    val fact = ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf (Int.- (mPos, 1))))
                  in
                    ComplexBall.mul wp (ComplexBall.divide wp (wPow, fact), ComplexBall.sub wp (hm1, lnMW))
                  end
                else
                  let
                    val oneMinusS = subComplexPreserving (wp, ComplexBall.one, s)
                    val g1ms = gammaComplex wp oneMinusS
                    val powNegW = ComplexElem.pow wp (negW, ComplexBall.sub wp (s, ComplexBall.one))
                  in
                    ComplexBall.mul wp (g1ms, powNegW)
                  end
              (* Sum_{k=0, k<>mPos-1}^inf zeta(s - k) * w^k / k! *)
              val k0 = Int.max (2, Int.+ (Real.ceil (BigFloat.toReal (BigFloat.ToPosInf, sReHi)), 2))
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
              val twoPiLo = Mag.fromReal 6.283185307179586
              val wOver2Pi = Mag.divide (wMag, twoPiLo)
              val prefMag =
                let
                  val p1 = Mag.exp (Mag.mul (sImHi, Mag.fromReal halfPiUpper))
                  val sReFloor = BigFloat.floor sReHi
                  val p2 =
                    if IntInf.compare (sReFloor, z0) = LESS then
                      Mag.pow (Mag.inv twoPiLo, IntInf.toInt (IntInf.~ sReFloor))
                    else
                      Mag.pow (Mag.fromReal twoPi, IntInf.toInt (IntInf.+ (sReFloor, z1)))
                in
                  Mag.mul (Mag.fromInt 2, Mag.mul (p1, p2))
                end
              fun loop (k, wPowOverKFact, gammaRatioMag, sum) =
                if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
                else
                  let
                    val term =
                      if mPos >= 1 andalso k = Int.- (mPos, 1) then ComplexBall.zero
                      else ComplexBall.mul wp (zetaComplex wp (ComplexBall.sub wp (s, ComplexBall.fromInt k)), wPowOverKFact)
                    val nextSum = ComplexBall.add wp (sum, term)
                    val kNext = Int.+ (k, 1)
                    val wNext = ComplexBall.divide wp (ComplexBall.mul wp (wPowOverKFact, w), ComplexBall.fromInt kNext)
                    val ratioMag =
                      if Int.>= (k, k0) then
                        let
                          val num = Mag.add (Mag.fromInt k, Mag.add (Mag.one, BigFloat.magUpper sReLo))
                        in
                          Mag.mul (Mag.divide (num, Mag.fromInt kNext), wOver2Pi)
                        end
                      else Mag.posInf
                    val gNext =
                      if k = k0 then
                        let
                          val aLo = RealBall.fromBigFloat (BigFloat.sub (64, BigFloat.ToNegInf, BigFloat.fromInt (Int.+ (k0, 1)), sReHi))
                          val gVal = gammaReal 64 aLo
                          val kf = RealBall.fromIntInf (factIntInf k0)
                        in
                          Mag.mul (realMagUpper (RealBall.divide 64 (gVal, kf)), Mag.pow (wOver2Pi, k0))
                        end
                      else if Int.> (k, k0) then
                        let
                          val factor =
                            if BigFloat.ge (sReLo, BigFloat.zero) then
                              Mag.divide (Mag.subLower (Mag.fromInt (Int.+ (k, 1)), BigFloat.magLower sReLo), Mag.fromInt k)
                            else
                              Mag.divide (Mag.add (Mag.fromInt (Int.+ (k, 1)), BigFloat.magUpper sReLo), Mag.fromInt k)
                        in
                          Mag.mul (gammaRatioMag, Mag.mul (factor, wOver2Pi))
                        end
                      else Mag.posInf
                    val _ = ratioMag
                    in
                      if Int.>= (k, k0) andalso Mag.compare (ratioMag, Mag.one) = LESS then
                      let
                        val rem = Mag.divide (Mag.mul (prefMag, gNext), Mag.subLower (Mag.one, ratioMag))
                        val sumMag = Mag.max (Mag.one, complexMagUpper nextSum)
                      in
                        if Mag.compare (rem, Mag.mul (sumMag, target)) <> GREATER then
                          ComplexBall.addError (nextSum, rem)
                        else
                          loop (kNext, wNext, gNext, nextSum)
                      end
                    else
                      loop (kNext, wNext, gNext, nextSum)
                  end
              val seriesVal = loop (0, ComplexBall.one, Mag.posInf, ComplexBall.zero)
            in
              ComplexBall.add wp (singularPart, seriesVal)
            end
        end
    end

  fun bernoulliPolyEval (wp : int, m : int, u : ComplexBall.t) : ComplexBall.t =
    (* B_m(u) = sum_{j=0}^m C(m, j) B_j u^(m-j) *)
    let
      fun loop (j, binom, acc) =
        if Int.> (j, m) then acc
        else
          let
            val bj = ComplexBall.fromRational wp (bernoulliRat j)
            val coeff = ComplexBall.mul wp (ComplexBall.fromIntInf binom, bj)
            val nextAcc =
              if j = 0 then coeff
              else ComplexBall.add wp (ComplexBall.mul wp (acc, u), coeff)
            val nextBinom =
              IntInf.quot (IntInf.* (binom, IntInf.fromInt (Int.- (m, j))), IntInf.fromInt (Int.+ (j, 1)))
          in
            loop (Int.+ (j, 1), nextBinom, nextAcc)
          end
    in
      loop (0, z1, ComplexBall.zero)
    end

  fun polylogComplex (prec : int) (s : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite s) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.zero
      else if ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue then
        if RealBall.gt (ComplexBall.re s, RealBall.one) = RealBall.SurelyTrue then zetaComplex prec s
        else ComplexBall.indeterminate
      else if ComplexBall.contains (z, ComplexBall.one) then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val zMag = complexMagUpper z
          val distToOne = complexMagUpper (subComplexPreserving (64, z, ComplexBall.one))
        in
          if Mag.compare (zMag, Mag.fromReal 0.85) <> GREATER then
            ComplexBall.add prec (polylogUnitDisk (wp, s, z), ComplexBall.zero)
          else if Mag.compare (distToOne, Mag.fromReal 0.6) <> GREATER then
            let
              val w = ComplexElem.ln wp z
            in
              ComplexBall.add prec (polylogCrandall (wp, s, w), ComplexBall.zero)
            end
          else
            case complexExactRealInt s of
              SOME m =>
                if IntInf.>= (m, z1) andalso IntInf.<= (m, IntInf.fromInt 200) andalso
                   Mag.compare (complexAbsLower z, Mag.fromReal 1.35) = GREATER then
                  let
                    val mInt = IntInf.toInt m
                    val invZ = ComplexBall.inv wp z
                    val liInv = polylogUnitDisk (wp, s, invZ)
                    val twoPiI = ComplexBall.rect (RealBall.zero, RealConst.tau wp)
                    val lnNegZ = ComplexElem.ln wp (ComplexBall.neg z)
                    val u = ComplexBall.add wp (halfCBall, ComplexBall.divide wp (lnNegZ, twoPiI))
                    val bPoly = bernoulliPolyEval (wp, mInt, u)
                    val pref = ComplexBall.divide wp (ComplexBall.powInt wp (twoPiI, m),
                                 ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf mInt)))
                    val corr = ComplexBall.mul wp (pref, bPoly)
                    val term1 = if Int.rem (mInt, 2) = 0 then ComplexBall.neg liInv else liInv
                  in
                    ComplexBall.sub prec (term1, corr)
                  end
                else if complexContainsPosInt s then ComplexBall.indeterminate
                else
                  let
                    val oneMinusS = subComplexPreserving (wp, ComplexBall.one, s)
                    val g1ms = gammaComplex wp oneMinusS
                    val twoPi = ComplexBall.fromRealBall (RealConst.tau wp)
                    val factor = ComplexBall.divide wp (g1ms, ComplexElem.pow wp (twoPi, oneMinusS))
                    val twoPiI = ComplexBall.rect (RealBall.zero, RealConst.tau wp)
                    val lnNegZ = ComplexElem.ln wp (ComplexBall.neg z)
                    val u = ComplexBall.divide wp (lnNegZ, twoPiI)
                    val aPlus = ComplexBall.add wp (halfCBall, u)
                    val aMinus = ComplexBall.sub wp (halfCBall, u)
                    val iPow1mS = ComplexElem.expPiI wp (ComplexBall.mul wp (halfCBall, oneMinusS))
                    val iPowSm1 = ComplexElem.expPiI wp (ComplexBall.mul wp (halfCBall, ComplexBall.sub wp (s, ComplexBall.one)))
                    val zPlus = hurwitzZetaComplex wp (oneMinusS, aPlus)
                    val zMinus = hurwitzZetaComplex wp (oneMinusS, aMinus)
                  in
                    ComplexBall.mul prec (factor,
                      ComplexBall.add wp (ComplexBall.mul wp (iPow1mS, zPlus), ComplexBall.mul wp (iPowSm1, zMinus)))
                  end
            | NONE =>
                if complexContainsPosInt s then ComplexBall.indeterminate
                else
                  let
                    val oneMinusS = subComplexPreserving (wp, ComplexBall.one, s)
                    val g1ms = gammaComplex wp oneMinusS
                    val twoPi = ComplexBall.fromRealBall (RealConst.tau wp)
                    val factor = ComplexBall.divide wp (g1ms, ComplexElem.pow wp (twoPi, oneMinusS))
                    val twoPiI = ComplexBall.rect (RealBall.zero, RealConst.tau wp)
                    val lnNegZ = ComplexElem.ln wp (ComplexBall.neg z)
                    val u = ComplexBall.divide wp (lnNegZ, twoPiI)
                    val aPlus = ComplexBall.add wp (halfCBall, u)
                    val aMinus = ComplexBall.sub wp (halfCBall, u)
                    val iPow1mS = ComplexElem.expPiI wp (ComplexBall.mul wp (halfCBall, oneMinusS))
                    val iPowSm1 = ComplexElem.expPiI wp (ComplexBall.mul wp (halfCBall, ComplexBall.sub wp (s, ComplexBall.one)))
                    val zPlus = hurwitzZetaComplex wp (oneMinusS, aPlus)
                    val zMinus = hurwitzZetaComplex wp (oneMinusS, aMinus)
                  in
                    ComplexBall.mul prec (factor,
                      ComplexBall.add wp (ComplexBall.mul wp (iPow1mS, zPlus), ComplexBall.mul wp (iPowSm1, zMinus)))
                  end
        end
    end

  fun polylogReal (prec : int) (s : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.ge (x, RealBall.one) <> RealBall.SurelyFalse then RealBall.indeterminate
      else RealBall.add prec (ComplexBall.re (polylogComplex (workPrec (prec, 0))
                               (ComplexBall.fromRealBall s, ComplexBall.fromRealBall x)),
                              RealBall.zero)
    end

  fun clausenSmallPos (wp : int, t : RealBall.t) : RealBall.t =
    if RealBall.isZero t then RealBall.zero
    else if RealBall.containsZero t then
      let
        val tHi = realMagUpper t
        val rApprox = Mag.toReal tHi
        val bnd =
          if rApprox <= 0.0 then Mag.zero
          else if rApprox >= 1.0 then Mag.fromReal 1.5
          else Mag.fromReal (rApprox * (1.0 + Math.ln (1.0 / rApprox) + 0.5))
      in
        RealBall.fromMidRad (BigFloat.zero, bnd)
      end
    else
      let
        val t2 = RealBall.sqr wp t
        val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
        (* t*(1 - ln(t)) + sum_{m=1}^inf |B_{2m}| / (2m * (2m+1)!) * t^(2m+1) *)
        fun loop (m, tPow, factDen, sum) =
          if Int.> (m, 600) then RealBall.indeterminate
          else
            let
              val twoM = Int.* (2, m)
              val nextFactDen = IntInf.* (factDen, IntInf.* (IntInf.fromInt twoM, IntInf.fromInt (Int.+ (twoM, 1))))
              val nextTPow = RealBall.mul wp (tPow, t2)
              val bMag = bernoulliRat twoM
              val absB = Rational.abs bMag
              val coeff = RealBall.fromRational wp (Rational./ (absB, Rational.fromIntInf (IntInf.* (IntInf.fromInt twoM, nextFactDen))))
              val term = RealBall.mul wp (coeff, nextTPow)
              val nextSum = RealBall.add wp (sum, term)
              val tTermMag = realMagUpper term
              val sumMag = Mag.max (Mag.one, realMagUpper nextSum)
            in
              if Mag.compare (Mag.mul2Exp (tTermMag, z1), Mag.mul (sumMag, target)) <> GREATER then
                RealBall.addError (nextSum, Mag.mul2Exp (tTermMag, z1))
              else
                loop (Int.+ (m, 1), nextTPow, nextFactDen, nextSum)
            end
        val base = RealBall.mul wp (t, RealBall.sub wp (RealBall.one, RealElem.ln wp t))
      in
        RealBall.add wp (base, loop (1, t, z1, RealBall.zero))
      end

  fun clausen (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
          val twoPi = RealConst.tau wp
          val piVal = RealConst.pi wp
          val ratio = RealBall.divide wp (x, twoPi)
          val kRound = BigFloat.roundInt (RealBall.mid ratio)
          val xRed = subPreserving (wp, x, RealBall.mul wp (RealBall.fromIntInf kRound, twoPi))
        in
          if RealBall.isNegative xRed then
            RealBall.neg (clausen prec (RealBall.neg xRed))
          else if RealBall.isPositive xRed then
            let
              val twoThirdPi = RealBall.mul wp (RealBall.fromRational wp (Rational.make (z2, IntInf.fromInt 3)), piVal)
            in
              if RealBall.gt (xRed, twoThirdPi) = RealBall.SurelyTrue then
                let
                  val u = subPreserving (wp, piVal, xRed)
                in
                  if RealBall.isPositive u then
                    RealBall.sub prec (clausenSmallPos (wp, u),
                      RealBall.mul2Exp (clausenSmallPos (wp, RealBall.mul2Exp (u, z1)), IntInf.~ z1))
                  else
                    RealBall.add prec (clausenSmallPos (wp, xRed), RealBall.zero)
                end
              else
                RealBall.add prec (clausenSmallPos (wp, xRed), RealBall.zero)
            end
          else
            RealBall.add prec (clausenSmallPos (wp, xRed), RealBall.zero)
        end
    end

  (* ---- M8: Bessel J, Y, I, K and Airy Ai, Bi, Ai', Bi' ---- *)

  (* Direct Hankel asymptotic for K_nu(z) valid on |arg(z)| <= 5*pi/6 with Re(nu) >= 0 *)
  fun besselKAsympDirect (wp : int, nuIn : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t option =
    let
      val nu = if RealBall.isNegative (ComplexBall.re nuIn) then ComplexBall.neg nuIn else nuIn
      val zAbsLo = complexAbsLower z
      val xLo = realLowerFull (ComplexBall.re z)
      val yLo = realAbsLower (ComplexBall.im z)
      val nuReHi = realUpperFull (ComplexBall.re nu)
      val nuReLo = realLowerFull (ComplexBall.re nu)
      val nuImHi = realMagUpper (ComplexBall.im nu)
      val nuMagHi = complexMagUpper nu
    in
      if Mag.isZero zAbsLo orelse not (BigFloat.isFinite xLo) orelse
         not (BigFloat.isFinite nuReHi) orelse not (BigFloat.isFinite nuReLo) then NONE
      else if BigFloat.lt (xLo, BigFloat.zero) andalso
              Mag.compare (Mag.divideLower (yLo, complexMagUpper z), Mag.fromReal 0.45) = LESS then NONE
      else
        let
          val minSin =
            if BigFloat.ge (xLo, BigFloat.zero) then Mag.one
            else Mag.divideLower (yLo, complexMagUpper z)
          val thetaHi =
            if BigFloat.ge (xLo, BigFloat.zero) then Mag.fromReal halfPiUpper
            else Mag.fromReal piUpper
          val expIm = Mag.exp (Mag.mul2Exp (Mag.mul (nuImHi, thetaHi), z1))
          val gammaPref =
            if ComplexBall.isReal nu then Mag.one
            else
              let
                val gNum = gammaReal 64 (RealBall.add 64 (ComplexBall.re nu, halfBall))
                val gDen = ComplexBall.add 64 (nu, ComplexBall.fromRealBall halfBall)
              in
                Mag.divide (realMagUpper gNum, complexAbsLower gDen)
              end
          val kMin =
            let
              val c = BigFloat.ceil (BigFloat.add (64, BigFloat.ToPosInf, nuReHi, BigFloat.from2Exp (IntInf.~ z1)))
            in
              if IntInf.compare (c, z1) = LESS then 1
              else if IntInf.compare (c, IntInf.fromInt 10000) = GREATER then 10000
              else IntInf.toInt c
            end
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
          val zInv = ComplexBall.inv wp z
          val twoZLo = Mag.mul2Exp (zAbsLo, z1)
          val maxK = Int.min (1200, Int.+ (magApproxBits zAbsLo, 64))
          val mu = ComplexBall.mul2Exp (ComplexBall.sqr wp nu, z2)
          fun remAt (k, termMag) =
            if ComplexBall.isReal nu andalso BigFloat.ge (xLo, BigFloat.zero) then termMag
            else
              let
                (* |a_k| / |z|^k bounded via product of (|1/2 - nu + j|*(Re(nu)+1/2+j)/((j+1)*2|z|)) *)
                fun prodBound (j, acc) =
                  if Int.>= (j, k) then acc
                  else
                    let
                      val jHalf = Mag.add (Mag.fromInt j, Mag.fromReal 0.5)
                      val f1 = Mag.add (jHalf, nuMagHi)
                      val f2 = Mag.add (jHalf, BigFloat.magUpper nuReHi)
                      val step = Mag.divide (Mag.mul (f1, f2), Mag.mulLower (Mag.fromInt (Int.+ (j, 1)), twoZLo))
                    in
                      prodBound (Int.+ (j, 1), Mag.mul (acc, step))
                    end
                val baseM = prodBound (0, Mag.one)
                val sinPow =
                  if BigFloat.ge (xLo, BigFloat.zero) then Mag.one
                  else
                    let
                      val e = Int.max (1, Int.- (Int.+ (k, 1), kMin))
                    in
                      Mag.inv (Mag.pow (minSin, e))
                    end
              in
                Mag.mul (Mag.mul (baseM, sinPow), Mag.mul (expIm, gammaPref))
              end
          fun loop (k, term, sum, prevErr) =
            if Int.> (k, maxK) then NONE
            else
              let
                val kNext = Int.+ (k, 1)
                val odd2 = Int.* (Int.- (Int.* (2, kNext), 1), Int.- (Int.* (2, kNext), 1))
                val nextTerm = ComplexBall.mul wp (term,
                                 ComplexBall.mul wp (ComplexBall.divide wp (ComplexBall.sub wp (mu, ComplexBall.fromInt odd2),
                                                                           ComplexBall.fromInt (Int.* (8, kNext))),
                                                     zInv))
                val err = remAt (kNext, complexMagUpper nextTerm)
              in
                if Int.>= (kNext, kMin) andalso Mag.compare (err, target) <> GREATER then
                  let
                    val sumErr = ComplexBall.addError (sum, err)
                    val pref = ComplexBall.mul wp (ComplexBall.sqrt wp (ComplexBall.divide wp (ComplexBall.fromRealBall (RealConst.pi wp),
                                                                                              ComplexBall.mul2Exp (z, z1))),
                                                   ComplexElem.exp wp (ComplexBall.neg z))
                  in
                    SOME (ComplexBall.mul wp (pref, sumErr))
                  end
                else if Int.> (kNext, kMin) andalso Int.> (k, 4) andalso Mag.compare (err, prevErr) = GREATER then
                  NONE
                else
                  loop (kNext, nextTerm, ComplexBall.add wp (sum, nextTerm), err)
              end
        in
          loop (0, ComplexBall.one, ComplexBall.one, Mag.posInf)
        end
    end

  (* Ascending 0F1(; nu + 1; w) series *)
  fun bessel0F1Series (wp : int, nu : ComplexBall.t, w : ComplexBall.t) : ComplexBall.t =
    let
      val wMag = complexMagUpper w
      val nuMag = complexMagUpper nu
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      fun loop (k, term, sum) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val kNext = Int.+ (k, 1)
            val den = ComplexBall.mul wp (ComplexBall.fromInt kNext, ComplexBall.add wp (nu, ComplexBall.fromInt kNext))
            val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, w), den)
            val nextSum = ComplexBall.add wp (sum, nextTerm)
            val nuPlusKLo = Mag.subLower (Mag.fromInt kNext, nuMag)
            val denLo = Mag.mulLower (Mag.fromInt kNext, nuPlusKLo)
          in
            if Int.> (kNext, 2) andalso Mag.compare (denLo, Mag.mul2Exp (wMag, z1)) = GREATER then
              let
                val ratio = Mag.divide (wMag, denLo)
                val tail = Mag.divide (Mag.mul (complexMagUpper nextTerm, ratio), Mag.subLower (Mag.one, ratio))
                val sumMag = Mag.max (Mag.one, complexMagUpper nextSum)
              in
                if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                  ComplexBall.addError (nextSum, tail)
                else
                  loop (kNext, nextTerm, nextSum)
              end
            else
              loop (kNext, nextTerm, nextSum)
          end
    in
      loop (0, ComplexBall.one, ComplexBall.one)
    end

  fun besselJI_SeriesCore (wp : int, nu : ComplexBall.t, z : ComplexBall.t, isI : bool) : ComplexBall.t =
    let
      val halfZ = ComplexBall.mul2Exp (z, IntInf.~ z1)
      val w0 = ComplexBall.sqr wp halfZ
      val w = if isI then w0 else ComplexBall.neg w0
    in
      case complexExactRealInt nu of
        SOME n =>
          if IntInf.< (n, z0) then
            let
              val posN = ComplexBall.fromIntInf (IntInf.~ n)
              val res = besselJI_SeriesCore (wp, posN, z, isI)
            in
              if isI orelse IntInf.rem (IntInf.~ n, z2) = z0 then res else ComplexBall.neg res
            end
          else
            let
              val nInt = IntInf.toInt n
              val pref = ComplexBall.divide wp (ComplexBall.powInt wp (halfZ, n),
                           ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf nInt)))
            in
              ComplexBall.mul wp (pref, bessel0F1Series (wp, nu, w))
            end
      | NONE =>
          if ComplexBall.isZero z then
            if RealBall.isPositive (ComplexBall.re nu) then ComplexBall.zero
            else ComplexBall.indeterminate
          else if ComplexBall.containsZero z then ComplexBall.indeterminate
          else if BigFloat.ge (realLower64 (ComplexBall.re nu), BigFloat.from2Exp (IntInf.~ z1)) then
            let
              val pref = ComplexBall.mul wp (ComplexElem.pow wp (halfZ, nu), rgammaComplex wp (ComplexBall.add wp (nu, ComplexBall.one)))
            in
              ComplexBall.mul wp (pref, bessel0F1Series (wp, nu, w))
            end
          else
            (* Split first n terms with rgamma to avoid negative-integer poles *)
            let
              val need = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, realLower64 (ComplexBall.re nu)))
              val nSplit =
                if IntInf.compare (need, z0) <> GREATER then 0
                else if IntInf.compare (need, IntInf.fromInt 2000) = GREATER then 2000
                else IntInf.toInt need
              fun sumHead (k, wPowOverK, acc) =
                if Int.>= (k, nSplit) then (wPowOverK, acc)
                else
                  let
                    val term = ComplexBall.mul wp (wPowOverK, rgammaComplex wp (ComplexBall.add wp (nu, ComplexBall.fromInt (Int.+ (k, 1)))))
                    val nextW = ComplexBall.divide wp (ComplexBall.mul wp (wPowOverK, w), ComplexBall.fromInt (Int.+ (k, 1)))
                  in
                    sumHead (Int.+ (k, 1), nextW, ComplexBall.add wp (acc, term))
                  end
              val (wN, headSum) = sumHead (0, ComplexBall.one, ComplexBall.zero)
              val nuShifted = ComplexBall.add wp (nu, ComplexBall.fromInt nSplit)
              val wMag = complexMagUpper w
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
              fun sumTail (m, term, acc) =
                if Int.> (m, maxSeriesTerms) then ComplexBall.indeterminate
                else
                  let
                    val mNext = Int.+ (m, 1)
                    val den = ComplexBall.mul wp (ComplexBall.fromInt (Int.+ (nSplit, mNext)),
                                ComplexBall.add wp (nuShifted, ComplexBall.fromInt mNext))
                    val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, w), den)
                    val nextAcc = ComplexBall.add wp (acc, nextTerm)
                    val denLo = Mag.mulLower (Mag.fromInt (Int.+ (nSplit, mNext)), Mag.fromInt mNext)
                  in
                    if Int.> (mNext, 2) andalso Mag.compare (denLo, Mag.mul2Exp (wMag, z1)) = GREATER then
                      let
                        val ratio = Mag.divide (wMag, denLo)
                        val tail = Mag.divide (Mag.mul (complexMagUpper nextTerm, ratio), Mag.subLower (Mag.one, ratio))
                        val accMag = Mag.max (Mag.one, complexMagUpper nextAcc)
                      in
                        if Mag.compare (tail, Mag.mul (accMag, target)) <> GREATER then
                          ComplexBall.addError (nextAcc, tail)
                        else
                          sumTail (mNext, nextTerm, nextAcc)
                      end
                    else
                      sumTail (mNext, nextTerm, nextAcc)
                  end
              val tail0 = ComplexBall.mul wp (wN, rgammaComplex wp (ComplexBall.add wp (nuShifted, ComplexBall.one)))
              val tailVal = sumTail (0, tail0, tail0)
              val pref = ComplexElem.pow wp (halfZ, nu)
            in
              ComplexBall.mul wp (pref, ComplexBall.add wp (headSum, tailVal))
            end
    end

  fun besselIAsympPos (wp : int, nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t option =
    let
      val zReLo = realLower64 (ComplexBall.re z)
      val yHi = realMagUpper (ComplexBall.im z)
      val xLo = realAbsLower (ComplexBall.re z)
      val nuReHi = realUpperFull (ComplexBall.re nu)
      val nuReLo = realLowerFull (ComplexBall.re nu)
      val nuMag = Mag.toReal (complexMagUpper nu)
    in
      if not (BigFloat.isFinite zReLo) orelse BigFloat.lt (zReLo, BigFloat.fromRealExact (3.0 * Real.fromInt wp * ln2Lower + 24.0 + nuMag)) then NONE
      else if Mag.compare (yHi, Mag.mul (xLo, Mag.fromReal 0.55)) = GREATER then NONE
      else
        let
          val zAbsLo = complexAbsLower z
          val rApprox = Mag.toReal zAbsLo
          val kMin = Int.max (1, Real.ceil (BigFloat.toReal (BigFloat.ToPosInf, nuReHi) + 0.5))
          val maxK = Int.min (1200, Real.floor (0.25 * rApprox) - 1)
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
          val negZInv = ComplexBall.neg (ComplexBall.inv wp z)
          val mu = ComplexBall.mul2Exp (ComplexBall.sqr wp nu, z2)
          fun loop (k, term, sum) =
            if Int.> (k, maxK) then NONE
            else
              let
                val kNext = Int.+ (k, 1)
                val odd2 = Int.* (Int.- (Int.* (2, kNext), 1), Int.- (Int.* (2, kNext), 1))
                val nextTerm = ComplexBall.mul wp (term,
                                 ComplexBall.mul wp (ComplexBall.divide wp (ComplexBall.sub wp (mu, ComplexBall.fromInt odd2),
                                                                           ComplexBall.fromInt (Int.* (8, kNext))),
                                                     negZInv))
                val scalePow2 = Int.max (1, Int.+ (kNext, Int.- (1, Real.floor (BigFloat.toReal (BigFloat.ToNegInf, nuReLo)))))
                val rem1 = Mag.mul2Exp (complexMagUpper nextTerm, IntInf.fromInt scalePow2)
                val reZReal = BigFloat.toReal (BigFloat.ToNegInf, zReLo)
                val expDiff = Real.~ (0.4 * reZReal)
                val rem2 =
                  if expDiff < ~700.0 then Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 20))))
                  else Mag.fromReal (Math.exp expDiff * 16.0)
                val totRem = Mag.add (rem1, rem2)
              in
                if Int.>= (kNext, kMin) andalso Mag.compare (totRem, target) <> GREATER then
                  let
                    val sumErr = ComplexBall.addError (sum, totRem)
                    val pref = ComplexBall.divide wp (ComplexElem.exp wp z,
                                 ComplexBall.sqrt wp (ComplexBall.mul2Exp (ComplexBall.mul wp (ComplexBall.fromRealBall (RealConst.pi wp), z), z1)))
                  in
                    SOME (ComplexBall.mul wp (pref, sumErr))
                  end
                else
                  loop (kNext, nextTerm, ComplexBall.add wp (sum, nextTerm))
              end
        in
          if Int.< (maxK, kMin) then NONE else loop (0, ComplexBall.one, ComplexBall.one)
        end
    end

  fun besselYKIntSeries (wp : int, nIn : int, z : ComplexBall.t, isK : bool) : ComplexBall.t =
    let
      val n = Int.abs nIn
      val halfZ = ComplexBall.mul2Exp (z, IntInf.~ z1)
      val w0 = ComplexBall.sqr wp halfZ
      val w = if isK then w0 else ComplexBall.neg w0
      val halfZInv = ComplexBall.inv wp halfZ
      (* Finite sum: sum_{k=0}^{n-1} (n-k-1)! / k! * (+- z^2/4)^k *)
      val finitePart =
        if n = 0 then ComplexBall.zero
        else
          let
            val wFin = if isK then ComplexBall.neg w0 else w0
            fun sumFin (k, wPow, acc) =
              if Int.>= (k, n) then acc
              else
                let
                  val coeff = Rational.make (factIntInf (Int.- (Int.- (n, k), 1)), factIntInf k)
                  val term = ComplexBall.mul wp (ComplexBall.fromRational wp coeff, wPow)
                in
                  sumFin (Int.+ (k, 1), ComplexBall.mul wp (wPow, wFin), ComplexBall.add wp (acc, term))
                end
            val sFin = sumFin (0, ComplexBall.one, ComplexBall.zero)
            val prefFin = ComplexBall.powInt wp (halfZInv, IntInf.fromInt n)
            val scaledFin = ComplexBall.mul wp (prefFin, sFin)
          in
            if isK then ComplexBall.mul2Exp (scaledFin, IntInf.~ z1)
            else ComplexBall.neg (ComplexBall.divide wp (scaledFin, ComplexBall.fromRealBall (RealConst.pi wp)))
          end
      val lnHalfZ = ComplexElem.ln wp halfZ
      val jiVal = besselJI_SeriesCore (wp, ComplexBall.fromInt n, z, isK)
      val logPart =
        if isK then
          let
            val s = ComplexBall.mul wp (lnHalfZ, jiVal)
          in
            if Int.rem (n, 2) = 0 then ComplexBall.neg s else s
          end
        else
          ComplexBall.mul2Exp (ComplexBall.divide wp (ComplexBall.mul wp (lnHalfZ, jiVal),
                                 ComplexBall.fromRealBall (RealConst.pi wp)), z1)
      (* Psi series: sum_{k=0}^inf (H_k + H_{n+k} - 2*gamma) * w^k / (k! * (n+k)!) *)
      val wMag = complexMagUpper w
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      val twoGamma = RealBall.mul2Exp (RealConst.eulerGamma wp, z1)
      val hN0 =
        let
          fun hLoop (j, acc) = if Int.> (j, n) then acc else hLoop (Int.+ (j, 1), Rational.+ (acc, Rational.make (z1, IntInf.fromInt j)))
        in
          RealBall.fromRational wp (hLoop (1, Rational.zero))
        end
      fun sumPsi (k, wPowTerm, hk, hnk, acc) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val psiSum = ComplexBall.fromRealBall (RealBall.sub wp (RealBall.add wp (hk, hnk), twoGamma))
            val term = ComplexBall.mul wp (psiSum, wPowTerm)
            val nextAcc = ComplexBall.add wp (acc, term)
            val kNext = Int.+ (k, 1)
            val nextWPow = ComplexBall.divide wp (ComplexBall.mul wp (wPowTerm, w),
                             ComplexBall.fromInt (Int.* (kNext, Int.+ (n, kNext))))
            val hkNext = RealBall.add wp (hk, RealBall.inv wp (RealBall.fromInt kNext))
            val hnkNext = RealBall.add wp (hnk, RealBall.inv wp (RealBall.fromInt (Int.+ (n, kNext))))
            val denLo = Mag.mulLower (Mag.fromInt kNext, Mag.fromInt (Int.+ (n, kNext)))
          in
            if Int.> (kNext, 2) andalso Mag.compare (denLo, Mag.mul2Exp (wMag, z1)) = GREATER then
              let
                val ratio = Mag.divide (wMag, denLo)
                val psiEst = Mag.add (Mag.fromReal 2.0, Mag.mul2Exp (Mag.fromReal (Math.ln (Real.fromInt (Int.+ (n, kNext) + 2))), z1))
                val tail = Mag.mul (psiEst, Mag.divide (Mag.mul (complexMagUpper nextWPow, ratio), Mag.subLower (Mag.one, ratio)))
                val accMag = Mag.max (Mag.one, complexMagUpper nextAcc)
              in
                if Mag.compare (tail, Mag.mul (accMag, target)) <> GREATER then
                  ComplexBall.addError (nextAcc, tail)
                else
                  sumPsi (kNext, nextWPow, hkNext, hnkNext, nextAcc)
              end
            else
              sumPsi (kNext, nextWPow, hkNext, hnkNext, nextAcc)
          end
      val w0Pref = ComplexBall.divide wp (ComplexBall.powInt wp (halfZ, IntInf.fromInt n),
                     ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf n)))
      val psiRaw = sumPsi (0, ComplexBall.one, RealBall.zero, hN0, ComplexBall.zero)
      val psiScaled = ComplexBall.mul wp (w0Pref, psiRaw)
      val psiPart =
        if isK then
          let
            val halfPsi = ComplexBall.mul2Exp (psiScaled, IntInf.~ z1)
          in
            if Int.rem (n, 2) = 0 then halfPsi else ComplexBall.neg halfPsi
          end
        else
          ComplexBall.neg (ComplexBall.divide wp (psiScaled, ComplexBall.fromRealBall (RealConst.pi wp)))
      val res = ComplexBall.add wp (ComplexBall.add wp (finitePart, logPart), psiPart)
    in
      if isK then res
      else if Int.>= (nIn, 0) orelse Int.rem (n, 2) = 0 then res
      else ComplexBall.neg res
    end

  (* BallSeries in t = nu - n for non-exact ball nu straddling integer n *)
  fun besselYKStraddleSeries (wp : int, nIn : int, nu : ComplexBall.t, z : ComplexBall.t, isK : bool) : ComplexBall.t =
    let
      val n = Int.abs nIn
      val tBall = subComplexPreserving (wp, nu, ComplexBall.fromInt nIn)
      val tMag = complexMagUpper tBall
      val tReal = Mag.toReal tMag
      val bitsPerTerm = if tReal <= 0.0 then 1000.0 else Real.max (1.5, Real.~ (Math.ln (tReal / 0.25) / ln2Lower))
      val kDeg = Int.min (256, Int.max (6, Real.ceil (Real.fromInt (Int.+ (wp, 24)) / bitsPerTerm) + 4))
      val len = Int.+ (kDeg, 1)
      val len1 = Int.+ (len, 1)
      (* Build 1 / Gamma(1 + t) and 1 / Gamma(1 - t) via ln(Gamma(1 + u)) = -gamma*u + sum (-1)^k zeta(k)/k * u^k *)
      fun buildInvGammaPlus (sgnU : real) : BallSeries.complex_series =
        let
          val gVal = ComplexBall.fromRealBall (RealConst.eulerGamma wp)
          fun coeffs (k, acc) =
            if Int.>= (k, len1) then List.rev acc
            else if k = 0 then coeffs (1, ComplexBall.zero :: acc)
            else if k = 1 then
              coeffs (2, (if sgnU > 0.0 then ComplexBall.neg gVal else gVal) :: acc)
            else
              let
                val zk = zetaComplex wp (ComplexBall.fromInt k)
                val c0 = ComplexBall.divide wp (zk, ComplexBall.fromInt k)
                val c = if sgnU > 0.0 andalso Int.rem (k, 2) = 1 then ComplexBall.neg c0 else c0
              in
                coeffs (Int.+ (k, 1), c :: acc)
              end
          val lgJet = BallSeries.complexFromList (coeffs (0, []))
        in
          BallSeries.complexExp wp (len1, BallSeries.complexNeg lgJet)
        end
      val invGPlus = buildInvGammaPlus 1.0
      val invGMinus = buildInvGammaPlus ~1.0
      val halfZ = ComplexBall.mul2Exp (z, IntInf.~ z1)
      val w0 = ComplexBall.sqr wp halfZ
      val w = if isK then w0 else ComplexBall.neg w0
      val lnHalfZ = ComplexElem.ln wp halfZ
      val hzPowT = BallSeries.complexExp wp (len1, BallSeries.complexFromList [ComplexBall.zero, lnHalfZ])
      val hzPowNegT = BallSeries.complexExp wp (len1, BallSeries.complexFromList [ComplexBall.zero, ComplexBall.neg lnHalfZ])
      val halfZN = ComplexBall.powInt wp (halfZ, IntInf.fromInt n)
      val halfZNegN = ComplexBall.powInt wp (halfZ, IntInf.fromInt (Int.~ n))
      (* J/I_{n+t}(z) jet *)
      fun buildPosSeries () : BallSeries.complex_series =
        let
          (* 1/Gamma(n+1+t) = invGPlus / ((1+t)...(n+t)) *)
          fun prodLinear (j, acc) =
            if Int.> (j, n) then acc
            else
              let
                val lin = BallSeries.complexFromList [ComplexBall.fromInt j, ComplexBall.one]
              in
                prodLinear (Int.+ (j, 1), BallSeries.complexMul wp (len1, acc, lin))
              end
          val pochJet = prodLinear (1, BallSeries.complexConst ComplexBall.one)
          val invGN1 = BallSeries.complexDivide wp (len1, invGPlus, pochJet)
          fun sumLoop (k, termJet, accJet) =
            if Int.> (k, 300) then accJet
            else
              let
                val kNext = Int.+ (k, 1)
                val lin = BallSeries.complexFromList [ComplexBall.fromInt (Int.+ (n, kNext)), ComplexBall.one]
                val num = BallSeries.complexScale wp (ComplexBall.divide wp (w, ComplexBall.fromInt kNext), termJet)
                val nextTerm = BallSeries.complexDivide wp (len1, num, lin)
                val nextAcc = BallSeries.complexAdd wp (accJet, nextTerm)
                val c0Mag = complexMagUpper (BallSeries.complexCoeff (nextTerm, 0))
              in
                if Int.> (kNext, 2) andalso Mag.compare (c0Mag, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 24))))) <> GREATER then
                  nextAcc
                else
                  sumLoop (kNext, nextTerm, nextAcc)
              end
          val sum0 = sumLoop (0, invGN1, invGN1)
        in
          BallSeries.complexScale wp (halfZN, BallSeries.complexMul wp (len1, hzPowT, sum0))
        end
      (* J/I_{-n-t}(z) jet *)
      fun buildNegSeries () : BallSeries.complex_series =
        let
          fun pochNegFrom (startJ, acc) =
            if Int.>= (startJ, n) then acc
            else
              let
                val lin = BallSeries.complexFromList [ComplexBall.fromInt (Int.- (Int.+ (startJ, 1), n)), ComplexBall.neg ComplexBall.one]
              in
                pochNegFrom (Int.+ (startJ, 1), BallSeries.complexMul wp (len1, acc, lin))
              end
          fun sumHead (k, wPowOverK, acc) =
            if Int.>= (k, n) then (wPowOverK, acc)
            else
              let
                val pLin = pochNegFrom (k, invGMinus)
                val term = BallSeries.complexScale wp (wPowOverK, pLin)
                val nextW = ComplexBall.divide wp (ComplexBall.mul wp (wPowOverK, w), ComplexBall.fromInt (Int.+ (k, 1)))
              in
                sumHead (Int.+ (k, 1), nextW, BallSeries.complexAdd wp (acc, term))
              end
          val (wN, headAcc) = sumHead (0, ComplexBall.one, BallSeries.complexZero)
          val termN = BallSeries.complexScale wp (wN, invGMinus)
          fun sumTail (m, termJet, accJet) =
            if Int.> (m, 300) then accJet
            else
              let
                val mNext = Int.+ (m, 1)
                val lin = BallSeries.complexFromList [ComplexBall.fromInt mNext, ComplexBall.neg ComplexBall.one]
                val scaled = BallSeries.complexScale wp (ComplexBall.divide wp (w, ComplexBall.fromInt (Int.+ (n, mNext))), termJet)
                val nextTerm = BallSeries.complexDivide wp (len1, scaled, lin)
                val nextAcc = BallSeries.complexAdd wp (accJet, nextTerm)
                val c0Mag = complexMagUpper (BallSeries.complexCoeff (nextTerm, 0))
              in
                if Int.> (mNext, 2) andalso Mag.compare (c0Mag, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 24))))) <> GREATER then
                  nextAcc
                else
                  sumTail (mNext, nextTerm, nextAcc)
              end
          val sum0 = sumTail (0, termN, BallSeries.complexAdd wp (headAcc, termN))
        in
          BallSeries.complexScale wp (halfZNegN, BallSeries.complexMul wp (len1, hzPowNegT, sum0))
        end
      val posJet = buildPosSeries ()
      val negJet = buildNegSeries ()
      (* For K_{n+t}: (-1)^n * pi/2 * (t / sin(pi*t)) * (I_{-n-t} - I_{n+t}) / t
         For Y_{n+t}: (J_{n+t}*cos(pi*t) - (-1)^n * J_{-n-t}) / sin(pi*t) *)
      val piC = ComplexBall.fromRealBall (RealConst.pi wp)
      val piT = BallSeries.complexFromList [ComplexBall.zero, piC]
      val (sinPiT, cosPiT) = BallSeries.complexSinCos wp (len1, piT)
      fun shiftDivT s =
        let
          val cs = BallSeries.complexToList s
        in
          case cs of
            [] => BallSeries.complexZero
          | _ :: rest => BallSeries.complexFromList rest
        end
      val sinPiT_over_t = shiftDivT sinPiT
      val diffOverT =
        if isK then
          shiftDivT (BallSeries.complexSub wp (negJet, posJet))
        else
          let
            val negSigned = if Int.rem (n, 2) = 0 then negJet else BallSeries.complexNeg negJet
            val num = BallSeries.complexSub wp (BallSeries.complexMul wp (len1, posJet, cosPiT), negSigned)
          in
            shiftDivT num
          end
      val rawJet = BallSeries.complexDivide wp (len, diffOverT, sinPiT_over_t)
      val res0 = BallSeries.complexEval wp (rawJet, tBall)
      (* Rigorous Cauchy Taylor truncation bound on |u| <= 0.25 *)
      val cauchyRem =
        let
          val ratio = Mag.divide (tMag, Mag.fromReal 0.25)
        in
          if Mag.compare (ratio, Mag.one) <> LESS then Mag.posInf
          else
            let
              val hzMag = complexMagUpper halfZ
              val hzLo = complexAbsLower halfZ
              val hzNegMag = if Mag.isZero hzLo then Mag.posInf else Mag.inv hzLo
              val hzMax = Mag.max (hzMag, hzNegMag)
              val wExp = Mag.exp (complexMagUpper w)
              val nFactM = Mag.fromIntInf (factIntInf (Int.+ (n, 1)))
              val boundJ = Mag.mul (Mag.pow (hzMax, Int.+ (n, 1)), Mag.mul (Mag.fromInt 16, Mag.mul (nFactM, wExp)))
              val m025 = Mag.mul (Mag.fromInt 8, boundJ)
            in
              Mag.divide (Mag.mul (m025, Mag.pow (ratio, len)), Mag.subLower (Mag.one, ratio))
            end
        end
      val resBounded = ComplexBall.addError (res0, cauchyRem)
      val resScaled =
        if isK then
          let
            val halfPi = ComplexBall.fromRealBall (RealConst.halfPi wp)
            val v = ComplexBall.mul wp (halfPi, resBounded)
          in
            if Int.rem (n, 2) = 0 then v else ComplexBall.neg v
          end
        else resBounded
    in
      if isK then resScaled
      else if Int.>= (nIn, 0) orelse Int.rem (n, 2) = 0 then resScaled
      else ComplexBall.neg resScaled
    end

  fun besselKComplex (prec : int) (nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite nu) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.containsZero z then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if BigFloat.lt (realUpper64 x, BigFloat.zero) then
            let
              val w = ComplexBall.neg z
              val kw = besselKComplex wp (nu, w)
              val iw = besselIComplex wp (nu, w)
              val piI = ComplexBall.rect (RealBall.zero, RealConst.pi wp)
              fun branch upper =
                let
                  val phase = ComplexElem.expPiI wp (if upper then ComplexBall.neg nu else nu)
                  val term2 = ComplexBall.mul wp (piI, iw)
                in
                  if upper then ComplexBall.sub wp (ComplexBall.mul wp (phase, kw), term2)
                  else ComplexBall.add wp (ComplexBall.mul wp (phase, kw), term2)
                end
            in
              if RealBall.isPositive y then ComplexBall.add prec (branch true, ComplexBall.zero)
              else if RealBall.isNegative y then ComplexBall.add prec (branch false, ComplexBall.zero)
              else ComplexBall.union prec (branch true, branch false)
            end
          else
            case (if BigFloat.ge (realLower64 x, BigFloat.zero) then besselKAsympDirect (wp, nu, z) else NONE) of
              SOME res => ComplexBall.add prec (res, ComplexBall.zero)
            | NONE =>
                let
                  val zMag = Mag.toReal (complexMagUpper z)
                  val extra = Int.min (Int.* (3, prec), Real.ceil (3.0 * zMag / ln2Lower))
                  val wp2 = workPrec (prec, extra)
                in
                  case complexExactRealInt nu of
                    SOME n =>
                      if IntInf.<= (IntInf.abs n, IntInf.fromInt 2000) then
                        ComplexBall.add prec (besselYKIntSeries (wp2, IntInf.toInt n, z, true), ComplexBall.zero)
                      else ComplexBall.indeterminate
                  | NONE =>
                      if complexContainsAnyInt nu then
                        let
                          val nNear = BigFloat.roundInt (RealBall.mid (ComplexBall.re nu))
                        in
                          ComplexBall.add prec (besselYKStraddleSeries (wp2, IntInf.toInt nNear, nu, z, true), ComplexBall.zero)
                        end
                      else
                        let
                          val nNear = BigFloat.roundInt (RealBall.mid (ComplexBall.re nu))
                          val dNu = negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, nu, ComplexBall.fromIntInf nNear)))
                          val wp3 = workPrec (prec, Int.max (extra, Int.min (prec, dNu)))
                          val iNeg = besselIComplex wp3 (ComplexBall.neg nu, z)
                          val iPos = besselIComplex wp3 (nu, z)
                          val sNu = ComplexElem.sinPi wp3 nu
                          val halfPi = ComplexBall.fromRealBall (RealConst.halfPi wp3)
                        in
                          ComplexBall.mul prec (halfPi, ComplexBall.divide wp3 (ComplexBall.sub wp3 (iNeg, iPos), sNu))
                        end
                end
        end
    end

  and besselIComplex (prec : int) (nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite nu) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then
        case complexExactRealInt nu of
          SOME n => if n = z0 then ComplexBall.one else ComplexBall.zero
        | NONE =>
            if RealBall.isPositive (ComplexBall.re nu) then ComplexBall.zero
            else ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if BigFloat.lt (realUpper64 x, BigFloat.zero) then
            let
              val w = ComplexBall.neg z
              val iw = besselIComplex wp (nu, w)
            in
              if RealBall.isPositive y then
                ComplexBall.mul prec (ComplexElem.expPiI wp nu, iw)
              else if RealBall.isNegative y then
                ComplexBall.mul prec (ComplexElem.expPiI wp (ComplexBall.neg nu), iw)
              else
                ComplexBall.union prec
                  (ComplexBall.mul wp (ComplexElem.expPiI wp nu, iw),
                   ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.neg nu), iw))
            end
          else
            case (if BigFloat.ge (realLower64 x, BigFloat.zero) then besselIAsympPos (wp, nu, z) else NONE) of
              SOME res => ComplexBall.add prec (res, ComplexBall.zero)
            | NONE =>
                let
                  val xLo = realAbsLower x
                  val yLo = realAbsLower y
                in
                  if Mag.compare (complexAbsLower z, Mag.fromReal (1.5 * Real.fromInt wp * ln2Lower + 24.0)) = GREATER andalso
                     Mag.compare (yLo, Mag.mul (xLo, Mag.fromReal 0.6)) = GREATER then
                    (* Near imaginary axis: rotate I_nu(z) = exp(-+ i*pi*nu/2) * J_nu(+- i*z) *)
                    if RealBall.isPositive y then
                      let
                        val phase = ComplexElem.expPiI wp (ComplexBall.mul2Exp (nu, IntInf.~ z1))
                      in
                        ComplexBall.mul prec (phase, besselJComplex wp (nu, ComplexBall.neg (ComplexBall.mulI z)))
                      end
                    else
                      let
                        val phase = ComplexElem.expPiI wp (ComplexBall.neg (ComplexBall.mul2Exp (nu, IntInf.~ z1)))
                      in
                        ComplexBall.mul prec (phase, besselJComplex wp (nu, ComplexBall.mulI z))
                      end
                  else
                    let
                      val zMag = Mag.toReal (complexMagUpper z)
                      val extra =
                        if ComplexBall.isReal z andalso RealBall.isPositive x andalso
                           ComplexBall.isReal nu andalso BigFloat.gt (realLower64 (ComplexBall.re nu), BigFloat.negOne) then 0
                        else Int.min (Int.* (3, prec), Real.ceil (2.0 * zMag / ln2Lower))
                      val wp2 = workPrec (prec, extra)
                    in
                      ComplexBall.add prec (besselJI_SeriesCore (wp2, nu, z, true), ComplexBall.zero)
                    end
                end
        end
    end

  and besselJYAsympRight (wp : int, nu : ComplexBall.t, z : ComplexBall.t) : (ComplexBall.t * ComplexBall.t) option =
    let
      val xLo = realAbsLower (ComplexBall.re z)
      val yHi = realMagUpper (ComplexBall.im z)
    in
      if Mag.isZero xLo orelse Mag.compare (yHi, xLo) = GREATER then NONE
      else
        let
          val halfNu = ComplexBall.mul2Exp (nu, IntInf.~ z1)
          val minusIZ = ComplexBall.neg (ComplexBall.mulI z)
          val plusIZ = ComplexBall.mulI z
        in
          case (besselKAsympDirect (wp, nu, minusIZ), besselKAsympDirect (wp, nu, plusIZ)) of
            (SOME km, SOME kp) =>
              let
                val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
                val h1 = ComplexBall.divI (ComplexBall.mul wp (twoOverPi,
                           ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.neg halfNu), km)))
                val h2 = ComplexBall.neg (ComplexBall.divI (ComplexBall.mul wp (twoOverPi,
                           ComplexBall.mul wp (ComplexElem.expPiI wp halfNu, kp))))
                val jVal = ComplexBall.mul2Exp (ComplexBall.add wp (h1, h2), IntInf.~ z1)
                val yVal = ComplexBall.mul2Exp (ComplexBall.divI (ComplexBall.sub wp (h1, h2)), IntInf.~ z1)
              in
                SOME (jVal, yVal)
              end
          | _ => NONE
        end
    end

  and besselJComplex (prec : int) (nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite nu) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then
        case complexExactRealInt nu of
          SOME n => if n = z0 then ComplexBall.one else ComplexBall.zero
        | NONE =>
            if RealBall.isPositive (ComplexBall.re nu) then ComplexBall.zero
            else ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if BigFloat.lt (realUpper64 x, BigFloat.zero) then
            let
              val w = ComplexBall.neg z
              val jw = besselJComplex wp (nu, w)
            in
              if RealBall.isPositive y then
                ComplexBall.mul prec (ComplexElem.expPiI wp nu, jw)
              else if RealBall.isNegative y then
                ComplexBall.mul prec (ComplexElem.expPiI wp (ComplexBall.neg nu), jw)
              else
                ComplexBall.union prec
                  (ComplexBall.mul wp (ComplexElem.expPiI wp nu, jw),
                   ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.neg nu), jw))
            end
          else
            case (if BigFloat.ge (realLower64 x, BigFloat.zero) then besselJYAsympRight (wp, nu, z) else NONE) of
              SOME (jVal, _) => ComplexBall.add prec (jVal, ComplexBall.zero)
            | NONE =>
                let
                  val xLo = realAbsLower x
                  val yLo = realAbsLower y
                in
                  if Mag.compare (complexAbsLower z, Mag.fromReal (1.5 * Real.fromInt wp * ln2Lower + 24.0)) = GREATER andalso
                     Mag.compare (yLo, xLo) = GREATER then
                    (* Near imaginary axis: J_nu(z) = exp(+- i*pi*nu/2) * I_nu(-+ i*z) *)
                    if RealBall.isPositive y then
                      let
                        val phase = ComplexElem.expPiI wp (ComplexBall.mul2Exp (nu, IntInf.~ z1))
                      in
                        ComplexBall.mul prec (phase, besselIComplex wp (nu, ComplexBall.neg (ComplexBall.mulI z)))
                      end
                    else
                      let
                        val phase = ComplexElem.expPiI wp (ComplexBall.neg (ComplexBall.mul2Exp (nu, IntInf.~ z1)))
                      in
                        ComplexBall.mul prec (phase, besselIComplex wp (nu, ComplexBall.mulI z))
                      end
                  else
                    let
                      val zMag = Mag.toReal (complexMagUpper z)
                      val extra = Int.min (Int.* (3, prec), Real.ceil (2.0 * zMag / ln2Lower))
                      val wp2 = workPrec (prec, extra)
                    in
                      ComplexBall.add prec (besselJI_SeriesCore (wp2, nu, z, false), ComplexBall.zero)
                    end
                end
        end
    end

  and besselYComplex (prec : int) (nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite nu) orelse not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.containsZero z then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if BigFloat.lt (realUpper64 x, BigFloat.zero) then
            let
              val w = ComplexBall.neg z
              val yw = besselYComplex wp (nu, w)
              val jw = besselJComplex wp (nu, w)
              val twoICosC = ComplexBall.mul2Exp (ComplexBall.mulI (ComplexElem.cosPi wp nu), z1)
              fun branch upper =
                let
                  val phase = ComplexElem.expPiI wp (if upper then ComplexBall.neg nu else nu)
                  val term2 = ComplexBall.mul wp (twoICosC, jw)
                in
                  if upper then ComplexBall.add wp (ComplexBall.mul wp (phase, yw), term2)
                  else ComplexBall.sub wp (ComplexBall.mul wp (phase, yw), term2)
                end
            in
              if RealBall.isPositive y then ComplexBall.add prec (branch true, ComplexBall.zero)
              else if RealBall.isNegative y then ComplexBall.add prec (branch false, ComplexBall.zero)
              else ComplexBall.union prec (branch true, branch false)
            end
          else
            case (if BigFloat.ge (realLower64 x, BigFloat.zero) then besselJYAsympRight (wp, nu, z) else NONE) of
              SOME (_, yVal) => ComplexBall.add prec (yVal, ComplexBall.zero)
            | NONE =>
                let
                  val xLo = realAbsLower x
                  val yLo = realAbsLower y
                in
                  if Mag.compare (complexAbsLower z, Mag.fromReal (1.5 * Real.fromInt wp * ln2Lower + 24.0)) = GREATER andalso
                     Mag.compare (yLo, xLo) = GREATER then
                    (* Near imaginary axis: Y_nu(z) via H^(1), H^(2) -> K_nu(-iz), K_nu(+iz) or I_nu/K_nu *)
                    if RealBall.isPositive y then
                      let
                        val w = ComplexBall.neg (ComplexBall.mulI z) (* Re(w) = y > 0 *)
                        val iVal = besselIComplex wp (nu, w)
                        val kVal = besselKComplex wp (nu, w)
                        val phase1 = ComplexElem.expPiI wp (ComplexBall.mul2Exp (nu, IntInf.~ z1))
                        val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
                      in
                        ComplexBall.sub prec
                          (ComplexBall.mul wp (ComplexBall.mulI phase1, iVal),
                           ComplexBall.mul wp (twoOverPi, ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.neg (ComplexBall.mul2Exp (nu, IntInf.~ z1))), kVal)))
                      end
                    else
                      let
                        val w = ComplexBall.mulI z (* Re(w) = -y > 0 *)
                        val iVal = besselIComplex wp (nu, w)
                        val kVal = besselKComplex wp (nu, w)
                        val phase1 = ComplexElem.expPiI wp (ComplexBall.neg (ComplexBall.mul2Exp (nu, IntInf.~ z1)))
                        val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
                      in
                        ComplexBall.sub prec
                          (ComplexBall.neg (ComplexBall.mul wp (ComplexBall.mulI phase1, iVal)),
                           ComplexBall.mul wp (twoOverPi, ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.mul2Exp (nu, IntInf.~ z1)), kVal)))
                      end
                  else
                    let
                      val zMag = Mag.toReal (complexMagUpper z)
                      val extra = Int.min (Int.* (3, prec), Real.ceil (2.0 * zMag / ln2Lower))
                      val wp2 = workPrec (prec, extra)
                    in
                      case complexExactRealInt nu of
                        SOME n =>
                          if IntInf.<= (IntInf.abs n, IntInf.fromInt 2000) then
                            ComplexBall.add prec (besselYKIntSeries (wp2, IntInf.toInt n, z, false), ComplexBall.zero)
                          else ComplexBall.indeterminate
                      | NONE =>
                          if complexContainsAnyInt nu then
                            let
                              val nNear = BigFloat.roundInt (RealBall.mid (ComplexBall.re nu))
                            in
                              ComplexBall.add prec (besselYKStraddleSeries (wp2, IntInf.toInt nNear, nu, z, false), ComplexBall.zero)
                            end
                          else
                            let
                              val nNear = BigFloat.roundInt (RealBall.mid (ComplexBall.re nu))
                              val dNu = negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, nu, ComplexBall.fromIntInf nNear)))
                              val wp3 = workPrec (prec, Int.max (extra, Int.min (prec, dNu)))
                              val jPos = besselJComplex wp3 (nu, z)
                              val jNeg = besselJComplex wp3 (ComplexBall.neg nu, z)
                              val cNu = ComplexElem.cosPi wp3 nu
                              val sNu = ComplexElem.sinPi wp3 nu
                            in
                              ComplexBall.divide prec (ComplexBall.sub wp3 (ComplexBall.mul wp3 (jPos, cNu), jNeg), sNu)
                            end
                    end
                end
        end
    end

  fun besselJReal (prec : int) (nu : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite nu) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if not (RealBall.isPositive x) then
        case ballExactInt nu of
          SOME n =>
            if RealBall.isZero x then
              if n = z0 then RealBall.one else RealBall.zero
            else
              let
                val wp = workPrec (prec, 0)
                val c = besselJComplex wp (ComplexBall.fromRealBall nu, ComplexBall.fromRealBall x)
              in
                RealBall.add prec (ComplexBall.re c, RealBall.zero)
              end
        | NONE =>
            if RealBall.isZero x andalso RealBall.isPositive nu then RealBall.zero
            else RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val c = besselJComplex wp (ComplexBall.fromRealBall nu, ComplexBall.fromRealBall x)
        in
          RealBall.add prec (ComplexBall.re c, RealBall.zero)
        end
    end

  fun besselIReal (prec : int) (nu : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite nu) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if not (RealBall.isPositive x) then
        case ballExactInt nu of
          SOME n =>
            if RealBall.isZero x then
              if n = z0 then RealBall.one else RealBall.zero
            else
              let
                val wp = workPrec (prec, 0)
                val c = besselIComplex wp (ComplexBall.fromRealBall nu, ComplexBall.fromRealBall x)
              in
                RealBall.add prec (ComplexBall.re c, RealBall.zero)
              end
        | NONE =>
            if RealBall.isZero x andalso RealBall.isPositive nu then RealBall.zero
            else RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val c = besselIComplex wp (ComplexBall.fromRealBall nu, ComplexBall.fromRealBall x)
        in
          RealBall.add prec (ComplexBall.re c, RealBall.zero)
        end
    end

  fun besselYReal (prec : int) (nu : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite nu) orelse not (RealBall.isFinite x) orelse not (RealBall.isPositive x) then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val c = besselYComplex wp (ComplexBall.fromRealBall nu, ComplexBall.fromRealBall x)
        in
          RealBall.add prec (ComplexBall.re c, RealBall.zero)
        end
    end

  fun besselKReal (prec : int) (nu : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite nu) orelse not (RealBall.isFinite x) orelse not (RealBall.isPositive x) then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val c = besselKComplex wp (ComplexBall.fromRealBall nu, ComplexBall.fromRealBall x)
        in
          RealBall.add prec (ComplexBall.re c, RealBall.zero)
        end
    end

  (* ---- Airy Ai, Bi, Ai', Bi' ---- *)

  fun airyMaclaurin (wp : int, z : ComplexBall.t) : ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t =
    let
      val z3 = ComplexBall.mul wp (ComplexBall.sqr wp z, z)
      val z3Mag = complexMagUpper z3
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
      fun loop (k, fT, gT, fpT, gpT, fS, gS, fpS, gpS) =
        if Int.> (k, maxSeriesTerms) then
          (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val kNext = Int.+ (k, 1)
            val m3 = Int.* (3, kNext)
            val dF = ComplexBall.fromInt (Int.* (Int.- (m3, 1), m3))
            val dG = ComplexBall.fromInt (Int.* (m3, Int.+ (m3, 1)))
            val dFp = ComplexBall.fromInt (Int.* (Int.- (m3, 3), Int.- (m3, 1)))
            val dGp = ComplexBall.fromInt (Int.* (Int.- (m3, 2), m3))
            val fNext = ComplexBall.divide wp (ComplexBall.mul wp (fT, z3), dF)
            val gNext = ComplexBall.divide wp (ComplexBall.mul wp (gT, z3), dG)
            val fpNext =
              if kNext = 1 then ComplexBall.mul2Exp (ComplexBall.sqr wp z, IntInf.~ z1)
              else ComplexBall.divide wp (ComplexBall.mul wp (fpT, z3), dFp)
            val gpNext = ComplexBall.divide wp (ComplexBall.mul wp (gpT, z3), dGp)
            val fS1 = ComplexBall.add wp (fS, fNext)
            val gS1 = ComplexBall.add wp (gS, gNext)
            val fpS1 = ComplexBall.add wp (fpS, fpNext)
            val gpS1 = ComplexBall.add wp (gpS, gpNext)
            val denomLo = Mag.mulLower (Mag.fromInt (Int.- (m3, 3)), Mag.fromInt (Int.- (m3, 1)))
          in
            if Int.> (m3, 3) andalso Mag.compare (denomLo, Mag.mul2Exp (z3Mag, z1)) = GREATER then
              let
                val ratio = Mag.divide (z3Mag, denomLo)
                fun tailOf (t, s) =
                  let
                    val tm = Mag.divide (Mag.mul (complexMagUpper t, ratio), Mag.subLower (Mag.one, ratio))
                    val sm = Mag.max (Mag.one, complexMagUpper s)
                  in
                    (tm, Mag.compare (tm, Mag.mul (sm, target)) <> GREATER)
                  end
                val (tf, ok1) = tailOf (fNext, fS1)
                val (tg, ok2) = tailOf (gNext, gS1)
                val (tfp, ok3) = tailOf (fpNext, fpS1)
                val (tgp, ok4) = tailOf (gpNext, gpS1)
              in
                if ok1 andalso ok2 andalso ok3 andalso ok4 then
                  (ComplexBall.addError (fS1, tf),
                   ComplexBall.addError (gS1, tg),
                   ComplexBall.addError (fpS1, tfp),
                   ComplexBall.addError (gpS1, tgp))
                else
                  loop (kNext, fNext, gNext, fpNext, gpNext, fS1, gS1, fpS1, gpS1)
              end
            else
              loop (kNext, fNext, gNext, fpNext, gpNext, fS1, gS1, fpS1, gpS1)
          end
      val (f, g, fp, gp) =
        loop (0, ComplexBall.one, z, ComplexBall.zero, ComplexBall.one,
                 ComplexBall.one, z, ComplexBall.zero, ComplexBall.one)
      val third = RealBall.fromRational wp (Rational.make (z1, IntInf.fromInt 3))
      val twoThird = RealBall.mul2Exp (third, z1)
      val c1 = ComplexBall.fromRealBall (RealBall.divide wp (RealBall.one,
                 RealBall.mul wp (RealElem.pow wp (RealBall.fromInt 3, twoThird), gammaReal wp twoThird)))
      val c2 = ComplexBall.fromRealBall (RealBall.divide wp (RealBall.one,
                 RealBall.mul wp (RealElem.pow wp (RealBall.fromInt 3, third), gammaReal wp third)))
      val sqrt3 = ComplexBall.fromRealBall (RealBall.sqrt wp (RealBall.fromInt 3))
      val ai = ComplexBall.sub wp (ComplexBall.mul wp (c1, f), ComplexBall.mul wp (c2, g))
      val bi = ComplexBall.mul wp (sqrt3, ComplexBall.add wp (ComplexBall.mul wp (c1, f), ComplexBall.mul wp (c2, g)))
      val aip = ComplexBall.sub wp (ComplexBall.mul wp (c1, fp), ComplexBall.mul wp (c2, gp))
      val bip = ComplexBall.mul wp (sqrt3, ComplexBall.add wp (ComplexBall.mul wp (c1, fp), ComplexBall.mul wp (c2, gp)))
    in
      (ai, bi, aip, bip)
    end

  fun airyComplexAll (prec : int, z : ComplexBall.t) : ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t =
    if not (ComplexBall.isFinite z) then
      (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate)
    else
      let
        val wp = workPrec (prec, 0)
        val zMag = Mag.toReal (complexMagUpper z)
        val zetaMagApprox = (2.0 / 3.0) * zMag * Math.sqrt zMag
      in
        if zetaMagApprox <= 1.5 * Real.fromInt wp * ln2Lower + 24.0 orelse
           Mag.compare (complexAbsLower z, Mag.fromReal 4.0) = LESS then
          let
            val extra = Int.min (Int.* (3, prec), Real.ceil (2.2 * zetaMagApprox / ln2Lower))
            val wp2 = workPrec (prec, extra)
            val (ai, bi, aip, bip) = airyMaclaurin (wp2, z)
          in
            (ComplexBall.add prec (ai, ComplexBall.zero),
             ComplexBall.add prec (bi, ComplexBall.zero),
             ComplexBall.add prec (aip, ComplexBall.zero),
             ComplexBall.add prec (bip, ComplexBall.zero))
          end
        else
          let
            val x = ComplexBall.re z
            val y = ComplexBall.im z
            val xLo = realLower64 x
            val xHi = realUpper64 x
            val yHi = realMagUpper y
            val thirdC = ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt 3))
            val twoThirdC = ComplexBall.mul2Exp (thirdC, z1)
            val sqrt3C = ComplexBall.fromRealBall (RealBall.sqrt wp (RealBall.fromInt 3))
            val piC = ComplexBall.fromRealBall (RealConst.pi wp)
          in
            if BigFloat.ge (xLo, BigFloat.zero) andalso
               Mag.compare (yHi, Mag.mul (realAbsLower x, Mag.fromReal 1.6)) <> GREATER then
              (* |arg(z)| <= ~58 deg <= pi/3 -> Re(zeta) >= 0 *)
              let
                val zeta = ComplexBall.mul wp (twoThirdC, ComplexBall.mul wp (z, ComplexBall.sqrt wp z))
                val sqrtZ3 = ComplexBall.sqrt wp (ComplexBall.divide wp (z, ComplexBall.fromInt 3))
                val zOverSqrt3 = ComplexBall.divide wp (z, sqrt3C)
                val k13 = besselKComplex wp (thirdC, zeta)
                val k23 = besselKComplex wp (twoThirdC, zeta)
                val ai = ComplexBall.divide prec (ComplexBall.mul wp (sqrtZ3, k13), piC)
                val aip = ComplexBall.neg (ComplexBall.divide prec (ComplexBall.mul wp (zOverSqrt3, k23), piC))
                val ip13 = besselIComplex wp (thirdC, zeta)
                val im13 = besselIComplex wp (ComplexBall.neg thirdC, zeta)
                val ip23 = besselIComplex wp (twoThirdC, zeta)
                val im23 = besselIComplex wp (ComplexBall.neg twoThirdC, zeta)
                val bi = ComplexBall.mul prec (sqrtZ3, ComplexBall.add wp (im13, ip13))
                val bip = ComplexBall.mul prec (zOverSqrt3, ComplexBall.add wp (im23, ip23))
              in
                (ai, bi, aip, bip)
              end
            else if BigFloat.lt (xHi, BigFloat.zero) andalso
                    Mag.compare (yHi, Mag.mul (realAbsLower x, Mag.fromReal 1.6)) <> GREATER then
              (* |arg(-z)| <= pi/3 -> negative real axis & sector *)
              let
                val w = ComplexBall.neg z
                val eta = ComplexBall.mul wp (twoThirdC, ComplexBall.mul wp (w, ComplexBall.sqrt wp w))
                val sqrtW = ComplexBall.sqrt wp w
                val sqrtW3 = ComplexBall.sqrt wp (ComplexBall.divide wp (w, ComplexBall.fromInt 3))
                val wOver3 = ComplexBall.divide wp (w, ComplexBall.fromInt 3)
                val wOverSqrt3 = ComplexBall.divide wp (w, sqrt3C)
                val j13 = besselJComplex wp (thirdC, eta)
                val jm13 = besselJComplex wp (ComplexBall.neg thirdC, eta)
                val j23 = besselJComplex wp (twoThirdC, eta)
                val jm23 = besselJComplex wp (ComplexBall.neg twoThirdC, eta)
                val ai = ComplexBall.divide prec (ComplexBall.mul wp (sqrtW, ComplexBall.add wp (j13, jm13)),
                           ComplexBall.fromInt 3)
                val bi = ComplexBall.mul prec (sqrtW3, ComplexBall.sub wp (jm13, j13))
                val aip = ComplexBall.neg (ComplexBall.mul prec (wOver3, ComplexBall.sub wp (jm23, j23)))
                val bip = ComplexBall.mul prec (wOverSqrt3, ComplexBall.add wp (jm23, j23))
              in
                (ai, bi, aip, bip)
              end
            else
              (* Near imaginary axis: |arg(z)| around pi/2 *)
              let
                val zeta = ComplexBall.mul wp (twoThirdC, ComplexBall.mul wp (z, ComplexBall.sqrt wp z))
                val sqrtZ3 = ComplexBall.sqrt wp (ComplexBall.divide wp (z, ComplexBall.fromInt 3))
                val zOverSqrt3 = ComplexBall.divide wp (z, sqrt3C)
                val k13 = besselKComplex wp (thirdC, zeta)
                val k23 = besselKComplex wp (twoThirdC, zeta)
                val ai = ComplexBall.divide prec (ComplexBall.mul wp (sqrtZ3, k13), piC)
                val aip = ComplexBall.neg (ComplexBall.divide prec (ComplexBall.mul wp (zOverSqrt3, k23), piC))
                val (bi, bip) =
                  if RealBall.isPositive y then
                    let
                      val rot = ComplexElem.expPiI wp (ComplexBall.neg twoThirdC)
                      val zRot = ComplexBall.mul wp (z, rot)
                      val (aiR, _, aipR, _) = airyComplexAll (wp, zRot)
                      val c1 = ComplexBall.mul2Exp (ComplexElem.expPiI wp (ComplexBall.fromRational wp (Rational.make (IntInf.fromInt ~1, IntInf.fromInt 6))), z1)
                      val c2 = ComplexBall.mul2Exp (ComplexElem.expPiI wp (ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt 6))), z1)
                    in
                      (ComplexBall.add prec (ComplexBall.mulI ai, ComplexBall.mul wp (c1, aiR)),
                       ComplexBall.sub prec (ComplexBall.mulI aip, ComplexBall.mul wp (c2, aipR)))
                    end
                  else if RealBall.isNegative y then
                    let
                      val rot = ComplexElem.expPiI wp twoThirdC
                      val zRot = ComplexBall.mul wp (z, rot)
                      val (aiR, _, aipR, _) = airyComplexAll (wp, zRot)
                      val c1 = ComplexBall.mul2Exp (ComplexElem.expPiI wp (ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt 6))), z1)
                      val c2 = ComplexBall.mul2Exp (ComplexElem.expPiI wp (ComplexBall.fromRational wp (Rational.make (IntInf.fromInt ~1, IntInf.fromInt 6))), z1)
                    in
                      (ComplexBall.add prec (ComplexBall.neg (ComplexBall.mulI ai), ComplexBall.mul wp (c1, aiR)),
                       ComplexBall.sub prec (ComplexBall.neg (ComplexBall.mulI aip), ComplexBall.mul wp (c2, aipR)))
                    end
                  else
                    let
                      val extra = Int.min (Int.* (3, prec), Real.ceil (2.2 * zetaMagApprox / ln2Lower))
                      val (_, bi0, _, bip0) = airyMaclaurin (workPrec (prec, extra), z)
                    in
                      (ComplexBall.add prec (bi0, ComplexBall.zero),
                       ComplexBall.add prec (bip0, ComplexBall.zero))
                    end
              in
                (ai, bi, aip, bip)
              end
          end
      end

  fun airyAiComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; #1 (airyComplexAll (prec, z)))

  fun airyBiComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; #2 (airyComplexAll (prec, z)))

  fun airyAiPrimeComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; #3 (airyComplexAll (prec, z)))

  fun airyBiPrimeComplex (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; #4 (airyComplexAll (prec, z)))

  fun airyAiReal (prec : int) (x : RealBall.t) : RealBall.t =
    (checkPrec prec;
     if not (RealBall.isFinite x) then RealBall.indeterminate
     else RealBall.add prec (ComplexBall.re (airyAiComplex (workPrec (prec, 0)) (ComplexBall.fromRealBall x)), RealBall.zero))

  fun airyBiReal (prec : int) (x : RealBall.t) : RealBall.t =
    (checkPrec prec;
     if not (RealBall.isFinite x) then RealBall.indeterminate
     else RealBall.add prec (ComplexBall.re (airyBiComplex (workPrec (prec, 0)) (ComplexBall.fromRealBall x)), RealBall.zero))

  fun airyAiPrimeReal (prec : int) (x : RealBall.t) : RealBall.t =
    (checkPrec prec;
     if not (RealBall.isFinite x) then RealBall.indeterminate
     else RealBall.add prec (ComplexBall.re (airyAiPrimeComplex (workPrec (prec, 0)) (ComplexBall.fromRealBall x)), RealBall.zero))

  fun airyBiPrimeReal (prec : int) (x : RealBall.t) : RealBall.t =
    (checkPrec prec;
     if not (RealBall.isFinite x) then RealBall.indeterminate
     else RealBall.add prec (ComplexBall.re (airyBiPrimeComplex (workPrec (prec, 0)) (ComplexBall.fromRealBall x)), RealBall.zero))

  (* ---- M9: Orthogonal Polynomials, Hypergeometric, Elliptic, Theta, Weierstrass, Lambert W ---- *)

  (* 1. Classical Orthogonal Polynomials *)

  fun chebyshevT (prec : int) (nIn : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val n = Int.abs nIn
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if n = 0 then RealBall.one
      else if n = 1 then RealBall.add prec (x, RealBall.zero)
      else
        let
          val nBits = IntInf.log2 (IntInf.fromInt (Int.max (2, n)))
          val extra = Int.min (prec, Int.+ (16, Int.* (2, nBits)))
          val wp = workPrec (prec, extra)
          val twoX = RealBall.mul2Exp (x, z1)
          (* Binary doubling returning (T_m, T_{m+1}) for m >= 0 *)
          fun dbl m =
            if m = 0 then (RealBall.one, x)
            else if m = 1 then (x, RealBall.sub wp (RealBall.mul wp (twoX, x), RealBall.one))
            else
              let
                val h = Int.quot (m, 2)
                val (th, th1) = dbl h
                val t2h = RealBall.sub wp (RealBall.mul2Exp (RealBall.sqr wp th, z1), RealBall.one)
                val t2h1 = RealBall.sub wp (RealBall.mul2Exp (RealBall.mul wp (th, th1), z1), x)
              in
                if Int.rem (m, 2) = 0 then (t2h, t2h1)
                else
                  let
                    val t2h2 = RealBall.sub wp (RealBall.mul2Exp (RealBall.sqr wp th1, z1), RealBall.one)
                  in
                    (t2h1, t2h2)
                  end
              end
          val (tn, _) = dbl n
        in
          RealBall.add prec (tn, RealBall.zero)
        end
    end

  fun chebyshevU (prec : int) (nIn : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if nIn = ~1 then RealBall.zero
      else if Int.< (nIn, ~1) then RealBall.neg (chebyshevU prec (Int.- (~2, nIn), x))
      else if nIn = 0 then RealBall.one
      else if nIn = 1 then RealBall.mul2Exp (RealBall.add prec (x, RealBall.zero), z1)
      else
        let
          val nBits = IntInf.log2 (IntInf.fromInt (Int.max (2, nIn)))
          val extra = Int.min (prec, Int.+ (16, Int.* (2, nBits)))
          val wp = workPrec (prec, extra)
          val twoX = RealBall.mul2Exp (x, z1)
          fun matMul ((a00, a01, a10, a11), (b00, b01, b10, b11)) =
            (RealBall.add wp (RealBall.mul wp (a00, b00), RealBall.mul wp (a01, b10)),
             RealBall.add wp (RealBall.mul wp (a00, b01), RealBall.mul wp (a01, b11)),
             RealBall.add wp (RealBall.mul wp (a10, b00), RealBall.mul wp (a11, b10)),
             RealBall.add wp (RealBall.mul wp (a10, b01), RealBall.mul wp (a11, b11)))
          fun matPow (mat, k) =
            if k = 1 then mat
            else
              let
                val h = matPow (mat, Int.quot (k, 2))
                val sq = matMul (h, h)
              in
                if Int.rem (k, 2) = 0 then sq else matMul (sq, mat)
              end
          val (u00, _, _, _) = matPow ((twoX, RealBall.neg RealBall.one, RealBall.one, RealBall.zero), nIn)
        in
          RealBall.add prec (u00, RealBall.zero)
        end
    end

  fun legendreP (prec : int) (n : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) orelse Int.> (n, maxSeriesTerms) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if n = 0 then RealBall.one
      else if n = 1 then RealBall.add prec (x, RealBall.zero)
      else
        let
          val wp = workPrec (prec, Int.min (prec, Int.+ (16, n)))
          fun loop (k, pPrev, pCur) =
            if Int.>= (k, n) then pCur
            else
              let
                val k1 = Int.+ (k, 1)
                val twoK1 = RealBall.fromInt (Int.+ (Int.* (2, k), 1))
                val kB = RealBall.fromInt k
                val num = RealBall.sub wp (RealBall.mul wp (RealBall.mul wp (twoK1, x), pCur),
                                        RealBall.mul wp (kB, pPrev))
                val pNext = RealBall.divide wp (num, RealBall.fromInt k1)
              in
                loop (k1, pCur, pNext)
              end
        in
          RealBall.add prec (loop (1, RealBall.one, x), RealBall.zero)
        end
    end

  fun legendreQ (prec : int) (n : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) orelse Int.> (n, maxSeriesTerms) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if RealBall.lt (RealBall.abs x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, Int.min (prec, Int.+ (16, n)))
          val q0 = RealElem.atanh wp x
        in
          if n = 0 then RealBall.add prec (q0, RealBall.zero)
          else
            let
              val q1 = RealBall.sub wp (RealBall.mul wp (x, q0), RealBall.one)
              fun loop (k, qPrev, qCur) =
                if Int.>= (k, n) then qCur
                else
                  let
                    val k1 = Int.+ (k, 1)
                    val twoK1 = RealBall.fromInt (Int.+ (Int.* (2, k), 1))
                    val kB = RealBall.fromInt k
                    val num = RealBall.sub wp (RealBall.mul wp (RealBall.mul wp (twoK1, x), qCur),
                                            RealBall.mul wp (kB, qPrev))
                    val qNext = RealBall.divide wp (num, RealBall.fromInt k1)
                  in
                    loop (k1, qCur, qNext)
                  end
            in
              RealBall.add prec (loop (1, q0, q1), RealBall.zero)
            end
        end
    end

  fun hermiteH (prec : int) (n : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) orelse Int.> (n, maxSeriesTerms) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if n = 0 then RealBall.one
      else if n = 1 then RealBall.mul2Exp (RealBall.add prec (x, RealBall.zero), z1)
      else
        let
          val wp = workPrec (prec, Int.min (Int.* (2, prec), Int.+ (16, n)))
          val twoX = RealBall.mul2Exp (x, z1)
          fun loop (k, hPrev, hCur) =
            if Int.>= (k, n) then hCur
            else
              let
                val hNext = RealBall.sub wp (RealBall.mul wp (twoX, hCur),
                                          RealBall.mul wp (RealBall.fromInt (Int.* (2, k)), hPrev))
              in
                loop (Int.+ (k, 1), hCur, hNext)
              end
        in
          RealBall.add prec (loop (1, RealBall.one, twoX), RealBall.zero)
        end
    end

  fun laguerreL (prec : int) (n : int, alpha : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) orelse Int.> (n, maxSeriesTerms) orelse
         not (RealBall.isFinite alpha) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if n = 0 then RealBall.one
      else
        let
          val wp = workPrec (prec, Int.min (Int.* (2, prec), Int.+ (16, n)))
          val l1 = RealBall.sub wp (RealBall.add wp (RealBall.one, alpha), x)
        in
          if n = 1 then RealBall.add prec (l1, RealBall.zero)
          else
            let
              fun loop (k, lPrev, lCur) =
                if Int.>= (k, n) then lCur
                else
                  let
                    val k1 = Int.+ (k, 1)
                    val c1 = RealBall.sub wp (RealBall.add wp (RealBall.fromInt (Int.+ (Int.* (2, k), 1)), alpha), x)
                    val c2 = RealBall.add wp (RealBall.fromInt k, alpha)
                    val num = RealBall.sub wp (RealBall.mul wp (c1, lCur), RealBall.mul wp (c2, lPrev))
                    val lNext = RealBall.divide wp (num, RealBall.fromInt k1)
                  in
                    loop (k1, lCur, lNext)
                  end
            in
              RealBall.add prec (loop (1, RealBall.one, l1), RealBall.zero)
            end
        end
    end

  fun jacobiPBinomial (wp : int, n : int, alpha : RealBall.t, beta : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val nAlpha = RealBall.add wp (RealBall.fromInt n, alpha)
      val nBeta = RealBall.add wp (RealBall.fromInt n, beta)
      val xM1 = RealBall.sub wp (x, RealBall.one)
      val xP1 = RealBall.add wp (x, RealBall.one)
      fun buildBinom (u, j, cur, acc) =
        if Int.> (j, n) then List.rev acc
        else
          let
            val next = RealBall.divide wp (RealBall.mul wp (cur, RealBall.sub wp (u, RealBall.fromInt j)),
                                        RealBall.fromInt (Int.+ (j, 1)))
          in
            buildBinom (u, Int.+ (j, 1), next, cur :: acc)
          end
      val cA = Vector.fromList (buildBinom (nAlpha, 0, RealBall.one, []))
      val cB = Vector.fromList (buildBinom (nBeta, 0, RealBall.one, []))
      fun sumTerms (k, acc) =
        if Int.> (k, n) then acc
        else
          let
            val nk = Int.- (n, k)
            val binA = Vector.sub (cA, nk)
            val binB = Vector.sub (cB, k)
            val p1 = RealBall.powInt wp (xM1, IntInf.fromInt k)
            val p2 = RealBall.powInt wp (xP1, IntInf.fromInt nk)
            val term = RealBall.mul wp (RealBall.mul wp (binA, binB), RealBall.mul wp (p1, p2))
          in
            sumTerms (Int.+ (k, 1), RealBall.add wp (acc, term))
          end
    in
      RealBall.mul2Exp (sumTerms (0, RealBall.zero), IntInf.fromInt (Int.~ n))
    end

  fun jacobiP (prec : int) (n : int, alpha : RealBall.t, beta : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) orelse Int.> (n, maxSeriesTerms) orelse
         not (RealBall.isFinite alpha) orelse not (RealBall.isFinite beta) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if n = 0 then RealBall.one
      else
        let
          val wp = workPrec (prec, Int.min (Int.* (2, prec), Int.+ (16, n)))
          val apb = RealBall.add wp (alpha, beta)
          val amb = RealBall.sub wp (alpha, beta)
          val p1 = RealBall.mul2Exp (RealBall.add wp (amb, RealBall.mul wp (RealBall.add wp (apb, twoBall), x)), IntInf.~ z1)
        in
          if n = 1 then RealBall.add prec (p1, RealBall.zero)
          else
            let
              val a2mb2 = RealBall.sub wp (RealBall.sqr wp alpha, RealBall.sqr wp beta)
              fun loop (k, pPrev, pCur) =
                if Int.>= (k, n) then pCur
                else
                  let
                    val k1 = Int.+ (k, 1)
                    val s2k = RealBall.add wp (RealBall.fromInt (Int.* (2, k)), apb)
                    val s2k1 = RealBall.add wp (s2k, RealBall.one)
                    val s2k2 = RealBall.add wp (s2k, twoBall)
                    val sk1 = RealBall.add wp (RealBall.fromInt k1, apb)
                    val c1 = RealBall.mul2Exp (RealBall.mul wp (RealBall.fromInt k1, RealBall.mul wp (sk1, s2k)), z1)
                  in
                    if RealBall.containsZero c1 then
                      jacobiPBinomial (wp, n, alpha, beta, x)
                    else
                      let
                        val c2 = RealBall.mul wp (s2k1, RealBall.add wp (RealBall.mul wp (RealBall.mul wp (s2k, s2k2), x), a2mb2))
                        val c3 = RealBall.mul2Exp (RealBall.mul wp (RealBall.add wp (RealBall.fromInt k, alpha),
                                                                 RealBall.mul wp (RealBall.add wp (RealBall.fromInt k, beta), s2k2)), z1)
                        val num = RealBall.sub wp (RealBall.mul wp (c2, pCur), RealBall.mul wp (c3, pPrev))
                      in
                        loop (k1, pCur, RealBall.divide wp (num, c1))
                      end
                  end
            in
              RealBall.add prec (loop (1, RealBall.one, p1), RealBall.zero)
            end
        end
    end

  fun gegenbauerC (prec : int) (n : int, lambda : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) orelse Int.> (n, maxSeriesTerms) orelse
         not (RealBall.isFinite lambda) orelse not (RealBall.isFinite x) then
        RealBall.indeterminate
      else if n = 0 then RealBall.one
      else
        let
          val wp = workPrec (prec, Int.min (Int.* (2, prec), Int.+ (16, n)))
          val c1 = RealBall.mul2Exp (RealBall.mul wp (lambda, x), z1)
        in
          if n = 1 then RealBall.add prec (c1, RealBall.zero)
          else
            let
              val twoLam = RealBall.mul2Exp (lambda, z1)
              fun loop (k, cPrev, cCur) =
                if Int.>= (k, n) then cCur
                else
                  let
                    val k1 = Int.+ (k, 1)
                    val kB = RealBall.fromInt k
                    val f1 = RealBall.mul2Exp (RealBall.mul wp (RealBall.add wp (kB, lambda), x), z1)
                    val f2 = RealBall.sub wp (RealBall.add wp (kB, twoLam), RealBall.one)
                    val num = RealBall.sub wp (RealBall.mul wp (f1, cCur), RealBall.mul wp (f2, cPrev))
                    val cNext = RealBall.divide wp (num, RealBall.fromInt k1)
                  in
                    loop (k1, cCur, cNext)
                  end
            in
              RealBall.add prec (loop (1, RealBall.one, c1), RealBall.zero)
            end
        end
    end

  (* 2. Generalized & Named Hypergeometric Functions *)

  fun allComplexFinite (xs : ComplexBall.t list) : bool =
    List.all ComplexBall.isFinite xs

  fun findPolyDegree (aList : ComplexBall.t list) : int option =
    let
      fun step (a, best) =
        case complexExactRealInt a of
          SOME n =>
            if IntInf.<= (n, z0) andalso IntInf.>= (n, IntInf.fromInt (Int.~ maxSeriesTerms)) then
              let
                val m = IntInf.toInt (IntInf.~ n)
              in
                case best of
                  NONE => SOME m
                | SOME b => SOME (Int.min (b, m))
              end
            else best
        | NONE => best
    in
      List.foldl step NONE aList
    end

  fun pFqRatioBound (p : int, q : int, aMags : Mag.t list, bMags : Mag.t list, zMag : Mag.t, k : int) : Mag.t =
    let
      val kM = Mag.fromInt k
      val k1M = Mag.fromInt (Int.+ (k, 1))
      fun bOk [] = true
        | bOk (bm :: bs) = Mag.compare (kM, bm) = GREATER andalso bOk bs
    in
      if not (bOk bMags) then Mag.posInf
      else
        let
          fun pairLoop (al, bl, acc) =
            case (al, bl) of
              ([], []) => acc
            | (am :: al', bm :: bl') =>
                let
                  val num = Mag.add (am, kM)
                  val den = Mag.subLower (kM, bm)
                in
                  pairLoop (al', bl', Mag.mul (acc, Mag.divide (num, den)))
                end
            | (am :: al', []) =>
                (* Only p = q + 1 reaches here with one leftover a: sup_{j >= k} (am + j)/(j + 1) = max(1, (am+k)/(k+1)) *)
                let
                  val f = Mag.max (Mag.one, Mag.divide (Mag.add (am, kM), k1M))
                in
                  pairLoop (al', [], Mag.mul (acc, f))
                end
            | ([], bm :: bl') =>
                let
                  val den = Mag.subLower (kM, bm)
                in
                  pairLoop ([], bl', Mag.mul (acc, Mag.inv den))
                end
          val base = pairLoop (aMags, bMags, Mag.one)
          val extraDen = if Int.<= (p, q) then Mag.inv k1M else Mag.one
        in
          Mag.mul (zMag, Mag.mul (base, extraDen))
        end
    end

  fun pFqSeries (wp : int, aList : ComplexBall.t list, bList : ComplexBall.t list, z : ComplexBall.t) : ComplexBall.t =
    if not (allComplexFinite aList) orelse not (allComplexFinite bList) orelse not (ComplexBall.isFinite z) then
      ComplexBall.indeterminate
    else if List.exists complexContainsNonPosInt bList then
      ComplexBall.indeterminate
    else
      case findPolyDegree aList of
        SOME deg =>
          let
            fun polyLoop (k, term, sum) =
              if Int.>= (k, deg) then sum
              else
                let
                  val kB = ComplexBall.fromInt k
                  val num0 = List.foldl (fn (a, acc) => ComplexBall.mul wp (acc, ComplexBall.add wp (a, kB))) ComplexBall.one aList
                  val den0 = List.foldl (fn (b, acc) => ComplexBall.mul wp (acc, ComplexBall.add wp (b, kB))) (ComplexBall.fromInt (Int.+ (k, 1))) bList
                  val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, ComplexBall.mul wp (num0, z)), den0)
                in
                  polyLoop (Int.+ (k, 1), nextTerm, ComplexBall.add wp (sum, nextTerm))
                end
          in
            polyLoop (0, ComplexBall.one, ComplexBall.one)
          end
      | NONE =>
          if ComplexBall.isZero z then ComplexBall.one
          else
            let
              val p = List.length aList
              val q = List.length bList
              val zMag = complexMagUpper z
            in
              if Int.> (p, Int.+ (q, 1)) then ComplexBall.indeterminate
              else if p = Int.+ (q, 1) andalso Mag.compare (zMag, Mag.one) <> LESS then
                ComplexBall.indeterminate
              else
                let
                  val aMags = List.map complexMagUpper aList
                  val bMags = List.map complexMagUpper bList
                  val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 14))))
                  fun loop (k, term, sum) =
                    if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
                    else
                      let
                        val kB = ComplexBall.fromInt k
                        val num0 = List.foldl (fn (a, acc) => ComplexBall.mul wp (acc, ComplexBall.add wp (a, kB))) ComplexBall.one aList
                        val den0 = List.foldl (fn (b, acc) => ComplexBall.mul wp (acc, ComplexBall.add wp (b, kB))) (ComplexBall.fromInt (Int.+ (k, 1))) bList
                        val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, ComplexBall.mul wp (num0, z)), den0)
                        val nextSum = ComplexBall.add wp (sum, nextTerm)
                        val ratio = pFqRatioBound (p, q, aMags, bMags, zMag, Int.+ (k, 1))
                      in
                        if Int.> (k, 1) andalso Mag.compare (ratio, Mag.one) = LESS then
                          let
                            val rem = Mag.divide (Mag.mul (complexMagUpper nextTerm, ratio), Mag.subLower (Mag.one, ratio))
                            val sumMag = Mag.max (Mag.one, complexMagUpper nextSum)
                          in
                            if Mag.compare (rem, Mag.mul (sumMag, target)) <> GREATER then
                              ComplexBall.addError (nextSum, rem)
                            else
                              loop (Int.+ (k, 1), nextTerm, nextSum)
                          end
                        else
                          loop (Int.+ (k, 1), nextTerm, nextSum)
                      end
                in
                  loop (0, ComplexBall.one, ComplexBall.one)
                end
            end

  fun hypergeomPFQ (prec : int) (aList : ComplexBall.t list, bList : ComplexBall.t list, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
      val zMag = Mag.toReal (complexMagUpper z)
      val extra =
        if List.length aList <= List.length bList andalso zMag > 1.0 then
          Int.min (Int.* (3, prec), Real.ceil (2.0 * zMag / ln2Lower))
        else 0
      val wp = workPrec (prec, extra)
    in
      ComplexBall.add prec (pFqSeries (wp, aList, bList, z), ComplexBall.zero)
    end

  fun hypergeom0F1 (prec : int) (b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite b) orelse not (ComplexBall.isFinite z) orelse complexContainsNonPosInt b then
        ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.one
      else
        let
          val zMag = Mag.toReal (complexMagUpper z)
          val wMag = 2.0 * Math.sqrt zMag
          val wp = workPrec (prec, 0)
        in
          if zMag <= 250.0 andalso wMag <= 1.2 * Real.fromInt wp * ln2Lower + 24.0 then
            let
              val extra = Int.min (Int.* (2, prec), Real.ceil (1.5 * wMag / ln2Lower) + 16)
              val wp2 = workPrec (prec, extra)
            in
              ComplexBall.add prec (pFqSeries (wp2, [], [b], z), ComplexBall.zero)
            end
          else
            let
              val nu = ComplexBall.sub wp (b, ComplexBall.one)
              val gb = gammaComplex wp b
            in
              if RealBall.isPositive (ComplexBall.re z) then
                let
                  val twoSqrtZ = ComplexBall.mul2Exp (ComplexBall.sqrt wp z, z1)
                  val powTerm = ComplexElem.pow wp (z, ComplexBall.mul2Exp (ComplexBall.neg nu, IntInf.~ z1))
                  val iVal = besselIComplex wp (nu, twoSqrtZ)
                in
                  ComplexBall.mul prec (ComplexBall.mul wp (gb, powTerm), iVal)
                end
              else if BigFloat.lt (realUpper64 (ComplexBall.re z), BigFloat.zero) then
                let
                  val negZ = ComplexBall.neg z
                  val twoSqrtNZ = ComplexBall.mul2Exp (ComplexBall.sqrt wp negZ, z1)
                  val powTerm = ComplexElem.pow wp (negZ, ComplexBall.mul2Exp (ComplexBall.neg nu, IntInf.~ z1))
                  val jVal = besselJComplex wp (nu, twoSqrtNZ)
                in
                  ComplexBall.mul prec (ComplexBall.mul wp (gb, powTerm), jVal)
                end
              else
                let
                  val extra = Int.min (Int.* (3, prec), Real.ceil (1.6 * wMag / ln2Lower) + 16)
                in
                  ComplexBall.add prec (pFqSeries (workPrec (prec, extra), [], [b], z), ComplexBall.zero)
                end
            end
        end
    end

  (* Asymptotic U(u, v, w) or 2F0(u, u-v+1; ; sgn/w) for large |w| *)
  fun hypergeom2F0Asymp (wp : int, u : ComplexBall.t, v : ComplexBall.t, wPowArg : ComplexBall.t,
                          seriesDen : ComplexBall.t, posSign : bool) : ComplexBall.t option =
    let
      val wAbsLo = complexAbsLower seriesDen
      val uMag = complexMagUpper u
      val qParam = ComplexBall.add wp (ComplexBall.sub wp (u, v), ComplexBall.one)
      val qMag = complexMagUpper qParam
      val xLo = realLower64 (ComplexBall.re seriesDen)
      val yLo = realAbsLower (ComplexBall.im seriesDen)
    in
      if Mag.isZero wAbsLo orelse not (BigFloat.isFinite xLo) then NONE
      else if BigFloat.lt (xLo, BigFloat.zero) andalso Mag.isZero yLo then NONE
      else
        let
          val wInv0 = ComplexBall.inv wp seriesDen
          val wInv = if posSign then wInv0 else ComplexBall.neg wInv0
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
          val maxK = Int.min (800, Int.+ (magApproxBits wAbsLo, 64))
          val secFactor =
            if BigFloat.ge (xLo, BigFloat.zero) then Mag.fromInt 2
            else Mag.mul2Exp (Mag.divide (complexMagUpper seriesDen, yLo), z1)
          fun loop (k, term, sum, prevMag) =
            if Int.> (k, maxK) then NONE
            else
              let
                val kB = ComplexBall.fromInt k
                val f = ComplexBall.mul wp (ComplexBall.add wp (u, kB), ComplexBall.add wp (qParam, kB))
                val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, ComplexBall.mul wp (f, wInv)),
                                                    ComplexBall.fromInt (Int.+ (k, 1)))
                val nextMag = complexMagUpper nextTerm
                val err = Mag.mul (nextMag, secFactor)
                val nextSum = ComplexBall.add wp (sum, nextTerm)
                val minNeed = Mag.add (uMag, qMag)
              in
                if Mag.compare (Mag.fromInt k, minNeed) = GREATER andalso
                   Mag.compare (err, target) <> GREATER then
                  let
                    val wPow = ComplexElem.pow wp (wPowArg, ComplexBall.neg u)
                    val sErr = ComplexBall.addError (nextSum, err)
                  in
                    SOME (ComplexBall.mul wp (wPow, sErr))
                  end
                else if Mag.compare (Mag.fromInt k, minNeed) = GREATER andalso
                        Int.> (k, 4) andalso Mag.compare (nextMag, prevMag) = GREATER then
                  NONE
                else
                  loop (Int.+ (k, 1), nextTerm, nextSum, nextMag)
              end
        in
          loop (0, ComplexBall.one, ComplexBall.one, Mag.posInf)
        end
    end

  fun hypergeom1F1 (prec : int) (a : ComplexBall.t, b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite a) orelse not (ComplexBall.isFinite b) orelse
         not (ComplexBall.isFinite z) orelse complexContainsNonPosInt b then
        ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.one
      else
        case findPolyDegree [a] of
          SOME _ =>
            let
              val zMag = Mag.toReal (complexMagUpper z)
              val extra = Int.min (Int.* (2, prec), Real.ceil (1.6 * zMag / ln2Lower) + 16)
            in
              ComplexBall.add prec (pFqSeries (workPrec (prec, extra), [a], [b], z), ComplexBall.zero)
            end
        | NONE =>
            let
              val bMinusA = ComplexBall.sub (workPrec (prec, 0)) (b, a)
            in
              case findPolyDegree [bMinusA] of
                SOME _ =>
                  let
                    val zMag = Mag.toReal (complexMagUpper z)
                    val extra = Int.min (Int.* (2, prec), Real.ceil (1.6 * zMag / ln2Lower) + 16)
                    val wp = workPrec (prec, extra)
                    val ba = ComplexBall.sub wp (b, a)
                  in
                    ComplexBall.mul prec (ComplexElem.exp wp z, pFqSeries (wp, [ba], [b], ComplexBall.neg z))
                  end
              | NONE =>
                  let
                    val zMag = Mag.toReal (complexMagUpper z)
                    val wp = workPrec (prec, 0)
                  in
                    if zMag <= 240.0 andalso zMag <= 1.2 * Real.fromInt wp * ln2Lower + 24.0 then
                      let
                        val extra = Int.min (Int.* (3, prec), Real.ceil (2.0 * zMag / ln2Lower) + 16)
                        val wp2 = workPrec (prec, extra)
                        val xLo = realLower64 (ComplexBall.re z)
                      in
                        if BigFloat.lt (xLo, BigFloat.zero) then
                          let
                            val ba = ComplexBall.sub wp2 (b, a)
                          in
                            ComplexBall.mul prec (ComplexElem.exp wp2 z, pFqSeries (wp2, [ba], [b], ComplexBall.neg z))
                          end
                        else
                          ComplexBall.add prec (pFqSeries (wp2, [a], [b], z), ComplexBall.zero)
                      end
                    else
                      let
                        val y = ComplexBall.im z
                        val gb = gammaComplex wp b
                        val gA = rgammaComplex wp a
                        val ba = ComplexBall.sub wp (b, a)
                        val gBA = rgammaComplex wp ba
                      in
                        case (hypergeom2F0Asymp (wp, a, b, ComplexBall.neg z, z, false),
                              hypergeom2F0Asymp (wp, ba, b, z, z, true)) of
                          (SOME u1, SOME u2) =>
                            let
                              val t1 = ComplexBall.mul wp (ComplexBall.mul wp (gb, gBA), u1)
                              val expZ = ComplexElem.exp wp z
                              val t2 = ComplexBall.mul wp (ComplexBall.mul wp (gb, gA), ComplexBall.mul wp (expZ, u2))
                            in
                              ComplexBall.add prec (t1, t2)
                            end
                        | _ =>
                            let
                              val extra = Int.min (Int.* (3, prec), Real.ceil (2.0 * zMag / ln2Lower) + 16)
                              val wp2 = workPrec (prec, extra)
                            in
                              if BigFloat.lt (realLower64 (ComplexBall.re z), BigFloat.zero) then
                                ComplexBall.mul prec (ComplexElem.exp wp2 z,
                                  pFqSeries (wp2, [ComplexBall.sub wp2 (b, a)], [b], ComplexBall.neg z))
                              else
                                ComplexBall.add prec (pFqSeries (wp2, [a], [b], z), ComplexBall.zero)
                            end
                      end
                  end
            end
    end

  (* Cut helpers for 2F1: continuous with Arb/DLMF z - i0+ on [1, +inf) *)
  fun lnCut1mZ (wp : int, z : ComplexBall.t) : ComplexBall.t =
    ComplexElem.ln wp (subComplexPreserving (wp, ComplexBall.one, z))

  fun powCut1mZ (wp : int, z : ComplexBall.t, e : ComplexBall.t) : ComplexBall.t =
    ComplexElem.exp wp (ComplexBall.mul wp (e, lnCut1mZ (wp, z)))

  fun powCutNegZ (wp : int, z : ComplexBall.t, e : ComplexBall.t) : ComplexBall.t =
    ComplexElem.exp wp (ComplexBall.mul wp (e, ComplexElem.ln wp (ComplexBall.neg z)))

  fun harmonicSumC (wp : int, m : int) : ComplexBall.t =
    ComplexBall.fromRealBall (harmonicRealBall (wp, m))

  (* DLMF 15.8.10 for c = a + b + m, m >= 0 integer, in w = 1 - z (|w| < 1) *)
  fun hypergeom2F1OneMinusInt (wp : int, a : ComplexBall.t, b : ComplexBall.t, m : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val w = subComplexPreserving (wp, ComplexBall.one, z)
      val c = ComplexBall.add wp (ComplexBall.add wp (a, b), ComplexBall.fromInt m)
      val am = ComplexBall.add wp (a, ComplexBall.fromInt m)
      val bm = ComplexBall.add wp (b, ComplexBall.fromInt m)
      val gc = gammaComplex wp c
      val lnW = lnCut1mZ (wp, z)
      val s1 =
        if m = 0 then ComplexBall.zero
        else
          let
            val m1Fact = ComplexBall.fromIntInf (factIntInf (Int.- (m, 1)))
            val pref1 = ComplexBall.mul wp (ComplexBall.mul wp (gc, m1Fact),
                          ComplexBall.mul wp (rgammaComplex wp am, rgammaComplex wp bm))
            fun sumFin (k, term, acc) =
              if Int.>= (k, Int.- (m, 1)) then acc
              else
                let
                  val kB = ComplexBall.fromInt k
                  val num = ComplexBall.mul wp (ComplexBall.add wp (a, kB), ComplexBall.add wp (b, kB))
                  val den = ComplexBall.mul wp (ComplexBall.fromInt (Int.+ (k, 1)), ComplexBall.fromInt (Int.- (Int.+ (1, k), m)))
                  val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, ComplexBall.mul wp (num, w)), den)
                in
                  sumFin (Int.+ (k, 1), nextTerm, ComplexBall.add wp (acc, nextTerm))
                end
          in
            ComplexBall.mul wp (pref1, sumFin (0, ComplexBall.one, ComplexBall.one))
          end
      val pref20 = ComplexBall.mul wp (gc, ComplexBall.mul wp (rgammaComplex wp a, rgammaComplex wp b))
      val pref2 = if Int.rem (m, 2) = 0 then pref20 else ComplexBall.neg pref20
      val invMFact = ComplexBall.fromRational wp (Rational.make (z1, factIntInf m))
      val wMag = complexMagUpper w
      val aMag = complexMagUpper am
      val bMag = complexMagUpper bm
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 14))))
      val psiA0 = digammaComplex wp am
      val psiB0 = digammaComplex wp bm
      val eulerG = ComplexBall.fromRealBall (RealConst.eulerGamma wp)
      val hM = harmonicSumC (wp, m)
      (* Sum_{k=0}^inf (a+m)_k (b+m)_k / (k! (k+m)!) * (psi(k+1) + psi(k+m+1) - psi(a+m+k) - psi(b+m+k) - ln(1-z)) * w^k *)
      fun sumInf (k, pochProd, wPow, hK, hKM, pA, pB, acc) =
        if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            val psiK1 = ComplexBall.sub wp (hK, eulerG)
            val psiKM1 = ComplexBall.sub wp (hKM, eulerG)
            val bracket = ComplexBall.sub wp (ComplexBall.add wp (psiK1, psiKM1),
                            ComplexBall.add wp (ComplexBall.add wp (pA, pB), lnW))
            val coeff = ComplexBall.mul wp (pochProd, wPow)
            val term = ComplexBall.mul wp (coeff, bracket)
            val nextAcc = ComplexBall.add wp (acc, term)
            val k1 = Int.+ (k, 1)
            val k1M = Int.+ (k1, m)
            val kB = ComplexBall.fromInt k
            val pochNext = ComplexBall.divide wp (ComplexBall.mul wp (pochProd,
                             ComplexBall.mul wp (ComplexBall.add wp (am, kB), ComplexBall.add wp (bm, kB))),
                             ComplexBall.mul wp (ComplexBall.fromInt k1, ComplexBall.fromInt k1M))
            val wNext = ComplexBall.mul wp (wPow, w)
            val hK1 = ComplexBall.add wp (hK, ComplexBall.inv wp (ComplexBall.fromInt k1))
            val hKM1 = ComplexBall.add wp (hKM, ComplexBall.inv wp (ComplexBall.fromInt k1M))
            val pA1 = ComplexBall.add wp (pA, ComplexBall.inv wp (ComplexBall.add wp (am, kB)))
            val pB1 = ComplexBall.add wp (pB, ComplexBall.inv wp (ComplexBall.add wp (bm, kB)))
            val kM = Mag.fromInt k1
            val ratio = Mag.mul (wMag, Mag.mul (Mag.max (Mag.one, Mag.divide (Mag.add (aMag, kM), kM)),
                                                Mag.max (Mag.one, Mag.divide (Mag.add (bMag, kM), Mag.fromInt k1M))))
          in
            if Int.> (k, 2) andalso Mag.compare (ratio, Mag.one) = LESS then
              let
                val bracketBound = Mag.add (complexMagUpper bracket, Mag.mul (Mag.fromInt 2, Mag.inv kM))
                val tail = Mag.divide (Mag.mul (Mag.mul (complexMagUpper coeff, bracketBound), ratio),
                             Mag.subLower (Mag.one, ratio))
                val sumMag = Mag.max (Mag.one, complexMagUpper nextAcc)
              in
                if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                  ComplexBall.addError (nextAcc, tail)
                else
                  sumInf (k1, pochNext, wNext, hK1, hKM1, pA1, pB1, nextAcc)
              end
            else
              sumInf (k1, pochNext, wNext, hK1, hKM1, pA1, pB1, nextAcc)
          end
      val s2Raw = sumInf (0, invMFact, ComplexBall.one, ComplexBall.zero, hM, psiA0, psiB0, ComplexBall.zero)
      val s2 = ComplexBall.mul wp (pref2, ComplexBall.mul wp (ComplexBall.powInt wp (w, IntInf.fromInt m), s2Raw))
    in
      ComplexBall.add wp (s1, s2)
    end

  (* DLMF 15.8.8 for b = a + m, m >= 0 integer, in 1/z (|z| > 1) *)
  fun hypergeom2F1OneOverZInt (wp : int, a : ComplexBall.t, m : int, c : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val zInv = ComplexBall.inv wp z
      val zInvMag = complexMagUpper zInv
      val gc = gammaComplex wp c
      val am = ComplexBall.add wp (a, ComplexBall.fromInt m)
      val cma = ComplexBall.sub wp (c, a)
      val cmam = ComplexBall.sub wp (cma, ComplexBall.fromInt m)
      val negZA = powCutNegZ (wp, z, ComplexBall.neg a)
      val negZAM = powCutNegZ (wp, z, ComplexBall.neg am)
      val lnNegZ = ComplexElem.ln wp (ComplexBall.neg z)
      val s1 =
        if m = 0 then ComplexBall.zero
        else
          let
            val m1Fact = ComplexBall.fromIntInf (factIntInf (Int.- (m, 1)))
            val pref1 = ComplexBall.mul wp (ComplexBall.mul wp (gc, m1Fact),
                          ComplexBall.mul wp (rgammaComplex wp am, rgammaComplex wp cma))
            val q0 = ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.one, c), a)
            fun sumFin (k, term, acc) =
              if Int.>= (k, Int.- (m, 1)) then acc
              else
                let
                  val kB = ComplexBall.fromInt k
                  val num = ComplexBall.mul wp (ComplexBall.add wp (a, kB), ComplexBall.add wp (q0, kB))
                  val den = ComplexBall.mul wp (ComplexBall.fromInt (Int.+ (k, 1)), ComplexBall.fromInt (Int.- (Int.+ (1, k), m)))
                  val nextTerm = ComplexBall.divide wp (ComplexBall.mul wp (term, ComplexBall.mul wp (num, zInv)), den)
                in
                  sumFin (Int.+ (k, 1), nextTerm, ComplexBall.add wp (acc, nextTerm))
                end
          in
            ComplexBall.mul wp (ComplexBall.mul wp (pref1, negZA), sumFin (0, ComplexBall.one, ComplexBall.one))
          end
      val pref20 = ComplexBall.mul wp (gc, ComplexBall.mul wp (rgammaComplex wp a, rgammaComplex wp cmam))
      val pref2 = if Int.rem (m, 2) = 0 then pref20 else ComplexBall.neg pref20
      val pref2NoU0 = ComplexBall.mul wp (gc, rgammaComplex wp a)
      val pref2NoU = if Int.rem (m, 2) = 0 then pref2NoU0 else ComplexBall.neg pref2NoU0
      val cmamIntOpt =
        case complexExactRealInt cmam of
          SOME n => if IntInf.>= (n, z1) andalso IntInf.<= (n, IntInf.fromInt 10000) then SOME (IntInf.toInt n) else NONE
        | NONE => NONE
      val invMFact = ComplexBall.fromRational wp (Rational.make (z1, factIntInf m))
      val qM = ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.one, c), am)
      val amMag = complexMagUpper am
      val qMMag = complexMagUpper qM
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 14))))
      val psiA0 = digammaComplex wp am
      val eulerG = ComplexBall.fromRealBall (RealConst.eulerGamma wp)
      val hM = harmonicSumC (wp, m)
      val s2 =
        case cmamIntOpt of
          SOME nInt =>
            let
              (* Sum 1: finite k = 0 .. nInt - 1 where cmam - k = nInt - k >= 1 *)
              fun finLoop (k, pochProd, zPow, hK, hKM, pA, pC, acc) =
                if Int.>= (k, nInt) then (pochProd, zPow, acc)
                else
                  let
                    val psiK1 = ComplexBall.sub wp (hK, eulerG)
                    val psiKM1 = ComplexBall.sub wp (hKM, eulerG)
                    val bracket = ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.add wp (psiK1, psiKM1),
                                    ComplexBall.add wp (pA, pC)), lnNegZ)
                    val term = ComplexBall.mul wp (ComplexBall.mul wp (pochProd, zPow), bracket)
                    val k1 = Int.+ (k, 1)
                    val k1M = Int.+ (k1, m)
                    val kB = ComplexBall.fromInt k
                    val pochNext = ComplexBall.divide wp (ComplexBall.mul wp (pochProd,
                                     ComplexBall.mul wp (ComplexBall.add wp (am, kB), ComplexBall.add wp (qM, kB))),
                                     ComplexBall.mul wp (ComplexBall.fromInt k1, ComplexBall.fromInt k1M))
                    val zNext = ComplexBall.mul wp (zPow, zInv)
                    val hK1 = ComplexBall.add wp (hK, ComplexBall.inv wp (ComplexBall.fromInt k1))
                    val hKM1 = ComplexBall.add wp (hKM, ComplexBall.inv wp (ComplexBall.fromInt k1M))
                    val pA1 = ComplexBall.add wp (pA, ComplexBall.inv wp (ComplexBall.add wp (am, kB)))
                    val pC1 =
                      if Int.>= (k1, nInt) then ComplexBall.zero
                      else ComplexBall.sub wp (pC, ComplexBall.inv wp (ComplexBall.fromInt (Int.- (nInt, k1))))
                  in
                    finLoop (k1, pochNext, zNext, hK1, hKM1, pA1, pC1, ComplexBall.add wp (acc, term))
                  end
              val (_, zPowN, accFin) =
                finLoop (0, invMFact, ComplexBall.one, ComplexBall.zero, hM, psiA0, digammaComplex wp cmam, ComplexBall.zero)
              val s2Fin = ComplexBall.mul wp (ComplexBall.mul wp (pref2, negZAM), accFin)
              (* Sum 2: k >= nInt: (-1)^nInt * (k - nInt)! * (a+m)_k / (k!(k+m)!) * z^{-k} *)
              fun buildAPoch (j, acc) =
                if Int.>= (j, nInt) then acc
                else
                  let
                    val j1 = Int.+ (j, 1)
                    val acc1 = ComplexBall.divide wp (ComplexBall.mul wp (acc, ComplexBall.add wp (am, ComplexBall.fromInt j)),
                                 ComplexBall.mul wp (ComplexBall.fromInt j1, ComplexBall.fromInt (Int.+ (j1, m))))
                  in
                    buildAPoch (j1, acc1)
                  end
              val aPochN = buildAPoch (0, invMFact)
              fun tailLoop (r, aPoch, zPow, acc) =
                if Int.> (r, maxSeriesTerms) then ComplexBall.indeterminate
                else
                  let
                    val k = Int.+ (nInt, r)
                    val term = ComplexBall.mul wp (aPoch, zPow)
                    val nextAcc = ComplexBall.add wp (acc, term)
                    val r1 = Int.+ (r, 1)
                    val k1 = Int.+ (k, 1)
                    val k1M = Int.+ (k1, m)
                    val aPochNext = ComplexBall.divide wp (ComplexBall.mul wp (aPoch,
                                      ComplexBall.mul wp (ComplexBall.fromInt r1, ComplexBall.add wp (am, ComplexBall.fromInt k))),
                                      ComplexBall.mul wp (ComplexBall.fromInt k1, ComplexBall.fromInt k1M))
                    val zNext = ComplexBall.mul wp (zPow, zInv)
                    val ratio = Mag.mul (zInvMag, Mag.max (Mag.one, Mag.divide (Mag.add (amMag, Mag.fromInt k1), Mag.fromInt k1M)))
                  in
                    if Int.> (r, 2) andalso Mag.compare (ratio, Mag.one) = LESS then
                      let
                        val tail = Mag.divide (Mag.mul (complexMagUpper term, ratio), Mag.subLower (Mag.one, ratio))
                        val sumMag = Mag.max (Mag.one, complexMagUpper nextAcc)
                      in
                        if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                          ComplexBall.addError (nextAcc, tail)
                        else
                          tailLoop (r1, aPochNext, zNext, nextAcc)
                      end
                    else
                      tailLoop (r1, aPochNext, zNext, nextAcc)
                  end
              val tailRaw = tailLoop (0, aPochN, zPowN, ComplexBall.zero)
              val prefTail = ComplexBall.mul wp (pref2NoU, negZAM)
              val s2Tail0 = ComplexBall.mul wp (prefTail, tailRaw)
              val s2Tail = if Int.rem (nInt, 2) = 0 then s2Tail0 else ComplexBall.neg s2Tail0
            in
              ComplexBall.add wp (s2Fin, s2Tail)
            end
        | NONE =>
            let
              val psiC0 = digammaComplex wp cmam
              fun sumInf (k, pochProd, zPow, hK, hKM, pA, pC, acc) =
                if Int.> (k, maxSeriesTerms) then ComplexBall.indeterminate
                else
                  let
                    val psiK1 = ComplexBall.sub wp (hK, eulerG)
                    val psiKM1 = ComplexBall.sub wp (hKM, eulerG)
                    val bracket = ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.add wp (psiK1, psiKM1),
                                    ComplexBall.add wp (pA, pC)), lnNegZ)
                    val coeff = ComplexBall.mul wp (pochProd, zPow)
                    val term = ComplexBall.mul wp (coeff, bracket)
                    val nextAcc = ComplexBall.add wp (acc, term)
                    val k1 = Int.+ (k, 1)
                    val k1M = Int.+ (k1, m)
                    val kB = ComplexBall.fromInt k
                    val pochNext = ComplexBall.divide wp (ComplexBall.mul wp (pochProd,
                                     ComplexBall.mul wp (ComplexBall.add wp (am, kB), ComplexBall.add wp (qM, kB))),
                                     ComplexBall.mul wp (ComplexBall.fromInt k1, ComplexBall.fromInt k1M))
                    val zNext = ComplexBall.mul wp (zPow, zInv)
                    val hK1 = ComplexBall.add wp (hK, ComplexBall.inv wp (ComplexBall.fromInt k1))
                    val hKM1 = ComplexBall.add wp (hKM, ComplexBall.inv wp (ComplexBall.fromInt k1M))
                    val pA1 = ComplexBall.add wp (pA, ComplexBall.inv wp (ComplexBall.add wp (am, kB)))
                    val pC1 = ComplexBall.sub wp (pC, ComplexBall.inv wp (ComplexBall.sub wp (cmam, ComplexBall.fromInt k1)))
                    val kM = Mag.fromInt k1
                    val ratio = Mag.mul (zInvMag, Mag.mul (Mag.max (Mag.one, Mag.divide (Mag.add (amMag, kM), kM)),
                                                          Mag.max (Mag.one, Mag.divide (Mag.add (qMMag, kM), Mag.fromInt k1M))))
                  in
                    if Int.> (k, 2) andalso Mag.compare (ratio, Mag.one) = LESS then
                      let
                        val bracketBound = Mag.add (complexMagUpper bracket, Mag.mul (Mag.fromInt 2, Mag.inv kM))
                        val tail = Mag.divide (Mag.mul (Mag.mul (complexMagUpper coeff, bracketBound), ratio),
                                     Mag.subLower (Mag.one, ratio))
                        val sumMag = Mag.max (Mag.one, complexMagUpper nextAcc)
                      in
                        if Mag.compare (tail, Mag.mul (sumMag, target)) <> GREATER then
                          ComplexBall.addError (nextAcc, tail)
                        else
                          sumInf (k1, pochNext, zNext, hK1, hKM1, pA1, pC1, nextAcc)
                      end
                    else
                      sumInf (k1, pochNext, zNext, hK1, hKM1, pA1, pC1, nextAcc)
                  end
              val s2Raw = sumInf (0, invMFact, ComplexBall.one, ComplexBall.zero, hM, psiA0, psiC0, ComplexBall.zero)
            in
              ComplexBall.mul wp (ComplexBall.mul wp (pref2, negZAM), s2Raw)
            end
    in
      ComplexBall.add wp (s1, s2)
    end

  (* Single short ODE Taylor hop returning (y(z1), y'(z1)) where |z1 - z0| is small enough to prevent wrapping *)
  fun hypergeom2F1ODEStep (wp : int, a : ComplexBall.t, b : ComplexBall.t, c : ComplexBall.t,
                            z0 : ComplexBall.t, y0 : ComplexBall.t, yp0 : ComplexBall.t, z1 : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
    let
      val w = ComplexBall.sub wp (z1, z0)
      val wMag = complexMagUpper w
      val p0 = ComplexBall.mul wp (z0, ComplexBall.sub wp (ComplexBall.one, z0))
      val lam1 = ComplexBall.neg (ComplexBall.inv wp z0)
      val lam2 = ComplexBall.inv wp (ComplexBall.sub wp (ComplexBall.one, z0))
      val lamDiffLo = complexAbsLower (ComplexBall.sub wp (lam1, lam2))
      val lamMax = Mag.max (complexMagUpper lam1, complexMagUpper lam2)
      val apb1 = ComplexBall.add wp (ComplexBall.add wp (a, b), ComplexBall.one)
      val ab = ComplexBall.mul wp (a, b)
      val constA = ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.sub wp (apb1, ComplexBall.fromInt 4), z0), c), twoCBall)
      val constAMag = complexMagUpper constA
      val constB1Mag = complexMagUpper (ComplexBall.sub wp (apb1, ComplexBall.fromInt 4))
      val constB2Mag = complexMagUpper (ComplexBall.sub wp (ab, twoCBall))
      val p0Lo = complexAbsLower p0
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
      fun vecNorm (ck1, ck) =
        let
          val u = complexMagUpper (ComplexBall.sub wp (ck1, ComplexBall.mul wp (lam2, ck)))
          val v = complexMagUpper (ComplexBall.sub wp (ComplexBall.mul wp (lam1, ck), ck1))
        in
          Mag.divide (Mag.max (u, v), lamDiffLo)
        end
      val pInfNorm = Mag.mul2Exp (Mag.max (Mag.one, lamMax), 1)
      fun loop (k, cPrev, cCur, wPowPrev, wPow, sumY, sumYp) =
        if Int.> (k, 4000) then (ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val kB = ComplexBall.fromInt k
            val k1 = Int.+ (k, 1)
            val k2 = Int.+ (k, 2)
            val twoK = Int.* (2, k)
            val coeff1 = ComplexBall.mul wp (ComplexBall.fromInt k1,
                           ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.add wp (apb1, ComplexBall.fromInt twoK), z0),
                                               ComplexBall.add wp (c, kB)))
            val coeff2 = ComplexBall.mul wp (ComplexBall.add wp (a, kB), ComplexBall.add wp (b, kB))
            val den = ComplexBall.mul wp (ComplexBall.fromInt (Int.* (k2, k1)), p0)
            val cNext = ComplexBall.divide wp (ComplexBall.add wp (ComplexBall.mul wp (coeff1, cCur),
                                                                ComplexBall.mul wp (coeff2, cPrev)), den)
            val wNext = ComplexBall.mul wp (wPow, w)
            val nextSumY = ComplexBall.add wp (sumY, ComplexBall.mul wp (cNext, wNext))
            val nextSumYp = ComplexBall.add wp (sumYp, ComplexBall.mul wp (ComplexBall.fromInt k2, ComplexBall.mul wp (cNext, wPow)))
            val dA = Mag.divide (constAMag, Mag.mulLower (Mag.fromInt k2, p0Lo))
            val dB = Mag.divide (Mag.add (constB1Mag, Mag.divide (constB2Mag, Mag.fromInt k1)),
                                 Mag.mulLower (Mag.fromInt k2, p0Lo))
            val rho = Mag.add (lamMax, Mag.mul2Exp (Mag.divide (Mag.add (Mag.mul (dA, lamMax), dB), lamDiffLo), 1))
            val q = Mag.mul (rho, wMag)
          in
            if Int.> (k, 4) andalso Mag.compare (q, Mag.one) = LESS then
              let
                val mk = vecNorm (cNext, cCur)
                val oneMinusQ = Mag.subLower (Mag.one, q)
                val baseTail = Mag.divide (Mag.mul (Mag.mul (pInfNorm, mk), Mag.mul (complexMagUpper wNext, q)),
                                           oneMinusQ)
                val ypTail =
                  if Mag.isZero wMag then baseTail
                  else
                    Mag.mul (Mag.add (Mag.fromInt k2, Mag.inv oneMinusQ),
                             Mag.divide (Mag.mul (Mag.mul (pInfNorm, mk), Mag.mul (complexMagUpper wPow, q)),
                                         oneMinusQ))
                val sumMag = Mag.max (Mag.one, Mag.max (complexMagUpper nextSumY, complexMagUpper nextSumYp))
              in
                if Mag.compare (Mag.max (baseTail, ypTail), Mag.mul (sumMag, target)) <> GREATER then
                  (ComplexBall.addError (nextSumY, baseTail), ComplexBall.addError (nextSumYp, ypTail))
                else
                  loop (k1, cCur, cNext, wPow, wNext, nextSumY, nextSumYp)
              end
            else
              loop (k1, cCur, cNext, wPow, wNext, nextSumY, nextSumYp)
          end
      val initY = ComplexBall.add wp (y0, ComplexBall.mul wp (yp0, w))
    in
      loop (0, y0, yp0, ComplexBall.one, w, initY, yp0)
    end

  fun hypergeom2F1ODE (wp : int, a : ComplexBall.t, b : ComplexBall.t, c : ComplexBall.t,
                        z0 : ComplexBall.t, y0 : ComplexBall.t, yp0 : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val nHops = 4
      val nB = ComplexBall.fromInt nHops
      fun runHop (i, zCur, yCur, ypCur) =
        if Int.> (i, nHops) then yCur
        else
          let
            val frac = ComplexBall.divide wp (ComplexBall.fromInt i, nB)
            val zNext =
              if i = nHops then z
              else ComplexBall.add wp (z0, ComplexBall.mul wp (frac, ComplexBall.sub wp (z, z0)))
            val (yNext, ypNext) = hypergeom2F1ODEStep (wp, a, b, c, zCur, yCur, ypCur, zNext)
          in
            runHop (Int.+ (i, 1), zNext, yNext, ypNext)
          end
    in
      runHop (1, z0, y0, yp0)
    end

  fun hypergeom2F1 (prec : int) (a : ComplexBall.t, b : ComplexBall.t, c : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite a) orelse not (ComplexBall.isFinite b) orelse
         not (ComplexBall.isFinite c) orelse not (ComplexBall.isFinite z) then
        ComplexBall.indeterminate
      else if complexContainsNonPosInt c then
        ComplexBall.indeterminate
      else
        case findPolyDegree [a, b] of
          SOME _ =>
            let
              val wp = workPrec (prec, 0)
            in
              ComplexBall.add prec (pFqSeries (wp, [a, b], [c], z), ComplexBall.zero)
            end
        | NONE =>
            if ComplexBall.isZero z then ComplexBall.one
            else
              let
                val wp = workPrec (prec, 0)
                val ca = subComplexPreserving (64, c, a)
                val cb = subComplexPreserving (64, c, b)
              in
                case findPolyDegree [ca, cb] of
                  SOME _ =>
                    (* Pfaff reduces polynomial (c - a) or (c - b) <= 0 *)
                    let
                      val caW = ComplexBall.sub wp (c, a)
                      val cbW = ComplexBall.sub wp (c, b)
                      val w = ComplexBall.divide wp (z, ComplexBall.sub wp (z, ComplexBall.one))
                    in
                      case findPolyDegree [ca] of
                        SOME _ =>
                          ComplexBall.mul prec (powCut1mZ (wp, z, ComplexBall.neg b), pFqSeries (wp, [caW, b], [c], w))
                      | NONE =>
                          ComplexBall.mul prec (powCut1mZ (wp, z, ComplexBall.neg a), pFqSeries (wp, [a, cbW], [c], w))
                    end
                | NONE =>
                    let
                      val zRe = ComplexBall.re z
                      val zIm = ComplexBall.im z
                      val onCutStraddle =
                        not (ComplexBall.isReal z) andalso RealBall.containsZero zIm andalso
                        BigFloat.ge (realUpperFull zRe, BigFloat.one)
                      val containsOne = ComplexBall.contains (z, ComplexBall.one)
                    in
                      if onCutStraddle then ComplexBall.indeterminate
                      else if ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue then
                        let
                          val d = ComplexBall.sub wp (ComplexBall.sub wp (c, a), b)
                        in
                          if RealBall.isPositive (ComplexBall.re d) then
                            ComplexBall.mul prec (ComplexBall.mul wp (gammaComplex wp c, gammaComplex wp d),
                              ComplexBall.mul wp (rgammaComplex wp (ComplexBall.sub wp (c, a)),
                                                rgammaComplex wp (ComplexBall.sub wp (c, b))))
                          else ComplexBall.indeterminate
                        end
                      else if containsOne then ComplexBall.indeterminate
                      else
                        let
                          val zMag = complexMagUpper z
                          val w1m = ComplexBall.sub wp (ComplexBall.one, z)
                          val w1mMag = complexMagUpper w1m
                          val wPfaff = ComplexBall.divide wp (z, ComplexBall.sub wp (z, ComplexBall.one))
                          val wPfaffMag = complexMagUpper wPfaff
                          val wInv = ComplexBall.inv wp z
                          val wInvMag = complexMagUpper wInv
                          val rLim = Mag.fromReal 0.65
                        in
                          if Mag.compare (zMag, rLim) <> GREATER then
                            ComplexBall.add prec (pFqSeries (wp, [a, b], [c], z), ComplexBall.zero)
                          else if Mag.compare (wPfaffMag, rLim) <> GREATER then
                            if Mag.compare (complexMagUpper b, complexMagUpper a) = LESS then
                              ComplexBall.mul prec (powCut1mZ (wp, z, ComplexBall.neg b),
                                pFqSeries (wp, [ComplexBall.sub wp (c, a), b], [c], wPfaff))
                            else
                              ComplexBall.mul prec (powCut1mZ (wp, z, ComplexBall.neg a),
                                pFqSeries (wp, [a, ComplexBall.sub wp (c, b)], [c], wPfaff))
                          else if Mag.compare (w1mMag, rLim) <> GREATER then
                            let
                              val d = subComplexPreserving (wp, ComplexBall.sub wp (c, a), b)
                            in
                              case complexExactRealInt d of
                                SOME mInf =>
                                  if IntInf.<= (IntInf.abs mInf, IntInf.fromInt 500) then
                                    let
                                      val m = IntInf.toInt mInf
                                    in
                                      if Int.>= (m, 0) then
                                        ComplexBall.add prec (hypergeom2F1OneMinusInt (wp, a, b, m, z), ComplexBall.zero)
                                      else
                                        let
                                          val aE = ComplexBall.sub wp (c, a)
                                          val bE = ComplexBall.sub wp (c, b)
                                          val resE = hypergeom2F1OneMinusInt (wp, aE, bE, Int.~ m, z)
                                        in
                                          ComplexBall.mul prec (powCut1mZ (wp, z, d), resE)
                                        end
                                    end
                                  else ComplexBall.indeterminate
                              | NONE =>
                                  if complexContainsAnyInt d then ComplexBall.indeterminate
                                  else
                                    let
                                      val t1 = ComplexBall.mul wp (ComplexBall.mul wp (gammaComplex wp c, gammaComplex wp d),
                                                 ComplexBall.mul wp (rgammaComplex wp (ComplexBall.sub wp (c, a)),
                                                                   rgammaComplex wp (ComplexBall.sub wp (c, b))))
                                      val f1 = pFqSeries (wp, [a, b], [ComplexBall.sub wp (ComplexBall.one, d)], w1m)
                                      val t2 = ComplexBall.mul wp (ComplexBall.mul wp (gammaComplex wp c, gammaComplex wp (ComplexBall.neg d)),
                                                 ComplexBall.mul wp (rgammaComplex wp a, rgammaComplex wp b))
                                      val f2 = pFqSeries (wp, [ComplexBall.sub wp (c, a), ComplexBall.sub wp (c, b)],
                                                 [ComplexBall.add wp (d, ComplexBall.one)], w1m)
                                      val w1mD = powCut1mZ (wp, z, d)
                                    in
                                      ComplexBall.add prec (ComplexBall.mul wp (t1, f1),
                                                            ComplexBall.mul wp (ComplexBall.mul wp (t2, w1mD), f2))
                                    end
                            end
                          else if Mag.compare (wInvMag, rLim) <> GREATER then
                            let
                              val (aU, bU) =
                                if BigFloat.lt (realLower64 (ComplexBall.re b), realLower64 (ComplexBall.re a)) then (b, a)
                                else (a, b)
                              val d = subComplexPreserving (wp, bU, aU)
                            in
                              case complexExactRealInt d of
                                SOME mInf =>
                                  if IntInf.<= (IntInf.abs mInf, IntInf.fromInt 500) then
                                    let
                                      val m = IntInf.toInt mInf
                                    in
                                      ComplexBall.add prec (hypergeom2F1OneOverZInt (wp, aU, m, c, z), ComplexBall.zero)
                                    end
                                  else ComplexBall.indeterminate
                              | NONE =>
                                  if complexContainsAnyInt d then ComplexBall.indeterminate
                                  else
                                    let
                                      val gc = gammaComplex wp c
                                      val t1 = ComplexBall.mul wp (ComplexBall.mul wp (gc, gammaComplex wp d),
                                                 ComplexBall.mul wp (rgammaComplex wp bU, rgammaComplex wp (ComplexBall.sub wp (c, aU))))
                                      val t2 = ComplexBall.mul wp (ComplexBall.mul wp (gc, gammaComplex wp (ComplexBall.neg d)),
                                                 ComplexBall.mul wp (rgammaComplex wp aU, rgammaComplex wp (ComplexBall.sub wp (c, bU))))
                                      val f1 = pFqSeries (wp, [aU, ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.one, c), aU)],
                                                 [ComplexBall.sub wp (ComplexBall.one, d)], wInv)
                                      val f2 = pFqSeries (wp, [bU, ComplexBall.add wp (ComplexBall.sub wp (ComplexBall.one, c), bU)],
                                                 [ComplexBall.add wp (d, ComplexBall.one)], wInv)
                                      val p1 = powCutNegZ (wp, z, ComplexBall.neg aU)
                                      val p2 = powCutNegZ (wp, z, ComplexBall.neg bU)
                                    in
                                      ComplexBall.add prec (ComplexBall.mul wp (ComplexBall.mul wp (t1, p1), f1),
                                                            ComplexBall.mul wp (ComplexBall.mul wp (t2, p2), f2))
                                    end
                            end
                          else
                            (* Corner regime e.g. near e^(+- i*pi/3): 1-step ODE continuation from z0 = 0.5 +- 0.36i *)
                            let
                              val sgn = if RealBall.isNegative zIm then ~1.0 else 1.0
                              val z0 = ComplexBall.rect (halfBall, RealBall.fromBigFloat (BigFloat.fromRealExact (sgn * 0.36)))
                              val y0 = pFqSeries (wp, [a, b], [c], z0)
                              val abOverC = ComplexBall.divide wp (ComplexBall.mul wp (a, b), c)
                              val yp0 = ComplexBall.mul wp (abOverC,
                                          pFqSeries (wp, [ComplexBall.add wp (a, ComplexBall.one), ComplexBall.add wp (b, ComplexBall.one)],
                                                     [ComplexBall.add wp (c, ComplexBall.one)], z0))
                            in
                              ComplexBall.add prec (hypergeom2F1ODE (wp, a, b, c, z0, y0, yp0, z), ComplexBall.zero)
                            end
                        end
                    end
              end
    end

  (* 3. Elliptic Integrals (AGM & Carlson Symmetric Forms) *)

  fun agmKE (wp : int, m : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
    let
      val oneMinusM = subComplexPreserving (wp, ComplexBall.one, m)
      val b0 = ComplexBall.sqrt wp oneMinusM
      val halfTarget = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (Int.quot (wp, 2), 8))))
      fun loop (k, a, b, sumC) =
        if Int.> (k, 256) then (ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val diff = ComplexBall.sub wp (a, b)
            val diffMag = complexMagUpper diff
            val aMag = Mag.max (Mag.one, complexMagUpper a)
            val a2mb2 = ComplexBall.mul wp (diff, ComplexBall.add wp (a, b))
            val cTerm = ComplexBall.mul2Exp (a2mb2, IntInf.fromInt (Int.- (k, 1)))
            val nextSumC = ComplexBall.add wp (sumC, cTerm)
          in
            if Int.> (k, 1) andalso Mag.compare (diffMag, Mag.mul (aMag, halfTarget)) <> GREATER then
              let
                val aFinal = ComplexBall.mul2Exp (ComplexBall.add wp (a, b), IntInf.~ z1)
                val agmRem = Mag.divide (Mag.sqr diffMag, Mag.mul2Exp (aMag, z2))
                val agmInf = ComplexBall.addError (aFinal, agmRem)
                val eRem = Mag.mul2Exp (Mag.mul (Mag.fromInt 2, agmRem), IntInf.fromInt k)
                val factor = ComplexBall.sub wp (ComplexBall.one, ComplexBall.addError (nextSumC, eRem))
                val halfPi = ComplexBall.fromRealBall (RealConst.halfPi wp)
                val kVal = ComplexBall.divide wp (halfPi, agmInf)
                val eVal = ComplexBall.mul wp (kVal, factor)
              in
                (kVal, eVal)
              end
            else
              let
                val aNext = ComplexBall.mul2Exp (ComplexBall.add wp (a, b), IntInf.~ z1)
                val bProd = ComplexBall.sqrt wp (ComplexBall.mul wp (a, b))
                val ratioRe = ComplexBall.re (ComplexBall.divide 64 (bProd, aNext))
                val bNext =
                  if BigFloat.lt (realLower64 ratioRe, BigFloat.zero) then ComplexBall.neg bProd
                  else bProd
              in
                loop (Int.+ (k, 1), aNext, bNext, nextSumC)
              end
          end
    in
      loop (0, ComplexBall.one, b0, ComplexBall.zero)
    end

  fun ellipticCutStraddle (m : ComplexBall.t) : bool =
    let
      val re = ComplexBall.re m
      val im = ComplexBall.im m
    in
      not (ComplexBall.isReal m) andalso RealBall.containsZero im andalso
      BigFloat.ge (realUpperFull re, BigFloat.one)
    end

  fun ellipticK (prec : int) (m : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite m) orelse ComplexBall.contains (m, ComplexBall.one) orelse ellipticCutStraddle m then
        ComplexBall.indeterminate
      else if ComplexBall.isZero m then ComplexBall.fromRealBall (RealConst.halfPi prec)
      else
        let
          val wp = workPrec (prec, 0)
          val (kVal, _) = agmKE (wp, m)
        in
          ComplexBall.add prec (kVal, ComplexBall.zero)
        end
    end

  fun ellipticE (prec : int) (m : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite m) orelse ellipticCutStraddle m then
        ComplexBall.indeterminate
      else if ComplexBall.eq (m, ComplexBall.one) = RealBall.SurelyTrue then ComplexBall.one
      else if ComplexBall.contains (m, ComplexBall.one) then ComplexBall.indeterminate
      else if ComplexBall.isZero m then ComplexBall.fromRealBall (RealConst.halfPi prec)
      else
        let
          val wp = workPrec (prec, 0)
          val (_, eVal) = agmKE (wp, m)
        in
          ComplexBall.add prec (eVal, ComplexBall.zero)
        end
    end

  fun carlsonRFCore (wp : int, x0 : ComplexBall.t, y0 : ComplexBall.t, z0 : ComplexBall.t) : ComplexBall.t =
    if not (ComplexBall.isFinite x0) orelse not (ComplexBall.isFinite y0) orelse not (ComplexBall.isFinite z0) then
      ComplexBall.indeterminate
    else if (ComplexBall.containsZero x0 andalso ComplexBall.containsZero y0) orelse
            (ComplexBall.containsZero y0 andalso ComplexBall.containsZero z0) orelse
            (ComplexBall.containsZero z0 andalso ComplexBall.containsZero x0) then
      ComplexBall.indeterminate
    else
      let
        val epsReq = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (Int.quot (wp, 6), 4))))
        val third = ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt 3))
        fun loop (step, x, y, z) =
          if Int.> (step, 256) then ComplexBall.indeterminate
          else
            let
              val a = ComplexBall.mul wp (third, ComplexBall.add wp (ComplexBall.add wp (x, y), z))
              val xD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (x, a))
              val yD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (y, a))
              val zD = ComplexBall.neg (ComplexBall.add wp (xD, yD))
              val eps = Mag.max (complexMagUpper xD, Mag.max (complexMagUpper yD, complexMagUpper zD))
            in
              if Mag.compare (eps, Mag.fromReal 0.5) = LESS andalso
                 Mag.compare (eps, epsReq) <> GREATER then
                let
                  val e2 = ComplexBall.sub wp (ComplexBall.mul wp (xD, yD), ComplexBall.sqr wp zD)
                  val e3 = ComplexBall.mul wp (ComplexBall.mul wp (xD, yD), zD)
                  val c1 = ComplexBall.divide wp (e2, ComplexBall.fromInt ~10)
                  val c2 = ComplexBall.divide wp (e3, ComplexBall.fromInt 14)
                  val c3 = ComplexBall.divide wp (ComplexBall.sqr wp e2, ComplexBall.fromInt 24)
                  val c4 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~3, ComplexBall.mul wp (e2, e3)),
                                                ComplexBall.fromInt 44)
                  val poly = ComplexBall.add wp (ComplexBall.one,
                               ComplexBall.add wp (ComplexBall.add wp (c1, c2), ComplexBall.add wp (c3, c4)))
                  val rem = Mag.divide (Mag.mul (Mag.fromInt 4, Mag.pow (eps, 6)),
                                        Mag.sqr (Mag.subLower (Mag.one, eps)))
                  val polyB = ComplexBall.addError (poly, rem)
                in
                  ComplexBall.divide wp (polyB, ComplexBall.sqrt wp a)
                end
              else
                let
                  val sx = ComplexBall.sqrt wp x
                  val sy = ComplexBall.sqrt wp y
                  val sz = ComplexBall.sqrt wp z
                  val lam = ComplexBall.add wp (ComplexBall.mul wp (sx, sy),
                              ComplexBall.add wp (ComplexBall.mul wp (sy, sz), ComplexBall.mul wp (sz, sx)))
                in
                  loop (Int.+ (step, 1),
                        ComplexBall.mul2Exp (ComplexBall.add wp (x, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (y, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (z, lam), IntInf.~ z2))
                end
            end
      in
        loop (0, x0, y0, z0)
      end

  fun carlsonRF (prec : int) (x : ComplexBall.t, y : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; ComplexBall.add prec (carlsonRFCore (workPrec (prec, 0), x, y, z), ComplexBall.zero))

  fun carlsonRDCore (wp : int, x0 : ComplexBall.t, y0 : ComplexBall.t, z0 : ComplexBall.t) : ComplexBall.t =
    if not (ComplexBall.isFinite x0) orelse not (ComplexBall.isFinite y0) orelse not (ComplexBall.isFinite z0) then
      ComplexBall.indeterminate
    else if ComplexBall.containsZero z0 orelse (ComplexBall.containsZero x0 andalso ComplexBall.containsZero y0) then
      ComplexBall.indeterminate
    else
      let
        val epsReq = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (Int.quot (wp, 6), 4))))
        val fifth = ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt 5))
        fun loop (step, fac, sum, x, y, z) =
          if Int.> (step, 256) then ComplexBall.indeterminate
          else
            let
              val a = ComplexBall.mul wp (fifth, ComplexBall.add wp (ComplexBall.add wp (x, y),
                                          ComplexBall.mul wp (ComplexBall.fromInt 3, z)))
              val xD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (x, a))
              val yD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (y, a))
              val zD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (z, a))
              val eps = Mag.max (complexMagUpper xD, Mag.max (complexMagUpper yD, complexMagUpper zD))
            in
              if Mag.compare (eps, Mag.fromReal 0.5) = LESS andalso
                 Mag.compare (eps, epsReq) <> GREATER then
                let
                  val xy = ComplexBall.mul wp (xD, yD)
                  val z2 = ComplexBall.sqr wp zD
                  val e2 = ComplexBall.sub wp (xy, ComplexBall.mul wp (ComplexBall.fromInt 6, z2))
                  val e3 = ComplexBall.mul wp (ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.fromInt 3, xy),
                                               ComplexBall.mul2Exp (z2, IntInf.fromInt 3)), zD)
                  val e4 = ComplexBall.mul wp (ComplexBall.fromInt 3, ComplexBall.mul wp (ComplexBall.sub wp (xy, z2), z2))
                  val e5 = ComplexBall.mul wp (xy, ComplexBall.mul wp (z2, zD))
                  val t1 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~3, e2), ComplexBall.fromInt 14)
                  val t2 = ComplexBall.divide wp (e3, ComplexBall.fromInt 6)
                  val t3 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt 9, ComplexBall.sqr wp e2), ComplexBall.fromInt 88)
                  val t4 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~3, e4), ComplexBall.fromInt 22)
                  val t5 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~9, ComplexBall.mul wp (e2, e3)), ComplexBall.fromInt 52)
                  val t6 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt 3, e5), ComplexBall.fromInt 26)
                  val poly = ComplexBall.add wp (ComplexBall.one,
                               ComplexBall.add wp (ComplexBall.add wp (ComplexBall.add wp (t1, t2), ComplexBall.add wp (t3, t4)),
                                                   ComplexBall.add wp (t5, t6)))
                  val omEps = Mag.subLower (Mag.one, eps)
                  val rem = Mag.divide (Mag.mul (Mag.fromInt 20, Mag.pow (eps, 6)),
                                        Mag.mulLower (omEps, Mag.sqr omEps))
                  val polyB = ComplexBall.addError (poly, rem)
                  val aSqrt = ComplexBall.sqrt wp a
                  val tail = ComplexBall.mul wp (fac, ComplexBall.divide wp (polyB, ComplexBall.mul wp (a, aSqrt)))
                in
                  ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromInt 3, sum), tail)
                end
              else
                let
                  val sx = ComplexBall.sqrt wp x
                  val sy = ComplexBall.sqrt wp y
                  val sz = ComplexBall.sqrt wp z
                  val lam = ComplexBall.add wp (ComplexBall.mul wp (sx, sy),
                              ComplexBall.add wp (ComplexBall.mul wp (sy, sz), ComplexBall.mul wp (sz, sx)))
                  val term = ComplexBall.divide wp (fac, ComplexBall.mul wp (sz, ComplexBall.add wp (z, lam)))
                in
                  loop (Int.+ (step, 1),
                        ComplexBall.mul2Exp (fac, IntInf.~ z2),
                        ComplexBall.add wp (sum, term),
                        ComplexBall.mul2Exp (ComplexBall.add wp (x, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (y, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (z, lam), IntInf.~ z2))
                end
            end
      in
        loop (0, ComplexBall.one, ComplexBall.zero, x0, y0, z0)
      end

  fun carlsonRD (prec : int) (x : ComplexBall.t, y : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; ComplexBall.add prec (carlsonRDCore (workPrec (prec, 0), x, y, z), ComplexBall.zero))

  fun carlsonRJCore (wp : int, x0 : ComplexBall.t, y0 : ComplexBall.t, z0 : ComplexBall.t, p0 : ComplexBall.t) : ComplexBall.t =
    if not (ComplexBall.isFinite x0) orelse not (ComplexBall.isFinite y0) orelse
       not (ComplexBall.isFinite z0) orelse not (ComplexBall.isFinite p0) then
      ComplexBall.indeterminate
    else if ComplexBall.containsZero p0 orelse
            (ComplexBall.containsZero x0 andalso ComplexBall.containsZero y0) orelse
            (ComplexBall.containsZero y0 andalso ComplexBall.containsZero z0) orelse
            (ComplexBall.containsZero z0 andalso ComplexBall.containsZero x0) then
      ComplexBall.indeterminate
    else
      let
        val epsReq = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (Int.quot (wp, 6), 4))))
        val fifth = ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt 5))
        fun loop (step, fac, sum, x, y, z, p) =
          if Int.> (step, 256) then ComplexBall.indeterminate
          else
            let
              val a = ComplexBall.mul wp (fifth, ComplexBall.add wp (ComplexBall.add wp (x, y),
                                          ComplexBall.add wp (z, ComplexBall.mul2Exp (p, z1))))
              val xD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (x, a))
              val yD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (y, a))
              val zD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (z, a))
              val pD = ComplexBall.sub wp (ComplexBall.one, ComplexBall.divide wp (p, a))
              val eps = Mag.max (Mag.max (complexMagUpper xD, complexMagUpper yD),
                                 Mag.max (complexMagUpper zD, complexMagUpper pD))
            in
              if Mag.compare (eps, Mag.fromReal 0.5) = LESS andalso
                 Mag.compare (eps, epsReq) <> GREATER then
                let
                  val e2 = ComplexBall.sub wp (ComplexBall.add wp (ComplexBall.mul wp (xD, yD),
                                                 ComplexBall.add wp (ComplexBall.mul wp (xD, zD), ComplexBall.mul wp (yD, zD))),
                                               ComplexBall.mul wp (ComplexBall.fromInt 3, ComplexBall.sqr wp pD))
                  val pD2 = ComplexBall.sqr wp pD
                  val e3 = ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.mul wp (xD, yD), zD),
                             ComplexBall.mul wp (ComplexBall.mul2Exp (e2, z1), pD))
                  val e3 = ComplexBall.add wp (e3, ComplexBall.mul2Exp (ComplexBall.mul wp (pD2, pD), z2))
                  val pTerm = ComplexBall.add wp (ComplexBall.add wp (ComplexBall.mul wp (xD, yD),
                                                ComplexBall.mul wp (xD, zD)), ComplexBall.mul wp (yD, zD))
                  val e4 = ComplexBall.mul wp (ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromInt 2,
                                                 ComplexBall.mul wp (ComplexBall.mul wp (xD, yD), zD)),
                                               ComplexBall.add wp (ComplexBall.mul wp (pTerm, pD),
                                                 ComplexBall.mul wp (ComplexBall.fromInt 3, ComplexBall.mul wp (pD2, pD)))), pD)
                  val e5 = ComplexBall.mul wp (ComplexBall.mul wp (xD, yD), ComplexBall.mul wp (zD, pD2))
                  val t1 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~3, e2), ComplexBall.fromInt 14)
                  val t2 = ComplexBall.divide wp (e3, ComplexBall.fromInt 6)
                  val t3 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt 9, ComplexBall.sqr wp e2), ComplexBall.fromInt 88)
                  val t4 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~3, e4), ComplexBall.fromInt 22)
                  val t5 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt ~9, ComplexBall.mul wp (e2, e3)), ComplexBall.fromInt 52)
                  val t6 = ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt 3, e5), ComplexBall.fromInt 26)
                  val poly = ComplexBall.add wp (ComplexBall.one,
                               ComplexBall.add wp (ComplexBall.add wp (ComplexBall.add wp (t1, t2), ComplexBall.add wp (t3, t4)),
                                                   ComplexBall.add wp (t5, t6)))
                  val omEps = Mag.subLower (Mag.one, eps)
                  val rem = Mag.divide (Mag.mul (Mag.fromInt 20, Mag.pow (eps, 6)),
                                        Mag.mulLower (omEps, Mag.sqr omEps))
                  val polyB = ComplexBall.addError (poly, rem)
                  val aSqrt = ComplexBall.sqrt wp a
                  val tail = ComplexBall.mul wp (fac, ComplexBall.divide wp (polyB, ComplexBall.mul wp (a, aSqrt)))
                in
                  ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromInt 3, sum), tail)
                end
              else
                let
                  val sx = ComplexBall.sqrt wp x
                  val sy = ComplexBall.sqrt wp y
                  val sz = ComplexBall.sqrt wp z
                  val lam = ComplexBall.add wp (ComplexBall.mul wp (sx, sy),
                              ComplexBall.add wp (ComplexBall.mul wp (sy, sz), ComplexBall.mul wp (sz, sx)))
                  val sxyz = ComplexBall.add wp (sx, ComplexBall.add wp (sy, sz))
                  val sProd = ComplexBall.mul wp (sx, ComplexBall.mul wp (sy, sz))
                  val alpha = ComplexBall.sqr wp (ComplexBall.add wp (ComplexBall.mul wp (p, sxyz), sProd))
                  val beta = ComplexBall.mul wp (p, ComplexBall.sqr wp (ComplexBall.add wp (p, lam)))
                  val rcVal = carlsonRFCore (wp, alpha, beta, beta)
                  val term = ComplexBall.mul wp (fac, rcVal)
                in
                  loop (Int.+ (step, 1),
                        ComplexBall.mul2Exp (fac, IntInf.~ z2),
                        ComplexBall.add wp (sum, term),
                        ComplexBall.mul2Exp (ComplexBall.add wp (x, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (y, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (z, lam), IntInf.~ z2),
                        ComplexBall.mul2Exp (ComplexBall.add wp (p, lam), IntInf.~ z2))
                end
            end
      in
        loop (0, ComplexBall.one, ComplexBall.zero, x0, y0, z0, p0)
      end

  fun carlsonRJ (prec : int) (x : ComplexBall.t, y : ComplexBall.t, z : ComplexBall.t, p : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; ComplexBall.add prec (carlsonRJCore (workPrec (prec, 0), x, y, z, p), ComplexBall.zero))

  fun ellipticPi (prec : int) (n : ComplexBall.t, m : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite n) orelse not (ComplexBall.isFinite m) orelse
         ComplexBall.contains (m, ComplexBall.one) orelse ComplexBall.contains (n, ComplexBall.one) orelse
         ellipticCutStraddle m orelse ellipticCutStraddle n then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val oneMinusM = subComplexPreserving (wp, ComplexBall.one, m)
          val oneMinusN = subComplexPreserving (wp, ComplexBall.one, n)
          val rf = carlsonRFCore (wp, ComplexBall.zero, oneMinusM, ComplexBall.one)
          val rj = carlsonRJCore (wp, ComplexBall.zero, oneMinusM, ComplexBall.one, oneMinusN)
          val thirdN = ComplexBall.divide wp (n, ComplexBall.fromInt 3)
        in
          ComplexBall.add prec (rf, ComplexBall.mul wp (thirdN, rj))
        end
    end

  (* 4. Jacobi Theta & Weierstrass Elliptic Functions *)

  (* Sum Jacobi theta_1..4(w, tau) and optionally jets of theta_1(w+eps, tau) for tau in fundamental domain *)
  fun jacobiThetaDirect (wp : int, jetLen : int, wIn : ComplexBall.t, tau : ComplexBall.t)
      : ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t list =
    let
      (* Quasi-periodicity reduction of w modulo 1 and tau so |Re(w)| <= 0.5 and |Im(w)| <= 0.5 * Im(tau) *)
      val tauImMid = RealBall.mid (ComplexBall.im tau)
      val wImMid = RealBall.mid (ComplexBall.im wIn)
      val nStep = BigFloat.roundInt (BigFloat.divide (64, BigFloat.ToNearestEven, wImMid, tauImMid))
      val w1 = ComplexBall.sub wp (wIn, ComplexBall.mul wp (ComplexBall.fromIntInf nStep, tau))
      val mStep = BigFloat.roundInt (RealBall.mid (ComplexBall.re w1))
      val w = ComplexBall.sub wp (w1, ComplexBall.fromIntInf mStep)
      val piR = RealConst.pi wp
      val piC = ComplexBall.fromRealBall piR
      val piI = ComplexBall.rect (RealBall.zero, piR)
      val q = ComplexElem.exp wp (ComplexBall.mul wp (piI, tau))
      val q2 = ComplexBall.sqr wp q
      val q14 = ComplexElem.exp wp (ComplexBall.mul2Exp (ComplexBall.mul wp (piI, tau), IntInf.~ z2))
      val qMag = complexMagUpper q
      val wImMag = realMagUpper (ComplexBall.im w)
      val uMag = Mag.exp (Mag.mul (Mag.fromReal piUpper, wImMag))
      val piW = ComplexBall.mul wp (piC, w)
      val (sinPiW, cosPiW) = ComplexElem.sinCos wp piW
      val (sn2PiW, cs2PiW) = ComplexElem.sinCos wp (ComplexBall.mul2Exp (piW, z1))
      (* Angle-addition recurrence for sin((2n+1)pi*w), cos((2n+1)pi*w), and cos(2n*pi*w) *)
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 20))))
      (* Precompute powers of pi for jetLen > 0 *)
      val t1Jet = Array.array (Int.max (1, jetLen), ComplexBall.zero)
      fun addToJet (k, signF, qPow, sn, cs) =
        if jetLen <= 0 then ()
        else
          let
            val freq = ComplexBall.fromInt (Int.+ (Int.* (2, k), 1))
            val pFreq = ComplexBall.mul wp (piC, freq)
            val baseS = ComplexBall.mul wp (signF, ComplexBall.mul wp (qPow, sn))
            val baseC = ComplexBall.mul wp (signF, ComplexBall.mul wp (qPow, cs))
            fun fill (j, fPow, invJ) =
              if Int.>= (j, jetLen) then ()
              else
                let
                  val jm4 = Int.rem (j, 4)
                  val derivVal =
                    if jm4 = 0 then ComplexBall.mul wp (fPow, baseS)
                    else if jm4 = 1 then ComplexBall.mul wp (fPow, baseC)
                    else if jm4 = 2 then ComplexBall.neg (ComplexBall.mul wp (fPow, baseS))
                    else ComplexBall.neg (ComplexBall.mul wp (fPow, baseC))
                  val c = ComplexBall.mul2Exp (ComplexBall.mul wp (derivVal, invJ), z1)
                in
                  Array.update (t1Jet, j, ComplexBall.add wp (Array.sub (t1Jet, j), c));
                  fill (Int.+ (j, 1), ComplexBall.mul wp (fPow, pFreq),
                        ComplexBall.divide wp (invJ, ComplexBall.fromInt (Int.+ (j, 1))))
                end
          in
            fill (0, ComplexBall.one, ComplexBall.one)
          end
      fun loop (k, qK2, qK2PlusK, snOdd, csOdd, snEven, csEven, s1, s2, s3, s4) =
        if Int.> (k, 1000) then
          (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val k1 = Int.+ (k, 1)
            val alt = if Int.rem (k, 2) = 0 then ComplexBall.one else ComplexBall.neg ComplexBall.one
            val t1Term = ComplexBall.mul wp (alt, ComplexBall.mul wp (qK2PlusK, snOdd))
            val t2Term = ComplexBall.mul wp (qK2PlusK, csOdd)
            val () = addToJet (k, alt, ComplexBall.mul wp (q14, qK2PlusK), snOdd, csOdd)
            val (s3Next, s4Next) =
              if k = 0 then (ComplexBall.one, ComplexBall.one)
              else
                let
                  val t3T = ComplexBall.mul2Exp (ComplexBall.mul wp (qK2, csEven), z1)
                in
                  (ComplexBall.add wp (s3, t3T),
                   if Int.rem (k, 2) = 0 then ComplexBall.add wp (s4, t3T) else ComplexBall.sub wp (s4, t3T))
                end
            val s1Next = ComplexBall.add wp (s1, t1Term)
            val s2Next = ComplexBall.add wp (s2, t2Term)
            (* Tail bound from n >= k1: |q|^{k1^2} * u^{2*k1+1} *)
            val stepM = Mag.mul (Mag.pow (qMag, Int.* (k1, k1)), Mag.pow (uMag, Int.+ (Int.* (2, k1), 1)))
            val ratio = Mag.mul (Mag.pow (qMag, Int.+ (Int.* (2, k1), 1)), Mag.sqr uMag)
          in
            if Int.>= (k, 2) andalso Mag.compare (ratio, Mag.fromReal 0.5) = LESS then
              let
                val tail = Mag.mul2Exp (Mag.divide (stepM, Mag.subLower (Mag.one, ratio)), z1)
                val q14M = complexMagUpper q14
                val tail12 = Mag.mul (q14M, tail)
                val mMax = Mag.max (Mag.one, Mag.max (complexMagUpper s3Next, complexMagUpper s4Next))
              in
                if Mag.compare (tail, Mag.mul (mMax, target)) <> GREATER andalso
                   Mag.compare (tail12, target) <> GREATER then
                  let
                    val r1 = ComplexBall.addError (ComplexBall.mul2Exp (ComplexBall.mul wp (q14, s1Next), z1), tail12)
                    val r2 = ComplexBall.addError (ComplexBall.mul2Exp (ComplexBall.mul wp (q14, s2Next), z1), tail12)
                    val r3 = ComplexBall.addError (s3Next, tail)
                    val r4 = ComplexBall.addError (s4Next, tail)
                    fun addJetErr j =
                      if Int.>= (j, jetLen) then ()
                      else
                        let
                          val fPow = Mag.pow (Mag.mul (Mag.fromReal piUpper, Mag.fromInt (Int.+ (Int.* (2, k1), 1))), j)
                        in
                          Array.update (t1Jet, j, ComplexBall.addError (Array.sub (t1Jet, j), Mag.mul (tail12, fPow)));
                          addJetErr (Int.+ (j, 1))
                        end
                    val () = addJetErr 0
                  in
                    (r1, r2, r3, r4)
                  end
                else
                  let
                    val snOddNext = ComplexBall.add wp (ComplexBall.mul wp (snOdd, cs2PiW), ComplexBall.mul wp (csOdd, sn2PiW))
                    val csOddNext = ComplexBall.sub wp (ComplexBall.mul wp (csOdd, cs2PiW), ComplexBall.mul wp (snOdd, sn2PiW))
                    val snEvenNext = ComplexBall.add wp (ComplexBall.mul wp (snEven, cs2PiW), ComplexBall.mul wp (csEven, sn2PiW))
                    val csEvenNext = ComplexBall.sub wp (ComplexBall.mul wp (csEven, cs2PiW), ComplexBall.mul wp (snEven, sn2PiW))
                    (* q^((k+1)^2) = q^(k^2) * q^(2k+1); q^(k1*(k1+1)) = q^(k*(k+1)) * q^(2k+2) *)
                    val qStepOdd = ComplexBall.mul wp (q, ComplexBall.powInt wp (q2, IntInf.fromInt k))
                    val qStepEven = ComplexBall.mul wp (q2, ComplexBall.powInt wp (q2, IntInf.fromInt k))
                  in
                    loop (k1, ComplexBall.mul wp (qK2, qStepOdd), ComplexBall.mul wp (qK2PlusK, qStepEven),
                          snOddNext, csOddNext, snEvenNext, csEvenNext, s1Next, s2Next, s3Next, s4Next)
                  end
              end
            else
              let
                val snOddNext = ComplexBall.add wp (ComplexBall.mul wp (snOdd, cs2PiW), ComplexBall.mul wp (csOdd, sn2PiW))
                val csOddNext = ComplexBall.sub wp (ComplexBall.mul wp (csOdd, cs2PiW), ComplexBall.mul wp (snOdd, sn2PiW))
                val snEvenNext = ComplexBall.add wp (ComplexBall.mul wp (snEven, cs2PiW), ComplexBall.mul wp (csEven, sn2PiW))
                val csEvenNext = ComplexBall.sub wp (ComplexBall.mul wp (csEven, cs2PiW), ComplexBall.mul wp (snEven, sn2PiW))
                val qStepOdd = ComplexBall.mul wp (q, ComplexBall.powInt wp (q2, IntInf.fromInt k))
                val qStepEven = ComplexBall.mul wp (q2, ComplexBall.powInt wp (q2, IntInf.fromInt k))
              in
                loop (k1, ComplexBall.mul wp (qK2, qStepOdd), ComplexBall.mul wp (qK2PlusK, qStepEven),
                      snOddNext, csOddNext, snEvenNext, csEvenNext, s1Next, s2Next, s3Next, s4Next)
              end
          end
      val (t1w, t2w, t3w, t4w) =
        loop (0, ComplexBall.one, ComplexBall.one, sinPiW, cosPiW, ComplexBall.zero, ComplexBall.one,
              ComplexBall.zero, ComplexBall.zero, ComplexBall.zero, ComplexBall.zero)
      (* Undo z = w + mStep + nStep * tau *)
      val nB = ComplexBall.fromIntInf nStep
      val argShift = ComplexBall.neg (ComplexBall.mul wp (piI,
                       ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.sqr wp nB, tau),
                                           ComplexBall.mul2Exp (ComplexBall.mul wp (nB, w), z1))))
      val expShift = if nStep = z0 then ComplexBall.one else ComplexElem.exp wp argShift
      val mOdd = IntInf.rem (IntInf.abs mStep, z2) = z1
      val nOdd = IntInf.rem (IntInf.abs nStep, z2) = z1
      fun sgnBool b x = if b then ComplexBall.neg x else x
      val t1Out = ComplexBall.mul wp (expShift, sgnBool (mOdd <> nOdd) t1w)
      val t2Out = ComplexBall.mul wp (expShift, sgnBool mOdd t2w)
      val t3Out = ComplexBall.mul wp (expShift, t3w)
      val t4Out = ComplexBall.mul wp (expShift, sgnBool nOdd t4w)
      val jetList =
        if jetLen <= 0 then []
        else
          let
            val baseJet = BallSeries.complexFromList (List.tabulate (jetLen, fn j => Array.sub (t1Jet, j)))
          in
            if nStep = z0 then
              List.tabulate (jetLen, fn j => sgnBool mOdd (BallSeries.complexCoeff (baseJet, j)))
            else
              let
                (* exp(-i*pi*(n^2*tau + 2*n*(w + eps))) = expShift * exp(-2*i*pi*n*eps) *)
                val linArg = BallSeries.complexFromList [ComplexBall.zero, ComplexBall.mul2Exp (ComplexBall.mul wp (ComplexBall.neg piI, nB), z1)]
                val expJet = BallSeries.complexScale wp (expShift, BallSeries.complexExp wp (jetLen, linArg))
                val prodJet = BallSeries.complexMul wp (jetLen, expJet, baseJet)
              in
                List.tabulate (jetLen, fn j => sgnBool (mOdd <> nOdd) (BallSeries.complexCoeff (prodJet, j)))
              end
          end
    in
      (t1Out, t2Out, t3Out, t4Out, jetList)
    end

  (* SL(2, Z) modular reduction of (z, tau) -> (z', tau') with tracking of theta_j factors *)
  fun jacobiThetaReduced (wp : int, z : ComplexBall.t, tau : ComplexBall.t)
      : ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t =
    let
      val piC = ComplexBall.fromRealBall (RealConst.pi wp)
      val piI = ComplexBall.rect (RealBall.zero, RealConst.pi wp)
      val quarterPiI = ComplexBall.mul2Exp (piI, IntInf.~ z2)
      fun reduce (step, zCur, tauCur) =
        if Int.> (step, 64) orelse not (RealBall.isPositive (ComplexBall.im tauCur)) then
          (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val reMid = RealBall.mid (ComplexBall.re tauCur)
            val kShift = BigFloat.roundInt reMid
            val tauShifted = ComplexBall.sub wp (tauCur, ComplexBall.fromIntInf kShift)
            val abs2 = RealBall.add 64 (RealBall.sqr 64 (ComplexBall.re tauShifted),
                                        RealBall.sqr 64 (ComplexBall.im tauShifted))
            val z8 = IntInf.fromInt 8
            val kMod8 = IntInf.toInt (IntInf.rem (IntInf.+ (IntInf.rem (kShift, z8), z8), z8))
            val tFactor =
              if kMod8 = 0 then ComplexBall.one
              else ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.fromInt kMod8, quarterPiI))
            val swap34 = (Int.rem (kMod8, 2) = 1)
            fun applyT (t1, t2, t3, t4) =
              (ComplexBall.mul wp (tFactor, t1),
               ComplexBall.mul wp (tFactor, t2),
               if swap34 then t4 else t3,
               if swap34 then t3 else t4)
          in
            if BigFloat.ge (RealBall.mid abs2, BigFloat.fromRealExact 0.95) andalso
               RealBall.isPositive (ComplexBall.im tauShifted) andalso
               BigFloat.ge (realLower64 (ComplexBall.im tauShifted), BigFloat.fromRealExact 0.5) then
              let
                val (t1, t2, t3, t4, _) = jacobiThetaDirect (wp, 0, zCur, tauShifted)
              in
                applyT (t1, t2, t3, t4)
              end
            else
              let
                val tauNext = ComplexBall.neg (ComplexBall.inv wp tauShifted)
                val zNext = ComplexBall.divide wp (zCur, tauShifted)
                val (s1, s2, s3, s4) = reduce (Int.+ (step, 1), zNext, tauNext)
                val alpha = ComplexBall.sqrt wp (ComplexBall.neg (ComplexBall.mulI tauShifted))
                val expZ2 = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.divide wp
                              (ComplexBall.mul wp (piI, ComplexBall.sqr wp zCur), tauShifted)))
                val pref = ComplexBall.divide wp (expZ2, alpha)
                val t1S = ComplexBall.mul wp (ComplexBall.mulI pref, s1)
                val t2S = ComplexBall.mul wp (pref, s4)
                val t3S = ComplexBall.mul wp (pref, s3)
                val t4S = ComplexBall.mul wp (pref, s2)
              in
                applyT (t1S, t2S, t3S, t4S)
              end
          end
    in
      reduce (0, z, tau)
    end

  fun jacobiTheta (prec : int) (z : ComplexBall.t, tau : ComplexBall.t)
      : {t1 : ComplexBall.t, t2 : ComplexBall.t, t3 : ComplexBall.t, t4 : ComplexBall.t} =
    let
      val () = checkPrec prec
      val indet = {t1 = ComplexBall.indeterminate, t2 = ComplexBall.indeterminate,
                   t3 = ComplexBall.indeterminate, t4 = ComplexBall.indeterminate}
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite tau) orelse
         not (RealBall.isPositive (ComplexBall.im tau)) then
        indet
      else
        let
          val wp = workPrec (prec, 0)
          val (t1, t2, t3, t4) = jacobiThetaReduced (wp, z, tau)
        in
          {t1 = ComplexBall.add prec (t1, ComplexBall.zero),
           t2 = ComplexBall.add prec (t2, ComplexBall.zero),
           t3 = ComplexBall.add prec (t3, ComplexBall.zero),
           t4 = ComplexBall.add prec (t4, ComplexBall.zero)}
        end
    end

  fun weierstrassInvariants (prec : int) (tau : ComplexBall.t)
      : {g2 : ComplexBall.t, g3 : ComplexBall.t, delta : ComplexBall.t} =
    let
      val () = checkPrec prec
      val indet = {g2 = ComplexBall.indeterminate, g3 = ComplexBall.indeterminate, delta = ComplexBall.indeterminate}
    in
      if not (ComplexBall.isFinite tau) orelse not (RealBall.isPositive (ComplexBall.im tau)) then
        indet
      else
        let
          val wp = workPrec (prec, 0)
          val (_, t2, t3, t4) = jacobiThetaReduced (wp, ComplexBall.zero, tau)
          val t2p4 = ComplexBall.powInt wp (t2, z4)
          val t3p4 = ComplexBall.powInt wp (t3, z4)
          val t4p4 = ComplexBall.powInt wp (t4, z4)
          val t2p8 = ComplexBall.sqr wp t2p4
          val t3p8 = ComplexBall.sqr wp t3p4
          val piC = ComplexBall.fromRealBall (RealConst.pi wp)
          val pi2 = ComplexBall.sqr wp piC
          val pi4 = ComplexBall.sqr wp pi2
          val pi6 = ComplexBall.mul wp (pi4, pi2)
          val g2 = ComplexBall.divide prec (ComplexBall.mul wp (ComplexBall.mul2Exp (pi4, z2),
                     ComplexBall.add wp (ComplexBall.sub wp (t2p8, ComplexBall.mul wp (t2p4, t3p4)), t3p8)),
                     ComplexBall.fromInt 3)
          val g3 = ComplexBall.divide prec (ComplexBall.mul wp (ComplexBall.mul2Exp (pi6, z2),
                     ComplexBall.mul wp (ComplexBall.add wp (t2p4, t3p4),
                       ComplexBall.mul wp (ComplexBall.add wp (t3p4, t4p4), ComplexBall.sub wp (t4p4, t2p4)))),
                     ComplexBall.fromInt 27)
          val twoPi12 = ComplexBall.powInt wp (ComplexBall.mul2Exp (piC, z1), IntInf.fromInt 12)
          val halfProd = ComplexBall.mul2Exp (ComplexBall.mul wp (t2, ComplexBall.mul wp (t3, t4)), IntInf.~ z1)
          val delta = ComplexBall.mul prec (twoPi12, ComplexBall.powInt wp (halfProd, IntInf.fromInt 8))
        in
          {g2 = g2, g3 = g3, delta = delta}
        end
    end

  (* Reduce (z, tau) to fundamental domain tau' and evaluate wp, wp', zeta_W, sigma, or eta_1 *)
  fun weierstrassEvalCore (wp : int, mode : int, zIn : ComplexBall.t, tauIn : ComplexBall.t) : ComplexBall.t =
    (* mode: 0 = wp, 1 = wp', 2 = zeta_W, 3 = sigma *)
    let
      (* First reduce zIn modulo Z + tauIn * Z *)
      val tauImMid = RealBall.mid (ComplexBall.im tauIn)
      val zImMid = RealBall.mid (ComplexBall.im zIn)
      val nLat = BigFloat.roundInt (BigFloat.divide (64, BigFloat.ToNearestEven, zImMid, tauImMid))
      val zShifted = ComplexBall.sub wp (zIn, ComplexBall.mul wp (ComplexBall.fromIntInf nLat, tauIn))
      val mLat = BigFloat.roundInt (RealBall.mid (ComplexBall.re zShifted))
      val w0 = ComplexBall.sub wp (zShifted, ComplexBall.fromIntInf mLat)
      fun reduceSL2 (step, w, tau) =
        if Int.> (step, 64) orelse not (RealBall.isPositive (ComplexBall.im tau)) then
          (ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val kShift = BigFloat.roundInt (RealBall.mid (ComplexBall.re tau))
            val tauS = ComplexBall.sub wp (tau, ComplexBall.fromIntInf kShift)
            val abs2 = RealBall.add 64 (RealBall.sqr 64 (ComplexBall.re tauS),
                                        RealBall.sqr 64 (ComplexBall.im tauS))
          in
            if BigFloat.ge (RealBall.mid abs2, BigFloat.fromRealExact 0.95) andalso
               RealBall.isPositive (ComplexBall.im tauS) andalso
               BigFloat.ge (realLower64 (ComplexBall.im tauS), BigFloat.fromRealExact 0.5) then
              let
                val (_, t20, t30, t40, jet0) = jacobiThetaDirect (wp, 4, ComplexBall.zero, tauS)
                val (t1, t2, t3, t4, jetW) = jacobiThetaDirect (wp, 2, w, tauS)
                val piC = ComplexBall.fromRealBall (RealConst.pi wp)
                val pi2 = ComplexBall.sqr wp piC
                val t1p0 = List.nth (jet0, 1)
                val t1p3_0 = ComplexBall.mul wp (ComplexBall.fromInt 6, List.nth (jet0, 3))
                (* eta_1 = -(1/6) * theta_1'''(0) / theta_1'(0) *)
                val eta1 = ComplexBall.neg (ComplexBall.divide wp (List.nth (jet0, 3), t1p0))
                val res =
                  if mode = 0 then
                    if ComplexBall.containsZero t1 then ComplexBall.indeterminate
                    else
                      let
                        val c = ComplexBall.mul wp (pi2, ComplexBall.mul wp (ComplexBall.sqr wp t20, ComplexBall.sqr wp t30))
                        val d = ComplexBall.divide wp (ComplexBall.mul wp (pi2, ComplexBall.add wp (ComplexBall.powInt wp (t20, z4),
                                                                                                   ComplexBall.powInt wp (t30, z4))),
                                                     ComplexBall.fromInt 3)
                      in
                        ComplexBall.sub wp (ComplexBall.mul wp (c, ComplexBall.sqr wp (ComplexBall.divide wp (t4, t1))), d)
                      end
                  else if mode = 1 then
                    if ComplexBall.containsZero t1 then ComplexBall.indeterminate
                    else
                      let
                        val pi3 = ComplexBall.mul wp (pi2, piC)
                        val prod0 = ComplexBall.mul wp (t20, ComplexBall.mul wp (t30, t40))
                        val prodW = ComplexBall.mul wp (t2, ComplexBall.mul wp (t3, t4))
                        val t1Cube = ComplexBall.powInt wp (t1, IntInf.fromInt 3)
                      in
                        ComplexBall.neg (ComplexBall.mul2Exp (ComplexBall.mul wp (ComplexBall.mul wp (pi3, ComplexBall.sqr wp prod0),
                                                                                 ComplexBall.divide wp (prodW, t1Cube)), z1))
                      end
                  else if mode = 2 then
                    if ComplexBall.containsZero t1 then ComplexBall.indeterminate
                    else
                      let
                        val t1pW = List.nth (jetW, 1)
                        val logDeriv = ComplexBall.divide wp (t1pW, t1)
                        val twoEta1W = ComplexBall.mul2Exp (ComplexBall.mul wp (eta1, w), z1)
                      in
                        ComplexBall.add wp (logDeriv, twoEta1W)
                      end
                  else
                    let
                      val expTerm = ComplexElem.exp wp (ComplexBall.mul wp (eta1, ComplexBall.sqr wp w))
                      val sigVal = ComplexBall.mul wp (expTerm, ComplexBall.divide wp (t1, t1p0))
                    in
                      sigVal
                    end
                val _ = t1p3_0
              in
                (res, eta1)
              end
            else
              let
                val tauNext = ComplexBall.neg (ComplexBall.inv wp tauS)
                val wNext = ComplexBall.divide wp (w, tauS)
                val (rSub, etaSub) = reduceSL2 (Int.+ (step, 1), wNext, tauNext)
                val piI = ComplexBall.rect (RealBall.zero, RealConst.pi wp)
                val etaOut = ComplexBall.add wp (ComplexBall.divide wp (piI, tauS),
                               ComplexBall.divide wp (etaSub, ComplexBall.sqr wp tauS))
                val rOut =
                  if mode = 0 then ComplexBall.divide wp (rSub, ComplexBall.sqr wp tauS)
                  else if mode = 1 then ComplexBall.divide wp (rSub, ComplexBall.powInt wp (tauS, IntInf.fromInt 3))
                  else if mode = 2 then ComplexBall.divide wp (rSub, tauS)
                  else ComplexBall.mul wp (tauS, rSub)
              in
                (rOut, etaOut)
              end
          end
      val (coreVal, eta1) = reduceSL2 (0, w0, tauIn)
    in
      if mode = 0 orelse mode = 1 then coreVal
      else if mLat = z0 andalso nLat = z0 then coreVal
      else
        let
          val piI = ComplexBall.rect (RealBall.zero, RealConst.pi wp)
          val eta2 = ComplexBall.sub wp (ComplexBall.mul wp (eta1, tauIn), piI)
          val shiftEta = ComplexBall.mul2Exp (ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromIntInf mLat, eta1),
                                                                  ComplexBall.mul wp (ComplexBall.fromIntInf nLat, eta2)), z1)
        in
          if mode = 2 then ComplexBall.add wp (coreVal, shiftEta)
          else
            let
              val zHalf = ComplexBall.add wp (w0, ComplexBall.mul2Exp (ComplexBall.sub wp (zIn, w0), IntInf.~ z1))
              val expF = ComplexElem.exp wp (ComplexBall.mul wp (shiftEta, zHalf))
              val mMod = IntInf.rem (IntInf.abs mLat, z2) = z1
              val nMod = IntInf.rem (IntInf.abs nLat, z2) = z1
              val parityOdd = (mMod andalso nMod andalso false)
              val oddExp = (IntInf.rem (IntInf.abs (IntInf.+ (IntInf.+ (mLat, nLat), IntInf.* (mLat, nLat))), z2) = z1)
              val raw = ComplexBall.mul wp (expF, coreVal)
              val _ = parityOdd
            in
              if oddExp then ComplexBall.neg raw else raw
            end
        end
    end

  fun weierstrassCheckPole (wp : int, z : ComplexBall.t, tau : ComplexBall.t) : int =
    (* Extra guard bits if near lattice point, or 0 *)
    let
      val tauImMid = RealBall.mid (ComplexBall.im tau)
      val zImMid = RealBall.mid (ComplexBall.im z)
      val nLat = BigFloat.roundInt (BigFloat.divide (64, BigFloat.ToNearestEven, zImMid, tauImMid))
      val zShifted = ComplexBall.sub 64 (z, ComplexBall.mul 64 (ComplexBall.fromIntInf nLat, tau))
      val mLat = BigFloat.roundInt (RealBall.mid (ComplexBall.re zShifted))
      val w = ComplexBall.sub 64 (zShifted, ComplexBall.fromIntInf mLat)
      val wMag = complexMagUpper w
      val _ = wp
    in
      Int.min (256, negCeilLog2Mag wMag)
    end

  fun weierstrassP (prec : int) (z : ComplexBall.t, tau : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite tau) orelse
         not (RealBall.isPositive (ComplexBall.im tau)) then
        ComplexBall.indeterminate
      else
        let
          val extra = weierstrassCheckPole (prec, z, tau)
          val wp = workPrec (prec, extra)
        in
          ComplexBall.add prec (weierstrassEvalCore (wp, 0, z, tau), ComplexBall.zero)
        end
    end

  fun weierstrassPPrime (prec : int) (z : ComplexBall.t, tau : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite tau) orelse
         not (RealBall.isPositive (ComplexBall.im tau)) then
        ComplexBall.indeterminate
      else
        let
          val extra = weierstrassCheckPole (prec, z, tau)
          val wp = workPrec (prec, extra)
        in
          ComplexBall.add prec (weierstrassEvalCore (wp, 1, z, tau), ComplexBall.zero)
        end
    end

  fun weierstrassZeta (prec : int) (z : ComplexBall.t, tau : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite tau) orelse
         not (RealBall.isPositive (ComplexBall.im tau)) then
        ComplexBall.indeterminate
      else
        let
          val extra = weierstrassCheckPole (prec, z, tau)
          val wp = workPrec (prec, extra)
        in
          ComplexBall.add prec (weierstrassEvalCore (wp, 2, z, tau), ComplexBall.zero)
        end
    end

  fun weierstrassSigma (prec : int) (z : ComplexBall.t, tau : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite tau) orelse
         not (RealBall.isPositive (ComplexBall.im tau)) then
        ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          ComplexBall.add prec (weierstrassEvalCore (wp, 3, z, tau), ComplexBall.zero)
        end
    end

  (* 5. Lambert W Function (Halley + Certified Krawczyk Enclosure) *)

  fun lambertWInitialComplex (wp : int, k : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val negInvE = ComplexBall.neg (ComplexBall.inv 64 (ComplexBall.fromRealBall (RealConst.e 64)))
      val dBranch = complexMagUpper (subComplexPreserving (64, z, negInvE))
    in
      if (k = 0 orelse k = ~1) andalso Mag.compare (dBranch, Mag.fromReal 0.08) = LESS then
        let
          val ez1 = ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromRealBall (RealConst.e wp), z), ComplexBall.one)
          val p0 = ComplexBall.sqrt wp (ComplexBall.mul2Exp (ez1, z1))
          val p = if k = 0 then p0 else ComplexBall.neg p0
          val p2 = ComplexBall.sqr wp p
        in
          ComplexBall.sub wp (ComplexBall.add wp (ComplexBall.neg ComplexBall.one, p),
                              ComplexBall.divide wp (p2, ComplexBall.fromInt 3))
        end
      else if k = 0 andalso Mag.compare (complexMagUpper z, Mag.fromReal 0.35) = LESS then
        ComplexBall.mul wp (z, ComplexBall.sub wp (ComplexBall.one, z))
      else if k = 0 andalso Mag.compare (complexMagUpper z, Mag.fromReal 2.5) <> GREATER andalso
              BigFloat.gt (realLower64 (ComplexBall.re z), BigFloat.fromRealExact ~0.35) then
        ComplexElem.ln wp (ComplexBall.add wp (ComplexBall.one, z))
      else
        let
          val l1 =
            let
              val lz = ComplexElem.ln wp z
              val twoPiIK = ComplexBall.rect (RealBall.zero,
                              ComplexBall.im (ComplexBall.mul wp (ComplexBall.fromInt k,
                                ComplexBall.rect (RealBall.zero, RealConst.tau wp))))
            in
              ComplexBall.add wp (lz, twoPiIK)
            end
          val l2 = ComplexElem.ln wp l1
        in
          ComplexBall.add wp (ComplexBall.sub wp (l1, l2), ComplexBall.divide wp (l2, l1))
        end
    end

  fun lambertWKrawczyk (wp : int, prec : int, z : ComplexBall.t, wInit : ComplexBall.t) : ComplexBall.t =
    let
      (* Run Halley iterations on exact midpoint in BigFloat/ComplexBall *)
      val zMid = ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re z)),
                                   RealBall.fromBigFloat (RealBall.mid (ComplexBall.im z)))
      fun halley (iter, w) =
        let
          val wMid = ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re w)),
                                       RealBall.fromBigFloat (RealBall.mid (ComplexBall.im w)))
        in
          if Int.>= (iter, 10) then wMid
          else
            let
              val ew = ComplexElem.exp wp wMid
              val f = ComplexBall.sub wp (ComplexBall.mul wp (wMid, ew), zMid)
              val w1 = ComplexBall.add wp (wMid, ComplexBall.one)
            in
              if ComplexBall.containsZero w1 then wMid
              else
                let
                  val fp = ComplexBall.mul wp (w1, ew)
                  val w2 = ComplexBall.add wp (wMid, twoCBall)
                  val denom = ComplexBall.sub wp (fp, ComplexBall.divide wp (ComplexBall.mul wp (f, w2),
                                                      ComplexBall.mul2Exp (w1, z1)))
                in
                  if ComplexBall.containsZero denom then wMid
                  else
                    let
                      val delta = ComplexBall.divide wp (f, denom)
                      val dMag = complexMagUpper delta
                    in
                      if Mag.compare (dMag, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 2) + 8)))) = LESS andalso iter >= 3 then
                        let
                          val wNext = ComplexBall.sub wp (wMid, delta)
                          val ewN = ComplexElem.exp wp wNext
                          val fN = ComplexBall.sub wp (ComplexBall.mul wp (wNext, ewN), zMid)
                          val fpN = ComplexBall.mul wp (ComplexBall.add wp (wNext, ComplexBall.one), ewN)
                          val corr = ComplexBall.divide wp (fN, fpN)
                        in
                          ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re (ComplexBall.sub wp (wNext, corr)))),
                                            RealBall.fromBigFloat (RealBall.mid (ComplexBall.im (ComplexBall.sub wp (wNext, corr)))))
                        end
                      else
                        halley (Int.+ (iter, 1), ComplexBall.sub wp (wMid, delta))
                    end
                end
            end
        end
      val wStar = halley (0, wInit)
      (* Certify uniqueness and enclosure of W(z) via Complex Krawczyk operator *)
      val ew = ComplexElem.exp wp wStar
      val res = ComplexBall.sub wp (ComplexBall.mul wp (wStar, ew), z)
      val fpStar = ComplexBall.mul wp (ComplexBall.add wp (wStar, ComplexBall.one), ew)
      val yInv = ComplexBall.inv wp fpStar
      val yResMag = complexMagUpper (ComplexBall.mul wp (yInv, res))
      fun tryCertify (tries, rCand) =
        if Int.> (tries, 6) orelse Mag.isInf rCand then ComplexBall.indeterminate
        else
          let
            val wBall = ComplexBall.addError (wStar, rCand)
            val ewBall = ComplexElem.exp wp wBall
            val fpBall = ComplexBall.mul wp (ComplexBall.add wp (wBall, ComplexBall.one), ewBall)
            val kContr = complexMagUpper (ComplexBall.sub wp (ComplexBall.one, ComplexBall.mul wp (yInv, fpBall)))
          in
            if Mag.compare (kContr, Mag.fromReal 0.85) = LESS then
              let
                val rFinal = Mag.divide (yResMag, Mag.subLower (Mag.one, kContr))
              in
                if Mag.compare (rFinal, rCand) <> GREATER then
                  ComplexBall.add prec (ComplexBall.addError (wStar, rFinal), ComplexBall.zero)
                else
                  tryCertify (Int.+ (tries, 1), Mag.mul2Exp (rFinal, z1))
              end
            else
              tryCertify (Int.+ (tries, 1), Mag.mul2Exp (rCand, IntInf.~ z1))
          end
      val r0 = Mag.add (Mag.mul2Exp (yResMag, z1), Mag.from2Exp (IntInf.fromInt (Int.~ wp)))
    in
      tryCertify (0, r0)
    end

  fun lambertWComplex (prec : int) (branch : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if branch = 0 andalso ComplexBall.isZero z then ComplexBall.zero
      else if branch <> 0 andalso ComplexBall.containsZero z then ComplexBall.indeterminate
      else
        let
          val wp0 = workPrec (prec, 0)
          val negInvE = ComplexBall.neg (ComplexBall.inv wp0 (ComplexBall.fromRealBall (RealConst.e wp0)))
          val zRe = ComplexBall.re z
          val zIm = ComplexBall.im z
          val onCut =
            if branch = 0 then
              not (ComplexBall.isReal z) andalso RealBall.containsZero zIm andalso
              BigFloat.le (realLowerFull zRe, realUpperFull (ComplexBall.re negInvE))
            else
              not (ComplexBall.isReal z) andalso RealBall.containsZero zIm andalso
              BigFloat.le (realLowerFull zRe, BigFloat.zero)
          val hitsBranchPt =
            (branch = 0 orelse branch = ~1) andalso ComplexBall.contains (z, negInvE)
        in
          if onCut orelse hitsBranchPt then ComplexBall.indeterminate
          else if branch = 0 andalso Mag.compare (complexMagUpper z, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 8))))) = LESS then
            let
              val z2 = ComplexBall.sqr wp0 z
              val approx = ComplexBall.sub wp0 (z, z2)
              val rem = Mag.mul (Mag.fromInt 4, Mag.pow (complexMagUpper z, 3))
            in
              ComplexBall.add prec (ComplexBall.addError (approx, rem), ComplexBall.zero)
            end
          else
            let
              val dBr = complexMagUpper (subComplexPreserving (64, z, negInvE))
              val extra =
                if branch = 0 orelse branch = ~1 then Int.min (prec, Int.quot (negCeilLog2Mag dBr, 2) + 16)
                else 16
              val wp = workPrec (prec, extra)
              val wInit = lambertWInitialComplex (wp, branch, z)
            in
              lambertWKrawczyk (wp, prec, z, wInit)
            end
        end
    end

  fun lambertWReal (prec : int) (branch : int, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if branch <> 0 andalso branch <> ~1 then RealBall.indeterminate
      else if branch = 0 andalso RealBall.isZero x then RealBall.zero
      else
        let
          val wp0 = workPrec (prec, 0)
          val negInvE = RealBall.neg (RealBall.inv wp0 (RealConst.e wp0))
        in
          if RealBall.gt (x, negInvE) <> RealBall.SurelyTrue then RealBall.indeterminate
          else if branch = ~1 andalso not (RealBall.isNegative x) then RealBall.indeterminate
          else
            let
              val c = lambertWComplex wp0 (branch, ComplexBall.fromRealBall x)
            in
              if not (ComplexBall.isFinite c) then RealBall.indeterminate
              else RealBall.add prec (ComplexBall.re c, RealBall.zero)
            end
        end
    end
end
