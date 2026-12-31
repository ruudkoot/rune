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

  fun magFromRealLower (x : real) : Mag.t =
    if not (Real.isFinite x) orelse x <= 0.0 then Mag.zero
    else BigFloat.magLower (BigFloat.fromRealExact x)

  fun magFromIntLower (n : int) : Mag.t =
    if Int.>= (n, ~536870911) andalso Int.<= (n, 536870911) then Mag.fromInt n
    else Mag.fromIntInfLower (IntInf.fromInt n)

  fun magSqrLower (r : Mag.t) : Mag.t =
    Mag.mulLower (r, r)

  fun magPowLower (r : Mag.t, n : int) : Mag.t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "SpecialBall.magPowLower", "exponent must be non-negative")
    else if n = 0 then Mag.one
    else if Mag.isZero r then Mag.zero
    else if Mag.isInf r then Mag.posInf
    else
      let
        fun loop (base, k, acc) =
          if k = 0 then acc
          else
            let
              val acc' = if Int.rem (k, 2) = 1 then Mag.mulLower (acc, base) else acc
              val k' = Int.quot (k, 2)
            in
              if k' = 0 then acc'
              else loop (Mag.mulLower (base, base), k', acc')
            end
      in
        loop (r, n, Mag.one)
      end

  fun magAddLower (a : Mag.t, b : Mag.t) : Mag.t =
    if Mag.isZero a then b
    else if Mag.isZero b then a
    else if Mag.isInf a orelse Mag.isInf b then Mag.posInf
    else
      case (Mag.toManExp a, Mag.toManExp b) of
        (SOME {man = m1, exp = e1}, SOME {man = m2, exp = e2}) =>
          let
            val aSmaller = IntInf.compare (e1, e2) = LESS
            val (mh, eh, ml, el) =
              if aSmaller then (m2, e2, m1, e1) else (m1, e1, m2, e2)
            val diff = IntInf.- (eh, el)
          in
            if IntInf.compare (diff, IntInf.fromInt 30) <> LESS then
              if aSmaller then b else a
            else
              let
                val d = IntInf.toInt diff
                val wSum = Word.+ (Word.fromInt mh, Word.>> (Word.fromInt ml, Word.fromInt d))
                val z30 = IntInf.fromInt 30
              in
                if Word.>= (wSum, 0wx40000000) then
                  Mag.mul2Exp (Mag.fromInt (Word.toInt (Word.>> (wSum, 0w1))), IntInf.- (IntInf.+ (eh, z1), z30))
                else
                  Mag.mul2Exp (Mag.fromInt (Word.toInt wSum), IntInf.- (eh, z30))
              end
          end
      | _ => Mag.max (a, b)

  fun magExpReal (x : real) : Mag.t =
    if not (Real.isFinite x) then
      if x > 0.0 then Mag.posInf else if x < 0.0 then Mag.zero else Mag.posInf
    else if x < 0.0 then Mag.expNeg (magFromRealLower (Real.~ x))
    else if x <= 0.0 then Mag.one
    else Mag.exp (Mag.fromReal x)

  fun magLeHalfK (m : Mag.t, k : int) : bool =
    Int.>= (k, 2) andalso Mag.compare (m, magFromIntLower (Int.quot (k, 2))) <> GREATER

  fun safeBigFloatIntExpOk (x : BigFloat.t) : bool =
    if not (BigFloat.isFinite x) then false
    else
      case BigFloat.toManExp x of
        NONE => true
      | SOME {exp, ...} =>
          IntInf.compare (IntInf.+ (exp, IntInf.fromInt (BigFloat.bitLength x)),
                          IntInf.fromInt 100000) <> GREATER

  fun safeRoundIntOpt (x : BigFloat.t) : IntInf.int option =
    if safeBigFloatIntExpOk x then SOME (BigFloat.roundInt x) else NONE

  fun safeFloorOpt (x : BigFloat.t) : IntInf.int option =
    if safeBigFloatIntExpOk x then SOME (BigFloat.floor x) else NONE

  fun safeCeilOpt (x : BigFloat.t) : IntInf.int option =
    if safeBigFloatIntExpOk x then SOME (BigFloat.ceil x) else NONE

  fun clampCeil (r : real, lo : int, hi : int) : int =
    if not (Real.isFinite r) orelse r >= Real.fromInt hi then hi
    else if r <= Real.fromInt lo then lo
    else Real.ceil r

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
      if Mag.isZero lx then ly
      else if Mag.isZero ly then lx
      else Mag.sqrtLower (magAddLower (magSqrLower lx, magSqrLower ly))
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
          if IntInf.compare (exp, z0) <> LESS andalso safeBigFloatIntExpOk (RealBall.mid x) then
            SOME (BigFloat.trunc (RealBall.mid x))
          else NONE

  fun ballContainsNonPosInt (x : RealBall.t) : bool =
    if not (RealBall.isFinite x) then true
    else if RealBall.isPositive x then false
    else if Mag.compare (RealBall.rad x, Mag.one) <> LESS then true
    else
      let
        val mx = RealBall.mid x
        val p = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (BigFloat.bitLength mx, 64)))
        val lo = RealBall.lower p x
        val hi = RealBall.upper p x
      in
        if BigFloat.isInf lo orelse BigFloat.isInf hi then true
        else
          case (safeCeilOpt lo, safeFloorOpt hi) of
            (SOME cLo, SOME fHi) => IntInf.<= (cLo, fHi) andalso IntInf.<= (cLo, z0)
          | _ =>
              (* Huge negative exponent: any float with exp >= 0 is itself an integer *)
              (case BigFloat.toManExp mx of
                 NONE => true
               | SOME {exp, ...} => IntInf.compare (exp, z0) <> LESS)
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
                val jm = magFromIntLower j
                val jPow = Mag.pow (Mag.inv jm, n)
                val intBound = Mag.divide (Mag.mul (Mag.fromInt j, jPow), magFromIntLower (Int.- (n, 1)))
              in
                Mag.add (jPow, intBound)
              end
            else Mag.posInf
        in
          if Int.>= (j, 2) andalso Mag.compare (tail, Mag.from2Exp targetExp) <> GREATER then
            RealBall.add wp (acc, RealBall.fromMidRad (BigFloat.zero, tail))
          else if Int.>= (j, maxSeriesTerms) then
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
      val logN = IntInf.log2 (IntInf.fromInt (Int.max (2, n)))
      val wp = workPrec (prec, Int.+ (Int.* (2, logN), 32))
      val twoPi = RealConst.tau wp
      val twoPiInv = RealBall.inv wp twoPi
      (* 2 * n! / (2*pi)^n * zeta(n) computed via Stirling (from cached B_{2j}) or balanced product tree *)
      fun prodExp (a, b) =
        if Int.> (a, b) then RealBall.one
        else if a = b then RealBall.mul wp (RealBall.fromInt a, twoPiInv)
        else
          let
            val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
          in
            RealBall.mul wp (prodExp (a, m), prodExp (Int.+ (m, 1), b))
          end
      fun stirlingRatioOpt () : RealBall.t option =
        let
          val n1Lo = magFromIntLower (Int.+ (n, 1))
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 8))))
          val kCap = Int.min (maxTangentCacheM, Int.quot (n, 4))
          fun remAt j =
            let
              val () = ensureBernoulliCache j
              val q = Array.sub (!bernoulliEvenCache, j)
              val b2j = Mag.divide (Mag.fromIntInf (Rational.num q), Mag.fromIntInfLower (Rational.den q))
              val den1 = Mag.mulLower (magFromIntLower (Int.* (2, j)), magFromIntLower (Int.- (Int.* (2, j), 1)))
              val den2 = magPowLower (n1Lo, Int.- (Int.* (2, j), 1))
            in
              Mag.divide (b2j, Mag.mulLower (den1, den2))
            end
          fun pickK (j, bestJ, bestRem) =
            if Int.> (j, kCap) then (bestJ, bestRem, false)
            else
              let
                val rem = remAt j
              in
                if Mag.compare (rem, target) <> GREATER then (j, rem, true)
                else if Int.> (j, 2) andalso Mag.compare (rem, bestRem) = GREATER then (bestJ, bestRem, false)
                else pickK (Int.+ (j, 1), j, rem)
              end
          val (kMax, remBound, converged) = pickK (1, 1, Mag.posInf)
        in
          if not converged andalso Int.<= (n, maxBernoulliRatN) then NONE
          else
            let
              val nReal = RealBall.fromInt n
              val n1 = RealBall.fromInt (Int.+ (n, 1))
              val l2pi = RealElem.ln wp twoPi
              val mainTerm =
                RealBall.sub wp
                  (RealBall.add wp (RealBall.mul wp (RealBall.sub wp (n1, halfBall), RealElem.ln wp n1),
                                    RealBall.mul2Exp (l2pi, IntInf.~ z1)),
                   n1)
              val wInv = RealBall.inv wp n1
              val wInv2 = RealBall.sqr wp wInv
              fun sumSeries (j, acc) =
                if Int.< (j, 1) then acc
                else
                  let
                    val b2j = Array.sub (!bernoulliEvenCache, j)
                    val d = Rational.make (z1, IntInf.fromInt (Int.* (Int.* (2, j), Int.- (Int.* (2, j), 1))))
                    val coeff = RealBall.fromRational wp (Rational.* (b2j, d))
                    val next =
                      if j = Int.- (kMax, 1) then coeff
                      else RealBall.add wp (coeff, RealBall.mul wp (acc, wInv2))
                  in
                    sumSeries (Int.- (j, 1), next)
                  end
              val tailSum =
                if Int.<= (kMax, 1) then RealBall.zero
                else RealBall.mul wp (wInv, sumSeries (Int.- (kMax, 1), RealBall.zero))
              val lnf = RealBall.addError (RealBall.add wp (mainTerm, tailSum), remBound)
            in
              SOME (RealElem.exp wp (RealBall.sub wp (lnf, RealBall.mul wp (nReal, l2pi))))
            end
        end
      val ratio =
        if Int.<= (n, 4000) then prodExp (1, n)
        else
          case stirlingRatioOpt () of
            SOME r => r
          | NONE => prodExp (1, n)
      val zVal = zetaEvenUpper (wp, n)
      val magVal = RealBall.mul2Exp (RealBall.mul prec (ratio, zVal), z1)
    in
      if Int.rem (k, 2) = 1 then magVal else RealBall.neg magVal
    end

  fun bernoulliRat (n : int) : Rational.t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "SpecialBall.bernoulliRat", "index must be non-negative")
    else if Int.> (n, maxBernoulliRatN) then
      MathError.raiseError (MathError.Budget, "SpecialBall.bernoulliRat",
        "index exceeds maximum: " ^ Int.toString n)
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
                  | NONE =>
                      MathError.raiseError (MathError.Precision, "SpecialBall.bernoulliRat",
                        "insufficient precision for numerator rounding")
                end
          end
      end

  fun bernoulli (prec : int) (n : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.bernoulli", "index must be non-negative")
      else if Int.> (n, maxBernoulliN) then
        MathError.raiseError (MathError.Budget, "SpecialBall.bernoulli",
          "index exceeds maximum: " ^ Int.toString n)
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
      val den1 = Mag.mulLower (magFromIntLower (Int.* (2, k)), magFromIntLower (Int.- (Int.* (2, k), 1)))
      val den2 = Mag.mulLower (magPowLower (wAbsLo, Int.- (Int.* (2, k), 1)), magPowLower (c2Lo, k))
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
            val c2Safe = Mag.max (magFromRealLower 0.5, Mag.divideLower (magAddLower (Mag.one, Mag.divideLower (xAbsLo, wAbsHi)), Mag.fromInt 2))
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
    in
      case safeRoundIntOpt (RealBall.mid x) of
        NONE => ComplexBall.indeterminate
      | SOME nRound =>
          let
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
      val den = Mag.mulLower (magFromIntLower (Int.* (2, k)), magPowLower (wAbsLo, Int.* (2, k)))
    in
      Mag.mul (factor, Mag.divide (b2k, den))
    end

  fun stirlingDigammaComplex (wp : int, w : ComplexBall.t) : ComplexBall.t =
    if not (ComplexBall.isFinite w) orelse not (RealBall.isPositive (ComplexBall.re w)) then
      ComplexBall.indeterminate
    else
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
    if not (ComplexBall.isFinite w) orelse not (RealBall.isPositive (ComplexBall.re w)) then
      ComplexBall.indeterminate
    else if n = 0 then stirlingDigammaComplex (wp, w)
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
        val cauchyFactor = Mag.divide (nFactMag, magPowLower (rho, n))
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
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.polygammaComplex", "order must be non-negative")
      else if Int.> (n, maxPolygammaN) then
        MathError.raiseError (MathError.Budget, "SpecialBall.polygammaComplex",
          "order exceeds maximum: " ^ Int.toString n)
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
            case safeRoundIntOpt (RealBall.mid (ComplexBall.re z)) of
              NONE => ComplexBall.indeterminate
            | SOME nRound =>
                let
                  val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
                  val p1mz = polygammaComplex wp (n, oneMinusZ)
                  val piC = ComplexBall.fromRealBall (RealConst.pi wp)
                  (* d^n/dz^n (pi * cot(pi * z)) via BallSeries after integer reduction *)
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
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.polygammaReal", "order must be non-negative")
      else if Int.> (n, maxPolygammaN) then
        MathError.raiseError (MathError.Budget, "SpecialBall.polygammaReal",
          "order exceeds maximum: " ^ Int.toString n)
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
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.factorial", "n must be non-negative")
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
            if not (ballContainsNonPosInt xn) then
              RealBall.mul prec (gammaReal wp xn, rgammaReal wp x)
            else
              let
                val oneMinusX = subPreserving (wp, RealBall.one, x)
                val oneMinusXn = subPreserving (wp, RealBall.one, xn)
              in
                if not (ballContainsNonPosInt oneMinusX) then
                  let
                    val g1 = RealBall.mul wp (gammaReal wp oneMinusX, rgammaReal wp oneMinusXn)
                  in
                    if Int.rem (n, 2) = 0 then RealBall.add prec (g1, RealBall.zero)
                    else RealBall.neg (RealBall.add prec (g1, RealBall.zero))
                  end
                else RealBall.indeterminate
              end
          end
      else
        let
          val nInf = IntInf.fromInt n
          val mInf = IntInf.~ nInf
          val wp = workPrec (prec, 0)
          val xn = RealBall.add wp (x, RealBall.fromIntInf nInf)
        in
          case Int.maxInt of
            SOME mx =>
              if IntInf.> (mInf, IntInf.fromInt mx) then RealBall.indeterminate
              else RealBall.inv prec (risingFactorialReal wp (xn, IntInf.toInt mInf))
          | NONE => RealBall.inv prec (risingFactorialReal wp (xn, IntInf.toInt mInf))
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
            if not (complexContainsNonPosInt zn) then
              ComplexBall.mul prec (gammaComplex wp zn, rgammaComplex wp z)
            else
              let
                val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
                val oneMinusZn = subComplexPreserving (wp, ComplexBall.one, zn)
              in
                if not (complexContainsNonPosInt oneMinusZ) then
                  let
                    val g1 = ComplexBall.mul wp (gammaComplex wp oneMinusZ, rgammaComplex wp oneMinusZn)
                  in
                    if Int.rem (n, 2) = 0 then ComplexBall.add prec (g1, ComplexBall.zero)
                    else ComplexBall.neg (ComplexBall.add prec (g1, ComplexBall.zero))
                  end
                else ComplexBall.indeterminate
              end
          end
      else
        let
          val nInf = IntInf.fromInt n
          val mInf = IntInf.~ nInf
          val wp = workPrec (prec, 0)
          val zn = ComplexBall.add wp (z, ComplexBall.fromIntInf nInf)
        in
          case Int.maxInt of
            SOME mx =>
              if IntInf.> (mInf, IntInf.fromInt mx) then ComplexBall.indeterminate
              else ComplexBall.inv prec (risingFactorialComplex wp (zn, IntInf.toInt mInf))
          | NONE => ComplexBall.inv prec (risingFactorialComplex wp (zn, IntInf.toInt mInf))
        end
    end

  fun binomialReal (prec : int) (x : RealBall.t, k : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (k, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.binomialReal", "k must be non-negative")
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
      val sReLo = realLowerFull (ComplexBall.re s)
      val sReHi = realUpperFull (ComplexBall.re s)
      val sImHi = realMagUpper (ComplexBall.im s)
    in
      if Mag.isZero zAbsLo orelse not (BigFloat.isFinite xLo) orelse
         not (BigFloat.isFinite sReLo) orelse not (BigFloat.isFinite sReHi) then NONE
      else if BigFloat.le (xLo, BigFloat.zero) andalso Mag.isZero yLo then NONE
      else
        case (safeCeilOpt sReHi, safeFloorOpt sReLo) of
          (SOME cHi, SOME fLo) =>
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
              val maxK = Int.min (2000, Int.+ (magApproxBits zAbsLo, 64))
            in
              if IntInf.compare (cHi, IntInf.fromInt maxK) = GREATER then NONE
              else if not (BigFloat.ge (xLo, BigFloat.zero)) andalso
                      IntInf.compare (fLo, IntInf.fromInt ~100000) = LESS then NONE
              else
                let
                  val sReCeil = if IntInf.compare (cHi, z0) = LESS then 0 else IntInf.toInt cHi
                  val sReFloor = IntInf.toInt fLo
                  val zInv = ComplexBall.inv wp z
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
                              (* Upper bound on (kNext + 1 - Re(s)) <= kNext + 1 - floor(sReLo) *)
                              val powExp = Int.max (1, Int.- (Int.+ (kNext, 1), sReFloor))
                            in
                              Mag.inv (magPowLower (minSinTheta, powExp))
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
        | _ => NONE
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
            case complexExactRealInt s of
              SOME n =>
                if IntInf.<= (IntInf.abs n, IntInf.fromInt 10000) then
                  ComplexBall.mul wp (ComplexBall.powInt wp (z, n), ComplexElem.exp wp (ComplexBall.neg z))
                else
                  ComplexElem.exp wp
                    (ComplexBall.sub wp (ComplexBall.mul wp (s, ComplexElem.ln wp z), z))
            | NONE =>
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

  (* Forward declaration style mutual helper: expIntEn needed for upperGamma at negative integers.
     Returns (logAbsorbed, sumVal) where sumVal = sum_{k=0, k<>n-1}^inf (-z)^k / ((k-n+1)*k!).
     When logAbsorbed is true, the logTerm error is rigorously included in sumVal's radius,
     so E_n(z) is enclosed by ComplexBall.neg sumVal. *)
  fun expIntSeriesSum (wp : int, n : int, z : ComplexBall.t) : bool * ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val nm1 = Int.- (n, 1)
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
      val negZ = ComplexBall.neg z
      val logTermBoundOpt =
        if Int.<= (nm1, 5000) then NONE
        else
          let
            val eUpper = Mag.fromReal 2.7182818284590455
            val ratioN = Mag.divide (Mag.mul (eUpper, zMag), magFromIntLower nm1)
          in
            if Mag.compare (ratioN, Mag.fromReal 0.75) <> LESS then NONE
            else
              let
                val lnZMag = complexMagUpper (ComplexElem.ln 64 z)
                val psiMag = Mag.fromReal (Math.ln (Real.fromInt n) + 1.0)
                val coeffMag = Mag.pow (ratioN, nm1)
              in
                SOME (Mag.mul (coeffMag, Mag.add (lnZMag, psiMag)))
              end
          end
      fun loop (k, termPow, sum) =
        if Int.> (k, maxSeriesTerms) then (false, ComplexBall.indeterminate)
        else
          let
            val kNext = Int.+ (k, 1)
            val nextPow = ComplexBall.divide wp (ComplexBall.mul wp (termPow, negZ), ComplexBall.fromInt kNext)
            val addSum =
              if kNext = nm1 then sum
              else ComplexBall.add wp (sum, ComplexBall.divide wp (nextPow, ComplexBall.fromInt (Int.- (kNext, nm1))))
            val powMag = complexMagUpper nextPow
            val denom = Int.- (kNext, nm1)
          in
            if Int.> (kNext, n) andalso magLeHalfK (zMag, kNext) andalso
               Mag.compare (Mag.mul2Exp (Mag.divide (powMag, magFromIntLower denom), z1),
                            Mag.mul (Mag.max (Mag.one, complexMagUpper addSum), target)) <> GREATER then
              let
                val tail = Mag.mul2Exp (Mag.divide (powMag, magFromIntLower denom), z1)
              in
                (false, ComplexBall.addError (addSum, tail))
              end
            else if Int.< (kNext, nm1) andalso magLeHalfK (zMag, kNext) then
              (case logTermBoundOpt of
                 SOME logBnd =>
                   let
                     val tail = Mag.add (Mag.mul2Exp (powMag, z1), logBnd)
                     val sumScale = Mag.max (Mag.one, complexMagUpper addSum)
                   in
                     if Mag.compare (tail, Mag.mul (sumScale, target)) <> GREATER then
                       (true, ComplexBall.addError (addSum, tail))
                     else
                       loop (kNext, nextPow, addSum)
                   end
               | NONE => loop (kNext, nextPow, addSum))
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
    if Int.> (n, 5000) then digammaReal wp (RealBall.fromInt n)
    else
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
            if magLeHalfK (zMag, kNext) andalso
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
              val exp04Mag = Mag.expNeg (Mag.mulLower (magFromRealLower 0.4, xLo))
              fun loop (k, term, sum) =
                if Int.> (k, maxK) then NONE
                else
                  let
                    val rem = Mag.mul2Exp (complexMagUpper (ComplexBall.fromRealBall term), z1)
                    val boundaryRem = Mag.mul (Mag.fromInt (Int.+ (k, 8)), exp04Mag)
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
                    val expDiffMag = Mag.expNeg (Mag.mulLower (magFromRealLower 0.266, wAbsLo))
                    fun loop (k, term, sum) =
                      if Int.> (k, maxK) then NONE
                      else
                        let
                          val rem = Mag.mul2Exp (complexMagUpper term, z1)
                          val bnd = Mag.mul (Mag.fromInt (Int.+ (k, 10)), expDiffMag)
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
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.expIntEn", "order n must be non-negative")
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
        (* Bounded near 0 for n >= 2: rigorous DLMF 8.19.8 bound on |z| <= r <= 0.5 *)
        let
          val wp = workPrec (prec, 0)
          val zMag = complexMagUpper z
        in
          if Mag.compare (zMag, Mag.fromReal 0.5) = GREATER then ComplexBall.indeterminate
          else
            let
              val c0 = ComplexBall.fromRational wp (Rational.make (z1, IntInf.fromInt (Int.- (n, 1))))
              val nm1 = Int.- (n, 1)
              val logPart =
                if Int.> (nm1, 200) then Mag.sqr zMag
                else
                  let
                    val invFact = Mag.inv (Mag.fromIntInfLower (factIntInf nm1))
                    val rPow = Mag.pow (zMag, nm1)
                    val psiPi = Mag.fromReal (Math.ln (Real.fromInt n) + piUpper + 0.01)
                    val rReal = Mag.toReal zMag
                    val negLnR =
                      if Mag.isZero zMag then Mag.zero
                      else if rReal > 1e~290 then Mag.fromReal (Real.max (0.0, Real.~ (Math.ln rReal)))
                      else
                        case Mag.toManExp zMag of
                          SOME {exp, ...} =>
                            Mag.mul (Mag.fromIntInf (IntInf.+ (IntInf.~ exp, z1)), Mag.fromReal ln2Upper)
                        | NONE => Mag.posInf
                    val rLogR =
                      if Mag.isZero zMag then Mag.zero
                      else if n = 2 andalso rReal > 0.367879 then Mag.fromReal 0.3678795
                      else Mag.mul (rPow, negLnR)
                  in
                    Mag.mul (invFact, Mag.add (Mag.mul (rPow, psiPi), rLogR))
                  end
              val linPart =
                if n = 2 then Mag.zero
                else Mag.divide (zMag, magFromIntLower (Int.- (n, 2)))
              val expTail = Mag.mul (Mag.sqr zMag, Mag.fromReal 0.6)
              val err1 = Mag.add (logPart, Mag.add (linPart, expTail))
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
                val (logAbsorbed, sum) = expIntSeriesSum (wp2, n, z)
                val nm1 = Int.- (n, 1)
              in
                if logAbsorbed then
                  ComplexBall.neg (ComplexBall.add prec (sum, ComplexBall.zero))
                else
                  let
                    val prefRatio =
                      if Int.<= (nm1, 5000) then
                        ComplexBall.divide wp2 (ComplexBall.powInt wp2 (ComplexBall.neg z, IntInf.fromInt nm1),
                          ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf nm1)))
                      else
                        ComplexBall.mul wp2 (ComplexBall.powInt wp2 (ComplexBall.neg z, IntInf.fromInt nm1),
                          ComplexBall.fromRealBall (rgammaReal wp2 (RealBall.fromInt n)))
                    val logFactor = ComplexBall.sub wp2 (ComplexBall.fromRealBall (psiPositiveInt (wp2, n)), ComplexElem.ln wp2 z)
                    val logTerm = ComplexBall.mul wp2 (prefRatio, logFactor)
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
      else if RealBall.containsZero x then RealBall.indeterminate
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
      else if RealBall.containsZero x then RealBall.indeterminate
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
                                   magAddLower (magAddLower (aLo, Mag.one), magFromIntLower k)))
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
          val splitRaw = RealBall.divide 64 (RealBall.add 64 (a, RealBall.one),
                           RealBall.add 64 (RealBall.add 64 (a, b), twoBall))
          val splitMidR = Real.min (0.99, Real.max (0.01, RealBall.toReal splitRaw))
          val splitPt = RealBall.fromRealExact splitMidR
        in
          if RealBall.le (x, splitPt) = RealBall.SurelyTrue then
            RealBall.add prec (regBetaISeries (wp, a, b, x), RealBall.zero)
          else if RealBall.gt (x, splitPt) = RealBall.SurelyTrue then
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
          else
            (* Straddles split point: I_x(a, b) is strictly increasing in x *)
            let
              val bLo = regBetaI wp (a, b, RealBall.fromBigFloat (realLowerFull x))
              val bHi = regBetaI wp (a, b, RealBall.fromBigFloat (realUpperFull x))
            in
              RealBall.fromInterval prec (RealBall.lower wp bLo, RealBall.upper wp bHi)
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
            if magLeHalfK (twoZ2Mag, den) andalso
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
            if magLeHalfK (z2Mag, kNext) andalso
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
    if not (ComplexBall.isFinite z) orelse not (RealBall.isPositive (ComplexBall.re z)) then NONE
    else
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
                          val sf = Mag.inv (Mag.sqrtLower (magPowLower (minSin2, Int.+ (Int.* (2, kNext), 1))))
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
          val expDiffMag = Mag.expNeg (Mag.mulLower (magFromRealLower 0.51, BigFloat.magLower reW2Lo))
          fun loop (k, term, sum) =
            if Int.> (k, maxK) then NONE
            else
              let
                val kNext = Int.+ (k, 1)
                val nextTerm = ComplexBall.mul wp (term, ComplexBall.mul wp (ComplexBall.fromInt (Int.- (Int.* (2, kNext), 1)), w2InvHalf))
                val rem = Mag.mul2Exp (complexMagUpper nextTerm, z1)
                val bnd = Mag.mul (Mag.fromInt (Int.+ (kNext, 4)), expDiffMag)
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
      val threeHalves = RealBall.fromMidRad (BigFloat.fromManExp (IntInf.fromInt 3, IntInf.~ z1), Mag.zero)
    in
      if not (RealBall.isFinite y) then RealBall.indeterminate
      else if RealBall.le (y, RealBall.zero) <> RealBall.SurelyFalse orelse
              RealBall.ge (y, twoBall) <> RealBall.SurelyFalse then
        RealBall.indeterminate
      else if RealBall.eq (y, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else if RealBall.ge (y, halfBall) = RealBall.SurelyTrue andalso
              RealBall.le (y, threeHalves) = RealBall.SurelyTrue then
        erfinv prec (subPreserving (workPrec (prec, 0), RealBall.one, y))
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
          val xLo = realAbsLower x
          val uApprox = halfPiUpper * (let val r = Mag.toReal xMag in r * r end)
          val uLoApprox = 1.5707963267948966 * (let val r = Mag.toReal xLo in r * r end)
          fun powerSeries () =
            let
              val unitBound = RealBall.fromMidRad (BigFloat.zero, Mag.one)
            in
              if (not (Real.isFinite uApprox) orelse uApprox > Real.fromInt maxSeriesTerms) orelse
                 (Mag.compare (RealBall.rad x, Mag.fromReal 0.5) <> LESS andalso
                  (not (Real.isFinite uApprox) orelse uApprox > 500.0)) then
                (unitBound, unitBound)
              else
                let
                  val extra = clampCeil (1.5 * uApprox / ln2Lower, 0, Int.* (2, prec))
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
                        if magLeHalfK (uMag, m2) andalso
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
        in
          if RealBall.isPositive x andalso Mag.isFinite xMag andalso
             Real.isFinite uLoApprox andalso
             uLoApprox > 1.2 * Real.fromInt wp * ln2Lower + 16.0 then
            let
              val piX2 = RealBall.mul wp (RealConst.pi wp, RealBall.sqr wp x)
              val piX2Lo = Mag.mulLower (magFromRealLower 3.141592653589793, magSqrLower xLo)
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
              val maxM = Int.min (2000, Int.+ (magApproxBits piX2Lo, 32))
              fun loop (m, term, sumF, sumG) =
                if Int.> (m, maxM) then NONE
                else
                  let
                    val stopOpt =
                      if Int.>= (m, 2) andalso Int.rem (m, 2) = 0 andalso
                         Mag.compare (Mag.fromInt (Int.+ (Int.* (2, m), 3)), piX2Lo) <> GREATER then
                        let
                          val t1 = RealBall.divide wp (RealBall.mul wp (term, RealBall.fromInt (Int.+ (Int.* (2, m), 1))), piX2)
                          val t2 = RealBall.divide wp (RealBall.mul wp (t1, RealBall.fromInt (Int.+ (Int.* (2, m), 3))), piX2)
                          val t1Mag = realMagUpper t1
                          val t2Mag = realMagUpper t2
                        in
                          if Mag.compare (t1Mag, target) <> GREATER andalso
                             Mag.compare (t2Mag, target) <> GREATER then
                            SOME (RealBall.addError (sumF, t2Mag), RealBall.addError (sumG, t1Mag))
                          else NONE
                        end
                      else NONE
                  in
                    case stopOpt of
                      SOME res => SOME res
                    | NONE =>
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
              | NONE => powerSeries ()
            end
          else
            powerSeries ()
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
                      if magLeHalfK (xMag, kNext) andalso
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
                val stopOpt =
                  if Int.>= (m, 2) andalso Int.rem (m, 2) = 0 andalso
                     Mag.compare (Mag.fromInt (Int.+ (m, 2)), xLo) <> GREATER then
                    let
                      val t1 = RealBall.mul wp (RealBall.mul wp (term, RealBall.fromInt (Int.+ (m, 1))), xInv)
                      val t2 = RealBall.mul wp (RealBall.mul wp (t1, RealBall.fromInt (Int.+ (m, 2))), xInv)
                      val t1Mag = realMagUpper t1
                      val t2Mag = realMagUpper t2
                    in
                      if Mag.compare (t1Mag, target) <> GREATER andalso
                         Mag.compare (t2Mag, target) <> GREATER then
                        SOME (RealBall.addError (fSum, t2Mag), RealBall.addError (gSum, t1Mag))
                      else NONE
                    end
                  else NONE
              in
                case stopOpt of
                  SOME res => SOME res
                | NONE =>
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
                val extra = clampCeil (1.5 * Mag.toReal xMag / ln2Lower, 0, Int.* (2, prec))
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
                      if magLeHalfK (xMag, d2) andalso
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
                val extra = clampCeil (1.5 * Mag.toReal xMag / ln2Lower, 0, Int.* (2, prec))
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
                      if magLeHalfK (xMag, d2) andalso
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
                      if magLeHalfK (xMag, d2) andalso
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
                      if magLeHalfK (xMag, d2) andalso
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
    else if Mag.compare (RealBall.rad x, Mag.one) <> LESS then true
    else
      let
        val mx = RealBall.mid x
        val p = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (BigFloat.bitLength mx, 64)))
        val lo = RealBall.lower p x
        val hi = RealBall.upper p x
      in
        if BigFloat.isInf lo orelse BigFloat.isInf hi then true
        else
          case (safeCeilOpt lo, safeFloorOpt hi) of
            (SOME cLo, SOME fHi) => IntInf.<= (cLo, fHi)
          | _ =>
              (case BigFloat.toManExp mx of
                 NONE => true
               | SOME {exp, ...} => IntInf.compare (exp, z0) <> LESS)
      end

  fun ballHasPosInt (x : RealBall.t) : bool =
    if not (RealBall.isFinite x) then true
    else if RealBall.isNonPositive x then false
    else if Mag.compare (RealBall.rad x, Mag.one) <> LESS then true
    else
      let
        val mx = RealBall.mid x
        val p = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (BigFloat.bitLength mx, 64)))
        val lo = RealBall.lower p x
        val hi = RealBall.upper p x
      in
        if BigFloat.isInf lo orelse BigFloat.isInf hi then true
        else
          case (safeCeilOpt lo, safeFloorOpt hi) of
            (SOME cLo, SOME fHi) => IntInf.<= (cLo, fHi) andalso IntInf.>= (fHi, z1)
          | _ =>
              (case BigFloat.toManExp mx of
                 NONE => false
               | SOME {exp, ...} => IntInf.compare (exp, z0) <> LESS)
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
      if not (RealBall.isPositive (ComplexBall.re u)) orelse
         Mag.isZero uReLo orelse Mag.isZero uAbsLo orelse not (BigFloat.isFinite sReLo) then
        Mag.posInf
      else
        case safeFloorOpt sReLo of
          NONE => Mag.posInf
        | SOME sReFloor =>
            let
              val twoM = Int.* (2, mOrder)
              val alphaFloor = IntInf.+ (sReFloor, IntInf.fromInt (Int.- (twoM, 1)))
            in
              if IntInf.compare (alphaFloor, z1) = LESS then Mag.posInf
              else if IntInf.compare (alphaFloor, IntInf.fromInt 100000) = GREATER andalso
                      Mag.compare (uAbsLo, Mag.one) = LESS then Mag.posInf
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
                  val twoPiLo = magFromRealLower 6.283185307179586
                  val twoPi2M = magPowLower (twoPiLo, twoM)
                  val uPow =
                    if IntInf.compare (alphaFloor, IntInf.fromInt 100000) = GREATER then
                      magPowLower (uAbsLo, 100000)
                    else
                      magPowLower (uAbsLo, IntInf.toInt alphaFloor)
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
      val mEM = Int.min (maxTangentCacheM, Int.max (10, Real.ceil (0.25 * Real.fromInt wp) + 4))
      val sDisk = ComplexBall.rect (RealBall.fromMidRad (BigFloat.one, Mag.fromReal r0),
                                    RealBall.fromMidRad (BigFloat.zero, Mag.fromReal r0))
      val emTarget = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
      fun pickNEM (nCur, tries) =
        if Int.> (tries, 16) orelse Int.>= (nCur, maxSeriesTerms) then Int.min (maxSeriesTerms, nCur)
        else
          let
            val rem = Mag.mul (Mag.fromReal 2.4, hurwitzRemBound (sDisk, ComplexBall.fromInt nCur, mEM))
          in
            if Mag.compare (rem, emTarget) <> GREATER then nCur
            else pickNEM (Int.min (maxSeriesTerms, Int.max (Int.+ (nCur, 16), Real.ceil (1.5 * Real.fromInt nCur))),
                          Int.+ (tries, 1))
          end
      val nEM = pickNEM (Int.max (12, Real.ceil (0.3 * Real.fromInt wp) + 6), 0)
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
            case safeCeilOpt sReHi of
              NONE => ComplexBall.indeterminate
            | SOME sReCeil =>
                if IntInf.compare (IntInf.abs sReCeil, IntInf.fromInt 10000) = GREATER then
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
                    val k0 = Int.max (2, Int.+ (IntInf.toInt sReCeil, 2))
                    val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
                    val twoPiLo = magFromRealLower 6.283185307179586
                    val twoPiHi = Mag.fromReal 6.283185307179587
                    val wOver2Pi = Mag.divide (wMag, twoPiLo)
                    val prefMag =
                      let
                        val p1 = Mag.exp (Mag.mul (sImHi, Mag.fromReal halfPiUpper))
                        val p2 =
                          if IntInf.compare (sReCeil, z0) = LESS then
                            Mag.pow (Mag.inv twoPiLo, IntInf.toInt (IntInf.~ sReCeil))
                          else
                            Mag.pow (twoPiHi, IntInf.toInt sReCeil)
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
                          val k1MinusSReLoHi = BigFloat.magUpper (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.fromInt (Int.+ (k, 1)), sReLo))
                          val ratioMag =
                            if Int.>= (k, k0) then
                              let
                                val rStep = Mag.max (Mag.one, Mag.divide (k1MinusSReLoHi, magFromIntLower kNext))
                              in
                                Mag.mul (rStep, wOver2Pi)
                              end
                            else Mag.posInf
                          val gNext =
                            if k = k0 then
                              let
                                (* Largest Gamma(k0 + 1 - sigma) on [sReLo, sReHi] since k0 + 1 - sigma >= 3 *)
                                val aHi = RealBall.fromBigFloat (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.fromInt (Int.+ (k0, 1)), sReLo))
                                val gVal = gammaReal 64 aHi
                                val kf = RealBall.fromIntInf (factIntInf k0)
                              in
                                Mag.mul (realMagUpper (RealBall.divide 64 (gVal, kf)), Mag.pow (wOver2Pi, k0))
                              end
                            else if Int.> (k, k0) then
                              let
                                val factor = Mag.divide (k1MinusSReLoHi, magFromIntLower k)
                              in
                                Mag.mul (gammaRatioMag, Mag.mul (factor, wOver2Pi))
                              end
                            else Mag.posInf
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
          fun tryCrandall () =
            let
              val w =
                if RealBall.isNegative (ComplexBall.re z) andalso RealBall.containsZero (ComplexBall.im z) then
                  ComplexBall.add wp (ComplexElem.ln wp (ComplexBall.neg z),
                                      ComplexBall.rect (RealBall.zero, RealConst.pi wp))
                else
                  ComplexElem.ln wp z
            in
              if Mag.compare (complexMagUpper w, Mag.fromReal 5.0) <> GREATER then
                SOME (ComplexBall.add prec (polylogCrandall (wp, s, w), ComplexBall.zero))
              else NONE
            end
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
                else if complexContainsPosInt s then
                  (case tryCrandall () of
                     SOME r => r
                   | NONE => ComplexBall.indeterminate)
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
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then
        if RealBall.gt (s, RealBall.one) = RealBall.SurelyTrue then zetaReal prec s
        else RealBall.indeterminate
      else if RealBall.ge (x, RealBall.one) <> RealBall.SurelyFalse then RealBall.indeterminate
      else RealBall.add prec (ComplexBall.re (polylogComplex (workPrec (prec, 0))
                               (ComplexBall.fromRealBall s, ComplexBall.fromRealBall x)),
                              RealBall.zero)
    end

  fun clausenSmallPos (wp : int, t : RealBall.t) : RealBall.t =
    if RealBall.isZero t then RealBall.zero
    else if Mag.compare (realMagUpper t, Mag.fromReal 4.0) <> LESS then
      RealBall.fromMidRad (BigFloat.zero, Mag.fromReal 1.02)
    else if RealBall.containsZero t then
      let
        val tHi = realMagUpper t
        val rApprox = Mag.toReal tHi
        val bnd =
          if rApprox <= 0.0 then Mag.zero
          else if rApprox >= 1.0 then Mag.fromReal 1.02
          else Mag.min (Mag.fromReal 1.02, Mag.fromReal (rApprox * (1.0 + Math.ln (1.0 / rApprox) + 0.5)))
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
      else if Mag.compare (RealBall.rad x, Mag.fromReal piUpper) <> LESS then
        RealBall.fromMidRad (BigFloat.zero, Mag.fromReal 1.02)
      else
        let
          val wp = workPrec (prec, 0)
          val twoPi = RealConst.tau wp
          val piVal = RealConst.pi wp
          val ratio = RealBall.divide wp (x, twoPi)
        in
          case safeRoundIntOpt (RealBall.mid ratio) of
            NONE => RealBall.fromMidRad (BigFloat.zero, Mag.fromReal 1.02)
          | SOME kRound =>
              let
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
                        if RealBall.isZero u then RealBall.zero
                        else if RealBall.isPositive u then
                          RealBall.sub prec (clausenSmallPos (wp, u),
                            RealBall.mul2Exp (clausenSmallPos (wp, RealBall.mul2Exp (u, z1)), IntInf.~ z1))
                        else if RealBall.isNegative u then
                          let
                            val negU = RealBall.neg u
                          in
                            RealBall.neg (RealBall.sub prec (clausenSmallPos (wp, negU),
                              RealBall.mul2Exp (clausenSmallPos (wp, RealBall.mul2Exp (negU, z1)), IntInf.~ z1)))
                          end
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
    end

  (* ---- M8: Bessel J, Y, I, K and Airy Ai, Bi, Ai', Bi' ---- *)

  (* Direct Hankel asymptotic for K_nu(z) valid on |arg(z)| <= 5*pi/6 with Re(nu) > -1/2 *)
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
      val negHalf = BigFloat.neg (BigFloat.from2Exp (IntInf.~ z1))
    in
      if Mag.isZero zAbsLo orelse not (BigFloat.isFinite xLo) orelse
         not (BigFloat.isFinite nuReHi) orelse not (BigFloat.isFinite nuReLo) orelse
         BigFloat.le (nuReLo, negHalf) then NONE
      else if BigFloat.lt (xLo, BigFloat.zero) andalso
              Mag.compare (Mag.divideLower (yLo, complexMagUpper z), Mag.fromReal 0.45) = LESS then NONE
      else
        case (safeCeilOpt (BigFloat.add (64, BigFloat.ToPosInf, nuReHi, BigFloat.from2Exp (IntInf.~ z1))),
              safeFloorOpt (BigFloat.add (64, BigFloat.ToNegInf, nuReLo, BigFloat.from2Exp (IntInf.~ z1)))) of
          (SOME kMinInf, SOME nuFloorInf) =>
            if IntInf.compare (kMinInf, IntInf.fromInt 10000) = GREATER orelse
               IntInf.compare (IntInf.abs nuFloorInf, IntInf.fromInt 10000) = GREATER then NONE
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
                      val gDen = gammaComplex 64 (ComplexBall.add 64 (nu, halfCBall))
                    in
                      Mag.divide (realMagUpper gNum, complexAbsLower gDen)
                    end
              in
                if Mag.isInf gammaPref orelse Mag.isInf expIm then NONE
                else
                  let
                    val kMin = Int.max (1, IntInf.toInt kMinInf)
                    val nuFloor = IntInf.toInt nuFloorInf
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
                                val step = Mag.divide (Mag.mul (f1, f2), Mag.mulLower (magFromIntLower (Int.+ (j, 1)), twoZLo))
                              in
                                prodBound (Int.+ (j, 1), Mag.mul (acc, step))
                              end
                          val baseM = prodBound (0, Mag.one)
                          val sinPow =
                            if BigFloat.ge (xLo, BigFloat.zero) then Mag.one
                            else
                              let
                                val e = Int.max (1, Int.- (Int.+ (k, 1), nuFloor))
                              in
                                Mag.inv (magPowLower (minSin, e))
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
        | _ => NONE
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
            val nuPlusKLo = Mag.subLower (magFromIntLower kNext, nuMag)
            val denLo = Mag.mulLower (magFromIntLower kNext, nuPlusKLo)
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
          else if IntInf.<= (n, IntInf.fromInt 5000) then
            let
              val nInt = IntInf.toInt n
              val pref = ComplexBall.divide wp (ComplexBall.powInt wp (halfZ, n),
                           ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf nInt)))
            in
              ComplexBall.mul wp (pref, bessel0F1Series (wp, nu, w))
            end
          else if ComplexBall.isZero z then ComplexBall.zero
          else
            let
              val pref = ComplexBall.mul wp (ComplexBall.powInt wp (halfZ, n),
                           rgammaComplex wp (ComplexBall.add wp (nu, ComplexBall.one)))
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
            (case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, realLower64 (ComplexBall.re nu))) of
               NONE => ComplexBall.indeterminate
             | SOME need =>
                 if IntInf.compare (need, IntInf.fromInt 2000) = GREATER then ComplexBall.indeterminate
                 else
                   let
                     val nSplit = if IntInf.compare (need, z0) <> GREATER then 0 else IntInf.toInt need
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
                           val denLo = Mag.mulLower (magFromIntLower (Int.+ (nSplit, mNext)), magFromIntLower mNext)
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
                   end)
    end

  (* Certified Poisson-integral asymptotic for I_nu(z) on Re(z) > 0, |Im(z)| <= 0.55 * Re(z) *)
  fun besselIAsympPos (wp : int, nuIn : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t option =
    let
      val zReLo = realLower64 (ComplexBall.re z)
      val yHi = realMagUpper (ComplexBall.im z)
      val xLo = realAbsLower (ComplexBall.re z)
      val nuReHi = realUpperFull (ComplexBall.re nuIn)
      val nuReLo = realLowerFull (ComplexBall.re nuIn)
      val nuImHi = realMagUpper (ComplexBall.im nuIn)
      val nuMagHi = complexMagUpper nuIn
      val nuMag = Mag.toReal nuMagHi
      val nuImMag = Mag.toReal nuImHi
      val negCutoff = BigFloat.fromRealExact ~0.49
    in
      if not (BigFloat.isFinite zReLo) orelse not (BigFloat.isFinite nuReHi) orelse
         not (BigFloat.isFinite nuReLo) orelse Mag.isZero xLo then NONE
      else if BigFloat.le (nuReLo, negCutoff) then
        if RealBall.isNegative (ComplexBall.re nuIn) then
          let
            val nuPos = ComplexBall.neg nuIn
          in
            case (besselIAsympPos (wp, nuPos, z), besselKAsympDirect (wp, nuPos, z)) of
              (SOME iPos, SOME kPos) =>
                let
                  val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
                  val corr = ComplexBall.mul wp (twoOverPi, ComplexBall.mul wp (ComplexElem.sinPi wp nuPos, kPos))
                in
                  SOME (ComplexBall.add wp (iPos, corr))
                end
            | _ => NONE
          end
        else NONE
      else if not (Real.isFinite nuMag) orelse not (Real.isFinite nuImMag) orelse
              BigFloat.lt (zReLo, BigFloat.fromRealExact (3.0 * Real.fromInt wp * ln2Lower + 24.0 + nuMag + 2.0 * piUpper * nuImMag)) then NONE
      else if Mag.compare (yHi, Mag.mul (xLo, Mag.fromReal 0.55)) = GREATER then NONE
      else
        case (safeCeilOpt (BigFloat.add (64, BigFloat.ToPosInf, nuReHi, BigFloat.from2Exp (IntInf.~ z1))),
              safeFloorOpt (BigFloat.add (64, BigFloat.ToNegInf, nuReLo, BigFloat.from2Exp (IntInf.~ z1)))) of
          (SOME kMinInf, SOME nuFloorInf) =>
            if IntInf.compare (kMinInf, IntInf.fromInt 10000) = GREATER orelse
               IntInf.compare (IntInf.abs nuFloorInf, IntInf.fromInt 10000) = GREATER then NONE
            else
              let
                val nu = nuIn
                val kMin = Int.max (1, IntInf.toInt kMinInf)
                val nuFloor = IntInf.toInt nuFloorInf
                val zAbsLo = complexAbsLower z
                val zMagHi = complexMagUpper z
                val reZReal = BigFloat.toReal (BigFloat.ToNegInf, zReLo)
                val halfReZ = if not (Real.isFinite reZReal) then 2000 else Real.floor (0.5 * reZReal)
                val maxK = Int.min (1200, Int.- (halfReZ, kMin))
                val gSigma = gammaReal 64 (RealBall.add 64 (ComplexBall.re nu, halfBall))
                val gTwoSigma = gammaReal 64 (RealBall.add 64 (RealBall.mul2Exp (ComplexBall.re nu, z1), RealBall.one))
                val invGammaNu = complexMagUpper (rgammaComplex 64 (ComplexBall.add 64 (nu, halfCBall)))
                val gammaPref =
                  if ComplexBall.isReal nu then Mag.one
                  else Mag.mul (realMagUpper gSigma, invGammaNu)
                val thetaHi = Mag.min (Mag.fromReal halfPiUpper, Mag.divide (yHi, xLo))
                val expIm = Mag.exp (Mag.mul (nuImHi, thetaHi))
                val rOverX = Mag.max (Mag.one, Mag.divide (zMagHi, xLo))
                val expNegX = Mag.expNeg (BigFloat.magLower zReLo)
                val rPow = Mag.pow (Mag.max (Mag.one, zMagHi), kMin)
                val twoRPow = Mag.pow (Mag.max (Mag.one, Mag.mul2Exp (zMagHi, z1)), kMin)
                val betaHalf = Mag.mul2Exp (Mag.divide (Mag.sqr (realMagUpper gSigma), realAbsLower gTwoSigma), IntInf.~ z1)
                val partB = Mag.mul (Mag.mul (invGammaNu, twoRPow), Mag.mul (expIm, Mag.mul (expNegX, betaHalf)))
                val tailAPref = Mag.mul (Mag.mul (invGammaNu, expIm), Mag.mul (rPow, Mag.mul (Mag.divide (Mag.fromInt 2, xLo), expNegX)))
                val twoZLo = Mag.mul2Exp (zAbsLo, z1)
                val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 10))))
                val negZInv = ComplexBall.neg (ComplexBall.inv wp z)
                val mu = ComplexBall.mul2Exp (ComplexBall.sqr wp nu, z2)
                fun loop (k, term, sum, baseM, bk, binomSum) =
                  if Int.> (k, maxK) then NONE
                  else
                    let
                      val kNext = Int.+ (k, 1)
                      val odd2 = Int.* (Int.- (Int.* (2, kNext), 1), Int.- (Int.* (2, kNext), 1))
                      val nextTerm = ComplexBall.mul wp (term,
                                       ComplexBall.mul wp (ComplexBall.divide wp (ComplexBall.sub wp (mu, ComplexBall.fromInt odd2),
                                                                                 ComplexBall.fromInt (Int.* (8, kNext))),
                                                           negZInv))
                      val kHalf = Mag.add (Mag.fromInt k, Mag.fromReal 0.5)
                      val f1 = Mag.add (kHalf, nuMagHi)
                      val f2 = Mag.add (kHalf, BigFloat.magUpper nuReHi)
                      val baseNext = Mag.mul (baseM, Mag.divide (Mag.mul (f1, f2), Mag.mulLower (magFromIntLower kNext, twoZLo)))
                      val binomSumNext = Mag.add (binomSum, Mag.mul2Exp (bk, IntInf.fromInt (Int.~ k)))
                      val bkNext = Mag.divide (Mag.mul (bk, f1), magFromIntLower kNext)
                      val scalePow2 = Int.max (1, Int.- (Int.+ (kNext, 1), nuFloor))
                      val rOverXPow = Mag.pow (rOverX, Int.+ (kMin, kNext))
                      val remTaylor =
                        Mag.mul (Mag.mul (gammaPref, expIm),
                                 Mag.mul (rOverXPow, Mag.mul2Exp (baseNext, IntInf.fromInt scalePow2)))
                      val remTailA = Mag.mul (tailAPref, binomSumNext)
                      val totRem = Mag.add (remTaylor, Mag.add (remTailA, partB))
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
                        loop (kNext, nextTerm, ComplexBall.add wp (sum, nextTerm), baseNext, bkNext, binomSumNext)
                    end
              in
                if Int.< (maxK, kMin) orelse Mag.isInf invGammaNu orelse Mag.isInf betaHalf orelse
                   Mag.isInf partB orelse Mag.isInf tailAPref then NONE
                else loop (0, ComplexBall.one, ComplexBall.one, Mag.one, Mag.one, Mag.zero)
              end
        | _ => NONE
    end

  fun besselYKIntSeries (wp : int, nIn : int, z : ComplexBall.t, isK : bool) : ComplexBall.t =
    let
      val nInf = IntInf.abs (IntInf.fromInt nIn)
    in
      if IntInf.compare (nInf, IntInf.fromInt 5000) = GREATER then ComplexBall.indeterminate
      else
        let
          val n = IntInf.toInt nInf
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
                val denLo = Mag.mulLower (magFromIntLower kNext, magFromIntLower (Int.+ (n, kNext)))
              in
                if Int.> (kNext, 2) andalso Mag.compare (denLo, Mag.mul2Exp (wMag, z1)) = GREATER then
                  let
                    (* Omitted terms start at index kNext (m = 0):
                       sum_{m>=0} (A + 2*m) * |nextWPow| * ratio^m
                       = |nextWPow| * (A / (1 - ratio) + 2*ratio / (1 - ratio)^2) *)
                    val ratio = Mag.divide (wMag, denLo)
                    val omr = Mag.subLower (Mag.one, ratio)
                    val omr2 = Mag.mulLower (omr, omr)
                    val aEst = Mag.add (Mag.fromReal 2.5, Mag.mul2Exp (Mag.fromReal (Math.ln (Real.fromInt (Int.+ (n, kNext) + 2))), z1))
                    val geomPart = Mag.add (Mag.divide (aEst, omr), Mag.divide (Mag.mul2Exp (ratio, z1), omr2))
                    val tail = Mag.mul (complexMagUpper nextWPow, geomPart)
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
    end

  (* BallSeries in t = nu - n for non-exact ball nu straddling integer n *)
  fun besselYKStraddleSeries (wp : int, nIn : int, nu : ComplexBall.t, z : ComplexBall.t, isK : bool) : ComplexBall.t =
    let
      val nInf = IntInf.abs (IntInf.fromInt nIn)
      val tBall = subComplexPreserving (wp, nu, ComplexBall.fromInt nIn)
      val tMag = complexMagUpper tBall
    in
      if IntInf.compare (nInf, IntInf.fromInt 2000) = GREATER orelse
         Mag.compare (tMag, Mag.fromReal 0.24) <> LESS then ComplexBall.indeterminate
      else
        let
          val n = IntInf.toInt nInf
          val tReal = Mag.toReal tMag
          val bitsPerTerm = if tReal <= 0.0 then 1000.0 else Real.max (1.5, Real.~ (Math.ln (tReal / 0.25) / ln2Lower))
          val kDeg = Int.min (256, Int.max (6, Real.ceil (Real.fromInt (Int.+ (wp, 24)) / bitsPerTerm) + 4))
          val len = Int.+ (kDeg, 1)
          val len1 = Int.+ (len, 1)
          val quarterMag = Mag.from2Exp (IntInf.fromInt ~2)
          val tDisk = ComplexBall.rect (RealBall.fromMidRad (BigFloat.zero, quarterMag),
                                        RealBall.fromMidRad (BigFloat.zero, quarterMag))
          fun addJetCauchyErr (s : BallSeries.complex_series, remDisk : Mag.t) : BallSeries.complex_series =
            let
              val cs = BallSeries.complexToList s
              fun loop (j, rest, acc) =
                if Int.>= (j, len1) then BallSeries.complexFromList (List.rev acc)
                else
                  let
                    val c = case rest of x :: _ => x | [] => ComplexBall.zero
                    val nextRest = case rest of _ :: xs => xs | [] => []
                    val errJ = Mag.mul2Exp (remDisk, IntInf.fromInt (Int.* (2, j)))
                  in
                    loop (Int.+ (j, 1), nextRest, ComplexBall.addError (c, errJ) :: acc)
                  end
            in
              loop (0, cs, [])
            end
          val indetJet =
            let
              fun mk (j, acc) = if Int.>= (j, len1) then BallSeries.complexFromList acc
                                else mk (Int.+ (j, 1), ComplexBall.indeterminate :: acc)
            in
              mk (0, [])
            end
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
          val wMag = complexMagUpper w
          val jetTarget = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 24))))
          val lnHalfZ = ComplexElem.ln wp halfZ
          val hzPowT = BallSeries.complexExp wp (len1, BallSeries.complexFromList [ComplexBall.zero, lnHalfZ])
          val hzPowNegT = BallSeries.complexExp wp (len1, BallSeries.complexFromList [ComplexBall.zero, ComplexBall.neg lnHalfZ])
          val halfZN = ComplexBall.powInt wp (halfZ, IntInf.fromInt n)
          val halfZNegN = ComplexBall.powInt wp (halfZ, IntInf.fromInt (Int.~ n))
          (* J/I_{n+t}(z) jet with certified Cauchy disk truncation bound on |t| <= 1/4 *)
          fun buildPosSeries () : BallSeries.complex_series =
            let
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
              val termDisk0 = complexMagUpper (rgammaComplex 64 (ComplexBall.add 64 (ComplexBall.fromInt (Int.+ (n, 1)), tDisk)))
              fun sumLoop (k, termJet, termDisk, accJet) =
                if Int.> (k, maxSeriesTerms) then indetJet
                else
                  let
                    val kNext = Int.+ (k, 1)
                    val lin = BallSeries.complexFromList [ComplexBall.fromInt (Int.+ (n, kNext)), ComplexBall.one]
                    val num = BallSeries.complexScale wp (ComplexBall.divide wp (w, ComplexBall.fromInt kNext), termJet)
                    val nextTerm = BallSeries.complexDivide wp (len1, num, lin)
                    val nextAcc = BallSeries.complexAdd wp (accJet, nextTerm)
                    val denDiskLo = Mag.mulLower (magFromIntLower kNext,
                                                  Mag.subLower (magFromIntLower (Int.+ (n, kNext)), quarterMag))
                    val termDiskNext = Mag.divide (Mag.mul (termDisk, wMag), denDiskLo)
                  in
                    if Int.> (kNext, 2) andalso Mag.compare (denDiskLo, Mag.mul2Exp (wMag, z1)) = GREATER then
                      let
                        val ratio = Mag.divide (wMag, denDiskLo)
                        val remDisk = Mag.divide (Mag.mul (termDiskNext, ratio), Mag.subLower (Mag.one, ratio))
                        val worstCoeffErr = Mag.mul2Exp (remDisk, IntInf.fromInt (Int.* (2, len1)))
                      in
                        if Mag.compare (worstCoeffErr, jetTarget) <> GREATER then
                          addJetCauchyErr (nextAcc, remDisk)
                        else
                          sumLoop (kNext, nextTerm, termDiskNext, nextAcc)
                      end
                    else
                      sumLoop (kNext, nextTerm, termDiskNext, nextAcc)
                  end
              val sum0 = sumLoop (0, invGN1, termDisk0, invGN1)
            in
              BallSeries.complexScale wp (halfZN, BallSeries.complexMul wp (len1, hzPowT, sum0))
            end
          (* J/I_{-n-t}(z) jet with certified Cauchy disk truncation bound on |t| <= 1/4 *)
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
              val termDisk0 = Mag.mul (complexMagUpper wN,
                                       complexMagUpper (rgammaComplex 64 (ComplexBall.add 64 (ComplexBall.one, tDisk))))
              fun sumTail (m, termJet, termDisk, accJet) =
                if Int.> (m, maxSeriesTerms) then indetJet
                else
                  let
                    val mNext = Int.+ (m, 1)
                    val lin = BallSeries.complexFromList [ComplexBall.fromInt mNext, ComplexBall.neg ComplexBall.one]
                    val scaled = BallSeries.complexScale wp (ComplexBall.divide wp (w, ComplexBall.fromInt (Int.+ (n, mNext))), termJet)
                    val nextTerm = BallSeries.complexDivide wp (len1, scaled, lin)
                    val nextAcc = BallSeries.complexAdd wp (accJet, nextTerm)
                    val denDiskLo = Mag.mulLower (magFromIntLower (Int.+ (n, mNext)),
                                                  Mag.subLower (magFromIntLower mNext, quarterMag))
                    val termDiskNext = Mag.divide (Mag.mul (termDisk, wMag), denDiskLo)
                  in
                    if Int.> (mNext, 2) andalso Mag.compare (denDiskLo, Mag.mul2Exp (wMag, z1)) = GREATER then
                      let
                        val ratio = Mag.divide (wMag, denDiskLo)
                        val remDisk = Mag.divide (Mag.mul (termDiskNext, ratio), Mag.subLower (Mag.one, ratio))
                        val worstCoeffErr = Mag.mul2Exp (remDisk, IntInf.fromInt (Int.* (2, len1)))
                      in
                        if Mag.compare (worstCoeffErr, jetTarget) <> GREATER then
                          addJetCauchyErr (nextAcc, remDisk)
                        else
                          sumTail (mNext, nextTerm, termDiskNext, nextAcc)
                      end
                    else
                      sumTail (mNext, nextTerm, termDiskNext, nextAcc)
                  end
              val sum0 = sumTail (0, termN, termDisk0, BallSeries.complexAdd wp (headAcc, termN))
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
              val ratio = Mag.divide (tMag, quarterMag)
            in
              if Mag.compare (ratio, Mag.one) <> LESS then Mag.posInf
              else
                let
                  val hzMag = complexMagUpper halfZ
                  val hzLo = complexAbsLower halfZ
                  val hzNegMag = if Mag.isZero hzLo then Mag.posInf else Mag.inv hzLo
                  val hzMax = Mag.max (hzMag, hzNegMag)
                  val hzU = Mag.exp (Mag.mul2Exp (complexMagUpper lnHalfZ, IntInf.fromInt ~2))
                  val wExp = Mag.exp wMag
                  val nFactM = Mag.fromIntInf (factIntInf (Int.+ (n, 1)))
                  val boundJ = Mag.mul (Mag.mul (Mag.pow (hzMax, n), hzU), Mag.mul (Mag.fromInt 16, Mag.mul (nFactM, wExp)))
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
            case besselKAsympDirect (wp, nu, z) of
              SOME res => ComplexBall.add prec (res, ComplexBall.zero)
            | NONE =>
                let
                  val zMag = Mag.toReal (complexMagUpper z)
                  val extra = clampCeil (3.0 * zMag / ln2Lower, 0, Int.* (3, prec))
                  val wp2 = workPrec (prec, extra)
                in
                  case complexExactRealInt nu of
                    SOME n =>
                      if IntInf.<= (IntInf.abs n, IntInf.fromInt 2000) then
                        ComplexBall.add prec (besselYKIntSeries (wp2, IntInf.toInt n, z, true), ComplexBall.zero)
                      else ComplexBall.indeterminate
                  | NONE =>
                      if complexContainsAnyInt nu then
                        (case safeRoundIntOpt (RealBall.mid (ComplexBall.re nu)) of
                           SOME nNear =>
                             if IntInf.<= (IntInf.abs nNear, IntInf.fromInt 2000) then
                               ComplexBall.add prec (besselYKStraddleSeries (wp2, IntInf.toInt nNear, nu, z, true), ComplexBall.zero)
                             else ComplexBall.indeterminate
                         | NONE => ComplexBall.indeterminate)
                      else
                        let
                          val dNu =
                            case safeRoundIntOpt (RealBall.mid (ComplexBall.re nu)) of
                              SOME nNear => negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, nu, ComplexBall.fromIntInf nNear)))
                            | NONE => 0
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
                        else clampCeil (2.0 * zMag / ln2Lower, 0, Int.* (3, prec))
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
                      val extra = clampCeil (2.0 * zMag / ln2Lower, 0, Int.* (3, prec))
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
                      val extra = clampCeil (2.0 * zMag / ln2Lower, 0, Int.* (3, prec))
                      val wp2 = workPrec (prec, extra)
                    in
                      case complexExactRealInt nu of
                        SOME n =>
                          if IntInf.<= (IntInf.abs n, IntInf.fromInt 2000) then
                            ComplexBall.add prec (besselYKIntSeries (wp2, IntInf.toInt n, z, false), ComplexBall.zero)
                          else ComplexBall.indeterminate
                      | NONE =>
                          if complexContainsAnyInt nu then
                            (case safeRoundIntOpt (RealBall.mid (ComplexBall.re nu)) of
                               SOME nNear =>
                                 if IntInf.<= (IntInf.abs nNear, IntInf.fromInt 2000) then
                                   ComplexBall.add prec (besselYKStraddleSeries (wp2, IntInf.toInt nNear, nu, z, false), ComplexBall.zero)
                                 else ComplexBall.indeterminate
                             | NONE => ComplexBall.indeterminate)
                          else
                            let
                              val dNu =
                                case safeRoundIntOpt (RealBall.mid (ComplexBall.re nu)) of
                                  SOME nNear => negCeilLog2Mag (complexMagUpper (subComplexPreserving (64, nu, ComplexBall.fromIntInf nNear)))
                                | NONE => 0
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
            val extra = clampCeil (2.2 * zetaMagApprox / ln2Lower, 0, Int.* (3, prec))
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
               Mag.compare (yHi, Mag.mul (realAbsLower x, Mag.fromReal 2.0)) <> GREATER then
              (* |arg(z)| <= atan(2) ~= 63.4 deg -> Re(zeta) > -0.1*Im(zeta); rotation from Sector 3 lands strictly inside *)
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
                      val extra = clampCeil (2.2 * zetaMagApprox / ln2Lower, 0, Int.* (3, prec))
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
      val n = IntInf.abs (IntInf.fromInt nIn)
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if n = z0 then RealBall.one
      else if n = z1 then RealBall.add prec (x, RealBall.zero)
      else
        let
          val nBits = IntInf.log2 (IntInf.max (z2, n))
          val extra = Int.min (prec, Int.+ (16, Int.* (2, nBits)))
          val wp = workPrec (prec, extra)
          val twoX = RealBall.mul2Exp (x, z1)
          (* Binary doubling returning (T_m, T_{m+1}) for m >= 0 *)
          fun dbl m =
            if m = z0 then (RealBall.one, x)
            else if m = z1 then (x, RealBall.sub wp (RealBall.mul wp (twoX, x), RealBall.one))
            else
              let
                val h = IntInf.quot (m, z2)
                val (th, th1) = dbl h
                val t2h = RealBall.sub wp (RealBall.mul2Exp (RealBall.sqr wp th, z1), RealBall.one)
                val t2h1 = RealBall.sub wp (RealBall.mul2Exp (RealBall.mul wp (th, th1), z1), x)
              in
                if IntInf.rem (m, z2) = z0 then (t2h, t2h1)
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
      val nInf = IntInf.fromInt nIn
      val negOneInf = IntInf.fromInt ~1
      val negTwoInf = IntInf.fromInt ~2
    in
      if not (RealBall.isFinite x) then RealBall.indeterminate
      else if nInf = negOneInf then RealBall.zero
      else
        let
          val (negate, m) =
            if IntInf.< (nInf, negOneInf) then (true, IntInf.- (negTwoInf, nInf))
            else (false, nInf)
          val res =
            if m = z0 then RealBall.one
            else if m = z1 then RealBall.mul2Exp (RealBall.add prec (x, RealBall.zero), z1)
            else
              let
                val nBits = IntInf.log2 (IntInf.max (z2, m))
                val extra = Int.min (prec, Int.+ (16, Int.* (2, nBits)))
                val wp = workPrec (prec, extra)
                val twoX = RealBall.mul2Exp (x, z1)
                fun matMul ((a00, a01, a10, a11), (b00, b01, b10, b11)) =
                  (RealBall.add wp (RealBall.mul wp (a00, b00), RealBall.mul wp (a01, b10)),
                   RealBall.add wp (RealBall.mul wp (a00, b01), RealBall.mul wp (a01, b11)),
                   RealBall.add wp (RealBall.mul wp (a10, b00), RealBall.mul wp (a11, b10)),
                   RealBall.add wp (RealBall.mul wp (a10, b01), RealBall.mul wp (a11, b11)))
                fun matPow (mat, k) =
                  if k = z1 then mat
                  else
                    let
                      val h = matPow (mat, IntInf.quot (k, z2))
                      val sq = matMul (h, h)
                    in
                      if IntInf.rem (k, z2) = z0 then sq else matMul (sq, mat)
                    end
                val (u00, _, _, _) = matPow ((twoX, RealBall.neg RealBall.one, RealBall.one, RealBall.zero), m)
              in
                RealBall.add prec (u00, RealBall.zero)
              end
        in
          if negate then RealBall.neg res else res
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
      val kLo = magFromIntLower k
      val k1Lo = magFromIntLower (Int.+ (k, 1))
      fun bOk [] = true
        | bOk (bm :: bs) = Mag.compare (kLo, bm) = GREATER andalso bOk bs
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
                  val den = Mag.subLower (kLo, bm)
                in
                  pairLoop (al', bl', Mag.mul (acc, Mag.divide (num, den)))
                end
            | (am :: al', []) =>
                (* Only p = q + 1 reaches here with one leftover a: sup_{j >= k} (am + j)/(j + 1) = max(1, (am+k)/(k+1)) *)
                let
                  val f = Mag.max (Mag.one, Mag.divide (Mag.add (am, kM), k1Lo))
                in
                  pairLoop (al', [], Mag.mul (acc, f))
                end
            | ([], bm :: bl') =>
                let
                  val den = Mag.subLower (kLo, bm)
                in
                  pairLoop ([], bl', Mag.mul (acc, Mag.inv den))
                end
          val base = pairLoop (aMags, bMags, Mag.one)
          val extraDen = if Int.<= (p, q) then Mag.inv k1Lo else Mag.one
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
          clampCeil (2.0 * zMag / ln2Lower, 0, Int.* (3, prec))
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
              val extra = clampCeil (1.5 * wMag / ln2Lower + 16.0, 0, Int.* (2, prec))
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
                  val extra = clampCeil (1.6 * wMag / ln2Lower + 16.0, 0, Int.* (3, prec))
                in
                  ComplexBall.add prec (pFqSeries (workPrec (prec, extra), [], [b], z), ComplexBall.zero)
                end
            end
        end
    end

  (* Certified Laplace-integral remainder bound for U(a, b, z) when Re(a) > 0 and |arg(z)| < pi *)
  fun hyperUAsympDirect (wp : int, a : ComplexBall.t, b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t option =
    let
      val zAbsLo = complexAbsLower z
      val zMagHi = complexMagUpper z
      val xLo = realLowerFull (ComplexBall.re z)
      val yLo = realAbsLower (ComplexBall.im z)
      val aReLo = realLowerFull (ComplexBall.re a)
      val aReHi = realUpperFull (ComplexBall.re a)
      val aImHi = realMagUpper (ComplexBall.im a)
      val aMagHi = complexMagUpper a
      val bma = subComplexPreserving (wp, b, a)
      val bmaReLo = realLowerFull (ComplexBall.re bma)
      val bmaReHi = realUpperFull (ComplexBall.re bma)
      val bmaImHi = realMagUpper (ComplexBall.im bma)
    in
      if Mag.isZero zAbsLo orelse not (BigFloat.isFinite xLo) orelse
         not (BigFloat.isFinite aReLo) orelse not (BigFloat.isFinite aReHi) orelse
         not (BigFloat.isFinite bmaReLo) orelse not (BigFloat.isFinite bmaReHi) orelse
         BigFloat.le (aReLo, BigFloat.zero) then
        NONE
      else if BigFloat.lt (xLo, BigFloat.zero) andalso Mag.isZero yLo then
        NONE
      else
        let
          val isRightHalf = BigFloat.ge (xLo, BigFloat.zero)
          val cAng = if isRightHalf then Mag.one else Mag.divideLower (yLo, zMagHi)
          val thetaMax = Mag.fromReal (if isRightHalf then halfPiUpper else piUpper)
        in
          if Mag.isZero cAng then NONE
          else
            let
              val ab1 = ComplexBall.add wp (ComplexBall.sub wp (a, b), ComplexBall.one)
              val ab1Mag = complexMagUpper ab1
              val isSimpleReal =
                isRightHalf andalso ComplexBall.isReal a andalso ComplexBall.isReal b andalso
                RealBall.isPositive (ComplexBall.re a)
              val gammaFactor =
                if isSimpleReal then Mag.one
                else
                  let
                    val gRe = realMagUpper (gammaReal 64 (ComplexBall.re a))
                    val gAbs = complexAbsLower (gammaComplex 64 a)
                    val ratioG = if Mag.isZero gAbs then Mag.posInf else Mag.divide (gRe, gAbs)
                    val expF = Mag.exp (Mag.mul (Mag.add (bmaImHi, aImHi), thetaMax))
                    val cAngBase =
                      if isRightHalf orelse BigFloat.ge (bmaReLo, BigFloat.one) then Mag.one
                      else
                        case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, bmaReLo)) of
                          NONE => Mag.posInf
                        | SOME eInt =>
                            if IntInf.compare (eInt, z0) <> GREATER then Mag.one
                            else if IntInf.compare (eInt, IntInf.fromInt 1000) = GREATER then Mag.posInf
                            else Mag.inv (magPowLower (cAng, IntInf.toInt eInt))
                  in
                    Mag.mul (ratioG, Mag.mul (expF, cAngBase))
                  end
            in
              if Mag.isInf gammaFactor then NONE
              else
                case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, bmaReHi, BigFloat.one)) of
                  NONE => NONE
                | SOME req =>
                    if IntInf.compare (req, IntInf.fromInt 4000) = GREATER then NONE
                    else
                      let
                        val kMin = if IntInf.compare (req, z1) = LESS then 1 else IntInf.toInt req
                        val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
                        val maxK = Int.min (1000, Int.+ (magApproxBits zAbsLo, 64))
                        val negZInv = ComplexBall.neg (ComplexBall.inv wp z)
                        val czLo = Mag.mulLower (cAng, zAbsLo)
                        fun loop (k, term, sum, boundProd, prevRem) =
                          if Int.> (k, maxK) then NONE
                          else
                            let
                              val rem =
                                if isSimpleReal then complexMagUpper term
                                else Mag.mul (gammaFactor, boundProd)
                            in
                              if Int.>= (k, kMin) andalso Mag.compare (rem, target) <> GREATER then
                                let
                                  val zPow = ComplexElem.pow wp (z, ComplexBall.neg a)
                                  val sumErr = ComplexBall.addError (sum, rem)
                                in
                                  SOME (ComplexBall.mul wp (zPow, sumErr))
                                end
                              else if Int.> (k, kMin) andalso Int.> (k, 4) andalso
                                      Mag.compare (rem, prevRem) = GREATER then
                                NONE
                              else
                                let
                                  val kB = ComplexBall.fromInt k
                                  val factor = ComplexBall.mul wp (ComplexBall.add wp (a, kB), ComplexBall.add wp (ab1, kB))
                                  val nextTerm = ComplexBall.divide wp
                                                   (ComplexBall.mul wp (term, ComplexBall.mul wp (factor, negZInv)),
                                                    ComplexBall.fromInt (Int.+ (k, 1)))
                                  val bStep =
                                    if isSimpleReal then Mag.one
                                    else
                                      let
                                        val f1 = Mag.add (ab1Mag, Mag.fromInt k)
                                        val f2 = Mag.add (aMagHi, Mag.fromInt k)
                                      in
                                        Mag.divide (Mag.mul (f1, f2), Mag.mulLower (magFromIntLower (Int.+ (k, 1)), czLo))
                                      end
                                in
                                  loop (Int.+ (k, 1), nextTerm, ComplexBall.add wp (sum, term),
                                        Mag.mul (boundProd, bStep), rem)
                                end
                            end
                      in
                        loop (0, ComplexBall.one, ComplexBall.zero, Mag.one, Mag.posInf)
                      end
            end
        end
    end

  fun hyperUAsymp (wp : int, a : ComplexBall.t, b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t option =
    let
      val aReLo = realLowerFull (ComplexBall.re a)
    in
      if not (BigFloat.isFinite aReLo) then NONE
      else if BigFloat.gt (aReLo, BigFloat.zero) then hyperUAsympDirect (wp, a, b, z)
      else
        case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, aReLo)) of
          NONE => NONE
        | SOME need =>
            let
              val zMag = Mag.toReal (complexMagUpper z)
              val twoA_B = Mag.toReal (complexMagUpper (ComplexBall.sub 64 (ComplexBall.mul2Exp (a, z1), b)))
            in
              if IntInf.compare (need, z1) = LESS orelse IntInf.compare (need, IntInf.fromInt 500) = GREATER orelse
                 not (Real.isFinite zMag) orelse not (Real.isFinite twoA_B) orelse
                 zMag < 2.0 * twoA_B + 8.0 then
                NONE
              else
                let
                  val m = IntInf.toInt need
                  val aM = ComplexBall.add wp (a, ComplexBall.fromInt m)
                  val aM1 = ComplexBall.add wp (aM, ComplexBall.one)
                in
                  case (hyperUAsympDirect (wp, aM, b, z), hyperUAsympDirect (wp, aM1, b, z)) of
                    (SOME um, SOME um1) =>
                      let
                        fun stepDown (k, uCur, uNext) =
                          if k = 0 then uCur
                          else
                            let
                              val ak = ComplexBall.add wp (a, ComplexBall.fromInt k)
                              val c1 = ComplexBall.sub wp (ComplexBall.add wp (z, ComplexBall.mul2Exp (ak, z1)), b)
                              val c2 = ComplexBall.mul wp (ak, ComplexBall.add wp (ComplexBall.sub wp (ak, b), ComplexBall.one))
                              val uPrev = ComplexBall.sub wp (ComplexBall.mul wp (c1, uCur), ComplexBall.mul wp (c2, uNext))
                            in
                              stepDown (Int.- (k, 1), uPrev, uCur)
                            end
                      in
                        SOME (stepDown (m, um, um1))
                      end
                  | _ => NONE
                end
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
              val extra = clampCeil (1.6 * zMag / ln2Lower + 16.0, 0, Int.* (2, prec))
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
                    val extra = clampCeil (1.6 * zMag / ln2Lower + 16.0, 0, Int.* (2, prec))
                    val wp = workPrec (prec, extra)
                    val ba = ComplexBall.sub wp (b, a)
                  in
                    ComplexBall.mul prec (ComplexElem.exp wp z, pFqSeries (wp, [ba], [b], ComplexBall.neg z))
                  end
              | NONE =>
                  let
                    val zMag = Mag.toReal (complexMagUpper z)
                    val wp = workPrec (prec, 0)
                    fun evalSeries () =
                      let
                        val extra = clampCeil (2.0 * zMag / ln2Lower + 16.0, 0, Int.* (3, prec))
                        val wp2 = workPrec (prec, extra)
                      in
                        if BigFloat.lt (realLower64 (ComplexBall.re z), BigFloat.zero) then
                          ComplexBall.mul prec (ComplexElem.exp wp2 z,
                            pFqSeries (wp2, [ComplexBall.sub wp2 (b, a)], [b], ComplexBall.neg z))
                        else
                          ComplexBall.add prec (pFqSeries (wp2, [a], [b], z), ComplexBall.zero)
                      end
                  in
                    if zMag <= 240.0 andalso zMag <= 1.2 * Real.fromInt wp * ln2Lower + 24.0 then
                      evalSeries ()
                    else
                      let
                        val y = ComplexBall.im z
                      in
                        if RealBall.isPositive y orelse RealBall.isNegative y then
                          let
                            (* DLMF 13.2.42 via certified hyperUAsymp:
                               1F1(a; b; z) = Gamma(b) * [ e^{sgn*i*pi*a}/Gamma(b-a) * U(a, b, z)
                                                         + e^{sgn*i*pi*(a-b)}*e^z/Gamma(a) * U(b-a, b, -z) ]
                               where sgn = +1 for Im(z) > 0, -1 for Im(z) < 0 *)
                            val sgnB = ComplexBall.fromInt (if RealBall.isPositive y then 1 else ~1)
                            val ba = ComplexBall.sub wp (b, a)
                          in
                            case (hyperUAsymp (wp, a, b, z), hyperUAsymp (wp, ba, b, ComplexBall.neg z)) of
                              (SOME u1, SOME u2) =>
                                let
                                  val gb = gammaComplex wp b
                                  val p1 = ComplexElem.expPiI wp (ComplexBall.mul wp (sgnB, a))
                                  val p2 = ComplexElem.expPiI wp (ComplexBall.mul wp (sgnB, ComplexBall.neg ba))
                                  val t1 = ComplexBall.mul wp (ComplexBall.mul wp (p1, rgammaComplex wp ba), u1)
                                  val t2 = ComplexBall.mul wp (ComplexBall.mul wp (ComplexBall.mul wp (p2, ComplexElem.exp wp z),
                                                                                   rgammaComplex wp a), u2)
                                in
                                  ComplexBall.mul prec (gb, ComplexBall.add wp (t1, t2))
                                end
                            | _ => evalSeries ()
                          end
                        else
                          evalSeries ()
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
            val kLo = magFromIntLower k
            val k1Lo = magFromIntLower k1
            val k1MLo = magFromIntLower k1M
            val ratio = Mag.mul (wMag, Mag.mul (Mag.max (Mag.one, Mag.divide (Mag.add (aMag, kM), k1Lo)),
                                                Mag.max (Mag.one, Mag.divide (Mag.add (bMag, kM), k1MLo))))
            val minK = Mag.add (Mag.max (aMag, bMag), Mag.fromInt 2)
          in
            if Int.> (k, 2) andalso Mag.compare (kLo, minK) = GREATER andalso
               Mag.compare (ratio, Mag.one) = LESS then
              let
                val kMinus1 = magFromIntLower (Int.- (k, 1))
                val dA = Mag.divide (Mag.add (aMag, Mag.one), Mag.subLower (kMinus1, aMag))
                val dB = Mag.divide (Mag.add (bMag, Mag.fromInt (Int.+ (m, 1))), Mag.subLower (kMinus1, bMag))
                val bracketBound = Mag.add (complexMagUpper bracket, Mag.add (dA, dB))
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
                    val kLo = magFromIntLower k
                    val k1Lo = magFromIntLower k1
                    val k1MLo = magFromIntLower k1M
                    val ratio = Mag.mul (zInvMag, Mag.mul (Mag.max (Mag.one, Mag.divide (Mag.add (amMag, kM), k1Lo)),
                                                          Mag.max (Mag.one, Mag.divide (Mag.add (qMMag, kM), k1MLo))))
                    val minK = Mag.add (Mag.max (amMag, qMMag), Mag.fromInt 2)
                  in
                    if Int.> (k, 2) andalso Mag.compare (kLo, minK) = GREATER andalso
                       Mag.compare (ratio, Mag.one) = LESS then
                      let
                        val kMinus1 = magFromIntLower (Int.- (k, 1))
                        val dA = Mag.divide (Mag.add (amMag, Mag.one), Mag.subLower (kMinus1, amMag))
                        val dQ = Mag.divide (Mag.add (qMMag, Mag.fromInt (Int.+ (m, 1))), Mag.subLower (kMinus1, qMMag))
                        val bracketBound = Mag.add (complexMagUpper bracket, Mag.add (dA, dQ))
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
      val eTarget = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 4))))
      fun loop (k, a, b, sumC) =
        if Int.> (k, 256) then (ComplexBall.indeterminate, ComplexBall.indeterminate)
        else
          let
            val diff = ComplexBall.sub wp (a, b)
            val diffMag = complexMagUpper diff
            val aLo = Mag.min (complexAbsLower a, complexAbsLower b)
            val a2mb2 = ComplexBall.mul wp (diff, ComplexBall.add wp (a, b))
            val cTerm = ComplexBall.mul2Exp (a2mb2, IntInf.fromInt (Int.- (k, 1)))
            val nextSumC = ComplexBall.add wp (sumC, cTerm)
            val eRem = Mag.mul2Exp (Mag.sqr diffMag, IntInf.fromInt (Int.- (k, 1)))
          in
            if Int.> (k, 1) andalso not (Mag.isZero aLo) andalso
               Mag.compare (Mag.mul2Exp (diffMag, z1), aLo) <> GREATER andalso
               Mag.compare (diffMag, Mag.mul (aLo, halfTarget)) <> GREATER andalso
               Mag.compare (eRem, Mag.mul (Mag.max (Mag.one, complexMagUpper nextSumC), eTarget)) <> GREATER then
              let
                val aFinal = ComplexBall.mul2Exp (ComplexBall.add wp (a, b), IntInf.~ z1)
                val agmRem = Mag.divide (Mag.sqr diffMag, Mag.mul2Exp (aLo, z2))
                val agmInf = ComplexBall.addError (aFinal, agmRem)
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
                                        magSqrLower (Mag.subLower (Mag.one, eps)))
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
                                        Mag.mulLower (omEps, magSqrLower omEps))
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
                  val e4 = ComplexBall.mul wp (ComplexBall.add wp (ComplexBall.mul2Exp (ComplexBall.mul wp (ComplexBall.mul wp (xD, yD), zD), z1),
                                                                   ComplexBall.mul wp (pTerm, pD)), pD)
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
                                        Mag.mulLower (omEps, magSqrLower omEps))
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
      val nStepOpt = safeRoundIntOpt (BigFloat.divide (64, BigFloat.ToNearestEven, wImMid, tauImMid))
      val indetOut =
        (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate,
         List.tabulate (Int.max (0, jetLen), fn _ => ComplexBall.indeterminate))
    in
      case nStepOpt of
        NONE => indetOut
      | SOME nStep =>
          let
            val w1 = ComplexBall.sub wp (wIn, ComplexBall.mul wp (ComplexBall.fromIntInf nStep, tau))
          in
            case safeRoundIntOpt (RealBall.mid (ComplexBall.re w1)) of
              NONE => indetOut
            | SOME mStep =>
                let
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
                      let
                        fun markIndet j =
                          if Int.>= (j, jetLen) then ()
                          else (Array.update (t1Jet, j, ComplexBall.indeterminate); markIndet (Int.+ (j, 1)))
                        val () = markIndet 0
                      in
                        (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate)
                      end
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
                        val oddK1 = Int.+ (Int.* (2, k1), 1)
                        val stepM = Mag.mul (Mag.pow (qMag, Int.* (k1, k1)), Mag.pow (uMag, oddK1))
                        val ratio = Mag.mul (Mag.pow (qMag, oddK1), Mag.sqr uMag)
                        val jetScale =
                          if Int.<= (jetLen, 1) then Mag.one
                          else Mag.pow (Mag.divide (Mag.fromInt (Int.+ (oddK1, 2)), magFromIntLower oddK1),
                                        Int.- (jetLen, 1))
                        val ratioJet = Mag.mul (ratio, jetScale)
                      in
                        if Int.>= (k, 2) andalso Mag.compare (ratioJet, Mag.fromReal 0.5) = LESS then
                          let
                            val tail = Mag.mul2Exp (Mag.divide (stepM, Mag.subLower (Mag.one, ratio)), z1)
                            val q14M = complexMagUpper q14
                            val tail12 = Mag.mul (q14M, tail)
                            val tailJet = Mag.mul (q14M, Mag.mul2Exp (Mag.divide (stepM, Mag.subLower (Mag.one, ratioJet)), z1))
                            val maxJetFPow =
                              if Int.<= (jetLen, 1) then Mag.one
                              else Mag.pow (Mag.mul (Mag.fromReal piUpper, Mag.fromInt oddK1), Int.- (jetLen, 1))
                            val mMax = Mag.max (Mag.one, Mag.max (complexMagUpper s3Next, complexMagUpper s4Next))
                          in
                            if Mag.compare (tail, Mag.mul (mMax, target)) <> GREATER andalso
                               Mag.compare (tail12, target) <> GREATER andalso
                               Mag.compare (Mag.mul (tailJet, maxJetFPow), target) <> GREATER then
                              let
                                val r1 = ComplexBall.addError (ComplexBall.mul2Exp (ComplexBall.mul wp (q14, s1Next), z1), tail12)
                                val r2 = ComplexBall.addError (ComplexBall.mul2Exp (ComplexBall.mul wp (q14, s2Next), z1), tail12)
                                val r3 = ComplexBall.addError (s3Next, tail)
                                val r4 = ComplexBall.addError (s4Next, tail)
                                fun addJetErr j =
                                  if Int.>= (j, jetLen) then ()
                                  else
                                    let
                                      val fPow = Mag.pow (Mag.mul (Mag.fromReal piUpper, Mag.fromInt oddK1), j)
                                    in
                                      Array.update (t1Jet, j, ComplexBall.addError (Array.sub (t1Jet, j), Mag.mul (tailJet, fPow)));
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
          end
    end

  (* SL(2, Z) modular reduction of (z, tau) -> (z', tau') with tracking of theta_j factors *)
  fun jacobiThetaReduced (wp : int, z : ComplexBall.t, tau : ComplexBall.t)
      : ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t =
    let
      val piI = ComplexBall.rect (RealBall.zero, RealConst.pi wp)
      val quarterPiI = ComplexBall.mul2Exp (piI, IntInf.~ z2)
      val indet4 = (ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate, ComplexBall.indeterminate)
      fun reduce (step, zCur, tauCur) =
        if Int.> (step, 64) orelse not (RealBall.isPositive (ComplexBall.im tauCur)) then indet4
        else
          case safeRoundIntOpt (RealBall.mid (ComplexBall.re tauCur)) of
            NONE => indet4
          | SOME kShift =>
              let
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
    in
      case safeRoundIntOpt (BigFloat.divide (64, BigFloat.ToNearestEven, zImMid, tauImMid)) of
        NONE => ComplexBall.indeterminate
      | SOME nLat =>
          let
            val zShifted = ComplexBall.sub wp (zIn, ComplexBall.mul wp (ComplexBall.fromIntInf nLat, tauIn))
          in
            case safeRoundIntOpt (RealBall.mid (ComplexBall.re zShifted)) of
              NONE => ComplexBall.indeterminate
            | SOME mLat =>
                let
                  val w0 = ComplexBall.sub wp (zShifted, ComplexBall.fromIntInf mLat)
                  fun reduceSL2 (step, w, tau) =
                    if Int.> (step, 64) orelse not (RealBall.isPositive (ComplexBall.im tau)) then
                      (ComplexBall.indeterminate, ComplexBall.indeterminate)
                    else
                      case safeRoundIntOpt (RealBall.mid (ComplexBall.re tau)) of
                        NONE => (ComplexBall.indeterminate, ComplexBall.indeterminate)
                      | SOME kShift =>
                          let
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
                          val oddExp = (IntInf.rem (IntInf.abs (IntInf.+ (IntInf.+ (mLat, nLat), IntInf.* (mLat, nLat))), z2) = z1)
                          val raw = ComplexBall.mul wp (expF, coreVal)
                        in
                          if oddExp then ComplexBall.neg raw else raw
                        end
                    end
                end
          end
    end

  fun weierstrassCheckPole (wp : int, z : ComplexBall.t, tau : ComplexBall.t) : int =
    (* Extra guard bits if near lattice point, or 0 *)
    let
      val tauImMid = RealBall.mid (ComplexBall.im tau)
      val zImMid = RealBall.mid (ComplexBall.im z)
      val _ = wp
    in
      case safeRoundIntOpt (BigFloat.divide (64, BigFloat.ToNearestEven, zImMid, tauImMid)) of
        NONE => 0
      | SOME nLat =>
          let
            val zShifted = ComplexBall.sub 64 (z, ComplexBall.mul 64 (ComplexBall.fromIntInf nLat, tau))
          in
            case safeRoundIntOpt (RealBall.mid (ComplexBall.re zShifted)) of
              NONE => 0
            | SOME mLat =>
                let
                  val w = ComplexBall.sub 64 (zShifted, ComplexBall.fromIntInf mLat)
                  val wMag = complexMagUpper w
                in
                  Int.min (256, negCeilLog2Mag wMag)
                end
          end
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
      val useBranchPuiseux =
        Mag.compare (dBranch, Mag.fromReal 0.08) = LESS andalso
        (k = 0 orelse
         (k = ~1 andalso not (RealBall.isNegative (ComplexBall.im z))) orelse
         (k = 1 andalso RealBall.isNegative (ComplexBall.im z)))
    in
      if useBranchPuiseux then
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
                              RealBall.mul wp (RealBall.fromIntInf (IntInf.fromInt k), RealConst.tau wp))
            in
              ComplexBall.add wp (lz, twoPiIK)
            end
          val l2 = ComplexElem.ln wp l1
        in
          ComplexBall.add wp (ComplexBall.sub wp (l1, l2), ComplexBall.divide wp (l2, l1))
        end
    end

  (* Certify that a Krawczyk-certified enclosure wBall of w*e^w = z belongs strictly to branch k *)
  fun lambertWVerifyBranch (wp : int, branch : int, z : ComplexBall.t, wBall : ComplexBall.t) : bool =
    let
      val x = ComplexBall.re wBall
      val y = ComplexBall.im wBall
      val zRe = ComplexBall.re z
      val zIm = ComplexBall.im z
      val piB = RealConst.pi wp
      val halfPiB = RealConst.halfPi wp
      val kInf = IntInf.fromInt branch
      val twoK = IntInf.* (z2, kInf)
      val fourK = IntInf.* (z4, kInf)
      fun inOpenPi (loMul : IntInf.int, hiMul : IntInf.int) : bool =
        RealBall.gt (y, RealBall.mul wp (RealBall.fromIntInf loMul, piB)) = RealBall.SurelyTrue andalso
        RealBall.lt (y, RealBall.mul wp (RealBall.fromIntInf hiMul, piB)) = RealBall.SurelyTrue
      fun inOpenHalfPi (loMul : IntInf.int, hiMul : IntInf.int) : bool =
        RealBall.gt (y, RealBall.mul wp (RealBall.fromIntInf loMul, halfPiB)) = RealBall.SurelyTrue andalso
        RealBall.lt (y, RealBall.mul wp (RealBall.fromIntInf hiMul, halfPiB)) = RealBall.SurelyTrue
    in
      if RealBall.isPositive zIm then
        if branch = 0 then inOpenPi (z0, z1)
        else if Int.> (branch, 0) then inOpenPi (IntInf.- (twoK, z1), IntInf.+ (twoK, z1))
        else inOpenPi (twoK, IntInf.+ (twoK, z2))
      else if RealBall.isNegative zIm then
        if branch = 0 then inOpenPi (IntInf.~ z1, z0)
        else if Int.> (branch, 0) then inOpenPi (IntInf.- (twoK, z2), twoK)
        else inOpenPi (IntInf.- (twoK, z1), IntInf.+ (twoK, z1))
      else if ComplexBall.isReal z then
        if RealBall.isPositive zRe then
          if branch = 0 then RealBall.containsZero y andalso RealBall.isPositive x
          else if Int.> (branch, 0) then inOpenPi (IntInf.- (twoK, z1), twoK)
          else inOpenPi (twoK, IntInf.+ (twoK, z1))
        else
          let
            val negInvE = RealBall.neg (RealBall.inv wp (RealConst.e wp))
          in
            if RealBall.gt (zRe, negInvE) = RealBall.SurelyTrue then
              if branch = 0 then
                RealBall.containsZero y andalso RealBall.gt (x, RealBall.negOne) = RealBall.SurelyTrue
              else if branch = ~1 then
                RealBall.containsZero y andalso RealBall.lt (x, RealBall.negOne) = RealBall.SurelyTrue
              else if Int.> (branch, 0) then inOpenPi (twoK, IntInf.+ (twoK, z1))
              else inOpenPi (IntInf.+ (twoK, z1), IntInf.+ (twoK, z2))
            else
              if branch = 0 then inOpenPi (z0, z1)
              else if branch = ~1 then inOpenPi (IntInf.~ z1, z0)
              else if Int.> (branch, 0) then inOpenPi (twoK, IntInf.+ (twoK, z1))
              else inOpenPi (IntInf.+ (twoK, z1), IntInf.+ (twoK, z2))
          end
      else if RealBall.isPositive zRe then
        if branch = 0 then inOpenHalfPi (IntInf.~ z1, z1) andalso RealBall.isPositive x
        else if Int.> (branch, 0) then inOpenHalfPi (IntInf.- (fourK, IntInf.fromInt 3), IntInf.+ (fourK, z1))
        else inOpenHalfPi (IntInf.- (fourK, z1), IntInf.+ (fourK, IntInf.fromInt 3))
      else if branch = 0 then
        inOpenPi (IntInf.~ z1, z1) andalso
        let
          val yHiMag = realMagUpper y
        in
          if Mag.compare (yHiMag, Mag.fromReal 0.001) = LESS then
            let
              val bnd = RealBall.add wp (RealBall.negOne, RealBall.fromMidRad (BigFloat.zero, Mag.sqr yHiMag))
            in
              RealBall.gt (x, bnd) = RealBall.SurelyTrue
            end
          else
            let
              val yHiB = RealBall.fromBigFloat (RealBall.upper wp (RealBall.abs y))
            in
              RealBall.lt (yHiB, piB) = RealBall.SurelyTrue andalso
              let
                val yCot = RealBall.neg (RealBall.divide wp (RealBall.mul wp (yHiB, RealElem.cos wp yHiB),
                                                             RealElem.sin wp yHiB))
              in
                RealBall.gt (x, yCot) = RealBall.SurelyTrue
              end
            end
        end
      else false
    end

  fun lambertWKrawczyk (wp : int, prec : int, branch : int, z : ComplexBall.t, wInit : ComplexBall.t) : ComplexBall.t =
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
                  let
                    val wCert = ComplexBall.addError (wStar, rFinal)
                  in
                    if lambertWVerifyBranch (wp, branch, z, wCert) then
                      ComplexBall.add prec (wCert, ComplexBall.zero)
                    else ComplexBall.indeterminate
                  end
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
                if branch = 0 orelse branch = ~1 orelse branch = 1 then
                  Int.min (prec, Int.quot (negCeilLog2Mag dBr, 2) + 16)
                else 16
              val wp = workPrec (prec, extra)
              val wInit = lambertWInitialComplex (wp, branch, z)
            in
              lambertWKrawczyk (wp, prec, branch, z, wInit)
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

  (* ---- M5 (PARI/GP 2.19.1 Extensions): GammaHalf, HyperU, Hankel/BesselZeros,
     Lerch, MZV/PolylogMult, GammaMellinInv, DedekindEta, Weber, ThetaNull,
     EllJacobi, RootsOf1 ---- *)

  (* 1. gammaHalf *)

  fun oddDoubleFactTree (a : int, b : int) : IntInf.int =
    if Int.> (a, b) then z1
    else if a = b then IntInf.fromInt (Int.- (Int.* (2, a), 1))
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
      in
        IntInf.* (oddDoubleFactTree (a, m), oddDoubleFactTree (Int.+ (m, 1), b))
      end

  fun gammaHalf (prec : int) (n : int) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, 0)
    in
      if n = 0 then RealConst.sqrtPi prec
      else if Int.> (n, 0) then
        if Int.<= (n, 4000) then
          let
            val num = oddDoubleFactTree (1, n)
            val sqPi = RealConst.sqrtPi wp
            val prod = RealBall.mul wp (sqPi, RealBall.fromIntInf num)
          in
            RealBall.add prec (RealBall.mul2Exp (prod, IntInf.fromInt (Int.~ n)), RealBall.zero)
          end
        else
          gammaReal prec (RealBall.add wp (RealBall.fromInt n, halfBall))
      else
        let
          val mInf = IntInf.~ (IntInf.fromInt n)
          val isOdd = IntInf.rem (mInf, z2) = z1
        in
          if IntInf.<= (mInf, IntInf.fromInt 4000) then
            let
              val m = IntInf.toInt mInf
              val den = oddDoubleFactTree (1, m)
              val sqPi = RealConst.sqrtPi wp
              val q = RealBall.divide wp (RealBall.mul2Exp (sqPi, mInf), RealBall.fromIntInf den)
              val signed = if isOdd then RealBall.neg q else q
            in
              RealBall.add prec (signed, RealBall.zero)
            end
          else
            let
              val gPos = gammaReal wp (RealBall.add wp (RealBall.fromIntInf mInf, halfBall))
              val q = RealBall.divide wp (RealConst.pi wp, gPos)
              val signed = if isOdd then RealBall.neg q else q
            in
              RealBall.add prec (signed, RealBall.zero)
            end
        end
    end

  (* 2. hyperU (Tricomi confluent hypergeometric U(a, b, z)) *)

  fun hyperUPolynomial (wp : int, n : int, b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    if n = 0 then ComplexBall.one
    else
      let
        val zMag = Mag.toReal (complexMagUpper z)
        val bMag = Mag.toReal (complexMagUpper b)
      in
        if zMag > Real.fromInt (Int.+ (n, 2)) + bMag andalso not (ComplexBall.containsZero z) then
          (* z^n * sum_{j=0}^n C(n, j) * (1 - b - n)_j * (+z)^(-j) *)
          let
            val zInv = ComplexBall.inv wp z
            val q0 = ComplexBall.sub wp (ComplexBall.fromInt (Int.- (1, n)), b)
            fun loop (j, term, acc) =
              if Int.>= (j, n) then acc
              else
                let
                  val factor = ComplexBall.mul wp (ComplexBall.fromInt (Int.- (n, j)),
                                 ComplexBall.add wp (q0, ComplexBall.fromInt j))
                  val nextTerm = ComplexBall.divide wp
                                   (ComplexBall.mul wp (term, ComplexBall.mul wp (factor, zInv)),
                                    ComplexBall.fromInt (Int.+ (j, 1)))
                in
                  loop (Int.+ (j, 1), nextTerm, ComplexBall.add wp (acc, nextTerm))
                end
            val zn = ComplexBall.powInt wp (z, IntInf.fromInt n)
          in
            ComplexBall.mul wp (zn, loop (0, ComplexBall.one, ComplexBall.one))
          end
        else
          (* U(-n, b, z) = sum_{k=0}^n c_k z^k with c_n = 1, c_{k-1} = -c_k * k/(n-k+1) * (b + k - 1) *)
          let
            fun buildCoeffs (k, ck, acc) =
              if k = 0 then ck :: acc
              else
                let
                  val num = ComplexBall.mul wp (ComplexBall.fromInt k,
                              ComplexBall.add wp (b, ComplexBall.fromInt (Int.- (k, 1))))
                  val cPrev = ComplexBall.neg (ComplexBall.divide wp (ComplexBall.mul wp (ck, num),
                                ComplexBall.fromInt (Int.- (Int.+ (n, 1), k))))
                in
                  buildCoeffs (Int.- (k, 1), cPrev, ck :: acc)
                end
            val coeffsRev = List.rev (buildCoeffs (n, ComplexBall.one, []))
          in
            List.foldl (fn (c, acc) => ComplexBall.add wp (ComplexBall.mul wp (acc, z), c))
              ComplexBall.zero coeffsRev
          end
      end

  (* BallSeries of 1 / Gamma(w0 + s * eps) of length len around eps = 0 *)
  fun invGammaJet (wp : int, len : int, w0 : ComplexBall.t, sDir : int) : BallSeries.complex_series =
    let
      val wReLo = realLower64 (ComplexBall.re w0)
      val need =
        if not (BigFloat.isFinite wReLo) then 0
        else if BigFloat.ge (wReLo, BigFloat.one) then 0
        else
          case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, wReLo)) of
            NONE => 2000
          | SOME c =>
              if IntInf.compare (c, z0) <> GREATER then 0
              else if IntInf.compare (c, IntInf.fromInt 2000) = GREATER then 2000
              else IntInf.toInt c
      val w1 = ComplexBall.add wp (w0, ComplexBall.fromInt need)
      val sB = ComplexBall.fromInt sDir
      val lg0 = lgammaComplex wp w1
      fun lgCoeffs (j, sPow, factJ, acc) =
        if Int.>= (j, len) then List.rev acc
        else if j = 0 then lgCoeffs (1, sB, z1, lg0 :: acc)
        else
          let
            val pj = polygammaComplex wp (Int.- (j, 1), w1)
            val nextFact = IntInf.* (factJ, IntInf.fromInt j)
            val c = ComplexBall.divide wp (ComplexBall.mul wp (pj, sPow),
                      ComplexBall.fromRealBall (RealBall.fromIntInf nextFact))
          in
            lgCoeffs (Int.+ (j, 1), ComplexBall.mul wp (sPow, sB), nextFact, c :: acc)
          end
      val lgSer = BallSeries.complexFromList (lgCoeffs (0, sB, z1, []))
      val invG1 = BallSeries.complexExp wp (len, BallSeries.complexNeg lgSer)
      fun mulShift (j, acc) =
        if Int.>= (j, need) then acc
        else
          let
            val lin = BallSeries.complexFromList [ComplexBall.add wp (w0, ComplexBall.fromInt j), sB]
          in
            mulShift (Int.+ (j, 1), BallSeries.complexMul wp (len, acc, lin))
          end
    in
      mulShift (0, invG1)
    end

  (* Regularized 1F1(u0 + u1*eps; v0 + v1*eps; z) / Gamma(v0 + v1*eps) as a BallSeries of length len
     with certified Cauchy disk truncation bound on |eps| <= rDisk *)
  fun hyper1F1RegJet (wp : int, len : int, u0 : ComplexBall.t, u1 : int,
                      v0 : ComplexBall.t, v1 : int, z : ComplexBall.t, rDisk : Mag.t) : BallSeries.complex_series =
    let
      val indetJet = BallSeries.complexFromList (List.tabulate (len, fn _ => ComplexBall.indeterminate))
      val uSer = BallSeries.complexFromList [u0, ComplexBall.fromInt u1]
      val vSer = BallSeries.complexFromList [v0, ComplexBall.fromInt v1]
      val vReLo = realLower64 (ComplexBall.re v0)
      val kShiftOpt =
        if not (BigFloat.isFinite vReLo) then NONE
        else if BigFloat.ge (vReLo, BigFloat.one) then SOME 0
        else
          case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, vReLo)) of
            NONE => NONE
          | SOME c =>
              if IntInf.compare (c, z0) <> GREATER then SOME 0
              else if IntInf.compare (c, IntInf.fromInt 2000) = GREATER then NONE
              else SOME (IntInf.toInt c)
    in
      case kShiftOpt of
        NONE => indetJet
      | SOME kShift =>
          let
            val invGShift = invGammaJet (wp, len, ComplexBall.add wp (v0, ComplexBall.fromInt kShift), v1)
            (* Precompute tailPoch[k] = prod_{j=k}^{kShift-1} (vSer + j) for 0 <= k <= kShift *)
            val tailArr = Array.array (Int.+ (kShift, 1), BallSeries.complexConst ComplexBall.one)
            fun fillTail k =
              if Int.< (k, 0) then ()
              else
                let
                  val lin = BallSeries.complexAdd wp (vSer, BallSeries.complexConst (ComplexBall.fromInt k))
                in
                  Array.update (tailArr, k, BallSeries.complexMul wp (len, lin, Array.sub (tailArr, Int.+ (k, 1))));
                  fillTail (Int.- (k, 1))
                end
            val () = fillTail (Int.- (kShift, 1))
            fun sumHead (k, numJet, acc) =
              if Int.>= (k, kShift) then (numJet, acc)
              else
                let
                  val gJet = BallSeries.complexMul wp (len, invGShift, Array.sub (tailArr, k))
                  val term = BallSeries.complexMul wp (len, numJet, gJet)
                  val linU = BallSeries.complexAdd wp (uSer, BallSeries.complexConst (ComplexBall.fromInt k))
                  val factor = BallSeries.complexScale wp (ComplexBall.divide wp (z, ComplexBall.fromInt (Int.+ (k, 1))), linU)
                  val nextNum = BallSeries.complexMul wp (len, numJet, factor)
                in
                  sumHead (Int.+ (k, 1), nextNum, BallSeries.complexAdd wp (acc, term))
                end
            val (numKShift, headAcc) = sumHead (0, BallSeries.complexConst ComplexBall.one, BallSeries.complexZero)
            val termKShift = BallSeries.complexMul wp (len, numKShift, invGShift)
            val zMag = complexMagUpper z
            val u1Mag = Mag.fromInt (Int.abs u1)
            val v1Mag = Mag.fromInt (Int.abs v1)
            val uRad = Mag.mul (u1Mag, rDisk)
            val vRad = Mag.mul (v1Mag, rDisk)
            val uDiskHi = Mag.add (complexMagUpper u0, uRad)
            val v0Mag = complexMagUpper v0
            val vDisk = ComplexBall.addError (v0, vRad)
            val invGDisk = complexMagUpper (rgammaComplex 64 (ComplexBall.add 64 (vDisk, ComplexBall.fromInt kShift)))
            fun buildNumDisk0 (j, acc) =
              if Int.>= (j, kShift) then acc
              else
                let
                  val step = Mag.divide (Mag.mul (Mag.add (uDiskHi, Mag.fromInt j), zMag),
                                         magFromIntLower (Int.+ (j, 1)))
                in
                  buildNumDisk0 (Int.+ (j, 1), Mag.mul (acc, step))
                end
            val termDisk0 = Mag.mul (buildNumDisk0 (0, Mag.one), invGDisk)
            val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
            val rDiskMaxPow = if Int.<= (len, 1) then Mag.one else magPowLower (rDisk, Int.- (len, 1))
            fun sumTail (k, termJet, termDisk, accJet) =
              if Int.> (k, maxSeriesTerms) orelse Mag.isInf termDisk then indetJet
              else
                let
                  val kB = ComplexBall.fromInt k
                  val nextAcc = BallSeries.complexAdd wp (accJet, termJet)
                  val linU = BallSeries.complexAdd wp (uSer, BallSeries.complexConst kB)
                  val linV = BallSeries.complexAdd wp (vSer, BallSeries.complexConst kB)
                  val k1 = Int.+ (k, 1)
                  val num = BallSeries.complexScale wp (ComplexBall.divide wp (z, ComplexBall.fromInt k1),
                              BallSeries.complexMul wp (len, termJet, linU))
                  val nextTerm = BallSeries.complexDivide wp (len, num, linV)
                  val vCurLo = Mag.subLower (complexAbsLower (ComplexBall.add 64 (v0, kB)), vRad)
                  val stepDisk =
                    if Mag.isZero vCurLo then Mag.posInf
                    else Mag.divide (Mag.mul (Mag.add (uDiskHi, Mag.fromInt k), zMag),
                                     Mag.mulLower (magFromIntLower k1, vCurLo))
                  val termDiskNext = Mag.mul (termDisk, stepDisk)
                  val vTailLo = Mag.subLower (magFromIntLower k1, Mag.add (v0Mag, vRad))
                in
                  if Int.> (k, Int.+ (kShift, 2)) andalso not (Mag.isZero vTailLo) andalso not (Mag.isInf termDiskNext) then
                    let
                      val uStep = Mag.max (Mag.one, Mag.divide (Mag.add (uDiskHi, Mag.fromInt k1),
                                                                magFromIntLower (Int.+ (k1, 1))))
                      val ratio = Mag.divide (Mag.mul (uStep, zMag), vTailLo)
                    in
                      if Mag.compare (ratio, Mag.fromReal 0.75) = LESS then
                        let
                          val supRem = Mag.divide (termDiskNext, Mag.subLower (Mag.one, ratio))
                          val worstErr = if Mag.isZero rDiskMaxPow then Mag.posInf
                                         else Mag.divide (supRem, rDiskMaxPow)
                        in
                          if Mag.compare (worstErr, target) <> GREATER then
                            let
                              fun addRem (j, outList) =
                                if Int.>= (j, len) then BallSeries.complexFromList (List.rev outList)
                                else
                                  let
                                    val rPowLo = magPowLower (rDisk, j)
                                    val errJ = if Mag.isZero rPowLo then Mag.posInf
                                               else Mag.divide (supRem, rPowLo)
                                    val cJ = ComplexBall.addError (BallSeries.complexCoeff (nextAcc, j), errJ)
                                  in
                                    addRem (Int.+ (j, 1), cJ :: outList)
                                  end
                            in
                              addRem (0, [])
                            end
                          else sumTail (k1, nextTerm, termDiskNext, nextAcc)
                        end
                      else sumTail (k1, nextTerm, termDiskNext, nextAcc)
                    end
                  else sumTail (k1, nextTerm, termDiskNext, nextAcc)
                end
          in
            sumTail (kShift, termKShift, termDisk0, headAcc)
          end
    end

  fun hyperUStraddleSeries (wp : int, m : int, a : ComplexBall.t, b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val epsBall = subComplexPreserving (wp, b, ComplexBall.fromInt m)
      val epsMag = complexMagUpper epsBall
      val epsZero = ComplexBall.isZero epsBall
      val rDisk = Mag.from2Exp (IntInf.fromInt ~2)
      val kDeg =
        if epsZero then 1
        else
          let
            val epsReal = Mag.toReal epsMag
            val bitsPerTerm = if epsReal <= 0.0 then 1000.0
                              else Real.max (1.5, Real.~ (Math.ln (epsReal / 0.25) / ln2Lower))
          in
            Int.min (200, Int.max (4, Real.ceil (Real.fromInt (Int.+ (wp, 24)) / bitsPerTerm) + 3))
          end
      val len = Int.+ (kDeg, 1)
      val len1 = Int.+ (len, 1)
      val ab1_0 = ComplexBall.add wp (ComplexBall.sub wp (a, ComplexBall.fromInt m), ComplexBall.one)
      val twoMinusM = ComplexBall.fromInt (Int.- (2, m))
      val m1Jet = hyper1F1RegJet (wp, len1, a, 0, ComplexBall.fromInt m, 1, z, rDisk)
      val invG_ab1 = invGammaJet (wp, len1, ab1_0, ~1)
      val f1Jet = BallSeries.complexMul wp (len1, m1Jet, invG_ab1)

      val m2Jet = hyper1F1RegJet (wp, len1, ab1_0, ~1, twoMinusM, ~1, z, rDisk)
      val invGa = rgammaComplex wp a
      val lnZ = ComplexElem.ln wp z
      val zPow1mM = ComplexElem.pow wp (z, ComplexBall.fromInt (Int.- (1, m)))
      val zPowNegEps = BallSeries.complexExp wp (len1, BallSeries.complexFromList [ComplexBall.zero, ComplexBall.neg lnZ])
      val zPowJet = BallSeries.complexScale wp (ComplexBall.mul wp (zPow1mM, invGa), zPowNegEps)
      val f2Jet = BallSeries.complexMul wp (len1, zPowJet, m2Jet)

      fun shiftDivEps s =
        case BallSeries.complexToList s of
          [] => BallSeries.complexZero
        | _ :: rest => BallSeries.complexFromList rest

      val diffOverEps = shiftDivEps (BallSeries.complexSub wp (f1Jet, f2Jet))
      val piC = ComplexBall.fromRealBall (RealConst.pi wp)
      val piEps = BallSeries.complexFromList [ComplexBall.zero, piC]
      val (sinPiEps, _) = BallSeries.complexSinCos wp (len1, piEps)
      val sinPiEps_over_piEps =
        BallSeries.complexScale wp (ComplexBall.inv wp piC, shiftDivEps sinPiEps)
      val rawJet = BallSeries.complexDivide wp (len, diffOverEps, sinPiEps_over_piEps)
      val rawVal =
        if epsZero then BallSeries.complexCoeff (rawJet, 0)
        else
          let
            val approx = BallSeries.complexEval wp (rawJet, epsBall)
            val ratio = Mag.divide (epsMag, rDisk)
          in
            if Mag.compare (ratio, Mag.one) <> LESS then ComplexBall.indeterminate
            else
              let
                (* Certified Cauchy remainder on |u| = 0.25 using exact 1F1_reg disk bound *)
                fun hyper1F1RegDiskBound (aDisk : ComplexBall.t, bDisk : ComplexBall.t, zMag : Mag.t) : Mag.t =
                  let
                    val bReLo = BigFloat.toReal (BigFloat.ToNegInf, realLower64 (ComplexBall.re bDisk))
                    val aHi = complexMagUpper aDisk
                  in
                    if not (Real.isFinite bReLo) orelse Mag.compare (aHi, Mag.fromInt 10000) = GREATER then
                      Mag.posInf
                    else
                      let
                        val n0 = clampCeil (1.0 - bReLo, 0, 10001)
                      in
                        if Int.> (n0, 10000) then Mag.posInf
                        else
                          let
                            val aInt = clampCeil (Mag.toReal aHi, 1, 10000)
                            fun headSum (n, aPoch, zPow, nFact, acc) =
                              if Int.>= (n, n0) then (aPoch, zPow, nFact, acc)
                              else
                                let
                                  val invG = complexMagUpper (rgammaComplex 64 (ComplexBall.add 64 (bDisk, ComplexBall.fromInt n)))
                                  val term = Mag.divide (Mag.mul (aPoch, Mag.mul (zPow, invG)), Mag.fromIntInfLower nFact)
                                  val n1 = Int.+ (n, 1)
                                in
                                  headSum (n1, Mag.mul (aPoch, Mag.add (aHi, Mag.fromInt n)),
                                           Mag.mul (zPow, zMag), IntInf.* (nFact, IntInf.fromInt n1),
                                           Mag.add (acc, term))
                                end
                            val (aPoch0, zPow0, nFact0, headB) = headSum (0, Mag.one, Mag.one, z1, Mag.zero)
                            val invG0 = complexMagUpper (rgammaComplex 64 (ComplexBall.add 64 (bDisk, ComplexBall.fromInt n0)))
                            val pref0 = Mag.divide (Mag.mul (aPoch0, Mag.mul (zPow0, invG0)), Mag.fromIntInfLower nFact0)
                            val tailB = Mag.mul (pref0, Mag.mul (Mag.exp zMag,
                                          Mag.pow (Mag.add (Mag.one, zMag), Int.- (Int.+ (aInt, n0), 1))))
                          in
                            Mag.add (headB, tailB)
                          end
                      end
                  end
                val bDisk = ComplexBall.addError (ComplexBall.fromInt m, rDisk)
                val zMag = complexMagUpper z
                val ab1Disk = ComplexBall.addError (ab1_0, rDisk)
                val b1Disk = subComplexPreserving (64, ComplexBall.one, bDisk)
                val twoMinusBDisk = subComplexPreserving (64, twoCBall, bDisk)
                val z1mBDisk = ComplexElem.pow 64 (z, b1Disk)
                val f1Bound = Mag.mul (hyper1F1RegDiskBound (a, bDisk, zMag), complexMagUpper (rgammaComplex 64 ab1Disk))
                val f2Bound = Mag.mul (complexMagUpper z1mBDisk,
                                Mag.mul (complexMagUpper (rgammaComplex 64 a),
                                         hyper1F1RegDiskBound (ab1Disk, twoMinusBDisk, zMag)))
                (* |pi / sin(pi*u)| <= pi / sin(pi/4) < 1 / 0.22 on |u| = 0.25 *)
                val sinMin = magFromRealLower 0.22
                val uBound = Mag.divide (Mag.add (f1Bound, f2Bound), sinMin)
                val tail = Mag.divide (Mag.mul (uBound, Mag.pow (ratio, len)), Mag.subLower (Mag.one, ratio))
              in
                ComplexBall.addError (approx, tail)
              end
          end
    in
      if Int.rem (Int.abs m, 2) = 0 then rawVal else ComplexBall.neg rawVal
    end

  fun hyperU (prec : int) (a : ComplexBall.t, b : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite a) orelse not (ComplexBall.isFinite b) orelse not (ComplexBall.isFinite z) then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          case findPolyDegree [a] of
            SOME n => ComplexBall.add prec (hyperUPolynomial (wp, n, b, z), ComplexBall.zero)
          | NONE =>
              let
                val ab1 = ComplexBall.add wp (ComplexBall.sub wp (a, b), ComplexBall.one)
              in
                case findPolyDegree [ab1] of
                  SOME n =>
                    let
                      val oneMinusB = subComplexPreserving (wp, ComplexBall.one, b)
                      val twoMinusB = subComplexPreserving (wp, twoCBall, b)
                    in
                      if ComplexBall.containsZero z then
                        if ComplexBall.isZero z andalso
                           RealBall.gt (ComplexBall.re oneMinusB, RealBall.zero) = RealBall.SurelyTrue then
                          ComplexBall.zero
                        else ComplexBall.indeterminate
                      else
                        ComplexBall.mul prec (ComplexElem.pow wp (z, oneMinusB), hyperUPolynomial (wp, n, twoMinusB, z))
                    end
                | NONE =>
                    if ComplexBall.containsZero z then
                      if ComplexBall.isZero z andalso
                         RealBall.lt (ComplexBall.re b, RealBall.one) = RealBall.SurelyTrue then
                        let
                          val oneMinusB = subComplexPreserving (wp, ComplexBall.one, b)
                        in
                          if complexContainsNonPosInt oneMinusB then ComplexBall.indeterminate
                          else ComplexBall.mul prec (gammaComplex wp oneMinusB, rgammaComplex wp ab1)
                        end
                      else ComplexBall.indeterminate
                    else
                      case hyperUAsymp (wp, a, b, z) of
                        SOME res => ComplexBall.add prec (res, ComplexBall.zero)
                      | NONE =>
                          let
                            val zMag = Mag.toReal (complexMagUpper z)
                            val extra = clampCeil (2.5 * zMag / ln2Lower + 40.0, 0, Int.* (3, prec))
                            val wp2 = workPrec (prec, extra)
                            val mOpt =
                              case safeRoundIntOpt (RealBall.mid (ComplexBall.re b)) of
                                SOME mNear =>
                                  if IntInf.compare (IntInf.abs mNear, IntInf.fromInt 10000) <> GREATER then
                                    SOME (IntInf.toInt mNear)
                                  else NONE
                              | NONE => NONE
                            val distB =
                              case mOpt of
                                SOME m => complexMagUpper (subComplexPreserving (64, b, ComplexBall.fromInt m))
                              | NONE => Mag.one
                          in
                            if not (complexContainsAnyInt b) andalso
                               Mag.compare (distB, Mag.fromReal 0.25) = GREATER then
                              let
                                val ab1_2 = ComplexBall.add wp2 (ComplexBall.sub wp2 (a, b), ComplexBall.one)
                                val twoMinusB = subComplexPreserving (wp2, twoCBall, b)
                                val oneMinusB = subComplexPreserving (wp2, ComplexBall.one, b)
                                val s1 = ComplexBall.mul wp2 (ComplexBall.mul wp2 (rgammaComplex wp2 ab1_2, rgammaComplex wp2 b),
                                           pFqSeries (wp2, [a], [b], z))
                                val s2 = ComplexBall.mul wp2 (ComplexBall.mul wp2 (rgammaComplex wp2 a, rgammaComplex wp2 twoMinusB),
                                           ComplexBall.mul wp2 (ComplexElem.pow wp2 (z, oneMinusB),
                                             pFqSeries (wp2, [ab1_2], [twoMinusB], z)))
                                val pref = ComplexBall.divide wp2 (ComplexBall.fromRealBall (RealConst.pi wp2),
                                             ComplexElem.sinPi wp2 b)
                              in
                                ComplexBall.mul prec (pref, ComplexBall.sub wp2 (s1, s2))
                              end
                            else
                              case mOpt of
                                SOME m => ComplexBall.add prec (hyperUStraddleSeries (wp2, m, a, b, z), ComplexBall.zero)
                              | NONE => ComplexBall.indeterminate
                          end
              end
        end
    end

  (* 3. Hankel H1, H2, spherical J_{n+1/2}, Bessel zeros J_zero / Y_zero *)

  fun besselH1 (prec : int) (nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite nu) orelse not (ComplexBall.isFinite z) orelse
         ComplexBall.containsZero z then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val halfNu = ComplexBall.mul2Exp (nu, IntInf.~ z1)
        in
          if RealBall.isPositive y andalso BigFloat.gt (realLower64 y, BigFloat.fromRealExact 1.0) then
            let
              val minusIZ = ComplexBall.neg (ComplexBall.mulI z)
              val km = besselKComplex wp (nu, minusIZ)
              val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
            in
              ComplexBall.divI (ComplexBall.mul prec (twoOverPi,
                ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.neg halfNu), km)))
            end
          else if BigFloat.ge (realLower64 x, BigFloat.zero) then
            case besselKAsympDirect (wp, nu, ComplexBall.neg (ComplexBall.mulI z)) of
              SOME km =>
                let
                  val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
                in
                  ComplexBall.divI (ComplexBall.mul prec (twoOverPi,
                    ComplexBall.mul wp (ComplexElem.expPiI wp (ComplexBall.neg halfNu), km)))
                end
            | NONE =>
                let
                  val jv = besselJComplex wp (nu, z)
                  val yv = besselYComplex wp (nu, z)
                in
                  ComplexBall.add prec (jv, ComplexBall.mulI yv)
                end
          else
            let
              val jv = besselJComplex wp (nu, z)
              val yv = besselYComplex wp (nu, z)
            in
              ComplexBall.add prec (jv, ComplexBall.mulI yv)
            end
        end
    end

  fun besselH2 (prec : int) (nu : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite nu) orelse not (ComplexBall.isFinite z) orelse
         ComplexBall.containsZero z then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val halfNu = ComplexBall.mul2Exp (nu, IntInf.~ z1)
        in
          if RealBall.isNegative y andalso BigFloat.lt (realUpper64 y, BigFloat.fromRealExact ~1.0) then
            let
              val plusIZ = ComplexBall.mulI z
              val kp = besselKComplex wp (nu, plusIZ)
              val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
            in
              ComplexBall.neg (ComplexBall.divI (ComplexBall.mul prec (twoOverPi,
                ComplexBall.mul wp (ComplexElem.expPiI wp halfNu, kp))))
            end
          else if BigFloat.ge (realLower64 x, BigFloat.zero) then
            case besselKAsympDirect (wp, nu, ComplexBall.mulI z) of
              SOME kp =>
                let
                  val twoOverPi = ComplexBall.divide wp (twoCBall, ComplexBall.fromRealBall (RealConst.pi wp))
                in
                  ComplexBall.neg (ComplexBall.divI (ComplexBall.mul prec (twoOverPi,
                    ComplexBall.mul wp (ComplexElem.expPiI wp halfNu, kp))))
                end
            | NONE =>
                let
                  val jv = besselJComplex wp (nu, z)
                  val yv = besselYComplex wp (nu, z)
                in
                  ComplexBall.sub prec (jv, ComplexBall.mulI yv)
                end
          else
            let
              val jv = besselJComplex wp (nu, z)
              val yv = besselYComplex wp (nu, z)
            in
              ComplexBall.sub prec (jv, ComplexBall.mulI yv)
            end
        end
    end

  fun besselJH (prec : int) (n : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if n = 0 andalso ComplexBall.isZero z then ComplexBall.zero
      else if n = 0 andalso not (ComplexBall.containsZero z) then
        let
          val wp = workPrec (prec, 0)
          val pref = ComplexBall.sqrt wp (ComplexBall.divide wp (twoCBall,
                       ComplexBall.mul wp (ComplexBall.fromRealBall (RealConst.pi wp), z)))
        in
          ComplexBall.mul prec (pref, ComplexElem.sin wp z)
        end
      else if n = ~1 andalso not (ComplexBall.containsZero z) then
        let
          val wp = workPrec (prec, 0)
          val pref = ComplexBall.sqrt wp (ComplexBall.divide wp (twoCBall,
                       ComplexBall.mul wp (ComplexBall.fromRealBall (RealConst.pi wp), z)))
        in
          ComplexBall.mul prec (pref, ComplexElem.cos wp z)
        end
      else
        let
          val wp = workPrec (prec, 0)
          val nu = ComplexBall.add wp (ComplexBall.fromInt n, halfCBall)
        in
          besselJComplex prec (nu, z)
        end
    end

  fun temmeFi (y : real) : real =
    let
      val halfPiR = 0.5 * 3.14159265358979323846
    in
      if y <= 0.0 then 0.0
      else if y > 100000.0 then halfPiR
      else
        let
          val p =
            if y < 1.0 then
              let
                val q = Math.exp (Math.ln (3.0 * y) / 3.0)
                val qq = q * q
              in
                q * (1.0 + qq * (~210.0 * qq + (27.0 - 2.0 * qq)) / 1575.0)
              end
            else
              let
                val q = 1.0 / (y + halfPiR)
                val qq = q * q
              in
                halfPiR - q * (1.0 + qq * (2310.0 + qq * (3003.0 + qq * (4818.0 + qq * (8591.0 + qq * 16328.0)))) / 3465.0)
              end
          val yp = y + p
          val pp = yp * yp
          val r = (p - Math.atan yp) / pp
        in
          p - (1.0 + pp) * r * (1.0 + r / yp)
        end
    end

  fun besselZeroInitialGuess (isJ : bool, nuReal : real, k : int) : real =
    let
      val piR = 3.14159265358979323846
      val t = if isJ then 0.25 else 0.75
      val kn = Real.fromInt k
    in
      if nuReal >= 0.0 then
        if kn >= 3.0 * nuReal - 8.0 then
          let
            val mu = 4.0 * nuReal * nuReal
            val mu2 = mu * mu
            val p = 7.0 * mu - 31.0
            val p0 = mu - 1.0
            val b = (kn + 0.5 * nuReal - t) * piR
            val c = 1.0 / (64.0 * b * b)
            val mcmahon2 =
              let
                val eightB = 8.0 * b
              in
                b - p0 / eightB - 4.0 * p0 * p / (3.0 * eightB * eightB * eightB)
              end
          in
            if Real.abs p < 1e~6 then mcmahon2
            else
              let
                val p1 = 4.0 * (253.0 * mu2 - 3722.0 * mu + 17869.0) / (15.0 * p)
                val q1 = 1.6 * (83.0 * mu2 - 982.0 * mu + 3779.0) / p
                val denomPade = 1.0 - q1 * c
              in
                if Real.abs denomPade < 0.25 then mcmahon2
                else b - p0 * (1.0 - p1 * c) / (8.0 * b * denomPade)
              end
          end
        else
          let
            val x =
              if k = 1 then (if isJ then ~2.33811 else ~1.17371)
              else
                let
                  val pp1 = 5.0 / 48.0
                  val qq1 = ~5.0 / 36.0
                  val y = 0.375 * piR
                  val xv = 4.0 * y * (kn - t)
                  val v = 1.0 / (xv * xv)
                in
                  Real.~ (Math.exp ((2.0 / 3.0) * Math.ln xv)) * (1.0 + v * (pp1 + qq1 * v))
                end
            val bb = if nuReal >= 3.0 then Math.exp ((~2.0 / 3.0) * Math.ln nuReal) else 1.0
            val u = x * bb
            val v = temmeFi ((2.0 / 3.0) * Math.exp (1.5 * Math.ln (Real.~ u)))
            val w = 1.0 / Math.cos v
            val xx = 1.0 - w * w
            val c = Math.sqrt (u / xx)
          in
            w * (nuReal + c / (48.0 * nuReal * u) * (~5.0 / u - c * (~10.0 / xx + 6.0)))
          end
      else if isJ andalso k = 1 andalso nuReal < ~0.5 then
        2.0 * Math.sqrt (Real.max (1e~8, nuReal + 1.0))
      else if (not isJ) andalso k = 1 andalso nuReal < ~0.5 then
        2.2 + 1.9 * (nuReal + 1.0)
      else if (not isJ) andalso k = 1 andalso nuReal > ~0.5 then
        let
          val g1 = Real.max (1e~6, Math.cos (piR * nuReal))
          val est = 2.0 * Math.exp ((~0.5 / nuReal) * Math.ln g1)
        in
          if Real.isFinite est andalso est > 1e~6 andalso est < 0.89 then est else 0.5
        end
      else
        let
          val knEff = if (not isJ) andalso nuReal < ~0.5 then kn + 1.0 else kn
          val b = piR * (knEff + 0.5 * nuReal - t)
          val m = 4.0 * nuReal * nuReal
        in
          b - (m - 1.0) / (8.0 * b)
        end
    end

  fun besselZeroCore (prec : int, isJ : bool, nu : RealBall.t, k : int) : RealBall.t =
    let
      val () = checkPrec prec
      val evalB = if isJ then besselJReal else besselYReal
    in
      if Int.< (k, 1) orelse not (RealBall.isFinite nu) then RealBall.indeterminate
      else if RealBall.ge (nu, RealBall.negOne) <> RealBall.SurelyTrue then RealBall.indeterminate
      else if RealBall.eq (nu, RealBall.negOne) = RealBall.SurelyTrue then
        besselZeroCore (prec, isJ, RealBall.one, k)
      else if RealBall.contains (nu, RealBall.negOne) then
        RealBall.indeterminate
      else if (not isJ) andalso RealBall.eq (nu, RealBall.neg halfBall) = RealBall.SurelyTrue then
        RealBall.mul prec (RealBall.fromInt k, RealConst.pi (workPrec (prec, 0)))
      else if (not isJ) andalso RealBall.contains (nu, RealBall.neg halfBall) then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 16)
          val nuMid = RealBall.fromBigFloat (RealBall.mid nu)
          val nuR = RealBall.toReal nuMid
          val x0 = RealBall.fromRealExact (Real.max (1e~6, besselZeroInitialGuess (isJ, nuR, k)))
          fun polishAt (p, step, xCur) =
            if Int.>= (step, 6) then xCur
            else
              let
                val pW = Int.min (BigFloat.maxPrecBits, Int.+ (p, 24))
                val xB = RealBall.fromBigFloat xCur
                val nuB = RealBall.add pW (nuMid, RealBall.zero)
                val nu1B = RealBall.add pW (nuB, RealBall.one)
                val f = evalB pW (nuB, xB)
                val fNext = evalB pW (nu1B, xB)
              in
                if not (RealBall.isFinite f) orelse not (RealBall.isFinite fNext) then xCur
                else
                  let
                    val fp = RealBall.sub pW (RealBall.divide pW (RealBall.mul pW (nuB, f), xB), fNext)
                  in
                    if RealBall.containsZero fp then xCur
                    else
                      let
                        val u = RealBall.divide pW (f, fp)
                        val nu2x2 = RealBall.sub pW (RealBall.one, RealBall.sqr pW (RealBall.divide pW (nuB, xB)))
                        val f2OverF1 = RealBall.neg (RealBall.add pW (RealBall.inv pW xB, RealBall.mul pW (nu2x2, u)))
                        val denom = RealBall.sub pW (RealBall.one, RealBall.mul2Exp (RealBall.mul pW (u, f2OverF1), IntInf.~ z1))
                        val delta = if RealBall.containsZero denom then u else RealBall.divide pW (u, denom)
                        val xNext = BigFloat.sub (pW, BigFloat.ToNearestEven, xCur, RealBall.mid delta)
                        val xScale = Mag.max (Mag.one, BigFloat.magUpper xNext)
                        val tol = Mag.mul (xScale, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.max (16, Int.- (p, 12))))))
                      in
                        if BigFloat.le (xNext, BigFloat.zero) then xCur
                        else if Mag.compare (BigFloat.magUpper (RealBall.mid delta), tol) <> GREATER then xNext
                        else polishAt (p, Int.+ (step, 1), xNext)
                      end
                  end
              end
          fun climbPrec (p, xCur) =
            let
              val xPol = polishAt (p, 0, xCur)
            in
              if Int.>= (p, wp) then xPol
              else climbPrec (Int.min (wp, Int.* (3, p)), xPol)
            end
          val xEst = climbPrec (64, RealBall.mid x0)
          val nu1 = RealBall.add wp (nu, RealBall.one)
          fun certify (tries, xCenter, rCur) =
            if Int.> (tries, 14) orelse Mag.isInf rCur then RealBall.indeterminate
            else
              let
                val xBox = RealBall.fromMidRad (xCenter, rCur)
              in
                if not (RealBall.isPositive xBox) then
                  certify (Int.+ (tries, 1), xCenter, Mag.mul2Exp (rCur, IntInf.~ z2))
                else
                  let
                    val xMidB = RealBall.fromBigFloat xCenter
                    val fMid = evalB wp (nu, xMidB)
                    val fBox = evalB wp (nu, xBox)
                    val f1Box = evalB wp (nu1, xBox)
                    val fpBox = RealBall.sub wp (RealBall.divide wp (RealBall.mul wp (nu, fBox), xBox), f1Box)
                  in
                    if not (RealBall.isFinite fMid) orelse not (RealBall.isFinite fpBox) orelse
                       RealBall.containsZero fpBox then
                      certify (Int.+ (tries, 1), xCenter, Mag.mul2Exp (rCur, IntInf.~ z2))
                    else
                      let
                        val nx = RealBall.sub wp (xMidB, RealBall.divide wp (fMid, fpBox))
                      in
                        if RealBall.contains (xBox, nx) then RealBall.add prec (nx, RealBall.zero)
                        else if RealBall.overlaps (xBox, nx) then
                          certify (Int.+ (tries, 1), RealBall.mid nx,
                            Mag.max (Mag.mul2Exp (RealBall.rad nx, z1), Mag.mul2Exp (rCur, z2)))
                        else
                          certify (Int.+ (tries, 1), RealBall.mid nx, Mag.mul2Exp (rCur, z2))
                      end
                  end
              end
          val r0 = Mag.max (Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 8)))),
                            Mag.mul (Mag.fromInt 8, RealBall.rad nu))
        in
          certify (0, xEst, r0)
        end
    end

  fun besselJZero (prec : int) (nu : RealBall.t, k : int) : RealBall.t =
    besselZeroCore (prec, true, nu, k)

  fun besselYZero (prec : int) (nu : RealBall.t, k : int) : RealBall.t =
    besselZeroCore (prec, false, nu, k)

  (* 4. Lerch transcendent, Lerch zeta, multiple polylogarithms, and MZVs *)

  fun lerchDirectSeries (wp : int, z : ComplexBall.t, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val sReLo = realLowerFull (ComplexBall.re s)
      val sReHi = realUpperFull (ComplexBall.re s)
      val sImHi = realMagUpper (ComplexBall.im s)
      val aReLo = realAbsLower (ComplexBall.re a)
      val aMagHi = complexMagUpper a
    in
      if Mag.compare (zMag, Mag.one) <> LESS orelse not (BigFloat.isFinite sReLo) orelse
         not (BigFloat.isFinite sReHi) orelse not (RealBall.isPositive (ComplexBall.re a)) orelse
         Mag.isZero aReLo then
        ComplexBall.indeterminate
      else
        let
          val negS = ComplexBall.neg s
          val expIm = Mag.exp (Mag.mul (sImHi, Mag.fromReal halfPiUpper))
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
          fun loop (n, zPow, sum) =
            if Int.> (n, maxSeriesTerms) then ComplexBall.indeterminate
            else
              let
                val an = ComplexBall.add wp (a, ComplexBall.fromInt n)
                val term = ComplexBall.mul wp (zPow, ComplexElem.pow wp (an, negS))
                val nextSum = ComplexBall.add wp (sum, term)
                val n1 = Int.+ (n, 1)
                val zNext = ComplexBall.mul wp (zPow, z)
                val an1Lo = complexAbsLower (ComplexBall.add wp (a, ComplexBall.fromInt n1))
                val an1Hi = Mag.add (aMagHi, Mag.fromInt n1)
                val term1Bound =
                  if BigFloat.ge (sReLo, BigFloat.zero) then
                    let
                      val base =
                        case safeFloorOpt sReLo of
                          NONE =>
                            if Mag.compare (an1Lo, Mag.one) <> LESS then Mag.pow (Mag.inv an1Lo, 10000)
                            else Mag.posInf
                        | SOME eFloor =>
                            if IntInf.compare (eFloor, z0) = LESS then Mag.one
                            else if IntInf.compare (eFloor, IntInf.fromInt 10000) = GREATER then
                              if Mag.compare (an1Lo, Mag.one) <> LESS then Mag.pow (Mag.inv an1Lo, 10000)
                              else Mag.posInf
                            else Mag.pow (Mag.inv an1Lo, IntInf.toInt eFloor)
                    in
                      Mag.mul (expIm, Mag.mul (Mag.pow (zMag, n1), base))
                    end
                  else
                    case safeCeilOpt (BigFloat.neg sReLo) of
                      NONE => Mag.posInf
                    | SOME mPow =>
                        if IntInf.compare (mPow, IntInf.fromInt 10000) = GREATER then Mag.posInf
                        else
                          let
                            val eInt = Int.max (0, IntInf.toInt mPow)
                          in
                            Mag.mul (expIm, Mag.mul (Mag.pow (zMag, n1), Mag.pow (an1Hi, eInt)))
                          end
                val ratio =
                  if BigFloat.ge (sReLo, BigFloat.zero) then zMag
                  else
                    case safeCeilOpt (BigFloat.neg sReLo) of
                      NONE => Mag.posInf
                    | SOME mPow =>
                        if IntInf.compare (mPow, IntInf.fromInt 1000) = GREATER then Mag.posInf
                        else
                          let
                            val eInt = Int.max (0, IntInf.toInt mPow)
                            val stepR = Mag.add (Mag.one, Mag.inv (magFromIntLower n1))
                          in
                            Mag.mul (zMag, Mag.pow (stepR, eInt))
                          end
              in
                if Int.> (n, 2) andalso Mag.compare (ratio, Mag.one) = LESS then
                  let
                    val tail = Mag.divide (term1Bound, Mag.subLower (Mag.one, ratio))
                    val sMag = Mag.max (Mag.one, complexMagUpper nextSum)
                  in
                    if Mag.compare (tail, Mag.mul (sMag, target)) <> GREATER then
                      ComplexBall.addError (nextSum, tail)
                    else loop (n1, zNext, nextSum)
                  end
                else loop (n1, zNext, nextSum)
              end
        in
          loop (0, ComplexBall.one, ComplexBall.zero)
        end
    end

  (* Certified 32-point Gauss-Legendre quadrature on Bernstein ellipses + PARI Hankel contour for Lerch Phi *)

  fun legPolyDP (wp : int, n : int, x : RealBall.t) : RealBall.t * RealBall.t =
    let
      fun loop (j, p0, p1) =
        if Int.> (j, n) then
          let
            val oneMinusX2 = RealBall.sub wp (RealBall.one, RealBall.sqr wp x)
            val num = RealBall.mul wp (RealBall.fromInt n,
                        RealBall.sub wp (p0, RealBall.mul wp (x, p1)))
          in
            (p1, RealBall.divide wp (num, oneMinusX2))
          end
        else
          let
            val c1 = RealBall.fromInt (Int.- (Int.* (2, j), 1))
            val c0 = RealBall.fromInt (Int.- (j, 1))
            val p2 = RealBall.divide wp
                       (RealBall.sub wp (RealBall.mul wp (c1, RealBall.mul wp (x, p1)),
                                         RealBall.mul wp (c0, p0)),
                        RealBall.fromInt j)
          in
            loop (Int.+ (j, 1), p1, p2)
          end
    in
      loop (2, RealBall.one, x)
    end

  fun legPolyDPReal (n : int, x : real) : real * real =
    let
      fun loop (j, p0, p1) =
        if Int.> (j, n) then
          (p1, Real.fromInt n * (p0 - x * p1) / (1.0 - x * x))
        else
          let
            val jf = Real.fromInt j
            val p2 = ((2.0 * jf - 1.0) * x * p1 - (jf - 1.0) * p0) / jf
          in
            loop (Int.+ (j, 1), p1, p2)
          end
    in
      loop (2, 1.0, x)
    end

  fun legPolyDPBigFloat (wp : int, n : int, x : BigFloat.t) : BigFloat.t * BigFloat.t =
    let
      val m = BigFloat.ToNearestEven
      fun loop (j, p0, p1) =
        if Int.> (j, n) then
          let
            val oneMinusX2 = BigFloat.sub (wp, m, BigFloat.one, BigFloat.sqr (wp, m, x))
            val num = BigFloat.mul (wp, m, BigFloat.fromInt n,
                        BigFloat.sub (wp, m, p0, BigFloat.mul (wp, m, x, p1)))
          in
            (p1, BigFloat.divide (wp, m, num, oneMinusX2))
          end
        else
          let
            val c1 = BigFloat.fromInt (Int.- (Int.* (2, j), 1))
            val c0 = BigFloat.fromInt (Int.- (j, 1))
            val p2 = BigFloat.divide (wp, m,
                       BigFloat.sub (wp, m,
                         BigFloat.mul (wp, m, c1, BigFloat.mul (wp, m, x, p1)),
                         BigFloat.mul (wp, m, c0, p0)),
                       BigFloat.fromInt j)
          in
            loop (Int.+ (j, 1), p1, p2)
          end
    in
      loop (2, BigFloat.one, x)
    end

  val glNodesCache : ((int * int) * (RealBall.t * RealBall.t) vector) list ref = ref []

  fun glNodesWeights (wp : int, n : int) : (RealBall.t * RealBall.t) vector =
    let
      val wpCache = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.* (Int.quot (Int.+ (wp, 31), 32), 32)))
      fun findCached [] = NONE
        | findCached (((wC, nC), v) :: rest) =
            if wC = wpCache andalso nC = n then SOME v else findCached rest
    in
      case findCached (!glNodesCache) of
        SOME cached => cached
      | NONE =>
          let
            val halfN = Int.quot (n, 2)
            val wpN = Int.min (BigFloat.maxPrecBits, Int.+ (wpCache, Int.+ (Int.* (3, n), 64)))
            val nf = Real.fromInt n
            val piD = 3.14159265358979323846
            val boxRad = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wpCache, Int.quot (Int.* (3, n), 2)))))
            val pairs = Array.array (n, (RealBall.zero, RealBall.zero))
            fun rootK k =
              let
                val th = piD * (Real.fromInt k - 0.25) / (nf + 0.5)
                val sTh = Math.sin th
                val x0 = (1.0 - (nf - 1.0) / (8.0 * nf * nf * nf)
                              - (39.0 - 28.0 / (sTh * sTh)) / (384.0 * nf * nf * nf * nf)) * Math.cos th
                fun refD (i, x) =
                  if Int.>= (i, 3) then x
                  else
                    let
                      val (p, dp) = legPolyDPReal (n, x)
                    in
                      refD (Int.+ (i, 1), x - p / dp)
                    end
                val xStartMid = BigFloat.fromRealExact (refD (0, x0))
                fun bfStep (wpStep, xMid) =
                  let
                    val (p, dp) = legPolyDPBigFloat (wpStep, n, xMid)
                    val nxt = BigFloat.sub (wpStep, BigFloat.ToNearestEven, xMid,
                                BigFloat.divide (wpStep, BigFloat.ToNearestEven, p, dp))
                  in
                    if BigFloat.isFinite nxt then nxt else xMid
                  end
                fun refStage (curWp, xMid) =
                  if Int.>= (curWp, wpN) then bfStep (wpN, xMid)
                  else
                    let
                      val nextX = bfStep (curWp, xMid)
                      val nextWp =
                        if Int.>= (Int.* (2, curWp), Int.- (wpN, 24)) then wpN
                        else Int.* (2, curWp)
                    in
                      refStage (nextWp, nextX)
                    end
                val xFinalMid = refStage (Int.min (wpN, 104), xStartMid)
                fun certify (tries, xMid, rCur) =
                  let
                    val xCenter = RealBall.fromMidRad (xMid, Mag.zero)
                    val xBox = RealBall.fromMidRad (xMid, rCur)
                    val (pCent, _) = legPolyDP (wpN, n, xCenter)
                    val (_, dpBox) = legPolyDP (wpN, n, xBox)
                    val xNew = RealBall.sub wpN (xCenter, RealBall.divide wpN (pCent, dpBox))
                  in
                    if RealBall.isFinite xNew andalso RealBall.contains (xBox, xNew) then
                      RealBall.add wpN (xNew, RealBall.zero)
                    else if Int.>= (tries, 4) then
                      RealBall.indeterminate
                    else if RealBall.isFinite xNew then
                      certify (Int.+ (tries, 1), RealBall.mid xNew,
                        Mag.max (Mag.mul2Exp (rCur, IntInf.fromInt 16), Mag.mul2Exp (RealBall.rad xNew, z2)))
                    else
                      certify (Int.+ (tries, 1), bfStep (wpN, xMid), Mag.mul2Exp (rCur, IntInf.fromInt 16))
                  end
                val xRoot = certify (0, xFinalMid, boxRad)
                val (_, dpRoot) = legPolyDP (wpN, n, xRoot)
                val wRoot = RealBall.divide wpCache (twoBall,
                              RealBall.mul wpN (RealBall.sub wpN (RealBall.one, RealBall.sqr wpN xRoot),
                                                RealBall.sqr wpN dpRoot))
                val xOut = RealBall.add wpCache (xRoot, RealBall.zero)
              in
                Array.update (pairs, Int.- (k, 1), (RealBall.neg xOut, wRoot));
                Array.update (pairs, Int.- (n, k), (xOut, wRoot))
              end
            fun fill k =
              if Int.> (k, halfN) then ()
              else (rootK k; fill (Int.+ (k, 1)))
            val () = fill 1
            val () =
              if Int.* (2, halfN) < n then
                let
                  val (_, dp0) = legPolyDP (wpN, n, RealBall.zero)
                  val w0 = RealBall.divide wpCache (twoBall, RealBall.sqr wpN dp0)
                in
                  Array.update (pairs, halfN, (RealBall.zero, w0))
                end
              else ()
            val res = Vector.tabulate (n, fn i => Array.sub (pairs, i))
            fun takeMax (0, _) = []
              | takeMax (_, []) = []
              | takeMax (k, x :: xs) = x :: takeMax (Int.- (k, 1), xs)
            val () = glNodesCache := ((wpCache, n), res) :: takeMax (15, !glNodesCache)
          in
            res
          end
    end

  (* Certified analytical box upper bound for |t^(s-1) * exp((1-a)*t) / (exp(t) - z)|
     and |exp(-+ i*pi*(s-1)) * ...| avoiding complex exp wraparound cancellation.
     mode = 0: power t^(s-1) (cut (-inf, 0]);
     mode = 1: power (-t)^(s-1) (cut [0, +inf));
     mode = 2: divided by w = exp(i*pi*(s-1)) on mode 0;
     mode = 3: multiplied by w = exp(i*pi*(s-1)) on mode 0. *)
  fun lerchIntegrandBoxBound (mode : int, zW : ComplexBall.t, sW : ComplexBall.t, aW : ComplexBall.t,
                              tBox : ComplexBall.t) : Mag.t option =
    let
      val xRe = ComplexBall.re tBox
      val yIm = ComplexBall.im tBox
      val xLoBF = realLower64 xRe
      val xHiBF = realUpper64 xRe
      val yLoBF = realLower64 yIm
      val yHiBF = realUpper64 yIm
      val xLo = BigFloat.toReal (BigFloat.ToNegInf, xLoBF)
      val xHi = BigFloat.toReal (BigFloat.ToPosInf, xHiBF)
      val yLo = BigFloat.toReal (BigFloat.ToNegInf, yLoBF)
      val yHi = BigFloat.toReal (BigFloat.ToPosInf, yHiBF)
      val yAbsHi = Real.max (Real.abs yLo, Real.abs yHi)
      val cutClear =
        if mode = 4 then true
        else if mode = 1 then
          not (yLo <= 0.0 andalso yHi >= 0.0 andalso xHi >= 0.0)
        else
          not (yLo <= 0.0 andalso yHi >= 0.0 andalso xLo <= 0.0)
      val tAbsLo = complexAbsLower tBox
      val tAbsHi = complexMagUpper tBox
    in
      if not cutClear orelse (mode <> 4 andalso Mag.isZero tAbsLo) orelse not (Mag.isFinite tAbsHi) then NONE
      else
        let
          val zMagHi = complexMagUpper zW
          val zMagLo = complexAbsLower zW
          val zReHiBF = realUpper64 (ComplexBall.re zW)
          val trueELo =
            if not (Real.isFinite xLo) then Mag.zero
            else if xLo >= 0.0 then Mag.invLower (Mag.expNeg (magFromRealLower xLo))
            else Mag.invLower (Mag.exp (Mag.fromReal (Real.~ xLo)))
          val expXHi =
            if not (Real.isFinite xHi) then Mag.posInf
            else if xHi >= 0.0 then Mag.exp (Mag.fromReal xHi)
            else Mag.expNeg (magFromRealLower (Real.~ xHi))
          val rotDenLo =
            if (yHi - yLo) <= 2.2 then
              let
                val rot = ComplexBall.mul 64 (zW, ComplexElem.exp 64 (ComplexBall.rect (RealBall.zero, RealBall.neg yIm)))
              in
                if not (ComplexBall.isFinite rot) then Mag.zero
                else if BigFloat.le (realUpper64 (ComplexBall.re rot), BigFloat.zero) then zMagLo
                else realAbsLower (ComplexBall.im rot)
              end
            else Mag.zero
          val denLo =
            if Mag.compare (trueELo, zMagHi) = GREATER then
              Mag.subLower (trueELo, zMagHi)
            else if Mag.compare (zMagLo, expXHi) = GREATER then
              Mag.subLower (zMagLo, expXHi)
            else if BigFloat.lt (zReHiBF, BigFloat.zero) andalso yAbsHi <= 1.5 then
              realAbsLower (ComplexBall.re zW)
            else if not (Mag.isZero rotDenLo) then
              rotDenLo
            else if (xHi - xLo) <= 1.3 andalso (yHi - yLo) <= 1.3 then
              complexAbsLower (ComplexBall.sub 64 (ComplexElem.exp 64 tBox, zW))
            else Mag.zero
        in
          if Mag.isZero denLo then NONE
          else
            let
              (* Power |t^(s-1)| or |(-t)^(s-1)| *)
              val sReLo = BigFloat.toReal (BigFloat.ToNegInf, realLower64 (ComplexBall.re sW)) - 1.0
              val sReHi = BigFloat.toReal (BigFloat.ToPosInf, realUpper64 (ComplexBall.re sW)) - 1.0
            in
              if not (Real.isFinite sReLo) orelse not (Real.isFinite sReHi) orelse
                 sReHi > 10000.0 orelse sReLo < ~10000.0 then NONE
              else
                let
                  val sImHi = realMagUpper (ComplexBall.im sW)
                  val powPos = if sReHi > 0.0 then Mag.pow (Mag.max (Mag.one, tAbsHi), Real.ceil sReHi) else Mag.one
                  val powNeg = if sReLo < 0.0 then Mag.pow (Mag.max (Mag.one, Mag.inv tAbsLo), Real.ceil (~sReLo)) else Mag.one
                  val argMax =
                    if (mode <> 1 andalso xLo > 0.0) orelse (mode = 1 andalso xHi < 0.0) then halfPiUpper
                    else piUpper
                  val wFactor =
                    if mode = 2 orelse mode = 3 then Mag.exp (Mag.mul (sImHi, Mag.fromReal piUpper))
                    else Mag.one
                  val tPowBound = Mag.mul (wFactor, Mag.mul (Mag.mul (powPos, powNeg),
                                    Mag.exp (Mag.mul (sImHi, Mag.fromReal argMax))))
                  (* |exp((1 - a) * t)| *)
                  val omaRe = ComplexBall.re (ComplexBall.sub 64 (ComplexBall.one, aW))
                  val omaIm = ComplexBall.im (ComplexBall.sub 64 (ComplexBall.one, aW))
                  val omaReLo = BigFloat.toReal (BigFloat.ToNegInf, realLower64 omaRe)
                  val omaReHi = BigFloat.toReal (BigFloat.ToPosInf, realUpper64 omaRe)
                  val reProdMax = Real.max (Real.max (omaReLo * xLo, omaReLo * xHi),
                                            Real.max (omaReHi * xLo, omaReHi * xHi))
                  val expReBound =
                    if not (Real.isFinite reProdMax) then Mag.posInf
                    else if reProdMax <= 0.0 then Mag.expNeg (magFromRealLower (Real.~ reProdMax))
                    else Mag.exp (Mag.fromReal reProdMax)
                  val expImBound = Mag.exp (Mag.mul (realMagUpper omaIm, Mag.fromReal yAbsHi))
                  val numBound = Mag.mul (tPowBound, Mag.mul (expReBound, expImBound))
                in
                  SOME (Mag.divide (numBound, denLo))
                end
            end
        end
    end

  val glEllipseShapes : (real * real * Mag.t * int) list = [
    (8.03125, 7.96875, Mag.from2Exp (IntInf.fromInt ~4), 2),
    (4.0625, 3.9375, Mag.from2Exp (IntInf.fromInt ~3), 2),
    (3.0833334, 2.9166667, Mag.fromReal 0.1666667, 2),
    (2.125, 1.875, Mag.from2Exp (IntInf.fromInt ~2), 2),
    (1.25, 0.75, Mag.from2Exp (IntInf.fromInt ~1), 2),
    (1.0833334, 0.4166667, Mag.fromReal 0.6666667, 3),
    (1.025, 0.225, Mag.fromReal 0.8000001, 5)
  ]

  val glUnitRealBox : ComplexBall.t =
    ComplexBall.rect (RealBall.fromMidRad (BigFloat.zero, Mag.one), RealBall.zero)

  fun glBuildTiers (glN : int) : (int * (Mag.t * int) list) list =
    let
      val ns =
        if Int.<= (glN, 16) then [glN]
        else if Int.<= (glN, 32) then [16, glN]
        else if Int.<= (glN, 52) then [16, 32, glN]
        else [16, 32, 48, glN]
      fun mkTier nTier =
        let
          val twoN = Int.* (2, nTier)
        in
          (nTier, List.map (fn (_, _, invRho, cScale) => (Mag.pow (invRho, twoN), cScale)) glEllipseShapes)
        end
    in
      List.map mkTier ns
    end

  fun glIntegrateSeg (wp : int, tiers : (int * (Mag.t * int) list) list,
                      mode : int, zW : ComplexBall.t, sW : ComplexBall.t, aW : ComplexBall.t,
                      f : int -> ComplexBall.t -> ComplexBall.t,
                      a : ComplexBall.t, b : ComplexBall.t, segTol : Mag.t, depth : int) : ComplexBall.t =
    let
      val c = ComplexBall.mul2Exp (ComplexBall.add wp (a, b), IntInf.~ z1)
      val h = ComplexBall.mul2Exp (ComplexBall.sub wp (b, a), IntInf.~ z1)
      val hMag = complexMagUpper h
      val mBounds =
        List.map (fn (aE, bE, _, _) =>
          let
            val uBox = ComplexBall.rect
                         (RealBall.fromMidRad (BigFloat.zero, Mag.fromReal aE),
                          RealBall.fromMidRad (BigFloat.zero, Mag.fromReal bE))
            val tBox = ComplexBall.add 64 (c, ComplexBall.mul 64 (h, uBox))
          in
            lerchIntegrandBoxBound (mode, zW, sW, aW, tBox)
          end) glEllipseShapes
      fun pairFind (mbOpt :: mbs, (rhoInv, cScale) :: rps) =
            (case mbOpt of
               NONE => pairFind (mbs, rps)
             | SOME mBound =>
                 let
                   val err = Mag.mul (hMag, Mag.mul (Mag.fromInt (Int.* (8, cScale)), Mag.mul (mBound, rhoInv)))
                 in
                   if Mag.compare (err, segTol) <> GREATER then SOME (err, mBound)
                   else pairFind (mbs, rps)
                 end)
        | pairFind _ = NONE
      fun tryTiers [] = NONE
        | tryTiers ((nTier, rhoPairs) :: rest) =
            (case pairFind (mBounds, rhoPairs) of
               SOME (err, mBound) => SOME (nTier, err, mBound)
             | NONE => tryTiers rest)
    in
      case tryTiers tiers of
        SOME (nTier, err, mBoundEll) =>
          let
            val nodes = glNodesWeights (wp, nTier)
            val nLen = Vector.length nodes
            val segBox = ComplexBall.add 64 (c, ComplexBall.mul 64 (h, glUnitRealBox))
            val mUse =
              case lerchIntegrandBoxBound (mode, zW, sW, aW, segBox) of
                SOME mSeg => mSeg
              | NONE => mBoundEll
            val segMag = Mag.mul (Mag.mul2Exp (hMag, z1), mUse)
            val pFloor = Int.min (wp, 64)
            val pSeg =
              if not (Mag.isFinite segMag) orelse Mag.isZero segTol then wp
              else
                case Mag.toManExp (Mag.divide (segMag, segTol)) of
                  NONE => if Mag.isZero segMag then pFloor else wp
                | SOME {exp, ...} =>
                    if IntInf.compare (exp, IntInf.fromInt 32) <> GREATER then pFloor
                    else if IntInf.compare (exp, IntInf.fromInt wp) <> LESS then wp
                    else Int.min (wp, Int.max (pFloor, Int.+ (IntInf.toInt exp, 32)))
            fun sumNodes (i, acc) =
              if Int.>= (i, nLen) then acc
              else
                let
                  val (xi, wi) = Vector.sub (nodes, i)
                  val ti = ComplexBall.add pSeg (c, ComplexBall.scale pSeg (xi, h))
                  val fi = f pSeg ti
                in
                  sumNodes (Int.+ (i, 1), ComplexBall.add pSeg (acc, ComplexBall.scale pSeg (wi, fi)))
                end
            val quad = ComplexBall.mul pSeg (h, sumNodes (0, ComplexBall.zero))
          in
            ComplexBall.addError (quad, err)
          end
      | NONE =>
          if Int.>= (depth, 12) then ComplexBall.indeterminate
          else
            let
              val halfTol = Mag.mul2Exp (segTol, IntInf.~ z1)
              val leftVal = glIntegrateSeg (wp, tiers, mode, zW, sW, aW, f, a, c, halfTol, Int.+ (depth, 1))
              val rightVal = glIntegrateSeg (wp, tiers, mode, zW, sW, aW, f, c, b, halfTol, Int.+ (depth, 1))
            in
              ComplexBall.add wp (leftVal, rightVal)
            end
    end

  fun lerchTailBoundT (sReHi : BigFloat.t, aReLo : Mag.t, zMag : Mag.t, rightD : real,
                       prefMag : Mag.t, target : Mag.t) : real * Mag.t =
    let
      val pReal = Real.max (0.0, BigFloat.toReal (BigFloat.ToPosInf, sReHi) - 1.0)
      val aReal = Real.max (1.0, Mag.toReal aReLo)
      val zLog = let val zm = Mag.toReal zMag in if zm > 0.5 then Math.ln (2.0 * zm + 2.0) else 0.0 end
      val tMin = Real.max (rightD + 1.0, Real.max (4.0, Real.max (zLog, 2.5 * pReal / aReal)))
    in
      if not (Real.isFinite pReal) orelse pReal > 10000.0 orelse not (Real.isFinite tMin) then
        (Real.max (4.0, rightD + 1.0), Mag.posInf)
      else
        let
          val pCeil = if pReal <= 0.0 then 0 else Real.ceil pReal
          val targetLog = Real.fromInt (negCeilLog2Mag target) * ln2Upper
          val prefR = Mag.toReal prefMag
          val prefLog = if Real.isFinite prefR andalso prefR > 1.0 then Math.ln prefR else 0.0
          val needLn = targetLog + prefLog + Math.ln (4.0 / aReal + 1.0) + 2.0
          val tInit =
            if Real.isFinite needLn andalso needLn > 0.0 then
              let
                val tEst = (needLn + Real.fromInt pCeil * Math.ln (Real.max (2.0, needLn / aReal))) / aReal
              in
                if Real.isFinite tEst then Real.max (tMin, tEst) else tMin
              end
            else tMin
          fun rawBoundAt tCur =
            let
              val pPow = if pCeil = 0 then Mag.one else Mag.pow (Mag.fromReal tCur, pCeil)
              val expTerm = Mag.expNeg (Mag.mulLower (aReLo, magFromRealLower tCur))
            in
              Mag.mul (Mag.divide (Mag.fromInt 4, aReLo), Mag.mul (pPow, expTerm))
            end
          fun findT (tCur, tries) =
            let
              val rawTail = rawBoundAt tCur
            in
              if Mag.compare (Mag.mul (prefMag, rawTail), target) <> GREATER orelse Int.> (tries, 30) then
                (tCur, rawTail)
              else
                findT (tCur + Real.max (4.0, 0.2 * tCur), Int.+ (tries, 1))
            end
        in
          findT (tInit, 0)
        end
    end

  fun integrateRayReal (wp : int, tiers : (int * (Mag.t * int) list) list,
                        zW : ComplexBall.t, sW : ComplexBall.t, aW : ComplexBall.t,
                        f : int -> ComplexBall.t -> ComplexBall.t,
                        tStart : real, tEnd : real, aReal : real, segTol : Mag.t) : ComplexBall.t =
    let
      val maxStep = Real.max (3.0, Real.min (12.0, 18.0 / Real.max (1.0, aReal)))
      fun loop (steps, cur, acc) =
        if not (Real.isFinite cur) orelse not (Real.isFinite tEnd) orelse cur >= tEnd then acc
        else if Int.> (steps, 2000) then ComplexBall.indeterminate
        else
          let
            val step = Real.min (tEnd - cur, Real.min (maxStep, Real.max (0.5, 0.5 * cur)))
            val nxt = cur + step
          in
            if not (nxt > cur) then ComplexBall.indeterminate
            else
              let
                val aB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact cur, Mag.zero))
                val bB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact nxt, Mag.zero))
                val seg = glIntegrateSeg (wp, tiers, 0, zW, sW, aW, f, aB, bB, segTol, 0)
              in
                loop (Int.+ (steps, 1), nxt, ComplexBall.add wp (acc, seg))
              end
          end
    in
      loop (0, tStart, ComplexBall.zero)
    end

  fun lerchNegIntPoly (wp : int, z : ComplexBall.t, k : int, a : ComplexBall.t) : ComplexBall.t =
    let
      val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, z)
      val w = ComplexBall.divide wp (z, ComplexBall.neg oneMinusZ)
      val kInf = IntInf.fromInt k
      val diffs = Array.array (Int.+ (k, 1), ComplexBall.zero)
      fun step q =
        let
          val aq = ComplexBall.add wp (a, ComplexBall.fromInt q)
          val fq = ComplexBall.powInt wp (aq, kInf)
          val () = Array.update (diffs, q, fq)
          fun upd j =
            if Int.< (j, 0) then ()
            else
              (Array.update (diffs, j, ComplexBall.sub wp (Array.sub (diffs, j), Array.sub (diffs, Int.+ (j, 1))));
               upd (Int.- (j, 1)))
        in
          upd (Int.- (q, 1));
          Array.sub (diffs, 0)
        end
      fun loop (q, wPow, sum) =
        if Int.> (q, k) then ComplexBall.divide wp (sum, oneMinusZ)
        else loop (Int.+ (q, 1), ComplexBall.mul wp (wPow, w),
                   ComplexBall.add wp (sum, ComplexBall.mul wp (wPow, step q)))
    in
      loop (0, ComplexBall.one, ComplexBall.zero)
    end

  fun lerchContour (prec : int, z : ComplexBall.t, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    let
      val sImHi = Mag.toReal (realMagUpper (ComplexBall.im s))
      val imExtra = clampCeil (3.141592654 * sImHi / ln2Lower, 0, Int.* (3, prec))
      val wp = workPrec (prec, Int.+ (16, imExtra))
      val glN = Int.* (2, Int.max (16, Int.min (48, Int.quot (Int.+ (prec, 79), 8))))
      val glTiers = glBuildTiers glN
      val zW = ComplexBall.add wp (z, ComplexBall.zero)
      val sW = ComplexBall.add wp (s, ComplexBall.zero)
      val aW = ComplexBall.add wp (a, ComplexBall.zero)
      val oneMinusA = ComplexBall.sub wp (ComplexBall.one, aW)
      val sMinusOne = ComplexBall.sub wp (sW, ComplexBall.one)
      val pi2I = ComplexBall.rect (RealBall.zero, RealBall.mul2Exp (RealConst.pi wp, z1))
      (* Safe log(z) avoiding negative real axis branch cut *)
      val lLog =
        if BigFloat.lt (realUpper64 (ComplexBall.re zW), BigFloat.zero) then
          ComplexBall.add wp (ComplexElem.ln wp (ComplexBall.neg zW),
            ComplexBall.rect (RealBall.zero, RealConst.pi wp))
        else
          ComplexElem.ln wp zW
      val reLD = BigFloat.toReal (BigFloat.ToPosInf, realLower64 (ComplexBall.re lLog))
      val imL = BigFloat.toReal (BigFloat.ToPosInf, realUpper64 (ComplexBall.im lLog))
      val twoPiD = 6.283185307179586
      val imMod = Real.abs imL
      val imDist = Real.min (imMod, Real.abs (twoPiD - imMod))
      val sReHi = realUpperFull (ComplexBall.re sW)
      val aReLo = realAbsLower (ComplexBall.re aW)
      val zMag = complexMagUpper zW
      val mIntOpt = complexExactRealInt sW
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 24))))
    in
      if not (ComplexBall.isFinite lLog) orelse not (BigFloat.isFinite sReHi) orelse Mag.isZero aReLo then
        ComplexBall.indeterminate
      else
        case mIntOpt of
          SOME mInf =>
            if IntInf.<= (mInf, z0) andalso IntInf.>= (mInf, IntInf.fromInt ~500) then
              ComplexBall.add prec (lerchNegIntPoly (wp, zW, IntInf.toInt (IntInf.~ mInf), aW), ComplexBall.zero)
            else if IntInf.>= (mInf, z1) then
              let
                val m = IntInf.toInt mInf
                val factM1 = ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf (Int.- (m, 1))))
                val prefMag = Mag.inv (Mag.fromIntInfLower (factIntInf (Int.- (m, 1))))
                fun fPos pEval t =
                  if RealBall.isZero (ComplexBall.im t) then
                    let
                      val tR = ComplexBall.re t
                      val expT = ComplexBall.fromRealBall (RealElem.exp pEval tR)
                      val den = ComplexBall.sub pEval (expT, zW)
                      val tPow = ComplexBall.fromRealBall (RealBall.powInt pEval (tR, IntInf.fromInt (Int.- (m, 1))))
                      val expA =
                        if RealBall.isZero (ComplexBall.im oneMinusA) then
                          ComplexBall.fromRealBall (RealElem.exp pEval (RealBall.mul pEval (ComplexBall.re oneMinusA, tR)))
                        else
                          ComplexElem.exp pEval (ComplexBall.scale pEval (tR, oneMinusA))
                    in
                      ComplexBall.divide pEval (ComplexBall.mul pEval (tPow, expA), den)
                    end
                  else
                    let
                      val expT = ComplexElem.exp pEval t
                      val den = ComplexBall.sub pEval (expT, zW)
                      val num = ComplexBall.mul pEval (ComplexBall.powInt pEval (t, IntInf.fromInt (Int.- (m, 1))),
                                  ComplexElem.exp pEval (ComplexBall.mul pEval (oneMinusA, t)))
                    in
                      ComplexBall.divide pEval (num, den)
                    end
                val (tEnd, tailRawErr) = lerchTailBoundT (sReHi, aReLo, zMag, Real.max (1.0, reLD + 1.0), prefMag, target)
                val segTol = Mag.mul2Exp (target, IntInf.fromInt ~6)
                val aRealD = Mag.toReal aReLo
                val totalInt =
                  if imDist > 0.4 orelse reLD < ~0.4 orelse Mag.compare (zMag, Mag.fromReal 0.999999) = LESS then
                    let
                      val maxStep = Real.max (3.0, Real.min (12.0, 18.0 / Real.max (1.0, aRealD)))
                      val minRayStep = if Real.abs reLD < 0.05 andalso imDist < 0.05 then 0.002 else 0.5
                      fun rayLoop (steps, cur, acc) =
                        if not (Real.isFinite cur) orelse not (Real.isFinite tEnd) orelse cur >= tEnd then acc
                        else if Int.> (steps, 2000) then ComplexBall.indeterminate
                        else
                          let
                            val step = Real.min (tEnd - cur, Real.min (maxStep, Real.max (minRayStep, 0.5 * cur)))
                            val nxt = cur + step
                          in
                            if not (nxt > cur) then ComplexBall.indeterminate
                            else
                              let
                                val aB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact cur, Mag.zero))
                                val bB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact nxt, Mag.zero))
                                val seg = glIntegrateSeg (wp, glTiers, 4, zW, sW, aW, fPos, aB, bB, segTol, 0)
                              in
                                rayLoop (Int.+ (steps, 1), nxt, ComplexBall.add wp (acc, seg))
                              end
                          end
                    in
                      rayLoop (0, 0.0, ComplexBall.zero)
                    end
                  else
                    let
                      val detourY = if imL > 0.0 then ~0.6 else 0.6
                      val rTurn = Real.max (1.0, reLD + 1.0)
                      val p0 = ComplexBall.zero
                      val p1 = ComplexBall.rect (RealBall.zero, RealBall.fromMidRad (BigFloat.fromRealExact detourY, Mag.zero))
                      val p2 = ComplexBall.rect (RealBall.fromMidRad (BigFloat.fromRealExact rTurn, Mag.zero),
                                 RealBall.fromMidRad (BigFloat.fromRealExact detourY, Mag.zero))
                      val p3 = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact rTurn, Mag.zero))
                      val s1 = glIntegrateSeg (wp, glTiers, 4, zW, sW, aW, fPos, p0, p1, segTol, 0)
                      val s2 = glIntegrateSeg (wp, glTiers, 4, zW, sW, aW, fPos, p1, p2, segTol, 0)
                      val s3 = glIntegrateSeg (wp, glTiers, 4, zW, sW, aW, fPos, p2, p3, segTol, 0)
                      val maxStep = Real.max (3.0, Real.min (12.0, 18.0 / Real.max (1.0, aRealD)))
                      fun rayLoop (steps, cur, acc) =
                        if not (Real.isFinite cur) orelse not (Real.isFinite tEnd) orelse cur >= tEnd then acc
                        else if Int.> (steps, 2000) then ComplexBall.indeterminate
                        else
                          let
                            val step = Real.min (tEnd - cur, Real.min (maxStep, Real.max (0.5, 0.5 * cur)))
                            val nxt = cur + step
                          in
                            if not (nxt > cur) then ComplexBall.indeterminate
                            else
                              let
                                val aB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact cur, Mag.zero))
                                val bB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact nxt, Mag.zero))
                                val seg = glIntegrateSeg (wp, glTiers, 4, zW, sW, aW, fPos, aB, bB, segTol, 0)
                              in
                                rayLoop (Int.+ (steps, 1), nxt, ComplexBall.add wp (acc, seg))
                              end
                          end
                      val sRay = rayLoop (0, rTurn, ComplexBall.zero)
                    in
                      ComplexBall.add wp (ComplexBall.add wp (s1, s2), ComplexBall.add wp (s3, sRay))
                    end
              in
                ComplexBall.divide prec (ComplexBall.addError (totalInt, tailRawErr), factM1)
              end
            else ComplexBall.indeterminate
        | NONE =>
            let
              val straddlesPosInt = complexContainsPosInt sW
              val sReLo = realLower64 (ComplexBall.re sW)
              fun evalHankel () =
                let
                  val oneMinusS = subComplexPreserving (wp, ComplexBall.one, sW)
                  val gam1ms = gammaComplex wp oneMinusS
                  val gam1msMag = complexMagUpper gam1ms
                  val wExp = ComplexElem.expPiI wp sMinusOne
                  val wInv = ComplexBall.inv wp wExp
                  val wDiff = ComplexBall.sub wp (wExp, wInv)
                  val (leftD, rightD, topD, hasRes) =
                    if imDist > 0.5 then
                      let
                        val d = Real.min (0.45 * imDist, 1.0)
                      in
                        (d, d, d, false)
                      end
                    else
                      let
                        val lAbsD = Mag.toReal (complexMagUpper lLog)
                        val lft = Real.max (0.0, ~reLD) + 0.8
                        val rgt = lAbsD + 0.8
                        val tp = imMod + 0.8
                      in
                        (lft, rgt, tp, true)
                      end
                  fun mkC (x, y) =
                    ComplexBall.rect
                      (RealBall.fromMidRad (BigFloat.fromRealExact x, Mag.zero),
                       RealBall.fromMidRad (BigFloat.fromRealExact y, Mag.zero))
                  val pR = mkC (rightD, 0.0)
                  val pRU = mkC (rightD, topD)
                  val pLU = mkC (~leftD, topD)
                  val pLD = mkC (~leftD, ~topD)
                  val pRD = mkC (rightD, ~topD)
                  fun fUpperRight pEval t =
                    let
                      val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                      val expT = ComplexElem.exp pEval t
                      val den = ComplexBall.sub pEval (expT, zW)
                      val arg = ComplexBall.add pArg
                                  (ComplexBall.mul pArg (sMinusOne, ComplexElem.ln pArg t),
                                   ComplexBall.mul pArg (oneMinusA, t))
                      val num = ComplexBall.divide pEval (ComplexElem.exp pEval arg, wExp)
                    in
                      ComplexBall.divide pEval (num, den)
                    end
                  fun fLowerRight pEval t =
                    let
                      val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                      val expT = ComplexElem.exp pEval t
                      val den = ComplexBall.sub pEval (expT, zW)
                      val arg = ComplexBall.add pArg
                                  (ComplexBall.mul pArg (sMinusOne, ComplexElem.ln pArg t),
                                   ComplexBall.mul pArg (oneMinusA, t))
                      val num = ComplexBall.mul pEval (ComplexElem.exp pEval arg, wExp)
                    in
                      ComplexBall.divide pEval (num, den)
                    end
                  fun fNegT pEval t =
                    let
                      val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                      val expT = ComplexElem.exp pEval t
                      val den = ComplexBall.sub pEval (expT, zW)
                      val arg = ComplexBall.add pArg
                                  (ComplexBall.mul pArg (sMinusOne, ComplexElem.ln pArg (ComplexBall.neg t)),
                                   ComplexBall.mul pArg (oneMinusA, t))
                      val num = ComplexElem.exp pEval arg
                    in
                      ComplexBall.divide pEval (num, den)
                    end
                  fun fPosRay pEval t =
                    if RealBall.isZero (ComplexBall.im t) then
                      let
                        val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                        val tR = ComplexBall.re t
                        val expT = ComplexBall.fromRealBall (RealElem.exp pEval tR)
                        val den = ComplexBall.sub pEval (expT, zW)
                        val lnT = RealElem.ln pArg tR
                        val arg = ComplexBall.add pArg
                                    (ComplexBall.scale pArg (lnT, sMinusOne),
                                     ComplexBall.scale pArg (tR, oneMinusA))
                        val num = ComplexElem.exp pEval arg
                      in
                        ComplexBall.divide pEval (num, den)
                      end
                    else
                      let
                        val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                        val expT = ComplexElem.exp pEval t
                        val den = ComplexBall.sub pEval (expT, zW)
                        val arg = ComplexBall.add pArg
                                    (ComplexBall.mul pArg (sMinusOne, ComplexElem.ln pArg t),
                                     ComplexBall.mul pArg (oneMinusA, t))
                        val num = ComplexElem.exp pEval arg
                      in
                        ComplexBall.divide pEval (num, den)
                      end
                  val prefScale = Mag.divide (gam1msMag, magFromRealLower 6.283185307179586)
                  val segTol = Mag.divide (Mag.mul2Exp (target, IntInf.fromInt ~6), Mag.max (Mag.one, prefScale))
                  val rayPrefMag = Mag.mul (prefScale, complexMagUpper wDiff)
                  val (tEnd, tailRawErr) = lerchTailBoundT (sReHi, aReLo, zMag, rightD, Mag.max (Mag.one, rayPrefMag), target)
                  val s1 = glIntegrateSeg (wp, glTiers, 2, zW, sW, aW, fUpperRight, pR, pRU, segTol, 0)
                  val s2 = glIntegrateSeg (wp, glTiers, 1, zW, sW, aW, fNegT, pRU, pLU, segTol, 0)
                  val s3 = glIntegrateSeg (wp, glTiers, 1, zW, sW, aW, fNegT, pLU, pLD, segTol, 0)
                  val s4 = glIntegrateSeg (wp, glTiers, 1, zW, sW, aW, fNegT, pLD, pRD, segTol, 0)
                  val s5 = glIntegrateSeg (wp, glTiers, 3, zW, sW, aW, fLowerRight, pRD, pR, segTol, 0)
                  val aRealD = Mag.toReal aReLo
                  val rayRaw = ComplexBall.addError (integrateRayReal (wp, glTiers, zW, sW, aW, fPosRay, rightD, tEnd, aRealD, segTol),
                                                     tailRawErr)
                  val rayTerm = ComplexBall.mul wp (wDiff, rayRaw)
                  val boxSum = ComplexBall.add wp (ComplexBall.add wp (ComplexBall.add wp (s1, s2), ComplexBall.add wp (s3, s4)),
                                 ComplexBall.add wp (s5, rayTerm))
                  val jDiv = ComplexBall.divide wp (boxSum, pi2I)
                  val jTotal =
                    if not hasRes then jDiv
                    else
                      let
                        val negL = ComplexBall.neg lLog
                        val resVal = ComplexBall.neg (ComplexBall.mul wp (ComplexElem.pow wp (negL, sMinusOne),
                                       ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.neg aW, lLog))))
                      in
                        ComplexBall.add wp (jDiv, resVal)
                      end
                in
                  ComplexBall.neg (ComplexBall.mul prec (gam1ms, jTotal))
                end
              val useLaplace =
                (straddlesPosInt andalso BigFloat.gt (sReLo, BigFloat.zero)) orelse
                (BigFloat.ge (sReLo, BigFloat.fromRealExact 0.25) andalso sImHi <= 10.0 andalso Int.<= (wp, 720))
            in
              if useLaplace then
                let
                  val lAbs = Mag.toReal (complexAbsLower lLog)
                  val aMagD = Mag.toReal (complexMagUpper oneMinusA)
                  val rCap = if Real.isFinite aMagD andalso aMagD > 2.0 then Real.min (1.0, 4.0 / aMagD) else 1.0
                  val rStart = Real.min (rCap, 0.45 * lAbs)
                  fun findCircle (steps, rCand) =
                    if Int.> (steps, 64) orelse not (Real.isFinite rCand) orelse rCand <= 1e~6 then NONE
                    else
                      let
                        val tCirc = ComplexBall.rect
                                      (RealBall.fromMidRad (BigFloat.zero, Mag.fromReal rCand),
                                       RealBall.fromMidRad (BigFloat.zero, Mag.fromReal rCand))
                        val den = ComplexBall.sub 64 (ComplexElem.exp 64 tCirc, zW)
                        val num = ComplexElem.exp 64 (ComplexBall.mul 64 (oneMinusA, tCirc))
                        val cBox = ComplexBall.divide 64 (num, den)
                      in
                        if ComplexBall.isFinite cBox then SOME (rCand, complexMagUpper cBox)
                        else findCircle (Int.+ (steps, 1), 0.5 * rCand)
                      end
                in
                  case findCircle (0, rStart) of
                    NONE => if straddlesPosInt then ComplexBall.indeterminate else evalHankel ()
                  | SOME (r0D, cBoxMag) =>
                let
                  val deltaD = 0.25 * r0D
                  val delta = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact deltaD, Mag.zero))
                  val oneMinusZ = subComplexPreserving (wp, ComplexBall.one, zW)
                  val jMax = Int.min (400, Int.max (32, Int.+ (Int.quot (Int.+ (wp, 24), 2), 4)))
                  val invFactsDelta = Array.array (Int.+ (jMax, 1), ComplexBall.one)
                  val () =
                    let
                      fun fill (j, cur) =
                        if Int.> (j, jMax) then ()
                        else
                          let
                            val nxt = ComplexBall.divide wp (ComplexBall.mul wp (cur, delta), ComplexBall.fromInt j)
                          in
                            Array.update (invFactsDelta, j, nxt);
                            fill (Int.+ (j, 1), nxt)
                          end
                    in
                      fill (1, ComplexBall.one)
                    end
                  val dArr = Array.array (Int.+ (jMax, 1), ComplexBall.zero)
                  fun fillD (k, numPow) =
                    if Int.> (k, jMax) then ()
                    else
                      let
                        val rhs0 = ComplexBall.mul wp (numPow, Array.sub (invFactsDelta, k))
                        fun subLoop (j, acc) =
                          if Int.> (j, k) then acc
                          else
                            let
                              val term = ComplexBall.mul wp (Array.sub (invFactsDelta, j), Array.sub (dArr, Int.- (k, j)))
                            in
                              subLoop (Int.+ (j, 1), ComplexBall.sub wp (acc, term))
                            end
                        val dk = ComplexBall.divide wp (subLoop (1, rhs0), oneMinusZ)
                      in
                        Array.update (dArr, k, dk);
                        fillD (Int.+ (k, 1), ComplexBall.mul wp (numPow, oneMinusA))
                      end
                  val () = fillD (0, ComplexBall.one)
                  val deltaS = ComplexElem.pow wp (delta, sW)
                  fun sumTaylor (k, acc) =
                    if Int.> (k, jMax) then acc
                    else
                      let
                        val term = ComplexBall.divide wp (Array.sub (dArr, k),
                                     ComplexBall.add wp (sW, ComplexBall.fromInt k))
                      in
                        sumTaylor (Int.+ (k, 1), ComplexBall.add wp (acc, term))
                      end
                  val sigmaJ1 = RealBall.fromBigFloat (BigFloat.add (64, BigFloat.ToNegInf, sReLo, BigFloat.fromInt (Int.+ (jMax, 1))))
                  val taylorErr = Mag.divide
                                    (Mag.mul (cBoxMag, Mag.mul (complexMagUpper deltaS,
                                      Mag.from2Exp (IntInf.fromInt (Int.* (~2, Int.+ (jMax, 1)))))),
                                     Mag.mulLower (realAbsLower sigmaJ1, magFromRealLower 0.75))
                  val headPart = ComplexBall.addError (ComplexBall.mul wp (deltaS, sumTaylor (0, ComplexBall.zero)), taylorErr)
                  fun fPos pEval t =
                    if RealBall.isZero (ComplexBall.im t) then
                      let
                        val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                        val tR = ComplexBall.re t
                        val expT = ComplexBall.fromRealBall (RealElem.exp pEval tR)
                        val den = ComplexBall.sub pEval (expT, zW)
                        val lnT = RealElem.ln pArg tR
                        val arg = ComplexBall.add pArg
                                    (ComplexBall.scale pArg (lnT, sMinusOne),
                                     ComplexBall.scale pArg (tR, oneMinusA))
                        val num = ComplexElem.exp pEval arg
                      in
                        ComplexBall.divide pEval (num, den)
                      end
                    else
                      let
                        val pArg = Int.min (BigFloat.maxPrecBits, Int.+ (pEval, 16))
                        val expT = ComplexElem.exp pEval t
                        val den = ComplexBall.sub pEval (expT, zW)
                        val arg = ComplexBall.add pArg
                                    (ComplexBall.mul pArg (sMinusOne, ComplexElem.ln pArg t),
                                     ComplexBall.mul pArg (oneMinusA, t))
                        val num = ComplexElem.exp pEval arg
                      in
                        ComplexBall.divide pEval (num, den)
                      end
                  val gamS = gammaComplex wp sW
                  val prefMag = Mag.inv (complexAbsLower gamS)
                  val (tEnd, tailRawErr) = lerchTailBoundT (sReHi, aReLo, zMag, Real.max (1.0, reLD + 1.0), prefMag, target)
                  val segTol = Mag.divide (Mag.mul2Exp (target, IntInf.fromInt ~6), Mag.max (Mag.one, prefMag))
                  val aRealD = Mag.toReal aReLo
                  val tailInt =
                    if imDist > 0.4 orelse reLD < ~0.4 orelse Mag.compare (zMag, Mag.fromReal 0.999999) = LESS then
                      let
                        val maxStep = Real.max (3.0, Real.min (12.0, 18.0 / Real.max (1.0, aRealD)))
                        val minRayStep = if Real.abs reLD < 0.05 andalso imDist < 0.05 then 0.25 * deltaD
                                         else Real.max (0.25 * deltaD, 0.25)
                        fun rayLoop (steps, cur, acc) =
                          if not (Real.isFinite cur) orelse not (Real.isFinite tEnd) orelse cur >= tEnd then acc
                          else if Int.> (steps, 2000) then ComplexBall.indeterminate
                          else
                            let
                              val step = Real.min (tEnd - cur, Real.min (maxStep, Real.max (minRayStep, 0.5 * cur)))
                              val nxt = cur + step
                            in
                              if not (nxt > cur) then ComplexBall.indeterminate
                              else
                                let
                                  val aB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact cur, Mag.zero))
                                  val bB = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact nxt, Mag.zero))
                                  val seg = glIntegrateSeg (wp, glTiers, 0, zW, sW, aW, fPos, aB, bB, segTol, 0)
                                in
                                  rayLoop (Int.+ (steps, 1), nxt, ComplexBall.add wp (acc, seg))
                                end
                            end
                      in
                        rayLoop (0, deltaD, ComplexBall.zero)
                      end
                    else
                      let
                        val detourY = if imL > 0.0 then ~0.6 else 0.6
                        val rTurn = Real.max (1.0, reLD + 1.0)
                        val p0 = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact deltaD, Mag.zero))
                        val p1 = ComplexBall.rect (RealBall.fromMidRad (BigFloat.fromRealExact deltaD, Mag.zero),
                                   RealBall.fromMidRad (BigFloat.fromRealExact detourY, Mag.zero))
                        val p2 = ComplexBall.rect (RealBall.fromMidRad (BigFloat.fromRealExact rTurn, Mag.zero),
                                   RealBall.fromMidRad (BigFloat.fromRealExact detourY, Mag.zero))
                        val p3 = ComplexBall.fromRealBall (RealBall.fromMidRad (BigFloat.fromRealExact rTurn, Mag.zero))
                        val s1 = glIntegrateSeg (wp, glTiers, 0, zW, sW, aW, fPos, p0, p1, segTol, 0)
                        val s2 = glIntegrateSeg (wp, glTiers, 0, zW, sW, aW, fPos, p1, p2, segTol, 0)
                        val s3 = glIntegrateSeg (wp, glTiers, 0, zW, sW, aW, fPos, p2, p3, segTol, 0)
                        val sRay = integrateRayReal (wp, glTiers, zW, sW, aW, fPos, rTurn, tEnd, aRealD, segTol)
                      in
                        ComplexBall.add wp (ComplexBall.add wp (s1, s2), ComplexBall.add wp (s3, sRay))
                      end
                  val fullInt = ComplexBall.add wp (headPart, ComplexBall.addError (tailInt, tailRawErr))
                in
                  ComplexBall.divide prec (fullInt, gamS)
                end
                end
              else if straddlesPosInt then
                ComplexBall.indeterminate
              else
                evalHankel ()
            end
    end

  fun lerchHasse (prec : int, z : ComplexBall.t, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    (* Globally convergent Hasse series for Re(z) < 1/2 *)
    let
      val oneMinusZ = subComplexPreserving (64, ComplexBall.one, z)
      val w = ComplexBall.divide 64 (z, ComplexBall.neg oneMinusZ)
      val wMag = complexMagUpper w
      val wReal = Mag.toReal wMag
      val bitsPerStep = if wReal <= 0.0 then 100.0 else Real.max (0.1, Real.~ (Math.ln wReal / ln2Lower))
      val kEst = Real.ceil (Real.fromInt (Int.+ (prec, 32)) / bitsPerStep) + 16
      val wp = workPrec (prec, Int.min (Int.* (3, prec), Int.+ (kEst, 32)))
      val oneMinusZW = subComplexPreserving (wp, ComplexBall.one, z)
      val wW = ComplexBall.divide wp (z, ComplexBall.neg oneMinusZW)
      val negS = ComplexBall.neg s
      val sReLo = realLowerFull (ComplexBall.re s)
      val aReLo = realAbsLower (ComplexBall.re a)
      val aMagHi = complexMagUpper a
      val pShift =
        if not (BigFloat.isFinite sReLo) then 0
        else if BigFloat.ge (sReLo, BigFloat.one) then 0
        else
          let
            val c = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, sReLo))
          in
            if IntInf.compare (c, z0) <> GREATER then 0
            else if IntInf.compare (c, IntInf.fromInt 200) = GREATER then 200
            else IntInf.toInt c
          end
      val sShifted = ComplexBall.add wp (s, ComplexBall.fromInt pShift)
      val gNum = realMagUpper (gammaReal 64 (ComplexBall.re sShifted))
      val gDen = complexAbsLower (gammaComplex 64 sShifted)
      val gRatio = if Mag.isZero gDen orelse not (RealBall.isPositive (ComplexBall.re a)) then Mag.posInf
                   else Mag.divide (gNum, gDen)
      val aPow =
        case safeFloorOpt (realLowerFull (ComplexBall.re sShifted)) of
          NONE =>
            if Mag.compare (aReLo, Mag.one) <> LESS then Mag.pow (Mag.inv aReLo, 1000)
            else Mag.posInf
        | SOME e =>
            if IntInf.compare (e, z0) <> GREATER then Mag.one
            else if IntInf.compare (e, IntInf.fromInt 1000) = GREATER then
              if Mag.compare (aReLo, Mag.one) <> LESS then Mag.pow (Mag.inv aReLo, 1000)
              else Mag.posInf
            else Mag.pow (Mag.inv aReLo, IntInf.toInt e)
      val baseDiffBound = Mag.mul (gRatio, aPow)
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 16))))
      val maxK = Int.min (Int.max (64, Int.+ (kEst, 64)) - 1, 2000)
      val diffs = Array.array (Int.+ (maxK, 1), ComplexBall.zero)
      fun stepDiff k =
        let
          val ak = ComplexBall.add wp (a, ComplexBall.fromInt k)
          val fk = ComplexElem.pow wp (ak, negS)
          val () = Array.update (diffs, k, fk)
          fun upd j =
            if Int.< (j, 0) then ()
            else
              (Array.update (diffs, j, ComplexBall.sub wp (Array.sub (diffs, j), Array.sub (diffs, Int.+ (j, 1))));
               upd (Int.- (j, 1)))
        in
          upd (Int.- (k, 1));
          Array.sub (diffs, 0)
        end
      fun loop (k, wPow, sum) =
        if Int.> (k, maxK) then ComplexBall.indeterminate
        else
          let
            val dk = stepDiff k
            val nextSum = ComplexBall.add wp (sum, ComplexBall.mul wp (wPow, dk))
            val k1 = Int.+ (k, 1)
            val wNext = ComplexBall.mul wp (wPow, wW)
            val polyFactor =
              if pShift = 0 then Mag.one
              else
                Mag.mul (Mag.fromInt (Int.+ (pShift, 1)),
                  Mag.mul (Mag.pow (Mag.fromInt (Int.+ (k1, 1)), pShift),
                    Mag.mul (Mag.from2Exp (IntInf.fromInt pShift),
                      Mag.pow (Mag.add (aMagHi, Mag.fromInt pShift), pShift))))
            val stepRatio =
              if pShift = 0 then wMag
              else Mag.mul (wMag, Mag.pow (Mag.add (Mag.one, Mag.inv (magFromIntLower k1)), pShift))
          in
            if Int.> (k, 2) andalso Mag.compare (stepRatio, Mag.one) = LESS andalso not (Mag.isInf gRatio) then
              let
                val tail = Mag.divide (Mag.mul (Mag.mul (Mag.pow (wMag, k1), baseDiffBound), polyFactor),
                             Mag.subLower (Mag.one, stepRatio))
                val sMag = Mag.max (Mag.one, complexMagUpper nextSum)
              in
                if Mag.compare (tail, Mag.mul (sMag, target)) <> GREATER then
                  ComplexBall.divide prec (ComplexBall.addError (nextSum, tail), oneMinusZW)
                else loop (k1, wNext, nextSum)
              end
            else loop (k1, wNext, nextSum)
          end
    in
      loop (0, ComplexBall.one, ComplexBall.zero)
    end

  fun lerchEM (prec : int, z : ComplexBall.t, c : ComplexBall.t, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t option =
    let
      val cReHi = realUpper64 (ComplexBall.re c)
      val cAbsLo = complexAbsLower c
      val cAbsHi = complexMagUpper c
      val sReLo = realLower64 (ComplexBall.re s)
      val sImHi = realMagUpper (ComplexBall.im s)
      val aReLoBF = realLower64 (ComplexBall.re a)
    in
      if not (ComplexBall.isFinite c) orelse not (BigFloat.isFinite cReHi) orelse
         not (BigFloat.isFinite sReLo) orelse not (BigFloat.isFinite aReLoBF) then NONE
      else if BigFloat.gt (cReHi, BigFloat.zero) then NONE
      else if BigFloat.lt (sReLo, BigFloat.fromRealExact 1.05) then NONE
      else if BigFloat.le (aReLoBF, BigFloat.zero) then NONE
      else if Mag.compare (cAbsLo, Mag.fromReal 0.15) = LESS orelse
              Mag.compare (cAbsHi, Mag.fromReal 2.9) = GREATER then NONE
      else
        let
          val cAbsLoD = Mag.toReal cAbsLo
          val cAbsHiD = Mag.toReal cAbsHi
          val qBase = (cAbsHiD + 0.75) / 6.283185
        in
          if qBase >= 0.78 then NONE
          else
            let
              val needBits = Int.+ (prec, 24)
              val mHalf = Int.min (240, Int.max (16,
                            Real.ceil (Real.fromInt needBits * 0.69315 / (2.0 * Real.~ (Math.ln qBase))) + 4))
              val twoM = Int.* (2, mHalf)
              val sMag = complexMagUpper s
              val n1 = Real.ceil ((Mag.toReal sMag + Real.fromInt twoM) / 0.75) + 4
              val n2 = Real.ceil (1.25 * Real.fromInt needBits / cAbsLoD) + 4
              val nMin = Int.max (n1, n2)
            in
              if Int.> (nMin, 900) orelse Int.>= (mHalf, 240) then NONE
              else
                let
                  val imExtra = clampCeil (3.141592654 * Mag.toReal sImHi / ln2Lower, 0, Int.* (3, prec))
                  val wp = workPrec (prec, Int.+ (24, imExtra))
                  val zW = ComplexBall.add wp (z, ComplexBall.zero)
                  val cW = ComplexBall.add wp (c, ComplexBall.zero)
                  val sW = ComplexBall.add wp (s, ComplexBall.zero)
                  val aW = ComplexBall.add wp (a, ComplexBall.zero)
                  val negS = ComplexBall.neg sW
                  val negC = ComplexBall.neg cW
                  val isRealPow = RealBall.isZero (ComplexBall.im sW) andalso RealBall.isZero (ComplexBall.im aW)
                  fun powTerm ak =
                    if isRealPow andalso RealBall.isPositive (ComplexBall.re ak) then
                      ComplexBall.fromRealBall
                        (RealElem.exp wp (RealBall.mul wp (ComplexBall.re negS, RealElem.ln wp (ComplexBall.re ak))))
                    else
                      ComplexElem.pow wp (ak, negS)
                  fun sumLoop (n, zPow, acc) =
                    if Int.>= (n, nMin) then acc
                    else
                      let
                        val ak = ComplexBall.add wp (aW, ComplexBall.fromInt n)
                        val term = ComplexBall.mul wp (zPow, powTerm ak)
                      in
                        sumLoop (Int.+ (n, 1), ComplexBall.mul wp (zPow, zW), ComplexBall.add wp (acc, term))
                      end
                  val sumN = sumLoop (0, ComplexBall.one, ComplexBall.zero)
                  val na = ComplexBall.add wp (aW, ComplexBall.fromInt nMin)
                  val zN =
                    if RealBall.isZero (ComplexBall.re cW) then
                      ComplexElem.exp wp (ComplexBall.scale wp (RealBall.fromInt nMin, cW))
                    else
                      ComplexBall.powInt wp (zW, IntInf.fromInt nMin)
                  val naPow = powTerm na
                  val gN = ComplexBall.mul wp (zN, naPow)
                  val w = ComplexBall.mul wp (negC, na)
                in
                  case upperGammaAsympRatio (wp, ComplexBall.sub wp (ComplexBall.one, sW), w) of
                    NONE => NONE
                  | SOME ug =>
                      let
                        val tailInt = ComplexBall.divide wp (ComplexBall.mul wp (gN, ug), negC)
                        val halfTerm = ComplexBall.mul2Exp (gN, IntInf.~ z1)
                        val cArr = Array.array (Int.+ (twoM, 1), ComplexBall.one)
                        val aArr = Array.array (Int.+ (twoM, 1), ComplexBall.one)
                        val aAbsArr = Array.array (Int.+ (twoM, 1), Mag.one)
                        val aReLoM = realAbsLower (ComplexBall.re aW)
                        val nPlusAReLo = magAddLower (magFromIntLower nMin, aReLoM)
                        val () =
                          let
                            fun fillCA (r, cCur, aCur, aAbsCur) =
                              if Int.> (r, twoM) then ()
                              else
                                let
                                  val rB = ComplexBall.fromInt r
                                  val cNext = ComplexBall.divide wp (ComplexBall.mul wp (cCur, cW), rB)
                                  val sFactor = ComplexBall.add wp (sW, ComplexBall.fromInt (Int.- (r, 1)))
                                  val aNext = ComplexBall.neg (ComplexBall.divide wp
                                                (ComplexBall.mul wp (aCur, sFactor), ComplexBall.mul wp (rB, na)))
                                  val sAbsF = Mag.add (sMag, Mag.fromInt (Int.- (r, 1)))
                                  val aAbsNext = Mag.divide (Mag.mul (aAbsCur, sAbsF),
                                                   Mag.mulLower (magFromIntLower r, nPlusAReLo))
                                in
                                  Array.update (cArr, r, cNext);
                                  Array.update (aArr, r, aNext);
                                  Array.update (aAbsArr, r, aAbsNext);
                                  fillCA (Int.+ (r, 1), cNext, aNext, aAbsNext)
                                end
                          in
                            fillCA (1, ComplexBall.one, ComplexBall.one, Mag.one)
                          end
                        fun convTerm m =
                          let
                            fun loop (j, acc) =
                              if Int.> (j, m) then acc
                              else
                                loop (Int.+ (j, 1),
                                  ComplexBall.add wp (acc, ComplexBall.mul wp (Array.sub (cArr, Int.- (m, j)), Array.sub (aArr, j))))
                          in
                            loop (0, ComplexBall.zero)
                          end
                        fun sumEM (k, acc) =
                          if Int.> (k, mHalf) then acc
                          else
                            let
                              val twoK = Int.* (2, k)
                              val bkOver2k = RealBall.divide wp (bernoulli wp twoK, RealBall.fromInt twoK)
                              val term = ComplexBall.scale wp (bkOver2k, convTerm (Int.- (twoK, 1)))
                            in
                              sumEM (Int.+ (k, 1), ComplexBall.add wp (acc, term))
                            end
                        val emSum = sumEM (1, ComplexBall.zero)
                        fun sumRem (j, acc) =
                          if Int.> (j, twoM) then acc
                          else
                            let
                              val cj = complexMagUpper (Array.sub (cArr, Int.- (twoM, j)))
                              val aj = Array.sub (aAbsArr, j)
                            in
                              sumRem (Int.+ (j, 1), Mag.add (acc, Mag.mul (cj, aj)))
                            end
                        val remSum = sumRem (0, Mag.zero)
                        val sReMinus1 = BigFloat.toReal (BigFloat.ToNegInf,
                                          BigFloat.sub (64, BigFloat.ToNegInf, sReLo, BigFloat.one))
                        val eFloor = Int.max (0, Real.floor sReMinus1)
                        val remPref = Mag.divide (Mag.exp (Mag.mul (sImHi, Mag.fromReal halfPiUpper)),
                                        Mag.mulLower (magFromRealLower sReMinus1, magPowLower (nPlusAReLo, eFloor)))
                        val remErr = Mag.mul (bernoulliMagUpper mHalf, Mag.mul (remPref, remSum))
                        val raw = ComplexBall.add wp (sumN,
                                    ComplexBall.sub wp (ComplexBall.add wp (tailInt, halfTerm),
                                      ComplexBall.mul wp (gN, emSum)))
                        val res = ComplexBall.add prec (ComplexBall.addError (raw, remErr), ComplexBall.zero)
                      in
                        if ComplexBall.isFinite res then SOME res else NONE
                      end
                end
            end
        end
    end

  fun lerchPhiWithLog (prec : int, depth : int, z : ComplexBall.t, cOpt : ComplexBall.t option,
                       s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    if Int.> (depth, 4) then ComplexBall.indeterminate
    else if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite s) orelse not (ComplexBall.isFinite a) then
      ComplexBall.indeterminate
    else if complexContainsNonPosInt a then ComplexBall.indeterminate
    else
      let
        val wp = workPrec (prec, 0)
      in
        if ComplexBall.isZero z then
          ComplexBall.add prec (ComplexElem.pow wp (a, ComplexBall.neg s), ComplexBall.zero)
        else if ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue then
          hurwitzZetaComplex prec (s, a)
        else if ComplexBall.contains (z, ComplexBall.one) then
          ComplexBall.indeterminate
        else
          let
            val zMag = complexMagUpper z
            val isDirect = Mag.compare (zMag, Mag.fromReal 0.8) <> GREATER
            val aMinRe =
              if isDirect then BigFloat.one
              else if Mag.compare (zMag, Mag.fromReal 1.05) <> GREATER then BigFloat.fromInt 6
              else BigFloat.fromInt 2
            val aReLo = realLower64 (ComplexBall.re a)
            val needOpt =
              if not (BigFloat.isFinite aReLo) then NONE
              else if BigFloat.ge (aReLo, aMinRe) then SOME 0
              else
                let
                  val c = BigFloat.ceil (BigFloat.sub (64, BigFloat.ToPosInf, aMinRe, aReLo))
                in
                  if IntInf.compare (c, z0) <> GREATER then SOME 0
                  else if IntInf.compare (c, IntInf.fromInt 2000) = GREATER then NONE
                  else SOME (IntInf.toInt c)
                end
          in
            case needOpt of
              NONE => ComplexBall.indeterminate
            | SOME need =>
                let
                  fun sumShift (n, zPow, acc) =
                    if Int.>= (n, need) then (zPow, acc)
                    else
                      let
                        val term = ComplexBall.mul wp (zPow,
                                     ComplexElem.pow wp (ComplexBall.add wp (a, ComplexBall.fromInt n), ComplexBall.neg s))
                      in
                        sumShift (Int.+ (n, 1), ComplexBall.mul wp (zPow, z), ComplexBall.add wp (acc, term))
                      end
                  val (zM, headSum) = sumShift (0, ComplexBall.one, ComplexBall.zero)
                  val aShifted = ComplexBall.add wp (a, ComplexBall.fromInt need)
                  val phiTail =
                    if ComplexBall.eq (z, ComplexBall.neg ComplexBall.one) = RealBall.SurelyTrue then
                      let
                        val halfA = ComplexBall.mul2Exp (aShifted, IntInf.~ z1)
                        val halfA1 = ComplexBall.mul2Exp (ComplexBall.add wp (aShifted, ComplexBall.one), IntInf.~ z1)
                        val diff = ComplexBall.sub wp (hurwitzZetaComplex wp (s, halfA), hurwitzZetaComplex wp (s, halfA1))
                      in
                        ComplexBall.mul wp (ComplexElem.pow wp (twoCBall, ComplexBall.neg s), diff)
                      end
                    else if isDirect then
                      lerchDirectSeries (wp, z, s, aShifted)
                    else
                      let
                        val emOpt =
                          case cOpt of
                            SOME cW => lerchEM (prec, z, cW, s, aShifted)
                          | NONE =>
                              if Mag.compare (zMag, Mag.fromReal 0.999999) = LESS andalso
                                 not (BigFloat.lt (realUpper64 (ComplexBall.re z), BigFloat.zero) andalso
                                      RealBall.containsZero (ComplexBall.im z)) then
                                let
                                  val cLog =
                                    if BigFloat.lt (realUpper64 (ComplexBall.re z), BigFloat.zero) then
                                      ComplexBall.add wp (ComplexElem.ln wp (ComplexBall.neg z),
                                        ComplexBall.rect (RealBall.zero, RealConst.pi wp))
                                    else
                                      ComplexElem.ln wp z
                                in
                                  lerchEM (prec, z, cLog, s, aShifted)
                                end
                              else NONE
                      in
                        case emOpt of
                          SOME emRes => emRes
                        | NONE =>
                            let
                              val onCut = RealBall.containsZero (ComplexBall.im z) andalso
                                          RealBall.ge (ComplexBall.re z, RealBall.one) <> RealBall.SurelyFalse
                            in
                              if onCut then ComplexBall.indeterminate
                              else
                                let
                                  val cRes = lerchContour (prec, z, s, aShifted)
                                in
                                  if ComplexBall.isFinite cRes then cRes
                                  else
                                    let
                                      val xHi = realUpper64 (ComplexBall.re z)
                                      val zOverZm1 = complexMagUpper (ComplexBall.divide 64 (z, subComplexPreserving (64, z, ComplexBall.one)))
                                    in
                                      if BigFloat.lt (xHi, BigFloat.fromRealExact 0.45) andalso
                                         Mag.compare (zOverZm1, Mag.fromReal 0.78) <> GREATER then
                                        lerchHasse (prec, z, s, aShifted)
                                      else ComplexBall.indeterminate
                                    end
                                end
                            end
                      end
                in
                  ComplexBall.add prec (headSum, ComplexBall.mul wp (zM, phiTail))
                end
          end
      end

  fun lerchPhiCore (prec : int, depth : int, z : ComplexBall.t, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    lerchPhiWithLog (prec, depth, z, NONE, s, a)

  fun lerchPhi (prec : int) (lam : ComplexBall.t, s : ComplexBall.t, a : ComplexBall.t) : ComplexBall.t =
    (checkPrec prec; lerchPhiCore (prec, 0, lam, s, a))

  fun lerchZeta (prec : int) (lam : RealBall.t, s : ComplexBall.t, a : RealBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite lam) orelse not (ComplexBall.isFinite s) orelse not (RealBall.isFinite a) then
        ComplexBall.indeterminate
      else
        let
          val sImHi = Mag.toReal (realMagUpper (ComplexBall.im s))
          val imExtra = clampCeil (3.141592654 * sImHi / ln2Lower, 0, Int.* (3, prec))
          val wp = workPrec (prec, Int.+ (24, imExtra))
          val kOpt = safeFloorOpt (BigFloat.add (64, BigFloat.ToZero, RealBall.mid lam, BigFloat.from2Exp (IntInf.~ z1)))
        in
          case kOpt of
            NONE => ComplexBall.indeterminate
          | SOME k =>
              let
                val lamRed = subPreserving (wp, lam, RealBall.fromIntInf k)
                val zLam = ComplexElem.expPiI wp (ComplexBall.fromRealBall (RealBall.mul2Exp (lamRed, z1)))
                val cOpt =
                  if RealBall.containsZero lamRed then NONE
                  else SOME (ComplexBall.rect (RealBall.zero, RealBall.mul2Exp (RealBall.mul wp (RealConst.pi wp, lamRed), z1)))
              in
                lerchPhiWithLog (prec, 0, zLam, cOpt, s, ComplexBall.fromRealBall a)
              end
        end
    end

  (* MZV representations: evec, avec, index *)

  fun mToEvec (m : int) : int list =
    let
      fun bits (x, acc) =
        if x <= 0 then acc
        else bits (Int.quot (x, 2), Int.rem (x, 2) :: acc)
    in
      case bits (m, []) of
        [] => MathError.raiseError (MathError.Domain, "SpecialBall.zetaMultConvert", "index must be positive")
      | _ :: rest => (0 :: rest) @ [1]
    end

  fun evecToIndex (e : int list) : int =
    let
      val len = List.length e
      fun dropLast [] = []
        | dropLast [_] = []
        | dropLast (x :: xs) = x :: dropLast xs
    in
      if len < 2 then
        MathError.raiseError (MathError.Domain, "SpecialBall.zetaMultConvert", "invalid evec length")
      else
        let
          val inner = List.tl (dropLast e)
        in
          List.foldl (fn (b, s) => Int.+ (Int.* (2, s), b)) 1 inner
        end
    end

  fun evecToAvec (e : int list) : int list =
    let
      fun loop (xs, run, acc) =
        case xs of
          [] => List.rev acc
        | b :: rest =>
            if b = 1 then loop (rest, 0, Int.+ (run, 1) :: acc)
            else loop (rest, Int.+ (run, 1), acc)
    in
      loop (e, 0, [])
    end

  fun avecToEvec (a : int list) : int list =
    let
      fun zeros n = if n <= 0 then [] else 0 :: zeros (Int.- (n, 1))
    in
      List.concat (List.map (fn s => zeros (Int.- (s, 1)) @ [1]) a)
    end

  fun zetaMultConvert (sList : int list, formatFlag : int) : int list =
    if Int.< (formatFlag, 0) orelse Int.> (formatFlag, 2) then
      MathError.raiseError (MathError.Domain, "SpecialBall.zetaMultConvert", "formatFlag must be 0, 1, or 2")
    else
      case sList of
        [] => []
      | x0 :: xs =>
          let
            val evec =
              if x0 = 0 then
                let
                  val len = List.length sList
                in
                  if Int.< (len, 2) orelse List.last sList <> 1 orelse
                     not (List.all (fn b => b = 0 orelse b = 1) sList) then
                    MathError.raiseError (MathError.Domain, "SpecialBall.zetaMultConvert", "invalid evec")
                  else sList
                end
              else if x0 = 1 andalso List.null xs then
                mToEvec 1
              else if Int.>= (x0, 2) andalso List.all (fn s => Int.>= (s, 1)) xs then
                avecToEvec sList
              else MathError.raiseError (MathError.Domain, "SpecialBall.zetaMultConvert", "invalid MZV index tuple")
          in
            case formatFlag of
              0 => evec
            | 1 => evecToAvec evec
            | _ => [evecToIndex evec]
          end

  fun zetaMultDual (sList : int list) : int list =
    case sList of
      [] => []
    | _ =>
        let
          val e = zetaMultConvert (sList, 0)
          val revFlip = List.rev (List.map (fn b => Int.- (1, b)) e)
        in
          evecToAvec revFlip
        end

  (* Akhilesh / Broadhurst-Bradley-Crandall certified MZV evaluator *)

  fun mzvBinomInvVecs (wp : int, n : int) : RealBall.t vector * RealBall.t vector * Mag.t * Mag.t =
    let
      val ibin = Array.array (Int.+ (n, 3), RealBall.zero)
      val ibin1 = Array.array (Int.+ (n, 3), RealBall.zero)
      val halfB = RealBall.fromMidRad (BigFloat.from2Exp (IntInf.~ z1), Mag.zero)
      val () = (Array.update (ibin, 2, halfB); Array.update (ibin1, 2, halfB))
      fun fill k =
        if Int.> (k, Int.+ (n, 1)) then ()
        else
          let
            val prev = Array.sub (ibin, k)
            val z = RealBall.divide wp (prev, RealBall.fromInt (Int.- (Int.* (4, k), 2)))
          in
            Array.update (ibin1, Int.+ (k, 1), z);
            Array.update (ibin, Int.+ (k, 1), RealBall.mul wp (z, RealBall.fromInt k));
            fill (Int.+ (k, 1))
          end
      val () = fill 2
      (* True upper bound on 1/binom(2*n, n) and 1/(n * binom(2*n, n)) *)
      val bTail = realMagUpper (Array.sub (ibin, Int.+ (n, 1)))
      val b1Tail = realMagUpper (Array.sub (ibin1, Int.+ (n, 1)))
    in
      (Vector.tabulate (Int.+ (n, 3), fn i => Array.sub (ibin, i)),
       Vector.tabulate (Int.+ (n, 3), fn i => Array.sub (ibin1, i)),
       bTail, b1Tail)
    end

  fun splitEvecABV (evec : int list) : int list * int list * int list * int * int =
    let
      val v = Vector.fromList evec
      val s = Vector.length v
    in
      if s = 2 then ([], [0], [1], 1, 1)
      else
        let
          fun findA j =
            if Int.> (j, Int.- (s, 2)) then Int.- (s, 1)
            else if Vector.sub (v, j) = 0 then j
            else findA (Int.+ (j, 1))
          fun findB j =
            if Int.< (j, 1) then Int.- (s, 1)
            else if Vector.sub (v, j) = 1 then Int.- (Int.- (s, 1), j)
            else findB (Int.- (j, 1))
          val a = findA 1
          val b = findB (Int.- (s, 2))
          val wmid =
            if Int.< (Int.+ (a, b), s) then
              List.tabulate (Int.- (Int.- (s, b), a), fn i => Vector.sub (v, Int.+ (a, i)))
            else []
          val ones = List.tabulate (Int.- (a, 1), fn _ => 1)
          val zeros = List.tabulate (Int.- (b, 1), fn _ => 0)
          val wini = [0] @ ones @ wmid
          val wfin = wmid @ zeros @ [1]
        in
          (wmid, wini, wfin, a, b)
        end
    end

  fun powTableReal (wp : int, n : int, k : int) : RealBall.t vector vector =
    let
      val empty = Vector.fromList []
    in
      Vector.tabulate (Int.+ (n, 1), fn m =>
        if m <= 1 then empty
        else
          let
            val mB = RealBall.fromInt m
            val arr = Array.array (Int.+ (k, 1), RealBall.one)
            fun fill j =
              if Int.> (j, k) then ()
              else (Array.update (arr, j, RealBall.mul wp (Array.sub (arr, Int.- (j, 1)), mB));
                    fill (Int.+ (j, 1)))
          in
            fill 1;
            Vector.tabulate (Int.+ (k, 1), fn j => Array.sub (arr, j))
          end)
    end

  fun evecKey (e : int list) : string =
    String.implode (List.map (fn b => if b = 0 then #"0" else #"1") e)

  fun evalMzvAkhilesh (wp : int, evec : int list, n : int) : RealBall.t * Mag.t =
    let
      val k = List.length evec
      val (ibin, ibin1, bTail, b1Tail) = mzvBinomInvVecs (wp, n)
      val pab = powTableReal (wp, n, k)
      val nLo = magFromIntLower n
      val threeHalves = Mag.fromReal 1.5
      (* Memo table storing (vec, tailBound) *)
      val memo : (string * (RealBall.t vector * Mag.t)) list ref = ref []
      fun lookup key =
        case List.find (fn (ky, _) => ky = key) (!memo) of
          SOME (_, v) => SOME v
        | NONE => NONE
      fun insert (key, v) = (memo := (key, v) :: (!memo); v)
      fun solve w =
        let
          val key = evecKey w
        in
          case lookup key of
            SOME res => res
          | NONE =>
              if List.null w then insert (key, (ibin, bTail))
              else if w = [0] orelse w = [1] then insert (key, (ibin1, b1Tail))
              else
                let
                  val (wmid, wini, wfin, a, b) = splitEvecABV w
                  val (midV, midB) = solve wmid
                  val (iniV, iniB) = solve wini
                  val (finV, finB) = solve wfin
                  val r = Array.array (Int.+ (n, 1), RealBall.zero)
                  fun fillBack m =
                    if Int.< (m, 1) then ()
                    else
                      let
                        val step =
                          if m = 1 then
                            RealBall.add wp (Vector.sub (iniV, 2),
                              RealBall.add wp (Vector.sub (finV, 2), Vector.sub (midV, 2)))
                          else
                            let
                              val pm = Vector.sub (pab, m)
                              val t = RealBall.mul wp (Vector.sub (iniV, Int.+ (m, 1)), Vector.sub (pm, a))
                              val u = RealBall.add wp (RealBall.mul wp (Vector.sub (finV, Int.+ (m, 1)), Vector.sub (pm, b)),
                                        Vector.sub (midV, Int.+ (m, 1)))
                              val s = RealBall.add wp (t, u)
                            in
                              RealBall.divide wp (s, Vector.sub (pm, Int.+ (a, b)))
                            end
                      in
                        Array.update (r, m, RealBall.add wp (Array.sub (r, Int.+ (m, 1)), step));
                        fillBack (Int.- (m, 1))
                      end
                  val () = fillBack (Int.- (n, 1))
                  val bw = Mag.mul (threeHalves,
                             Mag.add (Mag.divide (iniB, magPowLower (nLo, b)),
                               Mag.add (Mag.divide (finB, magPowLower (nLo, a)),
                                        Mag.divide (midB, magPowLower (nLo, Int.+ (a, b))))))
                  val vecOut = Vector.tabulate (Int.+ (n, 1), fn i => Array.sub (r, i))
                in
                  insert (key, (vecOut, bw))
                end
        end
      val (vec, errB) = solve evec
      val val0 = Vector.sub (vec, 1)
      val errBall = RealBall.fromMidRad (BigFloat.zero, errB)
    in
      (RealBall.add wp (val0, errBall), errB)
    end

  fun zetaMult (prec : int) (sList : int list) : RealBall.t =
    let
      val () = checkPrec prec
    in
      case sList of
        [] => RealBall.one
      | x0 :: xs =>
          let
            val avecOpt =
              if x0 = 0 then
                (SOME (zetaMultConvert (sList, 1))
                 handle MathError.Error {kind = MathError.Domain, ...} => NONE)
              else if Int.>= (x0, 2) andalso List.all (fn s => Int.>= (s, 1)) xs then
                SOME sList
              else NONE
          in
            case avecOpt of
              NONE => RealBall.indeterminate
            | SOME [] => RealBall.one
            | SOME [s1] => zetaReal prec (RealBall.fromInt s1)
            | SOME avec =>
                let
                  val k = List.foldl Int.+ 0 avec
                in
                  if Int.> (k, 1000) then
                    MathError.raiseError (MathError.Budget, "SpecialBall.zetaMult",
                      "weight exceeds maximum: " ^ Int.toString k)
                  else
                    let
                      val evec = avecToEvec avec
                      val wp = workPrec (prec, Int.+ (k, 16))
                      val n0 = Int.+ (Int.quot (wp, 2), Int.+ (32, Int.* (2, k)))
                      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 8))))
                      fun tryN (nCur, tries) =
                        let
                          val (res, errB) = evalMzvAkhilesh (wp, evec, nCur)
                        in
                          if Mag.compare (errB, target) <> GREATER orelse Int.>= (tries, 3) then
                            RealBall.add prec (res, RealBall.zero)
                          else
                            tryN (Int.+ (nCur, 32), Int.+ (tries, 1))
                        end
                    in
                      tryN (n0, 0)
                    end
                end
          end
    end

  fun zetaMultAll (prec : int) (weight : int) : RealBall.t vector =
    let
      val () = checkPrec prec
    in
      if Int.< (weight, 1) then
        MathError.raiseError (MathError.Domain, "SpecialBall.zetaMultAll", "weight must be >= 1")
      else if weight = 1 then Vector.fromList []
      else if Int.> (weight, 20) then
        MathError.raiseError (MathError.Budget, "SpecialBall.zetaMultAll",
          "weight exceeds maximum: " ^ Int.toString weight)
      else
        let
          val wp = workPrec (prec, Int.+ (weight, 24))
          val n = Int.+ (Int.quot (wp, 2), Int.+ (32, Int.* (2, weight)))
          val total = IntInf.toInt (IntInf.pow (z2, Int.- (weight, 1))) - 1
          val halfTotal = Int.quot (Int.+ (total, 1), 2)
          val (ibin, ibin1, bTail, b1Tail) = mzvBinomInvVecs (wp, n)
          val pab = powTableReal (wp, n, weight)
          val nLo = magFromIntLower n
          val threeHalves = Mag.fromReal 1.5
          (* lVec[0] = [] (ibin), lVec[1] = [0]/[1] (ibin1), lVec[m+1] for 1 <= m <= total *)
          val lVec : RealBall.t vector array = Array.array (Int.+ (total, 2), Vector.fromList [])
          val lErr = Array.array (Int.+ (total, 2), Mag.zero)
          val lVal = Array.array (Int.+ (total, 2), RealBall.zero)
          val () = (Array.update (lVec, 0, ibin); Array.update (lErr, 0, bTail);
                    Array.update (lVec, 1, ibin1); Array.update (lErr, 1, b1Tail))
          fun fillWeight s =
            if Int.> (s, weight) then ()
            else
              let
                val mStart = IntInf.toInt (IntInf.pow (z2, Int.- (s, 2)))
                val mEnd = Int.- (Int.* (2, mStart), 1)
                fun fillM m =
                  if Int.> (m, mEnd) then ()
                  else
                    let
                      val evec = mToEvec m
                      val mbar = evecToIndex (List.rev (List.map (fn b => Int.- (1, b)) evec))
                    in
                      if Int.< (mbar, m) then
                        (Array.update (lVec, Int.+ (m, 1), Array.sub (lVec, Int.+ (mbar, 1)));
                         Array.update (lErr, Int.+ (m, 1), Array.sub (lErr, Int.+ (mbar, 1)));
                         Array.update (lVal, Int.+ (m, 1), Array.sub (lVal, Int.+ (mbar, 1)));
                         fillM (Int.+ (m, 1)))
                      else
                        let
                          val (wmid, wini, wfin, a, b) = splitEvecABV evec
                          fun idxOf [] = 0
                            | idxOf [0] = 1
                            | idxOf [1] = 1
                            | idxOf w = Int.+ (evecToIndex w, 1)
                          val idxMid = idxOf wmid
                          val idxIni = idxOf wini
                          val idxFin = idxOf wfin
                          val midV = Array.sub (lVec, idxMid)
                          val iniV = Array.sub (lVec, idxIni)
                          val finV = Array.sub (lVec, idxFin)
                          val bw = Mag.mul (threeHalves,
                                     Mag.add (Mag.divide (Array.sub (lErr, idxIni), magPowLower (nLo, b)),
                                       Mag.add (Mag.divide (Array.sub (lErr, idxFin), magPowLower (nLo, a)),
                                                Mag.divide (Array.sub (lErr, idxMid), magPowLower (nLo, Int.+ (a, b))))))
                          val errBall = RealBall.fromMidRad (BigFloat.zero, bw)
                        in
                          if s = weight then
                            let
                              fun sumAll (j, acc) =
                                if Int.< (j, 1) then acc
                                else
                                  let
                                    val step =
                                      if j = 1 then
                                        RealBall.add wp (Vector.sub (iniV, 2),
                                          RealBall.add wp (Vector.sub (finV, 2), Vector.sub (midV, 2)))
                                      else
                                        let
                                          val pm = Vector.sub (pab, j)
                                          val t = RealBall.mul wp (Vector.sub (iniV, Int.+ (j, 1)), Vector.sub (pm, a))
                                          val u = RealBall.add wp (RealBall.mul wp (Vector.sub (finV, Int.+ (j, 1)), Vector.sub (pm, b)),
                                                    Vector.sub (midV, Int.+ (j, 1)))
                                        in
                                          RealBall.divide wp (RealBall.add wp (t, u), Vector.sub (pm, Int.+ (a, b)))
                                        end
                                  in
                                    sumAll (Int.- (j, 1), RealBall.add wp (acc, step))
                                  end
                              val valM = RealBall.add prec (RealBall.add wp (sumAll (Int.- (n, 1), RealBall.zero), errBall), RealBall.zero)
                            in
                              Array.update (lErr, Int.+ (m, 1), bw);
                              Array.update (lVal, Int.+ (m, 1), valM);
                              fillM (Int.+ (m, 1))
                            end
                          else
                            let
                              val r = Array.array (Int.+ (n, 1), RealBall.zero)
                              fun fillBack j =
                                if Int.< (j, 1) then ()
                                else
                                  let
                                    val step =
                                      if j = 1 then
                                        RealBall.add wp (Vector.sub (iniV, 2),
                                          RealBall.add wp (Vector.sub (finV, 2), Vector.sub (midV, 2)))
                                      else
                                        let
                                          val pm = Vector.sub (pab, j)
                                          val t = RealBall.mul wp (Vector.sub (iniV, Int.+ (j, 1)), Vector.sub (pm, a))
                                          val u = RealBall.add wp (RealBall.mul wp (Vector.sub (finV, Int.+ (j, 1)), Vector.sub (pm, b)),
                                                    Vector.sub (midV, Int.+ (j, 1)))
                                        in
                                          RealBall.divide wp (RealBall.add wp (t, u), Vector.sub (pm, Int.+ (a, b)))
                                        end
                                  in
                                    Array.update (r, j, RealBall.add wp (Array.sub (r, Int.+ (j, 1)), step));
                                    fillBack (Int.- (j, 1))
                                  end
                              val () = fillBack (Int.- (n, 1))
                              val valM = RealBall.add prec (RealBall.add wp (Array.sub (r, 1), errBall), RealBall.zero)
                            in
                              Array.update (lVec, Int.+ (m, 1), Vector.tabulate (Int.+ (n, 1), fn i => Array.sub (r, i)));
                              Array.update (lErr, Int.+ (m, 1), bw);
                              Array.update (lVal, Int.+ (m, 1), valM);
                              fillM (Int.+ (m, 1))
                            end
                        end
                    end
              in
                fillM mStart;
                fillWeight (Int.+ (s, 1))
              end
          val _ = halfTotal
          val () = fillWeight 2
        in
          Vector.tabulate (total, fn i => Array.sub (lVal, Int.+ (i, 2)))
        end
    end

  fun polylogMultDirect (prec : int, sList : int list, zList : ComplexBall.t list,
                         rhoMax : Mag.t) : ComplexBall.t =
    let
      val r = List.length sList
      val zMax = List.foldl (fn (z, m) => Mag.max (m, complexMagUpper z)) Mag.one zList
      val rhoReal = Mag.toReal rhoMax
      val zMaxReal = Mag.toReal zMax
      val bitsPerTerm = if rhoReal <= 0.0 then 100.0 else Real.max (0.1, Real.~ (Math.ln rhoReal / ln2Lower))
      val mEst = Real.ceil (Real.fromInt (Int.+ (prec, 32)) / bitsPerTerm) + Int.* (2, r)
      val growthBits = if zMaxReal <= 1.0 then 0
                       else Int.min (Int.* (3, prec), Real.ceil (Real.fromInt mEst * Math.ln zMaxReal / ln2Lower))
      val wp = workPrec (prec, Int.+ (growthBits, 16))
      val sArr = Vector.fromList sList
      val zArr = Vector.fromList zList
      val zPowArr = Array.array (r, ComplexBall.one)
      val accArr = Array.array (r, ComplexBall.zero)
      val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 12))))
      fun loop (m, binomM) =
        if Int.> (m, maxSeriesTerms) then ComplexBall.indeterminate
        else
          let
            fun updateJ j =
              if Int.>= (j, r) then ()
              else
                let
                  val zj = Vector.sub (zArr, j)
                  val sj = Vector.sub (sArr, j)
                  val zjPow = ComplexBall.mul wp (Array.sub (zPowArr, j), zj)
                  val () = Array.update (zPowArr, j, zjPow)
                  val mPow = ComplexBall.powInt wp (ComplexBall.fromInt m, IntInf.fromInt sj)
                  val innerAcc = if j = Int.- (r, 1) then ComplexBall.one else Array.sub (accArr, Int.+ (j, 1))
                  val term = ComplexBall.mul wp (ComplexBall.divide wp (zjPow, mPow), innerAcc)
                  val newAcc = ComplexBall.add wp (Array.sub (accArr, j), term)
                in
                  Array.update (accArr, j, newAcc);
                  updateJ (Int.+ (j, 1))
                end
            val () = updateJ 0
            (* binomCur = binom(m, r - 1) for m >= r - 1; first omitted term k = m + 1 has binom(m, r - 1) tuples *)
            val binomCur =
              if Int.< (m, r) then z1
              else IntInf.quot (IntInf.* (binomM, IntInf.fromInt m),
                                IntInf.fromInt (Int.- (Int.+ (m, 1), r)))
            val ratio =
              if Int.<= (m, r) then Mag.posInf
              else Mag.divide (Mag.mul (rhoMax, Mag.fromInt (Int.+ (m, 1))),
                               magFromIntLower (Int.- (Int.+ (m, 2), r)))
          in
            if Int.>= (m, Int.+ (r, 2)) andalso Mag.compare (ratio, Mag.one) = LESS then
              let
                val tail = Mag.divide (Mag.mul (Mag.fromIntInf binomCur, Mag.pow (rhoMax, Int.+ (m, 1))),
                             Mag.subLower (Mag.one, ratio))
                val sMag = Mag.max (Mag.one, complexMagUpper (Array.sub (accArr, 0)))
              in
                if Mag.compare (tail, Mag.mul (sMag, target)) <> GREATER then
                  ComplexBall.add prec (ComplexBall.addError (Array.sub (accArr, 0), tail), ComplexBall.zero)
                else loop (Int.+ (m, 1), binomCur)
              end
            else loop (Int.+ (m, 1), binomCur)
          end
    in
      loop (1, z1)
    end

  fun distToUnitInterval (y : ComplexBall.t) : Mag.t =
    let
      val re = ComplexBall.re y
      val im = ComplexBall.im y
      val xLo = realLower64 re
      val xHi = realUpper64 re
      val yLo = realAbsLower im
    in
      if not (BigFloat.isFinite xLo) orelse not (BigFloat.isFinite xHi) then Mag.zero
      else if BigFloat.lt (xHi, BigFloat.zero) then
        complexAbsLower y
      else if BigFloat.gt (xLo, BigFloat.one) then
        complexAbsLower (subComplexPreserving (64, y, ComplexBall.one))
      else yLo
    end

  fun polylogMultBBCCore (prec : int, sList : int list, zList : ComplexBall.t list) : ComplexBall.t =
    let
      (* Generalized Akhilesh / BBC recursion over alphabet X *)
      val r = List.length sList
      val kTotal = List.foldl Int.+ 0 sList
      val wp0 = workPrec (prec, Int.+ (32, Int.* (2, kTotal)))
      fun buildPrefixes (zs, prod, acc) =
        case zs of
          [] => List.rev acc
        | zj :: rest =>
            let
              val pNext = ComplexBall.mul wp0 (prod, zj)
            in
              buildPrefixes (rest, pNext, ComplexBall.inv wp0 pNext :: acc)
            end
      val yList = buildPrefixes (zList, ComplexBall.one, [])
      val kTotal = List.foldl Int.+ 0 sList
      (* Assign integer symbol IDs: 0 for zero, 1 for one, 2.. for distinct y_i *)
      val symVals : ComplexBall.t list ref = ref [ComplexBall.zero, ComplexBall.one]
      fun internVal y =
        if ComplexBall.isZero y then 0
        else if ComplexBall.eq (y, ComplexBall.one) = RealBall.SurelyTrue then 1
        else
          let
            fun find (idx, []) =
                  let
                    val id = List.length (!symVals)
                  in
                    symVals := (!symVals) @ [y];
                    id
                  end
              | find (idx, v :: vs) =
                  if ComplexBall.eq (y, v) = RealBall.SurelyTrue then idx
                  else find (Int.+ (idx, 1), vs)
          in
            find (0, !symVals)
          end
      val symIds = ref ([] : int list)
      val eSyms =
        List.concat (ListPair.map (fn (si, yi) =>
          let
            val id = internVal yi
          in
            symIds := id :: (!symIds);
            List.tabulate (Int.- (si, 1), fn _ => 0) @ [id]
          end) (sList, yList))
      val symIdList = List.rev (!symIds)
      val xVec = Vector.fromList (!symVals)
      val mAlpha = Vector.length xVec
      (* Convergence rate check *)
      val xCost = Array.array (mAlpha, 0.0)
      val yCost = Array.array (mAlpha, 0.0)
      val () =
        let
          fun fill i =
            if Int.>= (i, mAlpha) then ()
            else
              let
                val xi = Vector.sub (xVec, i)
                val xc =
                  if i = 1 then 0.0
                  else
                    let
                      val d = Mag.toReal (complexAbsLower (subComplexPreserving (64, ComplexBall.one, xi)))
                    in
                      if d <= 0.0 then 100.0 else Real.~ (Math.ln d / ln2Lower)
                    end
                val yc =
                  if i = 0 then 0.0
                  else
                    let
                      val d = Mag.toReal (complexAbsLower xi)
                    in
                      if d <= 0.0 then 100.0 else Real.~ (Math.ln d / ln2Lower)
                    end
              in
                Array.update (xCost, i, xc);
                Array.update (yCost, i, yc);
                fill (Int.+ (i, 1))
              end
        in
          fill 0
        end
      val zRate =
        let
          fun maxPair (i, cur) =
            if Int.>= (i, mAlpha) then cur
            else
              let
                fun inner (j, c) =
                  if Int.>= (j, mAlpha) then c
                  else inner (Int.+ (j, 1), Real.max (c, Array.sub (xCost, i) + Array.sub (yCost, j)))
              in
                maxPair (Int.+ (i, 1), inner (0, cur))
              end
        in
          maxPair (0, 0.0)
        end
    in
      if zRate >= 1.9 then ComplexBall.indeterminate
      else
        let
          val bitprec = Int.+ (prec, Int.+ (64, Int.* (2, kTotal)))
          val n = Int.+ (1, Real.ceil (Real.fromInt bitprec / (2.0 - zRate)))
          val wp = workPrec (prec, Int.+ (Real.ceil ((zRate + 0.55) * Real.fromInt n), Int.+ (64, Int.* (2, kTotal))))
          val symArrW = Array.fromList (!symVals)
          val () =
            let
              fun buildFull (zs, prod, acc) =
                case zs of
                  [] => List.rev acc
                | zj :: rest =>
                    let
                      val pNext = ComplexBall.mul wp (prod, zj)
                    in
                      buildFull (rest, pNext, ComplexBall.inv wp pNext :: acc)
                    end
              val yListW = buildFull (zList, ComplexBall.one, [])
            in
              ListPair.app (fn (id, yiW) => Array.update (symArrW, id, yiW)) (symIdList, yListW)
            end
          val xVec = Vector.tabulate (Array.length symArrW, fn i => Array.sub (symArrW, i))
          val (ibin, ibin1, bTail, b1Tail) = mzvBinomInvVecs (wp, n)
          val ibinC = Vector.map ComplexBall.fromRealBall ibin
          val ibin1C = Vector.map ComplexBall.fromRealBall ibin1
          val zeroErrV = Vector.tabulate (Int.+ (n, 2), fn _ => Mag.zero)
          val pab = powTableReal (wp, n, kTotal)
          val nLo = magFromIntLower n
          val threeHalves = Mag.fromReal 1.5
          (* Fill length-1 vectors for symbols >= 2, returning (vec, errVec, tailAtN, maxRho) *)
          fun fillLen1 (y : ComplexBall.t) : ComplexBall.t vector * Mag.t vector * Mag.t * Mag.t =
            let
              val distY = distToUnitInterval y
              val y1 = ComplexBall.sub wp (ComplexBall.mul2Exp (y, z1), ComplexBall.one)
              val y3 = ComplexBall.mul wp (y, ComplexBall.sub wp (ComplexBall.one, y))
              val y3Lo = complexAbsLower y3
              val y3Hi = complexMagUpper y3
              val arr = Array.array (Int.+ (n, 2), ComplexBall.zero)
              val eArr = Array.array (Int.+ (n, 2), Mag.zero)
            in
              if Mag.isZero distY then (Vector.fromList [], zeroErrV, Mag.posInf, Mag.posInf)
              else if Mag.compare (y3Lo, Mag.one) = GREATER then
                let
                  val y2 = ComplexBall.inv wp y3
                  val y2Mag = complexMagUpper y2
                  val bBound = Mag.divide (Mag.mul2Exp (b1Tail, z1), distY)
                  val () = Array.update (eArr, Int.+ (n, 1), bBound)
                  fun back m =
                    if Int.< (m, 1) then ()
                    else
                      let
                        val vNext = Array.sub (arr, Int.+ (m, 1))
                        val c = ComplexBall.mul wp (y2, ComplexBall.sub wp (vNext,
                                  ComplexBall.mul wp (y1, Vector.sub (ibin1C, Int.+ (m, 1)))))
                      in
                        Array.update (arr, m, c);
                        Array.update (eArr, m, Mag.mul (y2Mag, Array.sub (eArr, Int.+ (m, 1))));
                        back (Int.- (m, 1))
                      end
                  val () = back n
                in
                  (Vector.tabulate (Int.+ (n, 2), fn i => Array.sub (arr, i)),
                   Vector.tabulate (Int.+ (n, 2), fn i => Array.sub (eArr, i)),
                   bBound, Mag.max (Mag.one, y2Mag))
                end
              else
                let
                  val v1 = ComplexElem.ln wp (ComplexBall.divide wp (y, ComplexBall.sub wp (y, ComplexBall.one)))
                  val () = Array.update (arr, 1, v1)
                  fun fwd m =
                    if Int.>= (m, n) then ()
                    else
                      let
                        val vm = Array.sub (arr, m)
                        val vNext = ComplexBall.add wp (ComplexBall.mul wp (y3, vm),
                                      ComplexBall.mul wp (y1, Vector.sub (ibin1C, Int.+ (m, 1))))
                      in
                        Array.update (arr, Int.+ (m, 1), vNext);
                        fwd (Int.+ (m, 1))
                      end
                  val () = fwd 1
                  val bBound = Mag.divide (Mag.mul2Exp (b1Tail, z1), distY)
                  val () = Array.update (eArr, Int.+ (n, 1), bBound)
                  val _ = y3Hi
                in
                  (Vector.tabulate (Int.+ (n, 2), fn i => Array.sub (arr, i)),
                   Vector.tabulate (Int.+ (n, 2), fn i => Array.sub (eArr, i)),
                   bBound, Mag.one)
                end
            end
          fun symKey xs = String.concatWith "," (List.map Int.toString xs)
          val memo : (string * (ComplexBall.t vector * Mag.t vector * Mag.t * Mag.t)) list ref = ref []
          fun lookup k =
            case List.find (fn (ky, _) => ky = k) (!memo) of
              SOME (_, v) => SOME v
            | NONE => NONE
          fun insert (k, v) = (memo := (k, v) :: (!memo); v)
          val () = ignore (insert ("", (ibinC, zeroErrV, bTail, Mag.one)))
          val () = ignore (insert ("0", (ibin1C, zeroErrV, b1Tail, Mag.one)))
          val () = ignore (insert ("1", (ibin1C, zeroErrV, b1Tail, Mag.one)))
          fun initSyms i =
            if Int.>= (i, mAlpha) then ()
            else (ignore (insert (Int.toString i, fillLen1 (Vector.sub (xVec, i))));
                  initSyms (Int.+ (i, 1)))
          val () = initSyms 2
          fun splitGen (w : int list) =
            let
              val v = Vector.fromList w
              val s = Vector.length v
            in
              if s = 2 then ([], [Vector.sub (v, 0)], [Vector.sub (v, 1)], 1, 1)
              else
                let
                  fun findA j =
                    if Int.> (j, Int.- (s, 2)) then Int.- (s, 1)
                    else if Vector.sub (v, j) <> 1 then j
                    else findA (Int.+ (j, 1))
                  fun findB j =
                    if Int.< (j, 1) then Int.- (s, 1)
                    else if Vector.sub (v, j) <> 0 then Int.- (Int.- (s, 1), j)
                    else findB (Int.- (j, 1))
                  val a = findA 1
                  val b = findB (Int.- (s, 2))
                  val wmid =
                    if Int.< (Int.+ (a, b), s) then
                      List.tabulate (Int.- (Int.- (s, b), a), fn i => Vector.sub (v, Int.+ (a, i)))
                    else []
                  val ones = List.tabulate (Int.- (a, 1), fn _ => 1)
                  val zeros = List.tabulate (Int.- (b, 1), fn _ => 0)
                  val wini = [Vector.sub (v, 0)] @ ones @ wmid
                  val wfin = wmid @ zeros @ [Vector.sub (v, Int.- (s, 1))]
                in
                  (wmid, wini, wfin, a, b)
                end
            end
          fun solve w =
            let
              val key = symKey w
            in
              case lookup key of
                SOME res => res
              | NONE =>
                  let
                    val (wmid, wini, wfin, a, b) = splitGen w
                    val x0Id = List.hd w
                    val xsId = List.last w
                    val x0 = Vector.sub (xVec, x0Id)
                    val xs = Vector.sub (xVec, xsId)
                    val (midV, midEV, midB, midRho) = solve wmid
                    val (iniV, iniEV, iniB, iniRho) = solve wini
                    val (finV, finEV, finB, finRho) = solve wfin
                    val xIs0 = (x0Id = 0)
                    val xy1 =
                      if xIs0 then ComplexBall.inv wp xs
                      else ComplexBall.inv wp (ComplexBall.mul wp (ComplexBall.sub wp (ComplexBall.one, x0), xs))
                    val xy1Mag = complexMagUpper xy1
                    val maxRho = Mag.max (xy1Mag, Mag.max (midRho, Mag.max (iniRho, finRho)))
                    val tailDen = Mag.subLower (Mag.one, Mag.divide (maxRho, Mag.fromInt 4))
                  in
                    if Mag.isInf midB orelse Mag.isInf iniB orelse Mag.isInf finB orelse
                       not (ComplexBall.isFinite xy1) orelse Mag.isZero tailDen then
                      insert (key, (Vector.fromList [], zeroErrV, Mag.posInf, Mag.posInf))
                    else
                      let
                        val arr = Array.array (Int.+ (n, 2), ComplexBall.zero)
                        val eArr = Array.array (Int.+ (n, 2), Mag.zero)
                        val stepB = Mag.mul (xy1Mag,
                                      Mag.add (Mag.divide (iniB, magPowLower (nLo, b)),
                                        Mag.add (Mag.divide (finB, magPowLower (nLo, a)),
                                                 Mag.divide (midB, magPowLower (nLo, Int.+ (a, b))))))
                        val tailOut = Mag.divide (Mag.mul (threeHalves, stepB), tailDen)
                        val () = Array.update (eArr, Int.+ (n, 1), tailOut)
                        fun back m =
                          if Int.< (m, 1) then ()
                          else
                            let
                              val vPart =
                                if m = 1 then
                                  let
                                    val t = Vector.sub (iniV, 2)
                                    val u = ComplexBall.add wp (Vector.sub (finV, 2), Vector.sub (midV, 2))
                                  in
                                    if xIs0 then ComplexBall.add wp (t, u) else ComplexBall.sub wp (t, u)
                                  end
                                else
                                  let
                                    val pm = Vector.sub (pab, m)
                                    val t = ComplexBall.scale wp (Vector.sub (pm, a), Vector.sub (iniV, Int.+ (m, 1)))
                                    val u = ComplexBall.add wp
                                              (ComplexBall.scale wp (Vector.sub (pm, b), Vector.sub (finV, Int.+ (m, 1))),
                                               Vector.sub (midV, Int.+ (m, 1)))
                                    val num = if xIs0 then ComplexBall.add wp (t, u) else ComplexBall.sub wp (t, u)
                                  in
                                    ComplexBall.divide wp (num, ComplexBall.fromRealBall (Vector.sub (pm, Int.+ (a, b))))
                                  end
                              val vErr =
                                if m = 1 then
                                  Mag.add (Vector.sub (iniEV, 2),
                                    Mag.add (Vector.sub (finEV, 2), Vector.sub (midEV, 2)))
                                else
                                  let
                                    val invM = Mag.inv (magFromIntLower m)
                                  in
                                    Mag.add (Mag.mul (Vector.sub (iniEV, Int.+ (m, 1)), Mag.pow (invM, b)),
                                      Mag.add (Mag.mul (Vector.sub (finEV, Int.+ (m, 1)), Mag.pow (invM, a)),
                                               Mag.mul (Vector.sub (midEV, Int.+ (m, 1)), Mag.pow (invM, Int.+ (a, b)))))
                                  end
                            in
                              Array.update (arr, m, ComplexBall.mul wp (xy1, ComplexBall.add wp (Array.sub (arr, Int.+ (m, 1)), vPart)));
                              Array.update (eArr, m, Mag.mul (xy1Mag, Mag.add (Array.sub (eArr, Int.+ (m, 1)), vErr)));
                              back (Int.- (m, 1))
                            end
                        val () = back n
                        val _ = r
                      in
                        insert (key, (Vector.tabulate (Int.+ (n, 2), fn i => Array.sub (arr, i)),
                                      Vector.tabulate (Int.+ (n, 2), fn i => Array.sub (eArr, i)),
                                      tailOut, maxRho))
                      end
                  end
            end
          val (vecOut, errVecOut, errB, _) = solve eSyms
        in
          if Vector.length vecOut = 0 orelse Mag.isInf errB orelse Mag.isInf (Vector.sub (errVecOut, 1)) then
            ComplexBall.indeterminate
          else
            ComplexBall.add prec (ComplexBall.addError (Vector.sub (vecOut, 1), Vector.sub (errVecOut, 1)), ComplexBall.zero)
        end
    end

  fun polylogMultBBC (prec : int, sList : int list, zList : ComplexBall.t list) : ComplexBall.t =
    let
      fun midPt z =
        ComplexBall.rect
          (RealBall.fromMidRad (RealBall.mid (ComplexBall.re z), Mag.zero),
           RealBall.fromMidRad (RealBall.mid (ComplexBall.im z), Mag.zero))
      val zMidList = List.map midPt zList
      fun prefixProds (zs, prod, acc) =
        case zs of
          [] => List.rev acc
        | z :: rest =>
            let
              val p = ComplexBall.mul prec (prod, z)
            in
              prefixProds (rest, p, p :: acc)
            end
      val pOrig = prefixProds (zList, ComplexBall.one, [])
      val pMid = prefixProds (zMidList, ComplexBall.one, [])
      val pMaxAll = List.foldl (fn (p, m) => Mag.max (m, complexMagUpper p)) Mag.zero pOrig
      val oneMinusMax = Mag.subLower (Mag.one, pMaxAll)
    in
      if Mag.isZero oneMinusMax then
        polylogMultBBCCore (prec, sList, zList)
      else
        let
          val midRes = polylogMultBBCCore (prec, sList, zMidList)
        in
          if not (ComplexBall.isFinite midRes) then ComplexBall.indeterminate
          else
            let
              val oneMinusPs = List.map (fn p => Mag.subLower (Mag.one, complexMagUpper p)) pOrig
              val allProd = List.foldl (fn (d, acc) => Mag.divide (acc, d)) Mag.one oneMinusPs
              fun sumLip (po, pm, omp, acc) =
                case (po, pm, omp) of
                  ([], [], []) => acc
                | (p1 :: poR, m1 :: pmR, d1 :: ompR) =>
                    let
                      val dp = complexMagUpper (ComplexBall.sub 64 (p1, m1))
                      val term = Mag.mul (dp, Mag.divide (allProd, d1))
                    in
                      sumLip (poR, pmR, ompR, Mag.add (acc, term))
                    end
                | _ => acc
              val lipErr = sumLip (pOrig, pMid, oneMinusPs, Mag.zero)
            in
              ComplexBall.add prec (ComplexBall.addError (midRes, lipErr), ComplexBall.zero)
            end
        end
    end

  fun polylogMult (prec : int) (sList : int list, zList : ComplexBall.t list) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if List.length sList <> List.length zList then
        MathError.raiseError (MathError.DimensionMismatch, "SpecialBall.polylogMult",
          "sList and zList must have equal length")
      else if List.null sList then ComplexBall.one
      else if not (List.all ComplexBall.isFinite zList) then ComplexBall.indeterminate
      else if List.exists ComplexBall.isZero zList then ComplexBall.zero
      else if List.exists (fn s => Int.< (s, 1)) sList then ComplexBall.indeterminate
      else
        case (sList, zList) of
          ([s1], [z1v]) => polylogComplex prec (ComplexBall.fromInt s1, z1v)
        | _ =>
            let
              val s1 = List.hd sList
              val z1v = List.hd zList
            in
              if s1 = 1 andalso ComplexBall.contains (z1v, ComplexBall.one) then ComplexBall.indeterminate
              else if List.all (fn z => ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue) zList then
                if Int.< (s1, 2) then ComplexBall.indeterminate
                else ComplexBall.fromRealBall (zetaMult prec sList)
              else
                let
                  val wp = workPrec (prec, 0)
                  fun prefixMax (zs, prod, curMax) =
                    case zs of
                      [] => curMax
                    | z :: rest =>
                        let
                          val pNext = ComplexBall.mul wp (prod, z)
                        in
                          prefixMax (rest, pNext, Mag.max (curMax, complexMagUpper pNext))
                        end
                  val rhoMax = prefixMax (zList, ComplexBall.one, Mag.zero)
                in
                  if Mag.compare (rhoMax, Mag.fromReal 0.8) <> GREATER then
                    polylogMultDirect (prec, sList, zList, rhoMax)
                  else if Mag.compare (rhoMax, Mag.one) = GREATER then
                    ComplexBall.indeterminate
                  else
                    let
                      val bbc = polylogMultBBC (prec, sList, zList)
                    in
                      if ComplexBall.isFinite bbc then bbc
                      else if Mag.compare (rhoMax, Mag.fromReal 0.96) <> GREATER then
                        polylogMultDirect (prec, sList, zList, rhoMax)
                      else ComplexBall.indeterminate
                    end
                end
            end
    end

  (* 5. Inverse Mellin transforms of Gamma products (Dokchitser/Molin kernels) *)

  type gamma_mellin_data = {
    gammaShifts : ComplexBall.t list,
    derivOrder : int,
    initPrec : int,
    asympCache : (ComplexBall.t vector * int) option ref,
    cd : RealBall.t,
    a2 : ComplexBall.t
  }

  fun mellinAsympCoeffs (wp : int, vga : ComplexBall.t list, m : int, nLim : int) : ComplexBall.t vector =
    let
      val d = List.length vga
      val isEasy =
        d = 1 orelse
        (d = 2 andalso
         let
           val diff = ComplexBall.sub 64 (List.nth (vga, 0), List.nth (vga, 1))
         in
           ComplexBall.eq (diff, ComplexBall.one) = RealBall.SurelyTrue orelse
           ComplexBall.eq (diff, ComplexBall.neg ComplexBall.one) = RealBall.SurelyTrue
         end)
      val nMax = Int.max (1, Int.+ (nLim, m))
      val mArr = Array.array (Int.+ (nMax, 1), ComplexBall.zero)
      val () = Array.update (mArr, 0, ComplexBall.one)
      val _ =
        if isEasy then 1
        else
          let
            val s1 = List.foldl (fn (a, acc) => ComplexBall.add wp (acc, a)) ComplexBall.zero vga
            val dB = ComplexBall.fromInt d
            (* pol(X) = prod (X + d * a_j - s1) = sum_{j=0}^d sm[j] * X^(d - j) *)
            val sm = Array.array (Int.+ (d, 1), ComplexBall.zero)
            val () = Array.update (sm, 0, ComplexBall.one)
            val () = List.app (fn aj =>
              let
                val r = ComplexBall.sub wp (ComplexBall.mul wp (dB, aj), s1)
                fun upd j =
                  if Int.< (j, 1) then ()
                  else (Array.update (sm, j, ComplexBall.add wp (Array.sub (sm, j),
                                               ComplexBall.mul wp (r, Array.sub (sm, Int.- (j, 1)))));
                        upd (Int.- (j, 1)))
              in
                upd d
              end) vga
            (* smd[p][k] for p = 2..d, k = 0..p *)
            val smd = Array.tabulate (Int.+ (d, 1), fn p =>
              if p < 2 then Array.fromList []
              else
                let
                  val c = Array.array (Int.+ (p, 1), ComplexBall.zero)
                  val () = Array.update (c, 0, Array.sub (sm, p))
                  val bigD = Int.- (d, p)
                  fun fill (k, aProd) =
                    if Int.> (k, p) then ()
                    else
                      let
                        val aNext = IntInf.* (aProd, IntInf.fromInt (Int.+ (bigD, k)))
                      in
                        Array.update (c, k, ComplexBall.mul wp (Array.sub (sm, Int.- (p, k)),
                                              ComplexBall.fromIntInf aNext));
                        fill (Int.+ (k, 1), aNext)
                      end
                in
                  fill (1, z1);
                  c
                end)
            (* se(y) = sinh(sqrt(y))/sqrt(y) mod y^(d/2 + 1) *)
            val yLen = Int.+ (Int.quot (d, 2), 2)
            val seList =
              let
                fun build (j, fact, acc) =
                  if Int.>= (j, yLen) then List.rev acc
                  else
                    let
                      val nextF = if j = 0 then z1 else IntInf.* (fact, IntInf.fromInt (Int.* (Int.* (2, j), Int.+ (Int.* (2, j), 1))))
                    in
                      build (Int.+ (j, 1), nextF,
                             ComplexBall.fromRational wp (Rational.make (z1, nextF)) :: acc)
                    end
              in
                build (0, z1, [])
              end
            val seSer = BallSeries.complexFromList seList
            val vsinh = Array.array (Int.+ (d, 1), BallSeries.complexConst ComplexBall.one)
            val () =
              let
                fun fill k =
                  if Int.> (k, d) then ()
                  else (Array.update (vsinh, k, BallSeries.complexMul wp (yLen, Array.sub (vsinh, Int.- (k, 1)), seSer));
                        fill (Int.+ (k, 1)))
              in
                fill 1
              end
            val twoD = ComplexBall.fromInt (Int.* (2, d))
            val vd = Array.array (Int.+ (d, 1), ComplexBall.one)
            val () =
              let
                fun fill p =
                  if Int.> (p, d) then ()
                  else (Array.update (vd, p, ComplexBall.mul wp (Array.sub (vd, Int.- (p, 1)), twoD));
                        fill (Int.+ (p, 1)))
              in
                fill 1
              end
            fun vp (p, cVal) =
              let
                val cB = ComplexBall.fromInt cVal
                val ve = Array.array (Int.+ (p, 1), ComplexBall.one)
                val () =
                  let
                    fun fill j =
                      if Int.> (j, p) then ()
                      else (Array.update (ve, j, ComplexBall.divide wp (ComplexBall.mul wp (Array.sub (ve, Int.- (j, 1)), cB),
                                                   ComplexBall.fromInt j));
                            fill (Int.+ (j, 1)))
                  in
                    fill 1
                  end
                val smdP = Array.sub (smd, p)
                val shSer = Array.sub (vsinh, Int.- (d, p))
                fun sumM (mm, acc) =
                  if Int.> (mm, p) then acc
                  else
                    let
                      val cm = Array.sub (smdP, mm)
                    in
                      if ComplexBall.isZero cm then sumM (Int.+ (mm, 1), acc)
                      else
                        let
                          val halfM = Int.quot (mm, 2)
                          fun sumK (k, tAcc) =
                            if Int.> (k, halfM) then tAcc
                            else
                              let
                                val term = ComplexBall.mul wp (Array.sub (ve, Int.- (mm, Int.* (2, k))),
                                             BallSeries.complexCoeff (shSer, k))
                              in
                                sumK (Int.+ (k, 1), ComplexBall.add wp (tAcc, term))
                              end
                          val t = sumK (1, Array.sub (ve, mm))
                        in
                          sumM (Int.+ (mm, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (cm, t)))
                        end
                    end
              in
                sumM (1, Array.sub (smdP, 0))
              end
            fun fillM n0 =
              if Int.> (n0, nMax) then ()
              else
                let
                  val ld = Int.min (d, Int.+ (n0, 1))
                  fun sumP (p, acc) =
                    if Int.> (p, ld) then acc
                    else
                      let
                        val z = vp (p, Int.- (Int.+ (Int.* (2, n0), 1), p))
                        val term = ComplexBall.mul wp (ComplexBall.divide wp (z, Array.sub (vd, p)),
                                     Array.sub (mArr, Int.- (Int.+ (n0, 1), p)))
                      in
                        sumP (Int.+ (p, 1), ComplexBall.add wp (acc, term))
                      end
                  val v = ComplexBall.divide wp (sumP (2, ComplexBall.zero), ComplexBall.fromInt (Int.~ n0))
                in
                  Array.update (mArr, n0, v);
                  fillM (Int.+ (n0, 1))
                end
            val () = fillM 1
          in
            1
          end
      (* Apply m derivative steps: M[n+1] -= M[n] * (A - n/d) *)
      val s1Total = List.foldl (fn (a, acc) => ComplexBall.add wp (acc, a)) ComplexBall.zero vga
      val twoD_C = ComplexBall.fromInt (Int.* (2, d))
      val aInit = ComplexBall.divide wp (ComplexBall.add wp (ComplexBall.fromInt (Int.- (1, d)), s1Total), twoD_C)
      val aAdd = ComplexBall.fromRational wp (Rational.make (IntInf.fromInt (Int.- (2, d)), IntInf.fromInt (Int.* (2, d))))
      fun derivStep (i, aCur) =
        if Int.> (i, m) then ()
        else
          let
            fun upd n =
              if Int.< (n, 0) then ()
              else
                let
                  val factor = ComplexBall.sub wp (aCur,
                                 ComplexBall.fromRational wp (Rational.make (IntInf.fromInt n, IntInf.fromInt d)))
                  val delta = ComplexBall.mul wp (Array.sub (mArr, n), factor)
                in
                  Array.update (mArr, Int.+ (n, 1), ComplexBall.sub wp (Array.sub (mArr, Int.+ (n, 1)), delta));
                  upd (Int.- (n, 1))
                end
          in
            upd (Int.- (nMax, 1));
            derivStep (Int.+ (i, 1), ComplexBall.add wp (aCur, aAdd))
          end
      val () = derivStep (1, aInit)
    in
      Vector.tabulate (Int.+ (nLim, 1), fn i => Array.sub (mArr, i))
    end

  fun gammaMellinInvD1 (prec : int, a1 : ComplexBall.t, t : ComplexBall.t, m : int) : ComplexBall.t =
    let
      val wp = workPrec (prec, Int.* (2, m))
      val piC = ComplexBall.fromRealBall (RealConst.pi wp)
      val len = Int.+ (m, 1)
    in
      if ComplexBall.containsZero t then
        if ComplexBall.isZero t then
          case complexExactRealInt a1 of
            SOME k =>
              if IntInf.< (k, z0) then ComplexBall.indeterminate
              else
                let
                  val tJet = BallSeries.complexFromList [ComplexBall.zero, ComplexBall.one]
                  val tPow =
                    if IntInf.> (k, IntInf.fromInt m) then BallSeries.complexZero
                    else
                      let
                        val kInt = IntInf.toInt k
                      in
                        BallSeries.complexFromList (List.tabulate (kInt, fn _ => ComplexBall.zero) @ [ComplexBall.one])
                      end
                  val expArg = BallSeries.complexScale wp (ComplexBall.neg piC,
                                 BallSeries.complexMul wp (len, tJet, tJet))
                  val expJet = BallSeries.complexExp wp (len, expArg)
                  val fullJet = BallSeries.complexMul wp (len, tPow, expJet)
                  val cm = BallSeries.complexCoeff (fullJet, m)
                  val scale = RealBall.fromIntInf (IntInf.* (z2, factIntInf m))
                in
                  ComplexBall.scale prec (scale, cm)
                end
          | NONE => ComplexBall.indeterminate
        else ComplexBall.indeterminate
      else
        let
          val tPow = ComplexElem.pow wp (t, a1)
          val expT2 = ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.neg piC, ComplexBall.sqr wp t))
          val baseVal = ComplexBall.mul2Exp (ComplexBall.mul wp (tPow, expT2), z1)
        in
          if m = 0 then ComplexBall.add prec (baseVal, ComplexBall.zero)
          else
            let
              (* (t + eps)^a1 * exp(-pi*(t + eps)^2) = baseVal * exp(a1 * ln(1 + eps/t) - pi*(2*t*eps + eps^2)) *)
              val invT = ComplexBall.inv wp t
              val logArg = BallSeries.complexFromList [ComplexBall.one, invT]
              val lnJet = BallSeries.complexLn wp (len, logArg)
              val t2Jet = BallSeries.complexFromList [ComplexBall.zero, ComplexBall.mul2Exp (t, z1), ComplexBall.one]
              val expArg = BallSeries.complexSub wp (BallSeries.complexScale wp (a1, lnJet),
                             BallSeries.complexScale wp (piC, t2Jet))
              val jet = BallSeries.complexExp wp (len, expArg)
              val cm = BallSeries.complexCoeff (jet, m)
              val mFact = RealBall.fromIntInf (factIntInf m)
            in
              ComplexBall.mul prec (baseVal, ComplexBall.scale wp (mFact, cm))
            end
        end
    end

  fun gammaMellinInvD2 (prec : int, a1 : ComplexBall.t, a2 : ComplexBall.t, t : ComplexBall.t, m : int) : ComplexBall.t =
    if ComplexBall.containsZero t then ComplexBall.indeterminate
    else
      let
        val wp = workPrec (prec, Int.* (2, m))
        val twoPiC = ComplexBall.fromRealBall (RealConst.tau wp)
        val u0 = ComplexBall.mul wp (twoPiC, t)
        val nu = ComplexBall.mul2Exp (subComplexPreserving (wp, a1, a2), IntInf.~ z1)
        val avgA = ComplexBall.mul2Exp (ComplexBall.add wp (a1, a2), IntInf.~ z1)
        val k0 = besselKComplex wp (nu, u0)
      in
        if m = 0 then
          let
            val tPow = ComplexElem.pow wp (t, avgA)
          in
            ComplexBall.mul2Exp (ComplexBall.mul prec (tPow, k0), z2)
          end
        else
          let
            val k1 = besselKComplex wp (ComplexBall.add wp (nu, ComplexBall.one), u0)
            val cArr = Array.array (Int.+ (m, 1), ComplexBall.zero)
            val () = Array.update (cArr, 0, k0)
            val () = Array.update (cArr, 1, ComplexBall.sub wp (ComplexBall.divide wp (ComplexBall.mul wp (nu, k0), u0), k1))
            val u02 = ComplexBall.sqr wp u0
            val u02PlusNu2 = ComplexBall.add wp (u02, ComplexBall.sqr wp nu)
            val twoU0 = ComplexBall.mul2Exp (u0, z1)
            fun fill j =
              if Int.> (j, Int.- (m, 2)) then ()
              else
                let
                  val j1 = Int.+ (j, 1)
                  val j2 = Int.+ (j, 2)
                  val tA = ComplexBall.mul wp (ComplexBall.mul wp (u0, ComplexBall.fromInt (Int.* (j1, Int.+ (Int.* (2, j), 1)))),
                             Array.sub (cArr, j1))
                  val tB = ComplexBall.mul wp (ComplexBall.sub wp (ComplexBall.fromInt (Int.* (j, j)), u02PlusNu2),
                             Array.sub (cArr, j))
                  val tC = if j >= 1 then ComplexBall.mul wp (twoU0, Array.sub (cArr, Int.- (j, 1))) else ComplexBall.zero
                  val tD = if j >= 2 then Array.sub (cArr, Int.- (j, 2)) else ComplexBall.zero
                  val rhs = ComplexBall.sub wp (ComplexBall.add wp (tC, tD), ComplexBall.add wp (tA, tB))
                  val den = ComplexBall.mul wp (u02, ComplexBall.fromInt (Int.* (j2, j1)))
                in
                  Array.update (cArr, j2, ComplexBall.divide wp (rhs, den));
                  fill j1
                end
            val () = fill 0
            val len = Int.+ (m, 1)
            (* Convert eps = 2*pi*dt *)
            fun scalePow (j, pPow, acc) =
              if Int.> (j, m) then BallSeries.complexFromList (List.rev acc)
              else scalePow (Int.+ (j, 1), ComplexBall.mul wp (pPow, twoPiC),
                     ComplexBall.mul wp (pPow, Array.sub (cArr, j)) :: acc)
            val kJet = scalePow (0, ComplexBall.one, [])
            val tPow = ComplexElem.pow wp (t, avgA)
            val logArg = BallSeries.complexFromList [ComplexBall.one, ComplexBall.inv wp t]
            val tPowJet = BallSeries.complexScale wp (ComplexBall.mul2Exp (tPow, z2),
                            BallSeries.complexExp wp (len, BallSeries.complexScale wp (avgA, BallSeries.complexLn wp (len, logArg))))
            val prodJet = BallSeries.complexMul wp (len, tPowJet, kJet)
            val cm = BallSeries.complexCoeff (prodJet, m)
          in
            ComplexBall.scale prec (RealBall.fromIntInf (factIntInf m), cm)
          end
      end

  fun evalMellinAsympCore (prec : int, wpEval : int, gammaShifts : ComplexBall.t list,
                           derivOrder : int, t : ComplexBall.t, coeffs : ComplexBall.t vector,
                           cdIn : RealBall.t, a2In : ComplexBall.t, nMax : int) : ComplexBall.t =
    let
      val d = List.length gammaShifts
      val wpM = Int.max (wpEval, prec)
      val zM = ComplexBall.mul wpM (ComplexBall.fromRealBall (RealConst.pi wpM),
                 ComplexElem.pow wpM (t, ComplexBall.fromRational wpM (Rational.make (z2, IntInf.fromInt d))))
      val zMag = complexMagUpper zM
      val zReLo = realAbsLower (ComplexBall.re zM)
      val xLo = realLower64 (ComplexBall.re zM)
    in
      if Mag.isZero zReLo orelse not (BigFloat.isFinite xLo) orelse BigFloat.le (xLo, BigFloat.zero) then
        ComplexBall.indeterminate
      else
        let
          val cd = ComplexBall.fromRealBall (RealBall.add wpM (cdIn, RealBall.zero))
          val tdA = ComplexElem.pow wpM (t, ComplexBall.divide wpM (a2In, ComplexBall.fromInt d))
          val pref0 = ComplexBall.mul wpM (ComplexBall.mul wpM (cd, tdA),
                        ComplexElem.exp wpM (ComplexBall.neg (ComplexBall.mul wpM (ComplexBall.fromInt d, zM))))
          val pref =
            if derivOrder = 0 then pref0
            else ComplexBall.mul wpM (pref0, ComplexBall.powInt wpM (ComplexBall.neg (ComplexBall.mul2Exp (ComplexBall.fromRealBall (RealConst.pi wpM), z1)),
                                                IntInf.fromInt derivOrder))
          val zInv = ComplexBall.inv wpM zM
          val wpBase = workPrec (prec, Int.* (2, derivOrder))
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wpBase, 16))))
          val sumIm = List.foldl (fn (a, acc) => Mag.add (acc, realMagUpper (ComplexBall.im a))) Mag.zero gammaShifts
          (* Paris-Kaminski / Molin sector + Stokes remainder envelope *)
          val secArgZ = Mag.divide (zMag, zReLo)
          val secSq = Mag.sqr secArgZ
          val imExp = Mag.exp (Mag.mul (sumIm, Mag.fromReal piUpper))
          val dzRe = Mag.mulLower (Mag.fromInt d, zReLo)
          fun winMag (n, zPowInv) =
            let
              val jEnd = Int.min (d, Int.- (nMax, n))
              fun loopJ (j, zP, mx) =
                if Int.> (j, jEnd) then mx
                else
                  let
                    val m = complexMagUpper (ComplexBall.mul wpM (Vector.sub (coeffs, Int.+ (n, j)), zP))
                  in
                    loopJ (Int.+ (j, 1), ComplexBall.mul wpM (zP, zInv), Mag.max (mx, m))
                  end
            in
              loopJ (0, zPowInv, Mag.zero)
            end
          fun evalLoop (n, zPowInv, sum, bestWin, bestSum, bestErr, streak) =
            if Int.> (n, nMax) then ComplexBall.addError (bestSum, bestErr)
            else
              let
                val term = ComplexBall.mul wpM (Vector.sub (coeffs, n), zPowInv)
                val wMag = winMag (n, zPowInv)
                val stokes = 2.0 * Math.sqrt (6.283185307179586 * Real.fromInt (Int.max (n, d))) *
                             Real.fromInt (Int.+ (1, derivOrder))
                val qRatio = Mag.toReal (Mag.divide (Mag.fromInt n, dzRe))
                val geomC = 2.0 * Real.fromInt d / Real.max (0.1, 1.0 - Real.min (0.9, qRatio))
                val remScale = Mag.mul (secSq, Mag.mul (imExp, Mag.fromReal (stokes + geomC)))
                val err = Mag.mul (wMag, remScale)
                val nextSum = ComplexBall.add wpM (sum, term)
                val (bW, bS, bE, nextStreak) =
                  if Mag.compare (err, bestErr) = LESS then (wMag, sum, err, 0)
                  else (bestWin, bestSum, bestErr, Int.+ (streak, 1))
              in
                if Int.>= (n, 2) andalso Mag.compare (err, target) <> GREATER then
                  ComplexBall.addError (nextSum, err)
                else if Int.>= (n, Int.quot (nMax, 2)) andalso Int.>= (nextStreak, 3) then
                  ComplexBall.addError (bS, bE)
                else
                  evalLoop (Int.+ (n, 1), ComplexBall.mul wpM (zPowInv, zInv), nextSum, bW, bS, bE, nextStreak)
              end
          val sVal = evalLoop (1, zInv, Vector.sub (coeffs, 0), Mag.posInf, Vector.sub (coeffs, 0), Mag.posInf, 0)
        in
          ComplexBall.mul prec (pref, sVal)
        end
    end

  fun gammaMellinInvAsymp (prec : int) (gammaShifts : ComplexBall.t list, t : ComplexBall.t, derivOrder : int) : ComplexBall.t =
    let
      val () = checkPrec prec
      val d = List.length gammaShifts
    in
      if Int.< (derivOrder, 0) orelse d = 0 orelse
         not (List.all ComplexBall.isFinite gammaShifts) orelse not (ComplexBall.isFinite t) orelse
         ComplexBall.containsZero t then
        ComplexBall.indeterminate
      else if d = 1 then
        gammaMellinInvD1 (prec, List.hd gammaShifts, t, derivOrder)
      else if d = 2 then
        gammaMellinInvD2 (prec, List.nth (gammaShifts, 0), List.nth (gammaShifts, 1), t, derivOrder)
      else
        let
          val wp = workPrec (prec, Int.* (2, derivOrder))
          val t2d = ComplexElem.pow wp (t, ComplexBall.fromRational wp (Rational.make (z2, IntInf.fromInt d)))
          val piC = ComplexBall.fromRealBall (RealConst.pi wp)
          val z = ComplexBall.mul wp (piC, t2d)
          val zMag = complexMagUpper z
          val zLo = complexAbsLower z
          val xLo = realLower64 (ComplexBall.re z)
        in
          if not (BigFloat.isFinite xLo) orelse BigFloat.le (xLo, BigFloat.zero) then
            ComplexBall.indeterminate
          else
            let
              val nOpt = Int.min (300, Int.max (4, Real.floor (Real.fromInt d * Mag.toReal zLo)))
              val wpM = Int.+ (wp, Int.+ (Int.quot (wp, 2), Int.+ (Int.* (2, nOpt), 96)))
              val gsM = List.map (fn a => ComplexBall.add wpM (a, ComplexBall.zero)) gammaShifts
              val coeffs = mellinAsympCoeffs (wpM, gsM, derivOrder, nOpt)
              val s1 = List.foldl (fn (a, acc) => ComplexBall.add wpM (acc, a)) ComplexBall.zero gsM
              val a2 = ComplexBall.add wpM (ComplexBall.fromInt (Int.+ (Int.* (derivOrder, Int.- (2, d)), Int.- (1, d))), s1)
              val cd = RealBall.sqrt wpM (RealBall.divide wpM (RealBall.fromIntInf (IntInf.pow (z2, Int.+ (d, 1))),
                         RealBall.fromInt d))
              val asympRes = evalMellinAsympCore (prec, wpM, gsM, derivOrder, t, coeffs, cd, a2, nOpt)
            in
              if ComplexBall.isFinite asympRes andalso
                 (Int.>= (ComplexBall.relAccuracyBits asympRes, Int.- (prec, 16)) orelse
                  Mag.compare (Mag.mul (Mag.fromInt d, zMag), Mag.fromReal 160.0) = GREATER) then
                asympRes
              else
                let
                  val exactRes = mellinSmallEval (prec, gammaShifts, t, derivOrder)
                in
                  if ComplexBall.isFinite exactRes andalso
                     Int.> (ComplexBall.relAccuracyBits exactRes, ComplexBall.relAccuracyBits asympRes) then
                    exactRes
                  else asympRes
                end
            end
        end
    end

  and mellinSmallEval (prec : int, vga : ComplexBall.t list, t : ComplexBall.t, m : int) : ComplexBall.t =
    let
      val d = List.length vga
      val sectorLimit = Real.fromInt d * 0.7853981633974483
      val argMaxT =
        if RealBall.containsZero (ComplexBall.im t) andalso not (RealBall.isPositive (ComplexBall.re t)) then
          if d <= 4 then sectorLimit + 1.0
          else piUpper
        else
          let
            val lnT = ComplexElem.ln 64 t
          in
            if ComplexBall.isFinite lnT then Mag.toReal (realMagUpper (ComplexBall.im lnT))
            else sectorLimit + 1.0
          end
      val decayMargin = sectorLimit - argMaxT
    in
      if not (Real.isFinite decayMargin) orelse decayMargin <= 1e~6 then
        ComplexBall.indeterminate
      else
    let
      val wpBase = workPrec (prec, Int.* (2, m))
      val t2d = ComplexElem.pow wpBase (t, ComplexBall.fromRational wpBase (Rational.make (z2, IntInf.fromInt d)))
      val piZMag = Mag.toReal (Mag.mul (Mag.fromReal piUpper, complexMagUpper t2d))
      val extra = clampCeil (2.0 * Real.fromInt d * piZMag / ln2Lower + Real.fromInt (Int.+ (32, Int.* (4, m))),
                             0, Int.* (4, prec))
      val wp = workPrec (prec, extra)
      val piC = ComplexBall.fromRealBall (RealConst.pi wp)
      val u = ComplexBall.mul wp (ComplexElem.pow wp (piC,
                ComplexBall.fromRational wp (Rational.make (IntInf.fromInt d, z2))), t)
      val uMag = complexMagUpper u
      val s1 = List.foldl (fn (a, acc) => ComplexBall.add wp (acc, a)) ComplexBall.zero vga
      val piA =
        let
          val e = ComplexBall.sub wp (ComplexBall.fromInt (Int.* (m, d)), s1)
        in
          if ComplexBall.isZero e then ComplexBall.one
          else ComplexElem.pow wp (piC, ComplexBall.mul2Exp (e, IntInf.~ z1))
        end
      (* Group vga into mod 2Z classes *)
      val vArr = Vector.fromList vga
      fun evenIntDiff (a, b) : IntInf.int option =
        let
          val diff = subComplexPreserving (64, a, b)
        in
          case complexExactRealInt diff of
            SOME k => if IntInf.rem (k, z2) = z0 then SOME (IntInf.quot (k, z2)) else NONE
          | NONE => NONE
        end
      val classes : (int * ComplexBall.t * (int * int) list) list =
        let
          val used = Array.array (d, false)
          fun build i =
            if Int.>= (i, d) then []
            else if Array.sub (used, i) then build (Int.+ (i, 1))
            else
              let
                val ai = Vector.sub (vArr, i)
                val () = Array.update (used, i, true)
                fun collect j =
                  if Int.>= (j, d) then []
                  else if Array.sub (used, j) then collect (Int.+ (j, 1))
                  else
                    case evenIntDiff (Vector.sub (vArr, j), ai) of
                      SOME k => (Array.update (used, j, true); (j, IntInf.toInt k) :: collect (Int.+ (j, 1)))
                    | NONE => collect (Int.+ (j, 1))
                val members = (i, 0) :: collect (Int.+ (i, 1))
                val kMin = List.foldl (fn ((_, k), mk) => Int.min (k, mk)) 0 members
                val aMin = ComplexBall.add wp (ai, ComplexBall.fromInt (Int.* (2, kMin)))
                val normMembers = List.map (fn (idx, k) => (idx, Int.- (k, kMin))) members
              in
                (i, aMin, normMembers) :: build (Int.+ (i, 1))
              end
        in
          build 0
        end
      (* Choose R > max Re(a_j) + 2 + 2*N such that (-R + Re(a_j))/2 is bounded away from Z *)
      val maxReA = List.foldl (fn (a, mx) =>
        Real.max (mx, BigFloat.toReal (BigFloat.ToPosInf, realUpper64 (ComplexBall.re a)))) 0.0 vga
      val nMin = Int.max (4, Int.+ (clampCeil (1.8 * piZMag, 0, 10000) + Int.quot (wp, d) + 12, m))
      val deltaMin = 1.0 / Real.fromInt (Int.* (2, Int.+ (d, 1)))
      val maxHalfRad = List.foldl (fn (aj, mx) =>
        Real.max (mx, 0.5 * Mag.toReal (RealBall.rad (ComplexBall.re aj)))) 0.0 vga
      fun pickR (rCand, tries) =
        if Int.> (tries, 200) then NONE
        else
          let
            fun minDist [] md = md
              | minDist (aj :: rest) md =
                  let
                    val midRe = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid (ComplexBall.re aj))
                    val radRe = Mag.toReal (RealBall.rad (ComplexBall.re aj))
                    val x = 0.5 * (~rCand + midRe)
                    val f = x - Real.fromInt (Real.round x)
                    val distJ = Real.abs f - 0.5 * radRe
                  in
                    minDist rest (Real.min (md, distJ))
                  end
          in
            if minDist vga 1.0 >= deltaMin * 0.8 then SOME rCand
            else pickR (rCand + deltaMin, Int.+ (tries, 1))
          end
      val rBase = maxReA + 4.0 + Real.fromInt (Int.* (2, nMin))
    in
      if not (Real.isFinite maxHalfRad) orelse maxHalfRad >= 0.4 * deltaMin orelse
         not (Real.isFinite rBase) then
        ComplexBall.indeterminate
      else
        case pickR (rBase, 0) of
          NONE => ComplexBall.indeterminate
        | SOME rContour =>
      let
      val nLimit = clampCeil ((rContour - maxReA) / 2.0, 0, 50000) + 1
      (* Certified Stirling vertical-contour integral bound at Re(s) = -R integrating over y in (-inf, inf) *)
      val contourRem =
        let
          val pi3q = 2.356194490192345
          val sinDelta = Math.sin (3.1415926535897932 * deltaMin * 0.8)
          val logSinInv = Real.~ (Math.ln (Real.max (1e~8, 0.5 * sinDelta)))
          val uR = Mag.toReal uMag
          val lnU = if uR <= 0.0 then ~100.0 else Math.ln uR
          val logProd = List.foldl (fn (aj, acc) =>
            let
              val reA = BigFloat.toReal (BigFloat.ToPosInf, realUpper64 (ComplexBall.re aj))
              val imA = Mag.toReal (realMagUpper (ComplexBall.im aj))
              val xj = 0.5 * (~rContour + reA)
              val wj = 1.0 - xj
              val logStirl = (wj - 0.5) * Math.ln wj - wj + 0.9189385332 - 0.0833333334
            in
              acc + (1.1447298859 - logStirl + logSinInv + pi3q * imA)
            end) 0.0 vga
          val sInt =
            let
              fun sumK (k, cBin, factK, rPow, aPow, acc) =
                if Int.> (k, m) then acc
                else
                  let
                    val term = cBin * rPow * factK / aPow
                  in
                    if k = m then acc + term
                    else
                      let
                        val k1 = Int.+ (k, 1)
                        val cNext = cBin * Real.fromInt (Int.- (m, k)) / Real.fromInt k1
                      in
                        sumK (k1, cNext, factK * Real.fromInt k1, rPow / rContour, aPow * decayMargin, acc + term)
                      end
                  end
              val rPowM = Math.pow (rContour, Real.fromInt m)
            in
              sumK (0, 1.0, 1.0, rPowM, decayMargin, 0.0) / 3.1415926535897932
            end
          val logSInt = if sInt <= 0.0 then 0.0 else Math.ln sInt
          val logU = (~rContour - Real.fromInt m) * lnU
          val expTotal = logProd + logSInt + logU + 0.1
        in
          magExpReal expTotal
        end
      val u2 = ComplexBall.sqr wp u
      val lnU = ComplexElem.ln wp u
      val negLnU = ComplexBall.neg lnU
      fun evalClass (_, aMin, members) =
        let
          val lj = List.length members
          val kOf = Array.array (d, ~1)
          val () = List.app (fn (idx, kj) => Array.update (kOf, idx, kj)) members
          fun gammaJetAt (z0 : ComplexBall.t, len : int) : BallSeries.complex_series =
            let
              val zReLo = realLower64 (ComplexBall.re z0)
              val need =
                if not (BigFloat.isFinite zReLo) then 0
                else if BigFloat.ge (zReLo, BigFloat.one) then 0
                else
                  case safeCeilOpt (BigFloat.sub (64, BigFloat.ToPosInf, BigFloat.one, zReLo)) of
                    NONE => 2000
                  | SOME c =>
                      if IntInf.compare (c, IntInf.fromInt 0) <> GREATER then 0
                      else if IntInf.compare (c, IntInf.fromInt 2000) = GREATER then 2000
                      else IntInf.toInt c
              val z1v = ComplexBall.add wp (z0, ComplexBall.fromInt need)
              val halfC = ComplexBall.fromRational wp (Rational.make (z1, z2))
              val lg0 = lgammaComplex wp z1v
              fun lgCoeffs (j, hPow, factJ, acc) =
                if Int.>= (j, len) then List.rev acc
                else if j = 0 then lgCoeffs (1, halfC, z1, lg0 :: acc)
                else
                  let
                    val pj = polygammaComplex wp (Int.- (j, 1), z1v)
                    val nf = IntInf.* (factJ, IntInf.fromInt j)
                    val c = ComplexBall.divide wp (ComplexBall.mul wp (pj, hPow),
                              ComplexBall.fromRealBall (RealBall.fromIntInf nf))
                  in
                    lgCoeffs (Int.+ (j, 1), ComplexBall.mul wp (hPow, halfC), nf, c :: acc)
                  end
              val g1 = BallSeries.complexExp wp (len, BallSeries.complexFromList (lgCoeffs (0, halfC, z1, [])))
              fun divShift (j, acc) =
                if Int.>= (j, need) then acc
                else
                  let
                    val lin = BallSeries.complexFromList [ComplexBall.add wp (z0, ComplexBall.fromInt j), halfC]
                  in
                    divShift (Int.+ (j, 1), BallSeries.complexDivide wp (len, acc, lin))
                  end
            in
              divShift (0, g1)
            end
          val halfC = ComplexBall.fromRational wp (Rational.make (z1, z2))
          val g1PlusHalfW = gammaJetAt (ComplexBall.one, lj)
          (* Build C_0(w) and initial poleOrder *)
          val (c0, p0) =
            let
              fun foldI (i, cAcc, pAcc) =
                if Int.>= (i, d) then (cAcc, pAcc)
                else
                  let
                    val ki = Array.sub (kOf, i)
                  in
                    if ki = 0 then
                      foldI (Int.+ (i, 1),
                        BallSeries.complexMul wp (lj, cAcc, BallSeries.complexScale wp (twoCBall, g1PlusHalfW)),
                        Int.+ (pAcc, 1))
                    else
                      let
                        val zi = ComplexBall.mul2Exp (subComplexPreserving (wp, Vector.sub (vArr, i), aMin), IntInf.~ z1)
                        val gi = gammaJetAt (zi, lj)
                      in
                        foldI (Int.+ (i, 1), BallSeries.complexMul wp (lj, cAcc, gi), pAcc)
                      end
                  end
            in
              foldI (0, BallSeries.complexConst ComplexBall.one, 0)
            end
          val cMat = Array.tabulate (lj, fn _ => Array.array (Int.+ (nLimit, 1), ComplexBall.zero))
          fun recordCoeffs (n, cn, pOrder) =
            let
              fun loopK k =
                if Int.>= (k, pOrder) then ()
                else (Array.update (Array.sub (cMat, k), n, BallSeries.complexCoeff (cn, Int.- (Int.- (pOrder, 1), k)));
                      loopK (Int.+ (k, 1)))
            in
              loopK 0
            end
          val () = recordCoeffs (0, c0, p0)
          fun stepN (n, cPrev, pPrev) =
            if Int.> (n, nLimit) then ()
            else
              let
                fun applyFactor (i, cAcc, pAcc) =
                  if Int.>= (i, d) then (cAcc, pAcc)
                  else
                    let
                      val ki = Array.sub (kOf, i)
                    in
                      if ki = n then
                        applyFactor (Int.+ (i, 1), BallSeries.complexScale wp (twoCBall, cAcc), Int.+ (pAcc, 1))
                      else
                        let
                          val zi = ComplexBall.sub wp
                                     (ComplexBall.mul2Exp (subComplexPreserving (wp, Vector.sub (vArr, i), aMin), IntInf.~ z1),
                                      ComplexBall.fromInt n)
                          val lin = BallSeries.complexFromList [zi, halfC]
                        in
                          applyFactor (Int.+ (i, 1), BallSeries.complexDivide wp (lj, cAcc, lin), pAcc)
                        end
                    end
                val (cNext, pNext) = applyFactor (0, cPrev, pPrev)
              in
                recordCoeffs (n, cNext, pNext);
                stepN (Int.+ (n, 1), cNext, pNext)
              end
          val () = stepN (1, c0, p0)
          (* Apply m differentiations on u^M sum_k ((-ln u)^k / k!) C_k(u^2) *)
          val curC = Array.tabulate (lj, fn k =>
            Array.tabulate (Int.+ (nLimit, 1), fn n => Array.sub (Array.sub (cMat, k), n)))
          fun diffStep (step, mExp) =
            if Int.> (step, m) then ()
            else
              let
                val nextC = Array.tabulate (lj, fn k =>
                  Array.tabulate (Int.+ (nLimit, 1), fn n =>
                    let
                      val ck = Array.sub (Array.sub (curC, k), n)
                      val dCk = ComplexBall.mul wp (ComplexBall.fromInt (Int.* (2, n)), ck)
                      val t1 = ComplexBall.mul wp (ComplexBall.add wp (mExp, ComplexBall.fromInt (Int.* (2, n))), ck)
                      val t2 = if Int.< (Int.+ (k, 1), lj) then Array.sub (Array.sub (curC, Int.+ (k, 1)), n)
                               else ComplexBall.zero
                      val _ = dCk
                    in
                      ComplexBall.sub wp (t1, t2)
                    end))
                fun copyK k =
                  if Int.>= (k, lj) then ()
                  else
                    let
                      val src = Array.sub (nextC, k)
                      val dst = Array.sub (curC, k)
                      fun cp n = if Int.> (n, nLimit) then () else (Array.update (dst, n, Array.sub (src, n)); cp (Int.+ (n, 1)))
                    in
                      cp 0;
                      copyK (Int.+ (k, 1))
                    end
              in
                copyK 0;
                diffStep (Int.+ (step, 1), ComplexBall.sub wp (mExp, ComplexBall.one))
              end
          val () = diffStep (1, aMin)
          (* Evaluate u^(aMin - m) * sum_{k=0}^{lj-1} ((-ln u)^k / k!) * sum_{n=0}^{nLimit} c[k][n] u^(2n) *)
          fun hornerK (k, acc) =
            if Int.> (k, lj - 1) then acc
            else
              let
                val row = Array.sub (curC, k)
                fun hLoop (n, s) =
                  if Int.< (n, 0) then s
                  else hLoop (Int.- (n, 1), ComplexBall.add wp (Array.sub (row, n), ComplexBall.mul wp (s, u2)))
                val polyVal = hLoop (nLimit, ComplexBall.zero)
                val logPow = ComplexBall.divide wp (ComplexBall.powInt wp (negLnU, IntInf.fromInt k),
                               ComplexBall.fromRealBall (RealBall.fromIntInf (factIntInf k)))
              in
                hornerK (Int.+ (k, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (logPow, polyVal)))
              end
          val uPow = ComplexElem.pow wp (u, ComplexBall.sub wp (aMin, ComplexBall.fromInt m))
        in
          ComplexBall.mul wp (uPow, hornerK (0, ComplexBall.zero))
        end
      val phiVal = List.foldl (fn (cl, acc) => ComplexBall.add wp (acc, evalClass cl)) ComplexBall.zero classes
      val phiBounded = ComplexBall.addError (phiVal, contourRem)
    in
      ComplexBall.mul prec (piA, phiBounded)
    end
    end
    end

  fun gammaMellinInvInit (prec : int) ({gammaShifts : ComplexBall.t list, derivOrder : int}) : gamma_mellin_data =
    let
      val () = checkPrec prec
      val d = List.length gammaShifts
    in
      if Int.< (derivOrder, 0) orelse d = 0 orelse not (List.all ComplexBall.isFinite gammaShifts) then
        MathError.raiseError (MathError.Domain, "SpecialBall.gammaMellinInvInit",
          "invalid gammaShifts or negative derivOrder")
      else
        let
          val wp = workPrec (prec, Int.* (2, derivOrder))
          val nLim = Int.min (300, Int.+ (Int.quot (wp, 2), 32))
          val wpM = Int.+ (wp, Int.+ (Int.quot (wp, 2), Int.+ (Int.* (2, nLim), 96)))
          val gsM = List.map (fn a => ComplexBall.add wpM (a, ComplexBall.zero)) gammaShifts
          val s1 = List.foldl (fn (a, acc) => ComplexBall.add wpM (acc, a)) ComplexBall.zero gsM
          val a2 = ComplexBall.add wpM (ComplexBall.fromInt (Int.+ (Int.* (derivOrder, Int.- (2, d)), Int.- (1, d))), s1)
          val cd =
            if d <= 2 then twoBall
            else RealBall.sqrt wpM (RealBall.divide wpM (RealBall.fromIntInf (IntInf.pow (z2, Int.+ (d, 1))),
                   RealBall.fromInt d))
        in
          {gammaShifts = gammaShifts,
           derivOrder = derivOrder,
           initPrec = prec,
           asympCache = ref NONE,
           cd = cd,
           a2 = a2}
        end
    end

  fun gammaMellinInv (prec : int) (data : gamma_mellin_data, t : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
      val vga = #gammaShifts data
      val m = #derivOrder data
      val d = List.length vga
    in
      if not (ComplexBall.isFinite t) then ComplexBall.indeterminate
      else if d = 1 then gammaMellinInvD1 (prec, List.hd vga, t, m)
      else if d = 2 then gammaMellinInvD2 (prec, List.nth (vga, 0), List.nth (vga, 1), t, m)
      else if ComplexBall.containsZero t then ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, Int.* (2, m))
          val t2d = ComplexElem.pow wp (t, ComplexBall.fromRational wp (Rational.make (z2, IntInf.fromInt d)))
          val piC = ComplexBall.fromRealBall (RealConst.pi wp)
          val z = ComplexBall.mul wp (piC, t2d)
          val zLo = complexAbsLower z
          val xLo = realLower64 (ComplexBall.re z)
        in
          if BigFloat.gt (xLo, BigFloat.zero) andalso
             Mag.compare (Mag.mul (Mag.fromInt d, zLo),
                          Mag.fromReal (Real.fromInt wp * ln2Lower + 24.0)) <> LESS then
            let
              val asympVal =
                if Int.<= (prec, #initPrec data) then
                  let
                    val (coeffs, wpM) =
                      case !(#asympCache data) of
                        SOME pair => pair
                      | NONE =>
                          let
                            val wpInit = workPrec (#initPrec data, Int.* (2, m))
                            val nLimInit = Int.min (300, Int.+ (Int.quot (wpInit, 2), 32))
                            val wpMInit = Int.+ (wpInit, Int.+ (Int.quot (wpInit, 2), Int.+ (Int.* (2, nLimInit), 96)))
                            val gsM = List.map (fn a => ComplexBall.add wpMInit (a, ComplexBall.zero)) vga
                            val cVec = mellinAsympCoeffs (wpMInit, gsM, m, nLimInit)
                            val () = (#asympCache data) := SOME (cVec, wpMInit)
                          in
                            (cVec, wpMInit)
                          end
                    val nLim = Int.- (Vector.length coeffs, 1)
                  in
                    if Int.>= (nLim, 4) then
                      let
                        val dzReal = Real.fromInt d * Mag.toReal zLo
                        val nOpt =
                          if not (Real.isFinite dzReal) orelse dzReal >= Real.fromInt nLim then nLim
                          else Int.max (4, Real.floor dzReal)
                      in
                        evalMellinAsympCore (prec, wpM, vga, m, t, coeffs, #cd data, #a2 data, nOpt)
                      end
                    else
                      gammaMellinInvAsymp prec (vga, t, m)
                  end
                else
                  gammaMellinInvAsymp prec (vga, t, m)
            in
              if ComplexBall.isFinite asympVal andalso Int.>= (ComplexBall.relAccuracyBits asympVal, prec) then
                asympVal
              else
                mellinSmallEval (prec, vga, t, m)
            end
          else
            mellinSmallEval (prec, vga, t, m)
        end
    end

  (* 6. Dedekind eta, Weber functions, thetaNull, ellJacobi, rootsOf1 *)

  fun dedekindEta (prec : int) (tau : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite tau) orelse not (RealBall.isPositive (ComplexBall.im tau)) then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 16)
          val piR = RealConst.pi wp
          val piI = ComplexBall.rect (RealBall.zero, piR)
          val twoPiI = ComplexBall.mul2Exp (piI, z1)
          fun reduce (step, r24, sProd, tauCur) =
            if Int.> (step, 128) orelse not (RealBall.isPositive (ComplexBall.im tauCur)) then
              (0, ComplexBall.indeterminate, ComplexBall.indeterminate)
            else
              case safeRoundIntOpt (RealBall.mid (ComplexBall.re tauCur)) of
                NONE => (0, ComplexBall.indeterminate, ComplexBall.indeterminate)
              | SOME kShift =>
                  let
                    val tauShifted = ComplexBall.sub wp (tauCur, ComplexBall.fromIntInf kShift)
                    val r24New = IntInf.toInt (IntInf.rem (IntInf.+ (IntInf.rem (IntInf.+ (IntInf.fromInt r24, kShift), IntInf.fromInt 24),
                                   IntInf.fromInt 24), IntInf.fromInt 24))
                    val abs2 = RealBall.add 64 (RealBall.sqr 64 (ComplexBall.re tauShifted),
                                                RealBall.sqr 64 (ComplexBall.im tauShifted))
                  in
                    if BigFloat.ge (RealBall.mid abs2, BigFloat.fromRealExact 0.95) andalso
                       BigFloat.ge (realLower64 (ComplexBall.im tauShifted), BigFloat.fromRealExact 0.5) then
                      (r24New, sProd, tauShifted)
                    else
                      let
                        val sqrtMinITau = ComplexBall.sqrt wp (ComplexBall.neg (ComplexBall.mulI tauShifted))
                        val sNext = ComplexBall.divide wp (sProd, sqrtMinITau)
                        val tauNext = ComplexBall.neg (ComplexBall.inv wp tauShifted)
                      in
                        reduce (Int.+ (step, 1), r24New, sNext, tauNext)
                      end
                  end
          val (r24, sProd, tauRed) = reduce (0, 0, ComplexBall.one, tau)
        in
          if not (ComplexBall.isFinite tauRed) then ComplexBall.indeterminate
          else
            let
              val q = ComplexElem.exp wp (ComplexBall.mul wp (twoPiI, tauRed))
              val q124 = ComplexElem.exp wp (ComplexBall.divide wp (ComplexBall.mul wp (twoPiI, tauRed),
                           ComplexBall.fromInt 24))
              val qMag = complexMagUpper q
            in
              if Mag.compare (qMag, Mag.fromReal 0.8) <> LESS then ComplexBall.indeterminate
              else
                let
                  val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
                  (* Pentagonal number theorem: 1 + sum_{k>=1} (-1)^k (q^{k(3k-1)/2} + q^{k(3k+1)/2}) *)
                  fun loop (k, sum) =
                    if Int.> (k, 500) then ComplexBall.indeterminate
                    else
                      let
                        val e1 = Int.quot (Int.* (k, Int.- (Int.* (3, k), 1)), 2)
                        val e2 = Int.+ (e1, k)
                        val t1 = ComplexBall.powInt wp (q, IntInf.fromInt e1)
                        val t2 = ComplexBall.powInt wp (q, IntInf.fromInt e2)
                        val term = ComplexBall.add wp (t1, t2)
                        val nextSum = if Int.rem (k, 2) = 1 then ComplexBall.sub wp (sum, term)
                                      else ComplexBall.add wp (sum, term)
                        val k1 = Int.+ (k, 1)
                        val nextE1 = Int.quot (Int.* (k1, Int.- (Int.* (3, k1), 1)), 2)
                        val tail = Mag.divide (Mag.mul2Exp (Mag.pow (qMag, nextE1), z1),
                                     Mag.subLower (Mag.one, Mag.sqr qMag))
                      in
                        if Mag.compare (tail, target) <> GREATER then
                          ComplexBall.addError (nextSum, tail)
                        else
                          loop (k1, nextSum)
                      end
                  val prodVal = loop (1, ComplexBall.one)
                  val r24Factor =
                    if r24 = 0 then ComplexBall.one
                    else ComplexElem.expPiI wp (ComplexBall.fromRational wp
                           (Rational.make (IntInf.fromInt r24, IntInf.fromInt 12)))
                in
                  ComplexBall.mul prec (ComplexBall.mul wp (r24Factor, sProd),
                    ComplexBall.mul wp (q124, prodVal))
                end
            end
        end
    end

  fun weber (prec : int) (kind : int, tau : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (kind, 0) orelse Int.> (kind, 2) then
        MathError.raiseError (MathError.Domain, "SpecialBall.weber", "kind must be 0, 1, or 2")
      else if not (ComplexBall.isFinite tau) orelse not (RealBall.isPositive (ComplexBall.im tau)) then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val etaTau = dedekindEta wp tau
        in
          if kind = 0 then
            let
              val pref = ComplexElem.expPiI wp (ComplexBall.fromRational wp
                           (Rational.make (IntInf.fromInt ~1, IntInf.fromInt 24)))
              val halfTauP1 = ComplexBall.mul2Exp (ComplexBall.add wp (tau, ComplexBall.one), IntInf.~ z1)
            in
              ComplexBall.mul prec (pref, ComplexBall.divide wp (dedekindEta wp halfTauP1, etaTau))
            end
          else if kind = 1 then
            let
              val halfTau = ComplexBall.mul2Exp (tau, IntInf.~ z1)
            in
              ComplexBall.divide prec (dedekindEta wp halfTau, etaTau)
            end
          else
            let
              val sqrt2 = ComplexBall.fromRealBall (RealConst.sqrt2 wp)
              val twoTau = ComplexBall.mul2Exp (tau, z1)
            in
              ComplexBall.mul prec (sqrt2, ComplexBall.divide wp (dedekindEta wp twoTau, etaTau))
            end
        end
    end

  fun thetaNull (prec : int) (q : ComplexBall.t, k : int) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (k, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.thetaNull", "derivative order k must be non-negative")
      else if not (ComplexBall.isFinite q) then ComplexBall.indeterminate
      else
        let
          val qMag = complexMagUpper q
        in
          if Mag.compare (qMag, Mag.one) <> LESS then ComplexBall.indeterminate
          else if Int.rem (k, 2) = 0 then ComplexBall.zero
          else if ComplexBall.isZero q then ComplexBall.zero
          else
            let
              val wp = workPrec (prec, 16)
              val quarter = ComplexBall.fromRational wp (Rational.make (z1, z4))
              val q14 = ComplexElem.pow wp (q, quarter)
              val q14Mag = complexMagUpper q14
              val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 12))))
              (* 2 * q^(1/4) * (-1)^((k-1)/2) * sum_{n>=0} (-1)^n * (2n+1)^k * q^(n*(n+1)) *)
              fun loop (n, qPow, sum) =
                if Int.> (n, 5000) then ComplexBall.indeterminate
                else
                  let
                    val odd = Int.+ (Int.* (2, n), 1)
                    val oddK = ComplexBall.powInt wp (ComplexBall.fromInt odd, IntInf.fromInt k)
                    val term = ComplexBall.mul wp (oddK, qPow)
                    val nextSum = if Int.rem (n, 2) = 0 then ComplexBall.add wp (sum, term)
                                  else ComplexBall.sub wp (sum, term)
                    val n1 = Int.+ (n, 1)
                    val nextExp = Int.* (n1, Int.+ (n1, 1))
                    val oddNext = Int.+ (Int.* (2, n1), 1)
                    val nextQP = ComplexBall.mul wp (qPow, ComplexBall.powInt wp (q, IntInf.fromInt (Int.* (2, n1))))
                    val ratioMag = Mag.mul (Mag.pow (qMag, Int.* (2, n1)),
                                     Mag.pow (Mag.divide (Mag.fromInt (Int.+ (oddNext, 2)), magFromIntLower oddNext), k))
                  in
                    if Mag.compare (ratioMag, Mag.fromReal 0.75) = LESS then
                      let
                        val tNextMag = Mag.mul (Mag.pow (Mag.fromInt oddNext, k), Mag.pow (qMag, nextExp))
                        val tail = Mag.divide (tNextMag, Mag.subLower (Mag.one, ratioMag))
                        val sMag = Mag.max (Mag.one, complexMagUpper nextSum)
                      in
                        if Mag.compare (tail, Mag.mul (sMag, target)) <> GREATER then
                          ComplexBall.addError (nextSum, tail)
                        else loop (n1, nextQP, nextSum)
                      end
                    else loop (n1, nextQP, nextSum)
                  end
              val sVal = loop (0, ComplexBall.one, ComplexBall.zero)
              val res0 = ComplexBall.mul2Exp (ComplexBall.mul wp (q14, sVal), z1)
              val mHalf = Int.quot (Int.- (k, 1), 2)
              val _ = q14Mag
            in
              if Int.rem (mHalf, 2) = 0 then ComplexBall.add prec (res0, ComplexBall.zero)
              else ComplexBall.neg (ComplexBall.add prec (res0, ComplexBall.zero))
            end
        end
    end

  fun ellJacobi (prec : int) (z : ComplexBall.t, tau : ComplexBall.t)
      : {sn : ComplexBall.t, cn : ComplexBall.t, dn : ComplexBall.t} =
    let
      val () = checkPrec prec
      val indet = {sn = ComplexBall.indeterminate, cn = ComplexBall.indeterminate, dn = ComplexBall.indeterminate}
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite tau) orelse
         not (RealBall.isPositive (ComplexBall.im tau)) then
        indet
      else if ComplexBall.isZero z then
        {sn = ComplexBall.zero, cn = ComplexBall.one, dn = ComplexBall.one}
      else
        let
          val wp = workPrec (prec, 0)
          val th0 = jacobiTheta wp (ComplexBall.zero, tau)
          val t20 = #t2 th0
          val t30 = #t3 th0
          val t40 = #t4 th0
          val piC = ComplexBall.fromRealBall (RealConst.pi wp)
          val w = ComplexBall.divide wp (z, ComplexBall.mul wp (piC, ComplexBall.sqr wp t30))
          val thW = jacobiTheta wp (w, tau)
          val t1W = #t1 thW
          val t2W = #t2 thW
          val t3W = #t3 thW
          val t4W = #t4 thW
          val sn = ComplexBall.mul prec (ComplexBall.divide wp (t30, t20), ComplexBall.divide wp (t1W, t4W))
          val cn = ComplexBall.mul prec (ComplexBall.divide wp (t40, t20), ComplexBall.divide wp (t2W, t4W))
          val dn = ComplexBall.mul prec (ComplexBall.divide wp (t40, t30), ComplexBall.divide wp (t3W, t4W))
        in
          {sn = sn, cn = cn, dn = dn}
        end
    end

  fun rootsOf1 (prec : int) (n : int) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (n, 1) then
        MathError.raiseError (MathError.Domain, "SpecialBall.rootsOf1", "order n must be >= 1")
      else if n = 1 then ComplexBall.one
      else if n = 2 then ComplexBall.neg ComplexBall.one
      else if n = 4 then ComplexBall.i
      else
        let
          val nBits = IntInf.log2 (IntInf.fromInt (Int.max (2, n)))
          val wp = workPrec (prec, Int.+ (16, nBits))
          val q = Rational.make (z2, IntInf.fromInt n)
          val z = ComplexElem.expPiI prec (ComplexBall.fromRational wp q)
        in
          z
        end
    end

  (* 7. Certified Arbitrary-Precision Mathieu Functions (S22) *)

  (* Diagonal index value (2k)^2, (2k+1)^2, or (2k+2)^2 for Mathieu class cls in {0, 1, 2, 3}. *)
  fun mathieuDiagInt (cls : int, k : int) : int =
    if cls = 0 then Int.* (4, Int.* (k, k))
    else if cls = 1 orelse cls = 2 then
      let val m = Int.+ (Int.* (2, k), 1) in Int.* (m, m) end
    else
      let val m = Int.+ (Int.* (2, k), 2) in Int.* (m, m) end

  (* Fast BigFloat Sturm count for midpoint symmetric tridiagonal matrix. *)
  fun bfTridiagSturmCount (p : int, d : BigFloat.t array, e : BigFloat.t array,
                           n : int, mu : BigFloat.t) : int =
    let
      val rne = BigFloat.ToNearestEven
      val tiny = BigFloat.from2Exp (IntInf.fromInt ~1000)
      val p0 = BigFloat.sub (p, rne, Array.sub (d, 0), mu)
      val c0 = if BigFloat.lt (p0, BigFloat.zero) then 1 else 0
      fun loop (i, pv, c) =
        if Int.>= (i, n) then c
        else
          let
            val pSafe =
              if BigFloat.isZero pv then tiny
              else pv
            val ei = Array.sub (e, Int.- (i, 1))
            val e2 = BigFloat.sqr (p, rne, ei)
            val ratio = BigFloat.divide (p, rne, e2, pSafe)
            val pv' = BigFloat.sub (p, rne, BigFloat.sub (p, rne, Array.sub (d, i), mu), ratio)
            val c' = if BigFloat.lt (pv', BigFloat.zero) then Int.+ (c, 1) else c
          in
            loop (Int.+ (i, 1), pv', c')
          end
    in
      loop (1, p0, c0)
    end

  (* Certified infinite-operator Sturm count using RealBall arithmetic and the
     Schur-complement tail bound [0, q^2 / (d_N - mu - 2*|q|)] at row N - 1.
     Returns SOME count when every pivot is provably nonzero, else NONE. *)
  fun ballInfiniteSturmCount (wp : int, cls : int, d : RealBall.t array, e : RealBall.t array,
                              n : int, q : RealBall.t, mu : RealBall.t) : int option =
    let
      val qMag = realMagUpper q
      val dN = RealBall.fromInt (mathieuDiagInt (cls, n))
      val twoQ = RealBall.fromMidRad (BigFloat.zero, Mag.mul2Exp (qMag, z1))
      val denomTail = RealBall.sub wp (RealBall.sub wp (dN, mu), twoQ)
    in
      if not (RealBall.isPositive denomTail) then NONE
      else
        let
          val q2 = RealBall.sqr wp q
          val tailUpper = Mag.divide (realMagUpper q2, realAbsLower denomTail)
          (* Exact nonnegative enclosure [0, tailUpper] = [tailUpper/2 +/- tailUpper/2] *)
          val halfTail = Mag.mul2Exp (tailUpper, IntInf.~ z1)
          val tailEnc =
            case Mag.toManExp halfTail of
              NONE => RealBall.zero
            | SOME {man, exp} =>
                let val mBf = BigFloat.fromManExp (IntInf.fromInt man, IntInf.- (exp, IntInf.fromInt 30))
                in RealBall.fromMidRad (mBf, halfTail) end
          val p0 = RealBall.sub wp (Array.sub (d, 0), mu)
          fun loop (i, pv, c) =
            if not (RealBall.isNonzero pv) then NONE
            else
              let
                val c' = if RealBall.isNegative pv then Int.+ (c, 1) else c
              in
                if Int.>= (i, n) then SOME c'
                else
                  let
                    val ei = Array.sub (e, Int.- (i, 1))
                    val ratio = RealBall.divide wp (RealBall.sqr wp ei, pv)
                    val diAdj =
                      if i = Int.- (n, 1) then RealBall.sub wp (Array.sub (d, i), tailEnc)
                      else Array.sub (d, i)
                    val pv' = RealBall.sub wp (RealBall.sub wp (diAdj, mu), ratio)
                  in
                    loop (Int.+ (i, 1), pv', c')
                  end
              end
        in
          loop (1, p0, 0)
        end
    end

  (* BigFloat tridiagonal linear solve (T - shift*I) x = rhs with partial pivoting. *)
  fun bfTridiagSolve (p : int, d : BigFloat.t array, e : BigFloat.t array,
                      n : int, shift : BigFloat.t, rhs : BigFloat.t array) : BigFloat.t array =
    let
      val rne = BigFloat.ToNearestEven
      val tiny = BigFloat.from2Exp (IntInf.fromInt (Int.~ (Int.+ (p, 64))))
      val u0 = Array.tabulate (n, fn i => BigFloat.sub (p, rne, Array.sub (d, i), shift))
      val u1 = Array.tabulate (n, fn i => if Int.< (Int.+ (i, 1), n) then Array.sub (e, i) else BigFloat.zero)
      val u2 = Array.array (n, BigFloat.zero)
      val subD = Array.tabulate (n, fn i => if Int.< (Int.+ (i, 1), n) then Array.sub (e, i) else BigFloat.zero)
      val mulL = Array.array (n, BigFloat.zero)
      val swapped = Array.array (n, false)
      fun factor i =
        if Int.>= (Int.+ (i, 1), n) then ()
        else
          let
            val aii = Array.sub (u0, i)
            val subi = Array.sub (subD, i)
          in
            if BigFloat.gt (BigFloat.abs subi, BigFloat.abs aii) then
              let
                val aij = Array.sub (u1, i)
                val b0 = Array.sub (u0, Int.+ (i, 1))
                val b1 = Array.sub (u1, Int.+ (i, 1))
                val mult = BigFloat.divide (p, rne, aii, subi)
              in
                Array.update (swapped, i, true);
                Array.update (mulL, i, mult);
                Array.update (u0, i, subi);
                Array.update (u1, i, b0);
                Array.update (u2, i, b1);
                Array.update (u0, Int.+ (i, 1), BigFloat.sub (p, rne, aij, BigFloat.mul (p, rne, mult, b0)));
                Array.update (u1, Int.+ (i, 1), BigFloat.neg (BigFloat.mul (p, rne, mult, b1)));
                factor (Int.+ (i, 1))
              end
            else
              let
                val piv = if BigFloat.isZero aii then tiny else aii
                val mult = BigFloat.divide (p, rne, subi, piv)
              in
                Array.update (swapped, i, false);
                Array.update (mulL, i, mult);
                Array.update (u0, Int.+ (i, 1),
                  BigFloat.sub (p, rne, Array.sub (u0, Int.+ (i, 1)),
                                BigFloat.mul (p, rne, mult, Array.sub (u1, i))));
                factor (Int.+ (i, 1))
              end
          end
      val () = factor 0
      val v = Array.tabulate (n, fn i => Array.sub (rhs, i))
      fun fwd i =
        if Int.>= (Int.+ (i, 1), n) then ()
        else
          let val m = Array.sub (mulL, i)
          in
            if Array.sub (swapped, i) then
              let
                val vi = Array.sub (v, i)
                val vi1 = Array.sub (v, Int.+ (i, 1))
              in
                Array.update (v, i, vi1);
                Array.update (v, Int.+ (i, 1), BigFloat.sub (p, rne, vi, BigFloat.mul (p, rne, m, vi1)));
                fwd (Int.+ (i, 1))
              end
            else
              (Array.update (v, Int.+ (i, 1),
                 BigFloat.sub (p, rne, Array.sub (v, Int.+ (i, 1)),
                               BigFloat.mul (p, rne, m, Array.sub (v, i))));
               fwd (Int.+ (i, 1)))
          end
      fun bwd i =
        if Int.< (i, 0) then ()
        else
          let
            val r0 = Array.sub (v, i)
            val r1 =
              if Int.< (Int.+ (i, 1), n) then
                BigFloat.sub (p, rne, r0, BigFloat.mul (p, rne, Array.sub (u1, i), Array.sub (v, Int.+ (i, 1))))
              else r0
            val r2 =
              if Int.< (Int.+ (i, 2), n) then
                BigFloat.sub (p, rne, r1, BigFloat.mul (p, rne, Array.sub (u2, i), Array.sub (v, Int.+ (i, 2))))
              else r1
            val diag = Array.sub (u0, i)
            val dSafe = if BigFloat.isZero diag then tiny else diag
          in
            Array.update (v, i, BigFloat.divide (p, rne, r2, dSafe));
            bwd (Int.- (i, 1))
          end
      val () = fwd 0
      val () = bwd (Int.- (n, 1))
      fun normSq (i, acc) =
        if Int.>= (i, n) then BigFloat.sqrt (p, rne, acc)
        else normSq (Int.+ (i, 1), BigFloat.add (p, rne, acc, BigFloat.sqr (p, rne, Array.sub (v, i))))
      val nrm = normSq (0, BigFloat.zero)
      val () =
        if not (BigFloat.isZero nrm) andalso BigFloat.isFinite nrm then
          let
            fun sc i =
              if Int.>= (i, n) then ()
              else (Array.update (v, i, BigFloat.divide (p, rne, Array.sub (v, i), nrm)); sc (Int.+ (i, 1)))
          in sc 0 end
        else ()
    in
      v
    end

  (* Choose truncation dimension N so the Mathieu eigenvector tail decays below 2^{-(wp + 64)}. *)
  fun mathieuChooseDim (cls : int, nIdx : int, wp : int, qMagReal : real) : int =
    let
      val base = Int.+ (nIdx, Int.max (18, Int.+ (Real.ceil (2.5 * Math.sqrt qMagReal), 12)))
      val lamUpper = Real.fromInt (mathieuDiagInt (cls, nIdx)) + 2.0 * qMagReal + 4.0
      val targetBits = Real.fromInt (Int.+ (wp, 64))
      fun grow (k, bitsAcc) =
        if Int.>= (k, 600) then 600
        else if bitsAcc >= targetBits then k
        else
          let
            val dk = Real.fromInt (mathieuDiagInt (cls, k))
            val gap = dk - lamUpper - qMagReal
            val stepBits =
              if gap <= 2.0 * qMagReal orelse qMagReal <= 0.0 then
                if qMagReal <= 0.0 then 10.0 else 0.25
              else
                Math.ln (gap / qMagReal) / ln2Lower
          in
            grow (Int.+ (k, 1), bitsAcc + Real.max (0.1, stepBits))
          end
    in
      grow (base, 0.0)
    end

  (* Certified Mathieu eigenvalue and Fourier coefficients for class cls in {0, 1, 2, 3}.
     Returns SOME (lamBall, coeffsArr, coeffL1ErrMag, nMat) or NONE if certification fails. *)
  fun mathieuCertifiedSystem (wp : int, cls : int, nIdx : int, q : RealBall.t)
      : (RealBall.t * RealBall.t array * Mag.t * int) option =
    let
      val qMag = realMagUpper q
      val qMagReal = Mag.toReal qMag
    in
      if not (Real.isFinite qMagReal) orelse qMagReal > 1.0e7 then NONE
      else
        let
          val nMat = mathieuChooseDim (cls, nIdx, wp, qMagReal)
          val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 48))
          val rne = BigFloat.ToNearestEven
          val sq2Ball = RealConst.sqrt2 wp2
          val sq2Bf = RealBall.mid sq2Ball
          val qMid = RealBall.mid q

          (* Build RealBall tridiagonal T(q) and BigFloat midpoint tridiagonal T(qMid) *)
          val dBall = Array.tabulate (nMat, fn i =>
            if cls = 1 andalso i = 0 then RealBall.add wp2 (RealBall.one, q)
            else if cls = 2 andalso i = 0 then RealBall.sub wp2 (RealBall.one, q)
            else RealBall.fromInt (mathieuDiagInt (cls, i)))
          val eBall = Array.tabulate (Int.- (nMat, 1), fn i =>
            if cls = 0 andalso i = 0 then RealBall.mul wp2 (sq2Ball, q)
            else q)
          val dMid = Array.tabulate (nMat, fn i =>
            if cls = 1 andalso i = 0 then BigFloat.add (wp2, rne, BigFloat.one, qMid)
            else if cls = 2 andalso i = 0 then BigFloat.sub (wp2, rne, BigFloat.one, qMid)
            else BigFloat.fromInt (mathieuDiagInt (cls, i)))
          val eMid = Array.tabulate (Int.- (nMat, 1), fn i =>
            if cls = 0 andalso i = 0 then BigFloat.mul (wp2, rne, sq2Bf, qMid)
            else qMid)

          (* Step 1: 60-bit Sturm bisection for midpoint eigenvalue *)
          val pBis = 80
          val qAbsBf = BigFloat.abs qMid
          val loInit = BigFloat.sub (pBis, rne, BigFloat.neg (BigFloat.mul2Exp (qAbsBf, z1)), BigFloat.fromInt 2)
          val hiRaw = BigFloat.add (pBis, rne, Array.sub (dMid, nIdx),
                        BigFloat.add (pBis, rne, BigFloat.mul2Exp (qAbsBf, z1), BigFloat.fromInt 4))
          fun expandHi hi =
            if Int.> (bfTridiagSturmCount (pBis, dMid, eMid, nMat, hi), nIdx) then hi
            else expandHi (BigFloat.add (pBis, rne, hi,
                   BigFloat.max (BigFloat.fromInt 10, BigFloat.sub (pBis, rne, hi, loInit))))
          val hiInit = expandHi hiRaw
          fun bisect (it, lo, hi) =
            let val mid = BigFloat.mul2Exp (BigFloat.add (pBis, rne, lo, hi), IntInf.~ z1)
            in
              if Int.>= (it, 60) then mid
              else if Int.<= (bfTridiagSturmCount (pBis, dMid, eMid, nMat, mid), nIdx) then
                bisect (Int.+ (it, 1), mid, hi)
              else bisect (Int.+ (it, 1), lo, mid)
            end
          val lam52 = bisect (0, loInit, hiInit)

          (* Step 2: Shifted Rayleigh quotient inverse iteration at wp2 (cubic convergence!) *)
          fun rayleighBf (v : BigFloat.t array) : BigFloat.t =
            let
              fun lp (i, num, den) =
                if Int.>= (i, nMat) then BigFloat.divide (wp2, rne, num, den)
                else
                  let
                    val vi = Array.sub (v, i)
                    val t0 = BigFloat.mul (wp2, rne, Array.sub (dMid, i), vi)
                    val t1 =
                      if Int.> (i, 0) then
                        BigFloat.add (wp2, rne, t0, BigFloat.mul (wp2, rne, Array.sub (eMid, Int.- (i, 1)), Array.sub (v, Int.- (i, 1))))
                      else t0
                    val t2 =
                      if Int.< (Int.+ (i, 1), nMat) then
                        BigFloat.add (wp2, rne, t1, BigFloat.mul (wp2, rne, Array.sub (eMid, i), Array.sub (v, Int.+ (i, 1))))
                      else t1
                  in
                    lp (Int.+ (i, 1),
                        BigFloat.add (wp2, rne, num, BigFloat.mul (wp2, rne, vi, t2)),
                        BigFloat.add (wp2, rne, den, BigFloat.sqr (wp2, rne, vi)))
                  end
            in
              lp (0, BigFloat.zero, BigFloat.zero)
            end
          val v0 = Array.tabulate (nMat, fn i =>
            BigFloat.inv (wp2, rne, BigFloat.fromInt (Int.+ (1, Int.abs (Int.- (i, nIdx))))))
          val nRqi = if Int.<= (wp2, 160) then 3 else if Int.<= (wp2, 420) then 4 else 5
          fun rqiLoop (step, lamCur, vCur) =
            if Int.>= (step, nRqi) then (lamCur, vCur)
            else
              let
                val vNext = bfTridiagSolve (wp2, dMid, eMid, nMat, lamCur, vCur)
                val lamNext = rayleighBf vNext
              in
                if BigFloat.isFinite lamNext then rqiLoop (Int.+ (step, 1), lamNext, vNext)
                else (lamCur, vCur)
              end
          val (lamHat, vHat) = rqiLoop (0, lam52, v0)

          (* Step 3: Rigorous ball residual ||T_inf(q) vHat - lamHat vHat||_2 / ||vHat||_2 *)
          val lamExactBall = RealBall.fromBigFloat lamHat
          val vBalls = Array.tabulate (nMat, fn i => RealBall.fromBigFloat (Array.sub (vHat, i)))
          fun residLoop (i, rSqAcc, vSqAcc) =
            if Int.>= (i, nMat) then
              (* Include row N truncation coupling e_{N-1} * vHat_{N-1} *)
              let
                val tailTerm = RealBall.mul wp2 (q, Array.sub (vBalls, Int.- (nMat, 1)))
                val tailMag = realMagUpper tailTerm
                val rSqTotal = Mag.add (rSqAcc, Mag.sqr tailMag)
              in
                (Mag.sqrt rSqTotal, RealBall.sqrt wp2 vSqAcc)
              end
            else
              let
                val vi = Array.sub (vBalls, i)
                val t0 = RealBall.mul wp2 (RealBall.sub wp2 (Array.sub (dBall, i), lamExactBall), vi)
                val t1 =
                  if Int.> (i, 0) then
                    RealBall.add wp2 (t0, RealBall.mul wp2 (Array.sub (eBall, Int.- (i, 1)), Array.sub (vBalls, Int.- (i, 1))))
                  else t0
                val t2 =
                  if Int.< (Int.+ (i, 1), nMat) then
                    RealBall.add wp2 (t1, RealBall.mul wp2 (Array.sub (eBall, i), Array.sub (vBalls, Int.+ (i, 1))))
                  else t1
                val rm = realMagUpper t2
              in
                residLoop (Int.+ (i, 1), Mag.add (rSqAcc, Mag.sqr rm),
                           RealBall.add wp2 (vSqAcc, RealBall.sqr wp2 vi))
              end
          val (rNormUpper, vNormBall) = residLoop (0, Mag.zero, RealBall.zero)
          val vNormLo = realAbsLower vNormBall
        in
          if Mag.isZero vNormLo orelse not (Mag.isFinite rNormUpper) then NONE
          else
            let
              val epsMag = Mag.divide (rNormUpper, vNormLo)
              (* Step 4: Certify eigenvalue index nIdx and spectral gap via infinite Sturm count *)
              fun findGap (gExp : int) : Mag.t option =
                if Int.< (gExp, ~30) then NONE
                else
                  let
                    val gBf = BigFloat.from2Exp (IntInf.fromInt gExp)
                    val gMag = Mag.from2Exp (IntInf.fromInt gExp)
                  in
                    if Mag.compare (gMag, Mag.mul2Exp (epsMag, z2)) <> GREATER then NONE
                    else
                      let
                        val muLo = RealBall.sub wp2 (lamExactBall, RealBall.fromBigFloat gBf)
                        val muHi = RealBall.add wp2 (lamExactBall, RealBall.fromBigFloat gBf)
                      in
                        case (ballInfiniteSturmCount (pBis, cls, dBall, eBall, nMat, q, muLo),
                              ballInfiniteSturmCount (pBis, cls, dBall, eBall, nMat, q, muHi)) of
                          (SOME cLo, SOME cHi) =>
                            if cLo = nIdx andalso cHi = Int.+ (nIdx, 1) then SOME gMag
                            else findGap (Int.- (gExp, 1))
                        | _ => findGap (Int.- (gExp, 1))
                      end
                  end
              (* Also verify immediate eigenvalue isolation if gap is smaller than 2^-30 *)
              val gapOpt =
                case findGap 0 of
                  SOME g => SOME g
                | NONE =>
                    let
                      val gSmall = Mag.mul2Exp (epsMag, IntInf.fromInt 4)
                    in
                      case Mag.toManExp gSmall of
                        NONE => NONE
                      | SOME {man, exp} =>
                          let
                            val gBf = BigFloat.fromManExp (IntInf.fromInt man, IntInf.- (exp, IntInf.fromInt 30))
                            val muLo = RealBall.sub wp2 (lamExactBall, RealBall.fromBigFloat gBf)
                            val muHi = RealBall.add wp2 (lamExactBall, RealBall.fromBigFloat gBf)
                          in
                            case (ballInfiniteSturmCount (wp2, cls, dBall, eBall, nMat, q, muLo),
                                  ballInfiniteSturmCount (wp2, cls, dBall, eBall, nMat, q, muHi)) of
                              (SOME cLo, SOME cHi) =>
                                if cLo = nIdx andalso cHi = Int.+ (nIdx, 1) then SOME gSmall
                                else NONE
                            | _ => NONE
                          end
                    end
            in
              case gapOpt of
                NONE => NONE
              | SOME gapMag =>
                  let
                    val lamCert = RealBall.fromMidRad (lamHat, epsMag)
                    (* Normalized unit eigenvector balls u_k = vHat_k / ||vHat||_2 *)
                    val uBalls = Array.tabulate (nMat, fn i =>
                      RealBall.divide wp2 (Array.sub (vBalls, i), vNormBall))
                    (* Davis-Kahan L2 eigenvector error: ||v - u||_2 <= sqrt(2) * eps / (gap - eps) *)
                    val gapMinusEps = Mag.subLower (gapMag, epsMag)
                    val l2Err =
                      if Mag.isZero gapMinusEps then Mag.posInf
                      else Mag.divide (Mag.mul (Mag.fromReal 1.4142135623730954, epsMag), gapMinusEps)
                    (* L1 error on [0..N-1]: sqrt(N) * l2Err *)
                    val headL1Err = Mag.mul (Mag.sqrt (Mag.fromInt nMat), l2Err)
                    (* Tail L1 error on [N..inf): rho / (1 - rho) * (|u_{N-1}| + l2Err) *)
                    val dN = RealBall.fromInt (mathieuDiagInt (cls, nMat))
                    val tailDen = RealBall.sub wp2 (RealBall.sub wp2 (dN, lamCert),
                                    RealBall.fromMidRad (BigFloat.zero, qMag))
                    val tailL1Err =
                      if not (RealBall.isPositive tailDen) then Mag.posInf
                      else
                        let
                          val rho = Mag.divide (qMag, realAbsLower tailDen)
                          val oneMinusRho = Mag.subLower (Mag.one, rho)
                        in
                          if Mag.isZero oneMinusRho then Mag.posInf
                          else
                            let val vLast = Mag.add (realMagUpper (Array.sub (uBalls, Int.- (nMat, 1))), l2Err)
                            in Mag.divide (Mag.mul (rho, vLast), oneMinusRho) end
                        end
                    val totalL1Err = Mag.add (headL1Err, tailL1Err)
                    (* Convert u[0] -> A_0 = u[0]/sqrt(2) for ce_even *)
                    val () =
                      if cls = 0 then
                        Array.update (uBalls, 0, RealBall.divide wp2 (Array.sub (uBalls, 0), sq2Ball))
                      else ()
                    (* Canonical sign check: ce(0) > 0 for cls in {0, 1}, se'(0) > 0 for cls in {2, 3} *)
                    fun signSum (i, acc, wErr) =
                      if Int.>= (i, nMat) then (acc, wErr)
                      else
                        let
                          val w =
                            if cls = 0 orelse cls = 1 then 1
                            else if cls = 2 then Int.+ (Int.* (2, i), 1)
                            else Int.+ (Int.* (2, i), 2)
                          val term = RealBall.mul wp2 (RealBall.fromInt w, Array.sub (uBalls, i))
                        in
                          signSum (Int.+ (i, 1), RealBall.add wp2 (acc, term), Int.max (wErr, w))
                        end
                    val (sVal, maxW) = signSum (0, RealBall.zero, 1)
                    val sErr = Mag.mul (Mag.fromInt maxW, totalL1Err)
                    val sCert = RealBall.addError (sVal, sErr)
                    val () =
                      if RealBall.isNegative sCert then
                        let
                          fun negAll i =
                            if Int.>= (i, nMat) then ()
                            else (Array.update (uBalls, i, RealBall.neg (Array.sub (uBalls, i))); negAll (Int.+ (i, 1)))
                        in negAll 0 end
                      else ()
                    val finalL1Err =
                      if RealBall.isNonzero sCert then totalL1Err else Mag.posInf
                  in
                    SOME (lamCert, uBalls, finalL1Err, nMat)
                  end
            end
        end
    end

  fun evalMathieuFourierBall (prec : int, wp : int, cls : int,
                              coeffs : RealBall.t array, l1Err : Mag.t,
                              nMat : int, x : RealBall.t) : RealBall.t =
    if not (Mag.isFinite l1Err) then RealBall.indeterminate
    else
      let
        fun loop (k, acc) =
          if Int.>= (k, nMat) then acc
          else
            let
              val ck = Array.sub (coeffs, k)
              val mult =
                if cls = 0 then Int.* (2, k)
                else if cls = 1 orelse cls = 2 then Int.+ (Int.* (2, k), 1)
                else Int.+ (Int.* (2, k), 2)
              val arg = RealBall.mul wp (RealBall.fromInt mult, x)
              val trig =
                if cls = 0 orelse cls = 1 then RealElem.cos wp arg
                else RealElem.sin wp arg
            in
              loop (Int.+ (k, 1), RealBall.add wp (acc, RealBall.mul wp (ck, trig)))
            end
        val raw = loop (0, RealBall.zero)
      in
        RealBall.add prec (RealBall.addError (raw, l1Err), RealBall.zero)
      end

  fun mathieuA (prec : int) (r : int, q : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (r, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.mathieuA", "order r must be >= 0")
      else if not (RealBall.isFinite q) then RealBall.indeterminate
      else if RealBall.isZero q then RealBall.fromInt (Int.* (r, r))
      else
        let
          val wp = workPrec (prec, 32)
          val even = Int.rem (r, 2) = 0
          val nIdx = Int.quot (r, 2)
          val (cls, qUse) =
            if RealBall.isNegative q then
              (if even then 0 else 2, RealBall.neg q)
            else
              (if even then 0 else 1, q)
        in
          case mathieuCertifiedSystem (wp, cls, nIdx, qUse) of
            NONE => RealBall.indeterminate
          | SOME (lam, _, _, _) => RealBall.add prec (lam, RealBall.zero)
        end
    end

  fun mathieuB (prec : int) (r : int, q : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (r, 1) then
        MathError.raiseError (MathError.Domain, "SpecialBall.mathieuB", "order r must be >= 1")
      else if not (RealBall.isFinite q) then RealBall.indeterminate
      else if RealBall.isZero q then RealBall.fromInt (Int.* (r, r))
      else
        let
          val wp = workPrec (prec, 32)
          val odd = Int.rem (r, 2) = 1
          val nIdx = if odd then Int.quot (r, 2) else Int.quot (Int.- (r, 2), 2)
          val (cls, qUse) =
            if RealBall.isNegative q then
              (if odd then 1 else 3, RealBall.neg q)
            else
              (if odd then 2 else 3, q)
        in
          case mathieuCertifiedSystem (wp, cls, nIdx, qUse) of
            NONE => RealBall.indeterminate
          | SOME (lam, _, _, _) => RealBall.add prec (lam, RealBall.zero)
        end
    end

  fun mathieuCe (prec : int) (r : int, q : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (r, 0) then
        MathError.raiseError (MathError.Domain, "SpecialBall.mathieuCe", "order r must be >= 0")
      else if not (RealBall.isFinite q) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero q then
        if r = 0 then RealBall.inv prec (RealConst.sqrt2 prec)
        else
          let val wp = workPrec (prec, 16)
          in RealElem.cos prec (RealBall.mul wp (RealBall.fromInt r, x)) end
      else
        let
          val wp = workPrec (prec, 32)
          val even = Int.rem (r, 2) = 0
          val nIdx = Int.quot (r, 2)
        in
          if RealBall.isNegative q then
            let
              val cls = if even then 0 else 2
              val xShift = RealBall.sub wp (RealBall.mul2Exp (RealConst.pi wp, IntInf.~ z1), x)
            in
              case mathieuCertifiedSystem (wp, cls, nIdx, RealBall.neg q) of
                NONE => RealBall.indeterminate
              | SOME (_, coeffs, l1Err, nMat) =>
                  let val v = evalMathieuFourierBall (prec, wp, cls, coeffs, l1Err, nMat, xShift)
                  in if Int.rem (nIdx, 2) = 0 then v else RealBall.neg v end
            end
          else
            let val cls = if even then 0 else 1
            in
              case mathieuCertifiedSystem (wp, cls, nIdx, q) of
                NONE => RealBall.indeterminate
              | SOME (_, coeffs, l1Err, nMat) =>
                  evalMathieuFourierBall (prec, wp, cls, coeffs, l1Err, nMat, x)
            end
        end
    end

  fun mathieuSe (prec : int) (r : int, q : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (r, 1) then
        MathError.raiseError (MathError.Domain, "SpecialBall.mathieuSe", "order r must be >= 1")
      else if not (RealBall.isFinite q) orelse not (RealBall.isFinite x) then RealBall.indeterminate
      else if RealBall.isZero q then
        let val wp = workPrec (prec, 16)
        in RealElem.sin prec (RealBall.mul wp (RealBall.fromInt r, x)) end
      else
        let
          val wp = workPrec (prec, 32)
          val odd = Int.rem (r, 2) = 1
          val nIdx = if odd then Int.quot (r, 2) else Int.quot (Int.- (r, 2), 2)
        in
          if RealBall.isNegative q then
            let
              val cls = if odd then 1 else 3
              val xShift = RealBall.sub wp (RealBall.mul2Exp (RealConst.pi wp, IntInf.~ z1), x)
            in
              case mathieuCertifiedSystem (wp, cls, nIdx, RealBall.neg q) of
                NONE => RealBall.indeterminate
              | SOME (_, coeffs, l1Err, nMat) =>
                  let val v = evalMathieuFourierBall (prec, wp, cls, coeffs, l1Err, nMat, xShift)
                  in if Int.rem (nIdx, 2) = 0 then v else RealBall.neg v end
            end
          else
            let val cls = if odd then 2 else 3
            in
              case mathieuCertifiedSystem (wp, cls, nIdx, q) of
                NONE => RealBall.indeterminate
              | SOME (_, coeffs, l1Err, nMat) =>
                  evalMathieuFourierBall (prec, wp, cls, coeffs, l1Err, nMat, x)
            end
        end
    end
end
