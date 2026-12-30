(* Rigorous real elementary functions on RealBall.t using range reduction,
   Paterson-Stockmeyer rectangular splitting, binary splitting, and AGM
   (docs/plans/lib/realinf.md, Section 5). *)

structure RealElem :> REAL_ELEM =
struct
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z4 : IntInf.int = IntInf.fromInt 4

  val maxExpLim : IntInf.int = BigFloat.maxExpBits
  val expArgCap : IntInf.int = IntInf.fromInt 700000000

  val halfBf : BigFloat.t = BigFloat.fromManExp (z1, IntInf.~ z1)
  val halfBall : RealBall.t = RealBall.fromBigFloat halfBf
  val twoBall : RealBall.t = RealBall.fromInt 2
  val fourBall : RealBall.t = RealBall.fromInt 4

  val piUpperMag : Mag.t = Mag.fromReal 3.1415926535897936
  val halfPiUpperMag : Mag.t = Mag.fromReal 1.5707963267948968
  val unitBall : RealBall.t = RealBall.fromMidRad (BigFloat.zero, Mag.one)
  val sincRangeBall : RealBall.t =
    RealBall.fromMidRad (BigFloat.fromManExp (IntInf.fromInt 3, IntInf.fromInt ~3),
                         Mag.mul2Exp (Mag.fromInt 5, IntInf.fromInt ~3))

  fun checkPrec (prec : int) : unit =
    ignore (BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero))

  fun guardBits (prec : int) : int =
    let
      val lg = IntInf.log2 (IntInf.fromInt (Int.max (2, prec)))
    in
      Int.max (32, Int.* (2, Int.+ (lg, 8)))
    end

  fun workPrec (prec : int, extra : int) : int =
    Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (guardBits prec, Int.max (0, extra))))

  fun endpointPrec (wp : int, x : RealBall.t) : int =
    Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength (RealBall.mid x), 64)))

  fun topBit (x : BigFloat.t) : IntInf.int option =
    case BigFloat.toManExp x of
      NONE => NONE
    | SOME {man, exp} =>
        SOME (IntInf.+ (exp, IntInf.fromInt (IntInf.log2 (IntInf.abs man))))

  fun ballMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun ballAbsLower (x : RealBall.t) : Mag.t =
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

  fun factMagLower (n : int) : Mag.t =
    let
      fun loop (k, acc) =
        if Int.> (k, n) then acc
        else loop (Int.+ (k, 1), Mag.mulLower (acc, Mag.fromInt k))
    in
      loop (2, Mag.one)
    end

  fun magNegCeilBits (m : Mag.t) : int =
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

  (* Clamp a finite ball to [-1, 1] when rad > 0. *)
  fun clampUnit (prec : int, b : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite b) then b
    else if RealBall.provablyGe (b, RealBall.negOne) andalso RealBall.provablyLe (b, RealBall.one) then b
    else
      let
        val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
        val lo = BigFloat.max (BigFloat.negOne, RealBall.lower wp b)
        val hi = BigFloat.min (BigFloat.one, RealBall.upper wp b)
      in
        if BigFloat.gt (lo, hi) then unitBall
        else RealBall.fromInterval prec (lo, hi)
      end

  (* ---- Paterson-Stockmeyer rectangular splitting evaluators on small balls ---- *)

  (* Build array w^0, w^1, ..., w^m *)
  fun buildPowers (wp : int, w : RealBall.t, m : int) : RealBall.t array =
    let
      val arr = Array.array (Int.+ (m, 1), RealBall.one)
      fun fill i =
        if Int.> (i, m) then ()
        else
          (Array.update (arr, i,
             if i = 1 then w else RealBall.mul wp (Array.sub (arr, Int.- (i, 1)), w));
           fill (Int.+ (i, 1)))
    in
      fill 1;
      arr
    end

  (* Evaluate sum_{j=0}^{n-1} u^j / (j+1)! for |u| <= 1/2 using Paterson-Stockmeyer. *)
  fun polyExpM1Ratio (wp : int, u : RealBall.t, n : int) : RealBall.t =
    if Int.<= (n, 1) then RealBall.one
    else
      let
        val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt n)))
        val numBlocks = Int.quot (Int.+ (n, Int.- (m, 1)), m)
        val uPow = buildPowers (wp, u, m)
        val wm = Array.sub (uPow, m)
        val factVec =
          let
            val arr = Array.array (Int.+ (n, 1), z1)
            fun fill k =
              if Int.> (k, n) then ()
              else (Array.update (arr, k, IntInf.* (Array.sub (arr, Int.- (k, 1)), IntInf.fromInt k));
                    fill (Int.+ (k, 1)))
          in
            fill 1;
            arr
          end
        fun evalBlock (b, acc) =
          if Int.< (b, 0) then acc
          else
            let
              val j0 = Int.* (b, m)
              val j1 = Int.min (Int.- (n, 1), Int.+ (j0, Int.- (m, 1)))
              val den = Array.sub (factVec, Int.+ (j1, 1))
              fun sumTerms (j, s) =
                if Int.> (j, j1) then s
                else
                  let
                    val c = IntInf.quot (den, Array.sub (factVec, Int.+ (j, 1)))
                    val term = RealBall.mul wp (RealBall.fromIntInf c, Array.sub (uPow, Int.- (j, j0)))
                  in
                    sumTerms (Int.+ (j, 1), RealBall.add wp (s, term))
                  end
              val blockSum = RealBall.divide wp (sumTerms (j0, RealBall.zero), RealBall.fromIntInf den)
              val nextAcc =
                if b = Int.- (numBlocks, 1) then blockSum
                else RealBall.add wp (RealBall.mul wp (acc, wm), blockSum)
            in
              evalBlock (Int.- (b, 1), nextAcc)
            end
      in
        evalBlock (Int.- (numBlocks, 1), RealBall.zero)
      end

  (* Evaluate sum_{j=0}^{n-1} (-1)^j w^j / (2j+1)! *)
  fun polySinSeries (wp : int, w : RealBall.t, n : int) : RealBall.t =
    if Int.<= (n, 1) then RealBall.one
    else
      let
        val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt n)))
        val numBlocks = Int.quot (Int.+ (n, Int.- (m, 1)), m)
        val wPow = buildPowers (wp, w, m)
        val wm = Array.sub (wPow, m)
        val maxOdd = Int.+ (Int.* (2, n), 1)
        val factVec =
          let
            val arr = Array.array (Int.+ (maxOdd, 1), z1)
            fun fill k =
              if Int.> (k, maxOdd) then ()
              else (Array.update (arr, k, IntInf.* (Array.sub (arr, Int.- (k, 1)), IntInf.fromInt k));
                    fill (Int.+ (k, 1)))
          in
            fill 1;
            arr
          end
        fun evalBlock (b, acc) =
          if Int.< (b, 0) then acc
          else
            let
              val j0 = Int.* (b, m)
              val j1 = Int.min (Int.- (n, 1), Int.+ (j0, Int.- (m, 1)))
              val den = Array.sub (factVec, Int.+ (Int.* (2, j1), 1))
              fun sumTerms (j, s) =
                if Int.> (j, j1) then s
                else
                  let
                    val c0 = IntInf.quot (den, Array.sub (factVec, Int.+ (Int.* (2, j), 1)))
                    val c = if Int.rem (j, 2) = 0 then c0 else IntInf.~ c0
                    val term = RealBall.mul wp (RealBall.fromIntInf c, Array.sub (wPow, Int.- (j, j0)))
                  in
                    sumTerms (Int.+ (j, 1), RealBall.add wp (s, term))
                  end
              val blockSum = RealBall.divide wp (sumTerms (j0, RealBall.zero), RealBall.fromIntInf den)
              val nextAcc =
                if b = Int.- (numBlocks, 1) then blockSum
                else RealBall.add wp (RealBall.mul wp (acc, wm), blockSum)
            in
              evalBlock (Int.- (b, 1), nextAcc)
            end
      in
        evalBlock (Int.- (numBlocks, 1), RealBall.zero)
      end

  (* Evaluate sum_{j=0}^{n-1} (-1)^(j+1) w^j / (2j+2)! *)
  fun polyCosM1Series (wp : int, w : RealBall.t, n : int) : RealBall.t =
    if Int.<= (n, 0) then RealBall.zero
    else
      let
        val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt n)))
        val numBlocks = Int.quot (Int.+ (n, Int.- (m, 1)), m)
        val wPow = buildPowers (wp, w, m)
        val wm = Array.sub (wPow, m)
        val maxEven = Int.+ (Int.* (2, n), 2)
        val factVec =
          let
            val arr = Array.array (Int.+ (maxEven, 1), z1)
            fun fill k =
              if Int.> (k, maxEven) then ()
              else (Array.update (arr, k, IntInf.* (Array.sub (arr, Int.- (k, 1)), IntInf.fromInt k));
                    fill (Int.+ (k, 1)))
          in
            fill 1;
            arr
          end
        fun evalBlock (b, acc) =
          if Int.< (b, 0) then acc
          else
            let
              val j0 = Int.* (b, m)
              val j1 = Int.min (Int.- (n, 1), Int.+ (j0, Int.- (m, 1)))
              val den = Array.sub (factVec, Int.+ (Int.* (2, j1), 2))
              fun sumTerms (j, s) =
                if Int.> (j, j1) then s
                else
                  let
                    val c0 = IntInf.quot (den, Array.sub (factVec, Int.+ (Int.* (2, j), 2)))
                    val c = if Int.rem (j, 2) = 0 then IntInf.~ c0 else c0
                    val term = RealBall.mul wp (RealBall.fromIntInf c, Array.sub (wPow, Int.- (j, j0)))
                  in
                    sumTerms (Int.+ (j, 1), RealBall.add wp (s, term))
                  end
              val blockSum = RealBall.divide wp (sumTerms (j0, RealBall.zero), RealBall.fromIntInf den)
              val nextAcc =
                if b = Int.- (numBlocks, 1) then blockSum
                else RealBall.add wp (RealBall.mul wp (acc, wm), blockSum)
            in
              evalBlock (Int.- (b, 1), nextAcc)
            end
      in
        evalBlock (Int.- (numBlocks, 1), RealBall.zero)
      end

  (* Evaluate sum_{j=0}^{n-1} sign(j) * w^j / (2j+1) where alternating = true for atan, false for atanh. *)
  fun polyOddRecipSeries (wp : int, w : RealBall.t, n : int, alternating : bool) : RealBall.t =
    if Int.<= (n, 1) then RealBall.one
    else
      let
        val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt n)))
        val numBlocks = Int.quot (Int.+ (n, Int.- (m, 1)), m)
        val wPow = buildPowers (wp, w, m)
        val wm = Array.sub (wPow, m)
        fun evalBlock (b, acc) =
          if Int.< (b, 0) then acc
          else
            let
              val j0 = Int.* (b, m)
              val j1 = Int.min (Int.- (n, 1), Int.+ (j0, Int.- (m, 1)))
              fun prodDen (j, d) =
                if Int.> (j, j1) then d
                else prodDen (Int.+ (j, 1), IntInf.* (d, IntInf.fromInt (Int.+ (Int.* (2, j), 1))))
              val den = prodDen (j0, z1)
              fun sumTerms (j, s) =
                if Int.> (j, j1) then s
                else
                  let
                    val d = IntInf.fromInt (Int.+ (Int.* (2, j), 1))
                    val c0 = IntInf.quot (den, d)
                    val c = if alternating andalso Int.rem (j, 2) = 1 then IntInf.~ c0 else c0
                    val term = RealBall.mul wp (RealBall.fromIntInf c, Array.sub (wPow, Int.- (j, j0)))
                  in
                    sumTerms (Int.+ (j, 1), RealBall.add wp (s, term))
                  end
              val blockSum = RealBall.divide wp (sumTerms (j0, RealBall.zero), RealBall.fromIntInf den)
              val nextAcc =
                if b = Int.- (numBlocks, 1) then blockSum
                else RealBall.add wp (RealBall.mul wp (acc, wm), blockSum)
            in
              evalBlock (Int.- (b, 1), nextAcc)
            end
      in
        evalBlock (Int.- (numBlocks, 1), RealBall.zero)
      end

  (* ---- Binary splitting helpers for high precision (> 3072 bits) ---- *)

  (* Binary splitting for sum_{k=a}^{b-1} (pNum / 2^pDenShift)^k / k! = T / (Q * 2^s). *)
  fun bsExpRat (pNum : IntInf.int, pDenShift : int) (a : int, b : int)
      : IntInf.int * IntInf.int * int * IntInf.int =
    if Int.- (b, a) = 1 then
      if a = 0 then (z1, z1, 0, z1)
      else (pNum, IntInf.fromInt a, pDenShift, pNum)
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, sL, tL) = bsExpRat (pNum, pDenShift) (a, m)
        val (pR, qR, sR, tR) = bsExpRat (pNum, pDenShift) (m, b)
        val p = IntInf.* (pL, pR)
        val q = IntInf.* (qL, qR)
        val s = Int.+ (sL, sR)
        val tL' = IntInf.<< (IntInf.* (tL, qR), Word.fromInt sR)
        val t = IntInf.+ (tL', IntInf.* (pL, tR))
      in
        (p, q, s, t)
      end

  (* Choose N terms for |(pNum / 2^pDenShift)^N / N!| < 2^(-targetBits).
     Here |x| <= 2^(-shiftBits) where shiftBits >= 0. *)
  fun chooseExpTerms (shiftBits : int, targetBits : int) : int =
    let
      val ln2R = Math.ln 2.0
      val target = Real.fromInt targetBits
      val sh = Real.fromInt (Int.max (0, shiftBits))
      fun loop (k, accBits) =
        if Real.>= (accBits, target) then k
        else loop (Int.+ (k, 1), accBits + sh + Math.ln (Real.fromInt k) / ln2R)
    in
      loop (2, sh)
    end

  fun expChunkBS (wp : int, pNum : IntInf.int, pDenShift : int, shiftBits : int) : RealBall.t =
    let
      val n = chooseExpTerms (shiftBits, Int.+ (wp, 24))
      val (p, q, s, t) = bsExpRat (pNum, pDenShift) (0, n)
      val ratio = RealBall.mul2Exp (RealBall.divide wp (RealBall.fromIntInf t, RealBall.fromIntInf q),
                                    IntInf.~ (IntInf.fromInt s))
      val absP = IntInf.abs pNum
      val termNNum = Mag.mul (Mag.fromIntInf p, Mag.fromIntInf absP)
      val termNDen = Mag.mul2Exp (Mag.mulLower (Mag.fromIntInfLower q, Mag.fromInt n),
                                  IntInf.fromInt (Int.+ (s, pDenShift)))
      val termN = Mag.divide (termNNum, termNDen)
      val xMag = Mag.mul2Exp (Mag.fromIntInf absP, IntInf.fromInt (Int.~ pDenShift))
      val ratioN = Mag.divide (xMag, Mag.fromInt (Int.+ (n, 1)))
      val tailErr = Mag.divide (termN, Mag.subLower (Mag.one, ratioN))
    in
      RealBall.addError (ratio, tailErr)
    end

  (* Compute exp(t) - 1 for finite BigFloat t with |t| <= 1 at wp using bit-burst binary splitting. *)
  fun expm1SmallBS (wp : int, tBf : BigFloat.t) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 32))
      fun loop (rem : RealBall.t, chunkBits : int, firstChunk : bool, accExpm1 : RealBall.t) : RealBall.t =
        let
          val mRem = RealBall.mid rem
        in
          if BigFloat.isZero mRem then
            let
              val onePlusAcc = RealBall.add pw (RealBall.one, accExpm1)
              val propErr = Mag.mul (ballMagUpper onePlusAcc, Mag.expm1 (RealBall.rad rem))
            in
              RealBall.addError (accExpm1, propErr)
            end
          else
            case topBit mRem of
              NONE =>
                let
                  val onePlusAcc = RealBall.add pw (RealBall.one, accExpm1)
                  val propErr = Mag.mul (ballMagUpper onePlusAcc, Mag.expm1 (RealBall.rad rem))
                in
                  RealBall.addError (accExpm1, propErr)
                end
            | SOME top =>
                let
                  val topI = IntInf.toInt (IntInf.max (IntInf.fromInt ~10000000, IntInf.min (z0, top)))
                  val shiftBits = Int.max (0, Int.~ (Int.+ (topI, 1)))
                in
                  if Int.>= (shiftBits, Int.+ (wp, 24)) then
                    let
                      val remBound = Mag.expm1 (ballMagUpper rem)
                      val onePlusAcc = RealBall.add pw (RealBall.one, accExpm1)
                      val propErr = Mag.mul (ballMagUpper onePlusAcc, remBound)
                    in
                      RealBall.addError (accExpm1, propErr)
                    end
                  else
                    let
                      val takeBits = Int.min (chunkBits, Int.max (16, Int.- (Int.+ (wp, 24), shiftBits)))
                      val tkBf = BigFloat.round (takeBits, BigFloat.ToNearestEven, mRem)
                      val {man = ak, exp = ek} = valOf (BigFloat.toManExp tkBf)
                      val (pNum, pDenShift) =
                        if IntInf.compare (ek, z0) <> LESS then
                          (IntInf.<< (ak, Word.fromInt (IntInf.toInt ek)), 0)
                        else
                          (ak, IntInf.toInt (IntInf.~ ek))
                      val expTk = expChunkBS (pw, pNum, pDenShift, shiftBits)
                      val expm1Tk = RealBall.sub pw (expTk, RealBall.one)
                      val nextAcc =
                        if firstChunk then expm1Tk
                        else RealBall.add pw (accExpm1,
                               RealBall.add pw (expm1Tk, RealBall.mul pw (accExpm1, expm1Tk)))
                      val remNext = RealBall.sub pw (rem, RealBall.fromBigFloat tkBf)
                      val nextBits = if firstChunk then 16 else Int.min (pw, Int.* (chunkBits, 2))
                    in
                      loop (remNext, nextBits, false, nextAcc)
                    end
                end
        end
    in
      if BigFloat.isZero tBf then RealBall.zero
      else
        case topBit tBf of
          SOME top =>
            if IntInf.compare (top, IntInf.fromInt (Int.~ (Int.quot (wp, 4)))) <> GREATER then
              (* Tiny t: direct Paterson-Stockmeyer takes just a few terms! *)
              let
                val tBall = RealBall.fromBigFloat tBf
                val tMag = BigFloat.magUpper tBf
                val uBits = magNegCeilBits tMag
                val n = Int.max (2, Int.+ (Int.quot (Int.+ (pw, 16), Int.max (1, uBits)), 2))
                val poly = polyExpM1Ratio (pw, tBall, n)
                val res = RealBall.mul pw (tBall, poly)
                val ratio = Mag.divide (tMag, Mag.fromInt (Int.+ (n, 2)))
                val tail = Mag.divide (Mag.divide (Mag.pow (tMag, Int.+ (n, 1)), factMagLower (Int.+ (n, 1))),
                                       Mag.subLower (Mag.one, ratio))
              in
                RealBall.addError (res, tail)
              end
            else
              loop (RealBall.fromBigFloat tBf, 16, true, RealBall.zero)
        | NONE => RealBall.zero
    end

  (* Binary splitting for sin(x)/x = sum_{j=0}^{n-1} (-1)^j x^(2j) / (2j+1)! = T / (Q * 2^s) *)
  fun bsSinRat (pNum2 : IntInf.int, pDenShift2 : int) (a : int, b : int)
      : IntInf.int * IntInf.int * int * IntInf.int =
    if Int.- (b, a) = 1 then
      if a = 0 then (z1, z1, 0, z1)
      else
        let
          val j = a
          val f = IntInf.fromInt (Int.* (Int.* (2, j), Int.+ (Int.* (2, j), 1)))
        in
          (IntInf.~ pNum2, f, pDenShift2, IntInf.~ pNum2)
        end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, sL, tL) = bsSinRat (pNum2, pDenShift2) (a, m)
        val (pR, qR, sR, tR) = bsSinRat (pNum2, pDenShift2) (m, b)
        val p = IntInf.* (pL, pR)
        val q = IntInf.* (qL, qR)
        val s = Int.+ (sL, sR)
        val tL' = IntInf.<< (IntInf.* (tL, qR), Word.fromInt sR)
        val t = IntInf.+ (tL', IntInf.* (pL, tR))
      in
        (p, q, s, t)
      end

  (* Binary splitting for (cos(x)-1)/(-x^2) = sum_{j=0}^{n-1} (-1)^j x^(2j) / (2j+2)! = T / (Q * 2^s) *)
  fun bsCosM1Rat (pNum2 : IntInf.int, pDenShift2 : int) (a : int, b : int)
      : IntInf.int * IntInf.int * int * IntInf.int =
    if Int.- (b, a) = 1 then
      if a = 0 then (z1, z2, 0, z1)
      else
        let
          val j = a
          val f = IntInf.fromInt (Int.* (Int.+ (Int.* (2, j), 1), Int.+ (Int.* (2, j), 2)))
        in
          (IntInf.~ pNum2, f, pDenShift2, IntInf.~ pNum2)
        end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, sL, tL) = bsCosM1Rat (pNum2, pDenShift2) (a, m)
        val (pR, qR, sR, tR) = bsCosM1Rat (pNum2, pDenShift2) (m, b)
        val p = IntInf.* (pL, pR)
        val q = IntInf.* (qL, qR)
        val s = Int.+ (sL, sR)
        val tL' = IntInf.<< (IntInf.* (tL, qR), Word.fromInt sR)
        val t = IntInf.+ (tL', IntInf.* (pL, tR))
      in
        (p, q, s, t)
      end

  fun chooseTrigTerms (shiftBits : int, targetBits : int) : int =
    let
      val ln2R = Math.ln 2.0
      val target = Real.fromInt targetBits
      val sh2 = Real.fromInt (Int.* (2, Int.max (0, shiftBits)))
      fun loop (j, accBits) =
        if Real.>= (accBits, target) then j
        else
          let
            val k1 = Real.fromInt (Int.* (2, j))
            val k2 = Real.fromInt (Int.+ (Int.* (2, j), 1))
          in
            loop (Int.+ (j, 1), accBits + sh2 + (Math.ln k1 + Math.ln k2) / ln2R)
          end
    in
      loop (1, 0.0)
    end

  fun sinCosChunkBS (wp : int, pNum : IntInf.int, pDenShift : int, shiftBits : int)
      : RealBall.t * RealBall.t =
    let
      val n = chooseTrigTerms (shiftBits, Int.+ (wp, 24))
      val pNum2 = IntInf.* (pNum, pNum)
      val pDenShift2 = Int.* (2, pDenShift)
      val xBall = RealBall.mul2Exp (RealBall.fromIntInf pNum, IntInf.fromInt (Int.~ pDenShift))
      val x2Ball = RealBall.sqr wp xBall
      val xMag = Mag.mul2Exp (Mag.fromIntInf (IntInf.abs pNum), IntInf.fromInt (Int.~ pDenShift))
      val x2Mag = Mag.sqr xMag

      val (pS, qS, sS, tS) = bsSinRat (pNum2, pDenShift2) (0, n)
      val sinRatio = RealBall.mul2Exp (RealBall.divide wp (RealBall.fromIntInf tS, RealBall.fromIntInf qS),
                                       IntInf.~ (IntInf.fromInt sS))
      val sinBase = RealBall.mul wp (xBall, sinRatio)
      val nextSinNum = Mag.mul (Mag.fromIntInf pS, Mag.fromIntInf pNum2)
      val twoN = IntInf.fromInt (Int.* (2, n))
      val nextSinDen = Mag.mul2Exp (Mag.mulLower (Mag.fromIntInfLower qS,
                                                  Mag.fromIntInfLower (IntInf.* (twoN, IntInf.+ (twoN, z1)))),
                                    IntInf.fromInt (Int.+ (sS, pDenShift2)))
      val sinTail0 = Mag.mul (xMag, Mag.divide (nextSinNum, nextSinDen))
      val sinRatioN = Mag.divide (x2Mag, Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, z2), IntInf.+ (twoN, IntInf.fromInt 3))))
      val sinTail = Mag.divide (sinTail0, Mag.subLower (Mag.one, sinRatioN))
      val sinVal = RealBall.addError (sinBase, sinTail)

      val (pC, qC, sC, tC) = bsCosM1Rat (pNum2, pDenShift2) (0, n)
      val cosRatio = RealBall.mul2Exp (RealBall.divide wp (RealBall.fromIntInf tC, RealBall.fromIntInf qC),
                                       IntInf.~ (IntInf.fromInt sC))
      val cosM1Base = RealBall.neg (RealBall.mul wp (x2Ball, cosRatio))
      val nextCosNum = Mag.mul (Mag.fromIntInf pC, Mag.fromIntInf pNum2)
      val nextCosDen = Mag.mul2Exp (Mag.mulLower (Mag.fromIntInfLower qC,
                                                  Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, z1), IntInf.+ (twoN, z2)))),
                                    IntInf.fromInt (Int.+ (sC, pDenShift2)))
      val cosTail0 = Mag.mul (x2Mag, Mag.divide (nextCosNum, nextCosDen))
      val cosRatioN = Mag.divide (x2Mag, Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, IntInf.fromInt 3), IntInf.+ (twoN, z4))))
      val cosTail = Mag.divide (cosTail0, Mag.subLower (Mag.one, cosRatioN))
      val cosM1Val = RealBall.addError (cosM1Base, cosTail)
    in
      (sinVal, cosM1Val)
    end

  fun sinCosSmallBS (wp : int, tBf : BigFloat.t) : RealBall.t * RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 32))
      fun loop (rem : RealBall.t, chunkBits : int, firstChunk : bool,
                sAcc : RealBall.t, cm1Acc : RealBall.t) : RealBall.t * RealBall.t =
        let
          val mRem = RealBall.mid rem
        in
          if BigFloat.isZero mRem then
            let val r = RealBall.rad rem
            in (RealBall.addError (sAcc, r), RealBall.addError (cm1Acc, r)) end
          else
            case topBit mRem of
              NONE =>
                let val r = RealBall.rad rem
                in (RealBall.addError (sAcc, r), RealBall.addError (cm1Acc, r)) end
            | SOME top =>
                let
                  val topI = IntInf.toInt (IntInf.max (IntInf.fromInt ~10000000, IntInf.min (z0, top)))
                  val shiftBits = Int.max (0, Int.~ (Int.+ (topI, 1)))
                in
                  if Int.>= (shiftBits, Int.+ (wp, 24)) then
                    let val r = ballMagUpper rem
                    in (RealBall.addError (sAcc, r), RealBall.addError (cm1Acc, r)) end
                  else
                    let
                      val takeBits = Int.min (chunkBits, Int.max (16, Int.- (Int.+ (wp, 24), shiftBits)))
                      val tkBf = BigFloat.round (takeBits, BigFloat.ToNearestEven, mRem)
                      val {man = ak, exp = ek} = valOf (BigFloat.toManExp tkBf)
                      val (pNum, pDenShift) =
                        if IntInf.compare (ek, z0) <> LESS then
                          (IntInf.<< (ak, Word.fromInt (IntInf.toInt ek)), 0)
                        else
                          (ak, IntInf.toInt (IntInf.~ ek))
                      val (sb, cm1b) = sinCosChunkBS (pw, pNum, pDenShift, shiftBits)
                      val (nextS, nextCm1) =
                        if firstChunk then (sb, cm1b)
                        else
                          let
                            val ca = RealBall.add pw (RealBall.one, cm1Acc)
                            val cb = RealBall.add pw (RealBall.one, cm1b)
                            val ns = RealBall.add pw (RealBall.mul pw (sAcc, cb), RealBall.mul pw (ca, sb))
                            val ncm1 =
                              RealBall.sub pw (
                                RealBall.add pw (RealBall.add pw (cm1Acc, cm1b), RealBall.mul pw (cm1Acc, cm1b)),
                                RealBall.mul pw (sAcc, sb))
                          in
                            (ns, ncm1)
                          end
                      val remNext = RealBall.sub pw (rem, RealBall.fromBigFloat tkBf)
                      val nextBits = if firstChunk then 16 else Int.min (pw, Int.* (chunkBits, 2))
                    in
                      loop (remNext, nextBits, false, nextS, nextCm1)
                    end
                end
        end
    in
      if BigFloat.isZero tBf then (RealBall.zero, RealBall.one)
      else
        let
          val (sVal, cm1Val) = loop (RealBall.fromBigFloat tBf, 16, true, RealBall.zero, RealBall.zero)
        in
          (sVal, RealBall.add pw (RealBall.one, cm1Val))
        end
    end

  (* Binary splitting for sum_{j=a}^{b-1} (-1)^j (pNum/2^pDenShift)^(2j) / (2j+1) = T / (B * Q * 2^s) *)
  fun bsAtanRat (pNum2 : IntInf.int, pDenShift2 : int) (a : int, b : int)
      : IntInf.int * IntInf.int * IntInf.int * int * IntInf.int =
    if Int.- (b, a) = 1 then
      let
        val j = a
        val p = if j = 0 then z1 else IntInf.~ pNum2
        val s = if j = 0 then 0 else pDenShift2
        val br = IntInf.fromInt (Int.+ (Int.* (2, j), 1))
      in
        (p, z1, br, s, p)
      end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, bL, sL, tL) = bsAtanRat (pNum2, pDenShift2) (a, m)
        val (pR, qR, bR, sR, tR) = bsAtanRat (pNum2, pDenShift2) (m, b)
        val p = IntInf.* (pL, pR)
        val q = IntInf.* (qL, qR)
        val br = IntInf.* (bL, bR)
        val s = Int.+ (sL, sR)
        val tL' = IntInf.<< (IntInf.* (IntInf.* (tL, bR), qR), Word.fromInt sR)
        val t = IntInf.+ (tL', IntInf.* (IntInf.* (pL, bL), tR))
      in
        (p, q, br, s, t)
      end

  fun atanChunkBS (wp : int, pNum : IntInf.int, pDenShift : int, shiftBits : int) : RealBall.t =
    let
      val bitsPerTerm = Int.max (1, Int.* (2, Int.max (1, shiftBits)))
      val n = Int.+ (Int.quot (Int.+ (wp, 24), bitsPerTerm), 2)
      val pNum2 = IntInf.* (pNum, pNum)
      val pDenShift2 = Int.* (2, pDenShift)
      val (p, q, br, s, t) = bsAtanRat (pNum2, pDenShift2) (0, n)
      val xBall = RealBall.mul2Exp (RealBall.fromIntInf pNum, IntInf.fromInt (Int.~ pDenShift))
      val ratio = RealBall.mul2Exp (RealBall.divide wp (RealBall.fromIntInf t, RealBall.fromIntInf (IntInf.* (br, q))),
                                    IntInf.~ (IntInf.fromInt s))
      val base = RealBall.mul wp (xBall, ratio)
      val xMag = Mag.mul2Exp (Mag.fromIntInf (IntInf.abs pNum), IntInf.fromInt (Int.~ pDenShift))
      val x2Mag = Mag.sqr xMag
      val absTermN =
        Mag.mul (xMag,
          Mag.divide (Mag.mul (Mag.fromIntInf (IntInf.abs p), Mag.fromIntInf pNum2),
            Mag.mul2Exp (Mag.mulLower (Mag.fromIntInfLower q, Mag.fromInt (Int.+ (Int.* (2, n), 1))),
                         IntInf.fromInt (Int.+ (s, pDenShift2)))))
      val tail = Mag.divide (absTermN, Mag.subLower (Mag.one, x2Mag))
    in
      RealBall.addError (base, tail)
    end

  (* ---- Core expm1 / exp on finite balls ---- *)

  fun expm1SmallBall (wp : int, x : RealBall.t) : RealBall.t =
    (* |mid x| <= 0.6 *)
    let
      val mx = RealBall.mid x
      val rx = RealBall.rad x
      val expMid =
        if BigFloat.isZero mx then RealBall.zero
        else if Int.> (wp, 3072) then expm1SmallBS (wp, mx)
        else
          let
            val mxMag = BigFloat.magUpper mx
            val mxShift = magNegCeilBits mxMag
            val r =
              if Int.>= (mxShift, 16) then 0
              else Int.min (18, Int.max (8, Int.quot (Real.ceil (Math.sqrt (Real.fromInt wp)), 2)))
            val u = RealBall.mul2Exp (RealBall.fromBigFloat mx, IntInf.fromInt (Int.~ r))
            val uMag = BigFloat.magUpper (RealBall.mid u)
            val uShift = Int.max (1, magNegCeilBits uMag)
            val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), uShift), 2))
            val poly = polyExpM1Ratio (wp, u, n)
            val expm1U = RealBall.mul wp (u, poly)
            val ratio = Mag.divide (uMag, Mag.fromInt (Int.+ (n, 2)))
            val tail = Mag.divide (Mag.divide (Mag.pow (uMag, Int.+ (n, 1)), factMagLower (Int.+ (n, 1))),
                                   Mag.subLower (Mag.one, ratio))
            val expm1U' = RealBall.addError (expm1U, tail)
            fun sqrLoop (0, v) = v
              | sqrLoop (k, v) =
                  let
                    val vSq = RealBall.sqr wp v
                    val twoV = RealBall.mul2Exp (v, z1)
                  in
                    sqrLoop (Int.- (k, 1), RealBall.add wp (twoV, vSq))
                  end
          in
            sqrLoop (r, expm1U')
          end
    in
      if Mag.isZero rx then expMid
      else
        let
          val expValMag = Mag.add (Mag.one, ballMagUpper expMid)
          val propErr = Mag.mul (expValMag, Mag.expm1 rx)
        in
          RealBall.addError (expMid, propErr)
        end
    end

  fun expMidpoint (wp : int, mx : BigFloat.t) : RealBall.t =
    if BigFloat.isZero mx then RealBall.one
    else
      case topBit mx of
        NONE => RealBall.one
      | SOME top =>
          if IntInf.compare (top, IntInf.fromInt 29) = GREATER then
            if BigFloat.gt (mx, BigFloat.zero) then RealBall.indeterminate
            else RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
          else
            let
              val mxMag = BigFloat.magUpper mx
            in
              if Mag.compare (mxMag, Mag.fromReal 0.5) <> GREATER then
                RealBall.add wp (RealBall.one, expm1SmallBall (wp, RealBall.fromBigFloat mx))
              else
                let
                  val extra = Int.max (0, IntInf.toInt top)
                  val wpRed = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.+ (extra, 32)))
                  val ln2Ball = RealConst.ln2 wpRed
                  val q = BigFloat.roundInt (BigFloat.divide (64, BigFloat.ToNearestEven, mx, RealBall.mid ln2Ball))
                  val t0 = RealBall.sub wpRed (RealBall.fromBigFloat mx, RealBall.mul wpRed (RealBall.fromIntInf q, ln2Ball))
                  val (k, t) =
                    if BigFloat.gt (RealBall.mid t0, halfBf) then
                      (IntInf.+ (q, z1), RealBall.sub wpRed (t0, ln2Ball))
                    else if BigFloat.lt (RealBall.mid t0, BigFloat.neg halfBf) then
                      (IntInf.- (q, z1), RealBall.add wpRed (t0, ln2Ball))
                    else (q, t0)
                in
                  if IntInf.compare (IntInf.abs k, maxExpLim) = GREATER then
                    if IntInf.sign k > 0 then RealBall.indeterminate
                    else RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
                  else
                    let
                      val expT = RealBall.add wp (RealBall.one, expm1SmallBall (wp, t))
                    in
                      RealBall.mul2Exp (expT, k)
                    end
                end
            end

  fun exp (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.zero
      else if Mag.isInf rx then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.one
      else
        let
          val wp = workPrec (prec, 0)
          val hiTop =
            case topBit (RealBall.upper 64 x) of
              NONE => ~1
            | SOME t => IntInf.toInt (IntInf.min (IntInf.fromInt 1000, IntInf.max (IntInf.fromInt ~1000, t)))
        in
          if BigFloat.lt (RealBall.upper 64 x, BigFloat.fromIntInf (IntInf.~ expArgCap)) then
            RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
          else if Int.>= (hiTop, 29) andalso BigFloat.gt (RealBall.upper 64 x, BigFloat.fromIntInf expArgCap) then
            RealBall.indeterminate
          else
            let
              val expM = expMidpoint (wp, mx)
            in
              if not (RealBall.isFinite expM) then RealBall.indeterminate
              else if Mag.isZero rx then RealBall.add prec (expM, RealBall.zero)
              else
                let
                  val prop = Mag.mul (ballMagUpper expM, Mag.expm1 rx)
                in
                  if Mag.isInf prop then RealBall.indeterminate
                  else RealBall.add prec (RealBall.addError (expM, prop), RealBall.zero)
                end
            end
        end
    end

  fun expm1 (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.negOne
      else if Mag.isInf rx then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if Mag.compare (ballMagUpper x, Mag.fromReal 0.5) <> GREATER then
        let val wp = workPrec (prec, 0)
        in RealBall.add prec (expm1SmallBall (wp, x), RealBall.zero) end
      else
        let
          val wp = workPrec (prec, 0)
          val e = exp wp x
        in
          if not (RealBall.isFinite e) then RealBall.indeterminate
          else RealBall.sub prec (e, RealBall.one)
        end
    end

  fun exp2 (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.zero
      else if Mag.isInf rx then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.one
      else if BigFloat.gt (RealBall.upper 64 x, BigFloat.fromIntInf maxExpLim) then
        RealBall.indeterminate
      else if BigFloat.lt (RealBall.upper 64 x, BigFloat.fromIntInf (IntInf.~ maxExpLim)) then
        RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
      else
        case RealBall.floor x of
          SOME n =>
            if RealBall.eq (x, RealBall.fromIntInf n) = RealBall.SurelyTrue then
              if IntInf.compare (n, maxExpLim) = GREATER then RealBall.indeterminate
              else if IntInf.compare (n, IntInf.~ maxExpLim) = LESS then
                RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
              else RealBall.fromBigFloat (BigFloat.from2Exp n)
            else
              let
                val wp = workPrec (prec, 0)
                val hi = RealBall.upper wp x
              in
                if BigFloat.gt (hi, BigFloat.fromIntInf maxExpLim) then RealBall.indeterminate
                else if BigFloat.lt (hi, BigFloat.fromIntInf (IntInf.~ maxExpLim)) then
                  RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
                else
                  let
                    val k = BigFloat.roundInt (BigFloat.round (64, BigFloat.ToNearestEven, mx))
                    val f = RealBall.sub wp (x, RealBall.fromIntInf k)
                    val ef = exp wp (RealBall.mul wp (f, RealConst.ln2 wp))
                  in
                    RealBall.add prec (RealBall.mul2Exp (ef, k), RealBall.zero)
                  end
              end
        | NONE =>
            let
              val wp = workPrec (prec, 0)
            in
              case topBit mx of
                SOME top =>
                  if IntInf.compare (top, IntInf.fromInt 30) = GREATER then
                    RealBall.indeterminate
                  else
                    let
                      val k = BigFloat.roundInt mx
                      val f = RealBall.sub wp (x, RealBall.fromIntInf k)
                      val ef = exp wp (RealBall.mul wp (f, RealConst.ln2 wp))
                    in
                      RealBall.add prec (RealBall.mul2Exp (ef, k), RealBall.zero)
                    end
              | NONE => RealBall.add prec (exp wp (RealBall.mul wp (x, RealConst.ln2 wp)), RealBall.zero)
            end
    end

  fun exp10 (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.zero
      else if Mag.isInf rx then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.one
      else
        let
          val expLim10 = IntInf.fromInt 302000000
        in
          if BigFloat.gt (RealBall.upper 64 x, BigFloat.fromIntInf expLim10) then RealBall.indeterminate
          else if BigFloat.lt (RealBall.upper 64 x, BigFloat.fromIntInf (IntInf.~ expLim10)) then
            RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
          else
            let
              val extra =
                case topBit mx of
                  SOME t =>
                    if IntInf.compare (t, z0) <> GREATER then 0
                    else if IntInf.compare (t, IntInf.fromInt 32) = GREATER then 32
                    else IntInf.toInt t
                | NONE => 0
              val wp = workPrec (prec, Int.+ (extra, 4))
            in
              exp prec (RealBall.mul wp (x, RealConst.ln10 wp))
            end
        end
    end

  (* ---- Core ln / log1p / agm ---- *)

  fun agmPositiveExact (wp : int, a0 : BigFloat.t, b0 : BigFloat.t) : RealBall.t =
    if BigFloat.equal (a0, b0) then RealBall.fromBigFloat a0
    else
      let
        val (aMax, bMin) = if BigFloat.ge (a0, b0) then (a0, b0) else (b0, a0)
        val eShift =
          case topBit aMax of
            SOME t => t
          | NONE => z0
        val aS = RealBall.fromBigFloat (BigFloat.mul2Exp (aMax, IntInf.~ eShift))
        val bS = RealBall.fromBigFloat (BigFloat.mul2Exp (bMin, IntInf.~ eShift))
        val targetShift = Int.~ (Int.+ (wp, 8))
        fun loop (k, a, b) =
          if Int.>= (k, 200) then RealBall.union wp (a, b)
          else
            let
              val aNext = RealBall.mul2Exp (RealBall.add wp (a, b), IntInf.~ z1)
              val bNext = RealBall.sqrt wp (RealBall.mul wp (a, b))
              val diff = RealBall.abs (RealBall.sub wp (aNext, bNext))
              val diffMag = ballMagUpper diff
              val aLo = ballAbsLower aNext
            in
              if Int.>= (k, 1) andalso
                 Mag.compare (diffMag, Mag.mul2Exp (aLo, IntInf.fromInt targetShift)) <> GREATER then
                RealBall.union wp (aNext, bNext)
              else
                loop (Int.+ (k, 1), aNext, bNext)
            end
      in
        RealBall.mul2Exp (loop (0, aS, bS), eShift)
      end

  fun agmPositiveBall (wp : int, a : RealBall.t, b : RealBall.t) : RealBall.t =
    if RealBall.isExact a andalso RealBall.isExact b then
      agmPositiveExact (wp, RealBall.mid a, RealBall.mid b)
    else if Int.>= (RealBall.relAccuracyBits a, Int.quot (wp, 2)) andalso
            Int.>= (RealBall.relAccuracyBits b, Int.quot (wp, 2)) then
      let
        val eShift =
          case topBit (BigFloat.max (RealBall.mid a, RealBall.mid b)) of
            SOME t => t
          | NONE => z0
        val aS = RealBall.mul2Exp (a, IntInf.~ eShift)
        val bS = RealBall.mul2Exp (b, IntInf.~ eShift)
        val targetShift = Int.~ (Int.+ (wp, 8))
        fun loop (k, ak, bk) =
          if Int.>= (k, 200) then RealBall.union wp (ak, bk)
          else
            let
              val aNext = RealBall.mul2Exp (RealBall.add wp (ak, bk), IntInf.~ z1)
              val bNext = RealBall.sqrt wp (RealBall.mul wp (ak, bk))
              val diff = RealBall.abs (RealBall.sub wp (aNext, bNext))
            in
              if Int.>= (k, 1) andalso
                 Mag.compare (ballMagUpper diff, Mag.mul2Exp (ballAbsLower aNext, IntInf.fromInt targetShift)) <> GREATER then
                RealBall.union wp (aNext, bNext)
              else
                loop (Int.+ (k, 1), aNext, bNext)
            end
      in
        RealBall.mul2Exp (loop (0, aS, bS), eShift)
      end
    else
      let
        val aLo = RealBall.lower wp a
        val bLo = RealBall.lower wp b
        val aHi = RealBall.upper wp a
        val bHi = RealBall.upper wp b
        val loRes = agmPositiveExact (wp, aLo, bLo)
        val hiRes = agmPositiveExact (wp, aHi, bHi)
      in
        RealBall.fromInterval wp (RealBall.lower wp loRes, RealBall.upper wp hiRes)
      end

  fun agm (prec : int) (a : RealBall.t, b : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isNonNegative a) orelse not (RealBall.isNonNegative b) then
        RealBall.indeterminate
      else if RealBall.isZero a orelse RealBall.isZero b then
        RealBall.zero
      else if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) then
        if Mag.isInf (RealBall.rad a) orelse Mag.isInf (RealBall.rad b) then RealBall.indeterminate
        else RealBall.posInf
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.containsZero a orelse RealBall.containsZero b then
            let
              val hiRes = agmPositiveExact (wp, RealBall.upper wp a, RealBall.upper wp b)
            in
              RealBall.fromInterval prec (BigFloat.zero, RealBall.upper wp hiRes)
            end
          else if RealBall.eq (a, b) = RealBall.SurelyTrue then
            RealBall.add prec (a, RealBall.zero)
          else
            RealBall.add prec (agmPositiveBall (wp, a, b), RealBall.zero)
        end
    end

  (* Evaluate 2 * atanh(v) = 2 * v * sum_{j>=0} v^(2j) / (2j+1) for |v| <= 0.25 at wp. *)
  fun twoAtanhSmall (wp : int, v : RealBall.t) : RealBall.t =
    if RealBall.isZero v then RealBall.zero
    else
      let
        val vMag = ballMagUpper v
        val vShift = magNegCeilBits vMag
        val r =
          if Int.>= (vShift, 16) then 0
          else Int.min (16, Int.max (8, Int.quot (Real.ceil (Math.sqrt (Real.fromInt wp)), 2)))
        val wpR = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.+ (r, 24)))
        (* v <- v / (1 + sqrt(1 - v^2)) repeated r times *)
        fun halve (0, u) = u
          | halve (k, u) =
              let
                val u2 = RealBall.sqr wpR u
                val den = RealBall.add wpR (RealBall.one, RealBall.sqrt wpR (RealBall.sub wpR (RealBall.one, u2)))
              in
                halve (Int.- (k, 1), RealBall.divide wpR (u, den))
              end
        val u = halve (r, v)
        val uMag = ballMagUpper u
        val uShift = Int.max (1, magNegCeilBits uMag)
        val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), Int.* (2, uShift)), 2))
        val w = RealBall.sqr wpR u
        val wMag = Mag.sqr uMag
        val poly = polyOddRecipSeries (wpR, w, n, false)
        val sumVal = RealBall.mul wpR (u, poly)
        val tail = Mag.divide (Mag.mul (uMag, Mag.pow (wMag, n)),
                               Mag.mulLower (Mag.fromInt (Int.+ (Int.* (2, n), 1)), Mag.subLower (Mag.one, wMag)))
        val atanhU = RealBall.addError (sumVal, tail)
      in
        RealBall.mul2Exp (atanhU, IntInf.fromInt (Int.+ (r, 1)))
      end

  (* Compute ln(u) for exact BigFloat u in [1/sqrt(2), sqrt(2)]. *)
  fun lnReducedExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.equal (u, BigFloat.one) then RealBall.zero
    else if Int.>= (wp, 4096) then
      (* Brent-Salamin AGM formula:
         ln(s) = pi / (2 * AGM(1, 4/s)) - R, 0 <= R <= 6 * ln(s) / s^2, s = u * 2^m *)
      let
        val m = Int.+ (Int.quot (wp, 2), 20)
        val wpAgm = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 48))
        val s = RealBall.mul2Exp (RealBall.fromBigFloat u, IntInf.fromInt m)
        val kPrime = RealBall.divide wpAgm (fourBall, s)
        val g = agmPositiveBall (wpAgm, RealBall.one, kPrime)
        val kVal = RealBall.divide wpAgm (RealConst.pi wpAgm, RealBall.mul2Exp (g, z1))
        val mLn2 = RealBall.mul wpAgm (RealBall.fromIntInf (IntInf.fromInt m), RealConst.ln2 wpAgm)
        val lnU0 = RealBall.sub wpAgm (kVal, mLn2)
        val agmErr = Mag.mul2Exp (Mag.fromInt (Int.* (6, Int.+ (m, 2))),
                                  IntInf.fromInt (Int.- (2, Int.* (2, m))))
      in
        RealBall.addError (lnU0, agmErr)
      end
    else
      let
        val pw = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 24))
        val uBall = RealBall.fromBigFloat u
        val v = RealBall.divide pw (RealBall.sub pw (uBall, RealBall.one), RealBall.add pw (uBall, RealBall.one))
      in
        twoAtanhSmall (pw, v)
      end

  val sqrt2ApproxBf : BigFloat.t = BigFloat.fromRealExact 1.4142135623730951

  fun lnExact (wp : int, mx : BigFloat.t) : RealBall.t =
    if BigFloat.equal (mx, BigFloat.one) then RealBall.zero
    else
      case BigFloat.toManExp mx of
        NONE => RealBall.indeterminate
      | SOME {man, exp} =>
          if IntInf.compare (man, z1) = EQUAL then
            RealBall.mul wp (RealBall.fromIntInf exp, RealConst.ln2 wp)
          else
            let
              val b = Int.+ (IntInf.log2 man, 1)
              val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
              val u0 = BigFloat.mul2Exp (mx, IntInf.~ top)
              val (k, u) =
                if BigFloat.gt (u0, sqrt2ApproxBf) then
                  (IntInf.+ (top, z1), BigFloat.mul2Exp (u0, IntInf.~ z1))
                else
                  (top, u0)
              val lnU = lnReducedExact (wp, u)
              val kTerm =
                if IntInf.compare (k, z0) = EQUAL then RealBall.zero
                else RealBall.mul wp (RealBall.fromIntInf k, RealConst.ln2 wp)
            in
              RealBall.add wp (kTerm, lnU)
            end

  fun ln (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.indeterminate
      else if not (RealBall.isPositive x) then RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.isZero rx then
            RealBall.add prec (lnExact (wp, mx), RealBall.zero)
          else if Int.< (RealBall.relAccuracyBits x, 32) then
            let
              val loRes = lnExact (wp, RealBall.lower wp x)
              val hiRes = lnExact (wp, RealBall.upper wp x)
            in
              RealBall.fromInterval prec (RealBall.lower wp loRes, RealBall.upper wp hiRes)
            end
          else
            let
              val lnM = lnExact (wp, mx)
              val xLo = ballAbsLower x
              val propErr = Mag.log1p (Mag.divide (rx, xLo))
            in
              RealBall.add prec (RealBall.addError (lnM, propErr), RealBall.zero)
            end
        end
    end

  fun log1p (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.indeterminate
      else if RealBall.gt (x, RealBall.negOne) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if Mag.compare (ballMagUpper x, Mag.fromReal 0.25) <> GREATER then
        let
          val wp = workPrec (prec, 0)
        in
          if Int.< (wp, 4096) orelse
             Mag.compare (ballMagUpper x, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 8))))) <> GREATER then
            let
              val v = RealBall.divide wp (x, RealBall.add wp (twoBall, x))
            in
              RealBall.add prec (twoAtanhSmall (wp, v), RealBall.zero)
            end
          else
            let
              val shift = magNegCeilBits (ballMagUpper x)
              val wp1 = workPrec (prec, Int.+ (shift, 16))
            in
              ln prec (RealBall.add wp1 (RealBall.one, x))
            end
        end
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isNegative x andalso Mag.isFinite rx andalso Int.< (RealBall.relAccuracyBits (RealBall.add 64 (RealBall.one, x)), 16) then
            let
              val lo = RealBall.lower (Int.min (BigFloat.maxPrecBits, Int.+ (BigFloat.bitLength mx, 64))) x
              val hi = RealBall.upper (Int.min (BigFloat.maxPrecBits, Int.+ (BigFloat.bitLength mx, 64))) x
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength lo, 64)))
              val p2 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength hi, 64)))
              val onePlusLo = RealBall.add p1 (RealBall.one, RealBall.fromBigFloat lo)
              val onePlusHi = RealBall.add p2 (RealBall.one, RealBall.fromBigFloat hi)
              val lnLo = ln wp onePlusLo
              val lnHi = ln wp onePlusHi
            in
              RealBall.fromInterval prec (RealBall.lower wp lnLo, RealBall.upper wp lnHi)
            end
          else
            let
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
            in
              ln prec (RealBall.add p1 (RealBall.one, x))
            end
        end
    end

  fun log2 (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isPositive x) then RealBall.indeterminate
      else if RealBall.isExact x then
        (case BigFloat.toManExp (RealBall.mid x) of
           NONE => if BigFloat.isInf (RealBall.mid x) then RealBall.posInf else RealBall.indeterminate
         | SOME {man, exp} =>
             if IntInf.compare (man, z1) = EQUAL then
               RealBall.add prec (RealBall.fromIntInf exp, RealBall.zero)
             else
               let val wp = workPrec (prec, 0)
               in RealBall.divide prec (ln wp x, RealConst.ln2 wp) end)
      else if not (RealBall.isFinite x) then
        if Mag.isInf (RealBall.rad x) then RealBall.indeterminate else RealBall.posInf
      else
        let val wp = workPrec (prec, 0)
        in RealBall.divide prec (ln wp x, RealConst.ln2 wp) end
    end

  fun log10 (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isPositive x) then RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else if not (RealBall.isFinite x) then
        if Mag.isInf (RealBall.rad x) then RealBall.indeterminate else RealBall.posInf
      else
        let val wp = workPrec (prec, 0)
        in RealBall.divide prec (ln wp x, RealConst.ln10 wp) end
    end

  fun logBase (prec : int) (base : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isPositive base) orelse not (RealBall.isPositive x) then
        RealBall.indeterminate
      else if RealBall.containsInt (base, z1) then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue andalso RealBall.isFinite base then
        RealBall.zero
      else if not (RealBall.isFinite x) then
        if Mag.isInf (RealBall.rad x) orelse not (RealBall.isFinite base) then RealBall.indeterminate
        else if RealBall.provablyGt (base, RealBall.one) then RealBall.posInf
        else RealBall.negInf
      else if not (RealBall.isFinite base) then
        if Mag.isInf (RealBall.rad base) then RealBall.indeterminate
        else RealBall.zero
      else
        let val wp = workPrec (prec, 0)
        in RealBall.divide prec (ln wp x, ln wp base) end
    end

  fun pow (prec : int) (x : RealBall.t, y : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if BigFloat.isNan (RealBall.mid x) orelse BigFloat.isNan (RealBall.mid y) then
        RealBall.indeterminate
      else if RealBall.isExact y andalso BigFloat.isFinite (RealBall.mid y) andalso
              (case BigFloat.toManExp (RealBall.mid y) of
                 NONE => true
               | SOME {exp, ...} => IntInf.compare (exp, z0) <> LESS) then
        let
          val my = RealBall.mid y
        in
          case BigFloat.toManExp my of
            NONE => RealBall.one
          | SOME {exp, ...} =>
              if IntInf.compare (exp, IntInf.fromInt 30) = GREATER then
                if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.one
                else if RealBall.eq (x, RealBall.negOne) = RealBall.SurelyTrue then RealBall.one
                else RealBall.indeterminate
              else
                RealBall.powInt prec (x, BigFloat.trunc my)
        end
      else if not (RealBall.isPositive x) then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue andalso RealBall.isFinite y then
        RealBall.one
      else if not (RealBall.isFinite x) then
        if Mag.isInf (RealBall.rad x) then RealBall.indeterminate
        else if RealBall.isPositive y then RealBall.posInf
        else if RealBall.isNegative y then RealBall.zero
        else RealBall.indeterminate
      else if not (RealBall.isFinite y) then
        if Mag.isInf (RealBall.rad y) then RealBall.indeterminate
        else if RealBall.provablyGt (x, RealBall.one) then
          if BigFloat.gt (RealBall.mid y, BigFloat.zero) then RealBall.posInf else RealBall.zero
        else if RealBall.provablyLt (x, RealBall.one) then
          if BigFloat.gt (RealBall.mid y, BigFloat.zero) then RealBall.zero else RealBall.posInf
        else RealBall.indeterminate
      else
        let
          val wp0 = workPrec (prec, 0)
          val lnx = ln wp0 x
          val extra =
            case topBit (BigFloat.mul (64, BigFloat.ToNearestEven, RealBall.mid y, RealBall.mid lnx)) of
              SOME t =>
                if IntInf.compare (t, z0) <> GREATER then 0
                else if IntInf.compare (t, IntInf.fromInt 2000) = GREATER then 2000
                else IntInf.toInt t
            | NONE => 0
          val wp = workPrec (prec, extra)
        in
          exp prec (RealBall.mul wp (y, ln wp x))
        end
    end

  (* ---- Core trigonometric functions ---- *)

  (* sin(t) and cos(t) for small RealBall t with |mid t| <= 0.9. *)
  fun sinCosSmall (wp : int, t : RealBall.t) : RealBall.t * RealBall.t =
    let
      val mt = RealBall.mid t
      val rt = RealBall.rad t
    in
      if RealBall.isZero t then (RealBall.zero, RealBall.one)
      else if BigFloat.isZero mt then
        let val s = RealBall.fromMidRad (BigFloat.zero, Mag.min (Mag.one, rt))
            val c = clampUnit (wp, RealBall.fromMidRad (BigFloat.one, Mag.min (Mag.fromInt 2, Mag.mul2Exp (Mag.sqr rt, IntInf.~ z1))))
        in (s, c) end
      else
        let
          val (sMid, cMid) =
            if Int.> (wp, 3072) then sinCosSmallBS (wp, mt)
            else
              let
                val mtMag = BigFloat.magUpper mt
                val mtShift = magNegCeilBits mtMag
                val r =
                  if Int.>= (mtShift, 16) then 0
                  else Int.min (18, Int.max (8, Int.quot (Real.ceil (Math.sqrt (Real.fromInt wp)), 2)))
                val u = RealBall.mul2Exp (RealBall.fromBigFloat mt, IntInf.fromInt (Int.~ r))
                val u2 = RealBall.sqr wp u
                val uMag = BigFloat.magUpper (RealBall.mid u)
                val u2Mag = Mag.sqr uMag
                val uShift = Int.max (1, magNegCeilBits uMag)
                val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), Int.* (2, uShift)), 2))
                val sPoly = polySinSeries (wp, u2, n)
                val cPoly = polyCosM1Series (wp, u2, n)
                val s0 = RealBall.mul wp (u, sPoly)
                val cm1_0 = RealBall.mul wp (u2, cPoly)
                val twoN = IntInf.fromInt (Int.* (2, n))
                val sRatio = Mag.divide (u2Mag, Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, z2), IntInf.+ (twoN, IntInf.fromInt 3))))
                val sTail = Mag.divide (Mag.divide (Mag.pow (uMag, Int.+ (Int.* (2, n), 1)),
                                                    factMagLower (Int.+ (Int.* (2, n), 1))),
                                        Mag.subLower (Mag.one, sRatio))
                val cRatio = Mag.divide (u2Mag, Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, IntInf.fromInt 3), IntInf.+ (twoN, z4))))
                val cTail = Mag.divide (Mag.divide (Mag.pow (uMag, Int.+ (Int.* (2, n), 2)),
                                                    factMagLower (Int.+ (Int.* (2, n), 2))),
                                        Mag.subLower (Mag.one, cRatio))
                val sU = RealBall.addError (s0, sTail)
                val cm1U = RealBall.addError (cm1_0, cTail)
                fun doubleLoop (0, s, cm1) = (s, RealBall.add wp (RealBall.one, cm1))
                  | doubleLoop (k, s, cm1) =
                      let
                        val c = RealBall.add wp (RealBall.one, cm1)
                        val sNext = RealBall.mul2Exp (RealBall.mul wp (s, c), z1)
                        val cm1Next = RealBall.neg (RealBall.mul2Exp (RealBall.sqr wp s, z1))
                      in
                        doubleLoop (Int.- (k, 1), sNext, cm1Next)
                      end
              in
                doubleLoop (r, sU, cm1U)
              end
          val prop = Mag.min (Mag.fromInt 2, rt)
        in
          (clampUnit (wp, RealBall.addError (sMid, prop)),
           clampUnit (wp, RealBall.addError (cMid, prop)))
        end
    end

  fun rotateQuadrant (q4 : int, s : RealBall.t, c : RealBall.t) : RealBall.t * RealBall.t =
    case q4 of
      0 => (s, c)
    | 1 => (c, RealBall.neg s)
    | 2 => (RealBall.neg s, RealBall.neg c)
    | _ => (RealBall.neg c, s)

  fun sinCos (prec : int) (x : RealBall.t) : RealBall.t * RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx orelse BigFloat.isInf mx then (RealBall.indeterminate, RealBall.indeterminate)
      else if Mag.isInf rx orelse Mag.compare (rx, Mag.fromInt 4) <> LESS then (unitBall, unitBall)
      else if RealBall.isZero x then (RealBall.zero, RealBall.one)
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.compare (BigFloat.magUpper mx, Mag.fromReal 0.785) <> GREATER then
            let val (s, c) = sinCosSmall (wp, x)
            in (RealBall.add prec (s, RealBall.zero), RealBall.add prec (c, RealBall.zero)) end
          else
            case topBit mx of
              NONE => (RealBall.zero, RealBall.one)
            | SOME top =>
                if IntInf.compare (top, IntInf.fromInt (Int.- (BigFloat.maxPrecBits, 64))) = GREATER then
                  (unitBall, unitBall)
                else
                  let
                    val extra = Int.max (0, IntInf.toInt top)
                    val wpRed = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.+ (extra, 32)))
                    val halfPiBall = RealConst.halfPi wpRed
                    val qP = Int.min (BigFloat.maxPrecBits, Int.+ (extra, 64))
                    val q0 = BigFloat.roundInt (BigFloat.divide (qP, BigFloat.ToNearestEven, mx, RealBall.mid halfPiBall))
                    val t0 = RealBall.sub wpRed (RealBall.fromBigFloat mx,
                               RealBall.mul wpRed (RealBall.fromIntInf q0, halfPiBall))
                    val (q, t) =
                      if BigFloat.gt (RealBall.mid t0, BigFloat.fromRealExact 0.79) then
                        (IntInf.+ (q0, z1), RealBall.sub wpRed (t0, halfPiBall))
                      else if BigFloat.lt (RealBall.mid t0, BigFloat.fromRealExact ~0.79) then
                        (IntInf.- (q0, z1), RealBall.add wpRed (t0, halfPiBall))
                      else (q0, t0)
                  in
                    if Mag.compare (ballMagUpper t, Mag.fromReal 0.88) = GREATER then
                      (unitBall, unitBall)
                    else
                      let
                        val q4 = IntInf.toInt (IntInf.mod (q, z4))
                        val (st, ct) = sinCosSmall (wp, t)
                        val (sRot, cRot) = rotateQuadrant (q4, st, ct)
                        val prop = Mag.min (Mag.fromInt 2, rx)
                      in
                        (clampUnit (prec, RealBall.add prec (RealBall.addError (sRot, prop), RealBall.zero)),
                         clampUnit (prec, RealBall.add prec (RealBall.addError (cRot, prop), RealBall.zero)))
                      end
                  end
        end
    end

  fun sin (prec : int) (x : RealBall.t) : RealBall.t = #1 (sinCos prec x)
  fun cos (prec : int) (x : RealBall.t) : RealBall.t = #2 (sinCos prec x)

  fun tan (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, 0)
      val (s, c) = sinCos wp x
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite c) orelse RealBall.containsZero c then
        RealBall.indeterminate
      else if Mag.compare (RealBall.rad x, Mag.fromReal 0.05) = GREATER andalso RealBall.isFinite x then
        let
          val lo = RealBall.fromBigFloat (RealBall.lower wp x)
          val hi = RealBall.fromBigFloat (RealBall.upper wp x)
          val (sLo, cLo) = sinCos wp lo
          val (sHi, cHi) = sinCos wp hi
          val tLo = RealBall.divide wp (sLo, cLo)
          val tHi = RealBall.divide wp (sHi, cHi)
          val sameSign =
            (RealBall.isPositive c andalso RealBall.isPositive cLo andalso RealBall.isPositive cHi) orelse
            (RealBall.isNegative c andalso RealBall.isNegative cLo andalso RealBall.isNegative cHi)
        in
          if sameSign andalso RealBall.isFinite tLo andalso RealBall.isFinite tHi then
            let
              val a = RealBall.lower wp tLo
              val b = RealBall.upper wp tHi
            in
              if BigFloat.le (a, b) then RealBall.fromInterval prec (a, b)
              else RealBall.divide prec (s, c)
            end
          else RealBall.divide prec (s, c)
        end
      else RealBall.divide prec (s, c)
    end

  fun cot (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, 0)
      val (s, c) = sinCos wp x
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite c) orelse RealBall.containsZero s then
        RealBall.indeterminate
      else if Mag.compare (RealBall.rad x, Mag.fromReal 0.05) = GREATER andalso RealBall.isFinite x then
        let
          val lo = RealBall.fromBigFloat (RealBall.lower wp x)
          val hi = RealBall.fromBigFloat (RealBall.upper wp x)
          val (sLo, cLo) = sinCos wp lo
          val (sHi, cHi) = sinCos wp hi
          val c1 = RealBall.divide wp (cHi, sHi)
          val c2 = RealBall.divide wp (cLo, sLo)
          val sameSign =
            (RealBall.isPositive s andalso RealBall.isPositive sLo andalso RealBall.isPositive sHi) orelse
            (RealBall.isNegative s andalso RealBall.isNegative sLo andalso RealBall.isNegative sHi)
        in
          if sameSign andalso RealBall.isFinite c1 andalso RealBall.isFinite c2 then
            let
              val a = RealBall.lower wp c1
              val b = RealBall.upper wp c2
            in
              if BigFloat.le (a, b) then RealBall.fromInterval prec (a, b)
              else RealBall.divide prec (c, s)
            end
          else RealBall.divide prec (c, s)
        end
      else RealBall.divide prec (c, s)
    end

  fun sec (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, 0)
      val c = cos wp x
    in
      if not (RealBall.isFinite c) orelse RealBall.containsZero c then RealBall.indeterminate
      else RealBall.inv prec c
    end

  fun csc (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, 0)
      val s = sin wp x
    in
      if not (RealBall.isFinite s) orelse RealBall.containsZero s then RealBall.indeterminate
      else RealBall.inv prec s
    end

  (* Exact reduction of mx = q * (1/2) + r with |r| <= 1/4, returning (q mod 4, r). *)
  fun reduceHalfPiRatio (mx : BigFloat.t) : int * BigFloat.t =
    case BigFloat.toManExp mx of
      NONE => (0, BigFloat.zero)
    | SOME {man, exp} =>
        if IntInf.compare (exp, z1) <> LESS then (0, BigFloat.zero)
        else if IntInf.compare (exp, z0) = EQUAL then (2, BigFloat.zero)
        else if IntInf.compare (exp, IntInf.~ z1) = EQUAL then
          let val m4 = IntInf.toInt (IntInf.mod (man, z4))
          in (m4, BigFloat.zero) end
        else
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
          in
            if IntInf.compare (top, IntInf.~ z2) = LESS then (0, mx)
            else
              let
                val pExact = Int.min (BigFloat.maxPrecBits, Int.+ (b, 4))
                val q = BigFloat.roundInt (BigFloat.mul2Exp (mx, z1))
                val q4 = IntInf.toInt (IntInf.mod (q, z4))
                val r = BigFloat.sub (pExact, BigFloat.ToNearestEven, mx,
                          BigFloat.mul2Exp (BigFloat.fromIntInf q, IntInf.~ z1))
              in
                (q4, r)
              end
          end

  fun sinCosPi (prec : int) (x : RealBall.t) : RealBall.t * RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx orelse BigFloat.isInf mx then (RealBall.indeterminate, RealBall.indeterminate)
      else if Mag.isInf rx orelse Mag.compare (rx, Mag.one) <> LESS then (unitBall, unitBall)
      else
        let
          val (q4, r) = reduceHalfPiRatio mx
        in
          if BigFloat.isZero r andalso Mag.isZero rx then
            case q4 of
              0 => (RealBall.zero, RealBall.one)
            | 1 => (RealBall.one, RealBall.zero)
            | 2 => (RealBall.zero, RealBall.negOne)
            | _ => (RealBall.negOne, RealBall.zero)
          else
            let
              val wp = workPrec (prec, 0)
              val (st, ct) =
                if BigFloat.isZero r then (RealBall.zero, RealBall.one)
                else
                  let val t = RealBall.mul wp (RealConst.pi wp, RealBall.fromBigFloat r)
                  in sinCosSmall (wp, t) end
              val (sRot, cRot) = rotateQuadrant (q4, st, ct)
              val prop = Mag.min (Mag.fromInt 2, Mag.mul (piUpperMag, rx))
            in
              (clampUnit (prec, RealBall.add prec (RealBall.addError (sRot, prop), RealBall.zero)),
               clampUnit (prec, RealBall.add prec (RealBall.addError (cRot, prop), RealBall.zero)))
            end
        end
    end

  fun sinPi (prec : int) (x : RealBall.t) : RealBall.t = #1 (sinCosPi prec x)
  fun cosPi (prec : int) (x : RealBall.t) : RealBall.t = #2 (sinCosPi prec x)

  fun tanPi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, 0)
      val (s, c) = sinCosPi wp x
    in
      if not (RealBall.isFinite s) orelse not (RealBall.isFinite c) orelse RealBall.containsZero c then
        RealBall.indeterminate
      else if RealBall.isZero s then RealBall.zero
      else RealBall.divide prec (s, c)
    end

  fun sinc (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if Mag.isInf rx then sincRangeBall
      else if RealBall.isZero x then RealBall.one
      else if Mag.compare (ballMagUpper x, Mag.one) <> GREATER then
        (* |x| <= 1: Taylor series sum_{j=0}^{n-1} (-1)^j x^(2j) / (2j+1)! *)
        let
          val wp = workPrec (prec, 0)
          val xMag = ballMagUpper x
          val xShift = magNegCeilBits xMag
          val x2 = RealBall.sqr wp x
          val x2Mag = Mag.sqr xMag
        in
          if Int.<= (wp, 3072) orelse Int.>= (xShift, 16) then
            let
              val bitsPerTerm = Int.max (3, Int.* (2, xShift))
              val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), bitsPerTerm), 3))
              val poly = polySinSeries (wp, x2, n)
              val twoN = IntInf.fromInt (Int.* (2, n))
              val ratio = Mag.divide (x2Mag, Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, z2), IntInf.+ (twoN, IntInf.fromInt 3))))
              val tail = Mag.divide (Mag.divide (Mag.pow (xMag, Int.* (2, n)),
                                                 factMagLower (Int.+ (Int.* (2, n), 1))),
                                     Mag.subLower (Mag.one, ratio))
            in
              RealBall.add prec (RealBall.addError (poly, tail), RealBall.zero)
            end
          else if RealBall.isNonzero x then
            RealBall.divide prec (sin wp x, x)
          else
            sincRangeBall
        end
      else if RealBall.isNonzero x then
        let val wp = workPrec (prec, 0)
        in RealBall.divide prec (sin wp x, x) end
      else
        sincRangeBall
    end

  fun sincPi (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if Mag.isInf rx then sincRangeBall
      else if RealBall.isZero x then RealBall.one
      else if Mag.compare (ballMagUpper x, Mag.fromReal 0.25) <> GREATER then
        let val wp = workPrec (prec, 0)
        in sinc prec (RealBall.mul wp (RealConst.pi wp, x)) end
      else if RealBall.isNonzero x then
        let
          val wp = workPrec (prec, 0)
          val s = sinPi wp x
        in
          if RealBall.isZero s then RealBall.zero
          else RealBall.divide prec (s, RealBall.mul wp (RealConst.pi wp, x))
        end
      else
        sincRangeBall
    end

  (* ---- Inverse trigonometric functions ---- *)

  (* Evaluate atan(u) for exact non-negative BigFloat u in [0, 1]. *)
  fun atanUnitExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.isZero u then RealBall.zero
    else if BigFloat.equal (u, BigFloat.one) then RealBall.mul2Exp (RealConst.pi wp, IntInf.fromInt ~2)
    else if Int.> (wp, 3072) then
      (* Bit-burst using atan(u) - atan(t_k) = atan((u - t_k)/(1 + u * t_k)). *)
      let
        val pw = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 40))
        val initRem =
          if BigFloat.gt (u, BigFloat.fromRealExact 0.45) then
            let
              val uB = RealBall.fromBigFloat u
              val num = RealBall.sub pw (uB, RealBall.one)
              val den = RealBall.add pw (RealBall.one, uB)
            in
              (RealBall.mul2Exp (RealConst.pi pw, IntInf.fromInt ~2),
               RealBall.divide pw (num, den))
            end
          else (RealBall.zero, RealBall.fromBigFloat u)
        fun loop (rem : RealBall.t, chunkBits : int, firstChunk : bool, acc : RealBall.t) : RealBall.t =
          let val mRem = RealBall.mid rem
          in
            if BigFloat.isZero mRem then RealBall.addError (acc, RealBall.rad rem)
            else
              case topBit mRem of
                NONE => RealBall.addError (acc, RealBall.rad rem)
              | SOME top =>
                  let
                    val topI = IntInf.toInt (IntInf.max (IntInf.fromInt ~10000000, IntInf.min (z0, top)))
                    val shiftBits = Int.max (0, Int.~ (Int.+ (topI, 1)))
                  in
                    if Int.>= (shiftBits, Int.+ (wp, 24)) then
                      RealBall.addError (acc, ballMagUpper rem)
                    else
                      let
                        val takeBits = Int.min (chunkBits, Int.max (16, Int.- (Int.+ (wp, 24), shiftBits)))
                        val tkBf = BigFloat.round (takeBits, BigFloat.ToNearestEven, mRem)
                        val {man = ak, exp = ek} = valOf (BigFloat.toManExp tkBf)
                        val (pNum, pDenShift) =
                          if IntInf.compare (ek, z0) <> LESS then
                            (IntInf.<< (ak, Word.fromInt (IntInf.toInt ek)), 0)
                          else
                            (ak, IntInf.toInt (IntInf.~ ek))
                        val aTk = atanChunkBS (pw, pNum, pDenShift, shiftBits)
                        val tkBall = RealBall.fromBigFloat tkBf
                        val num = RealBall.sub pw (rem, tkBall)
                        val den = RealBall.add pw (RealBall.one, RealBall.mul pw (rem, tkBall))
                        val remNext = RealBall.divide pw (num, den)
                        val nextBits = if firstChunk then 16 else Int.min (pw, Int.* (chunkBits, 2))
                      in
                        loop (remNext, nextBits, false, RealBall.add pw (acc, aTk))
                      end
                  end
          end
        val (acc0, rem0) = initRem
      in
        loop (rem0, 16, true, acc0)
      end
    else
      let
        val uBall = RealBall.fromBigFloat u
        val uMag = BigFloat.magUpper u
        val uShift = magNegCeilBits uMag
        val r =
          if Int.>= (uShift, 16) then 0
          else Int.min (18, Int.max (8, Int.quot (Real.ceil (Math.sqrt (Real.fromInt wp)), 2)))
        val wpR = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.+ (r, 24)))
        fun halve (0, v) = v
          | halve (k, v) =
              let
                val v2 = RealBall.sqr wpR v
                val den = RealBall.add wpR (RealBall.one, RealBall.sqrt wpR (RealBall.add wpR (RealBall.one, v2)))
              in
                halve (Int.- (k, 1), RealBall.divide wpR (v, den))
              end
        val v = halve (r, uBall)
        val vMag = ballMagUpper v
        val vShift = Int.max (1, magNegCeilBits vMag)
        val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), Int.* (2, vShift)), 2))
        val w = RealBall.sqr wpR v
        val wMag = Mag.sqr vMag
        val poly = polyOddRecipSeries (wpR, w, n, true)
        val atanV = RealBall.mul wpR (v, poly)
        val tail = Mag.divide (Mag.mul (vMag, Mag.pow (wMag, n)),
                               Mag.mulLower (Mag.fromInt (Int.+ (Int.* (2, n), 1)), Mag.subLower (Mag.one, wMag)))
      in
        RealBall.mul2Exp (RealBall.addError (atanV, tail), IntInf.fromInt r)
      end

  fun atanExact (wp : int, mx : BigFloat.t) : RealBall.t =
    if BigFloat.isZero mx then RealBall.zero
    else if BigFloat.lt (mx, BigFloat.zero) then RealBall.neg (atanExact (wp, BigFloat.neg mx))
    else if BigFloat.le (mx, BigFloat.one) then atanUnitExact (wp, mx)
    else
      let
        val invM = RealBall.inv wp (RealBall.fromBigFloat mx)
        val invMid = RealBall.mid invM
        val invRad = RealBall.rad invM
        val aInv = RealBall.addError (atanUnitExact (wp, invMid), invRad)
      in
        RealBall.sub wp (RealConst.halfPi wp, aInv)
      end

  fun atan (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.fromMidRad (BigFloat.zero, halfPiUpperMag)
        else if BigFloat.gt (mx, BigFloat.zero) then RealConst.halfPi prec
        else RealBall.neg (RealConst.halfPi prec)
      else if Mag.isInf rx then RealBall.fromMidRad (BigFloat.zero, halfPiUpperMag)
      else if RealBall.isZero x then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.isZero rx then
            RealBall.add prec (atanExact (wp, mx), RealBall.zero)
          else if Int.< (RealBall.relAccuracyBits x, 16) then
            let
              val loRes = atanExact (wp, RealBall.lower wp x)
              val hiRes = atanExact (wp, RealBall.upper wp x)
            in
              RealBall.fromInterval prec (RealBall.lower wp loRes, RealBall.upper wp hiRes)
            end
          else
            let
              val aM = atanExact (wp, mx)
              val xLo = ballAbsLower x
              val denLo = Mag.max (Mag.one, Mag.mulLower (xLo, xLo))
              val prop = Mag.divide (rx, denLo)
            in
              RealBall.add prec (RealBall.addError (aM, prop), RealBall.zero)
            end
        end
    end

  (* Exact asin on BigFloat u in [-1, 1]. *)
  fun asinExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.isZero u then RealBall.zero
    else if BigFloat.lt (u, BigFloat.zero) then RealBall.neg (asinExact (wp, BigFloat.neg u))
    else if BigFloat.ge (u, BigFloat.one) then RealConst.halfPi wp
    else if BigFloat.le (u, BigFloat.fromRealExact 0.75) then
      let
        val uB = RealBall.fromBigFloat u
        val den = RealBall.sqrt wp (RealBall.sub wp (RealBall.one, RealBall.sqr wp uB))
        val ratio = RealBall.divide wp (uB, den)
      in
        atan wp ratio
      end
    else
      let
        val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
        val uB = RealBall.fromBigFloat u
        val num = RealBall.sub pSub (RealBall.one, uB)
        val den = RealBall.add pSub (RealBall.one, uB)
        val sq = RealBall.sqrt wp (RealBall.divide wp (num, den))
      in
        RealBall.sub wp (RealConst.halfPi wp, RealBall.mul2Exp (atan wp sq, z1))
      end

  fun asin (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if RealBall.ge (x, RealBall.negOne) <> RealBall.SurelyTrue orelse
         RealBall.le (x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealConst.halfPi prec
      else if RealBall.eq (x, RealBall.negOne) = RealBall.SurelyTrue then RealBall.neg (RealConst.halfPi prec)
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isExact x then
            RealBall.add prec (asinExact (wp, RealBall.mid x), RealBall.zero)
          else
            let
              val pEnd = endpointPrec (wp, x)
              val lo = BigFloat.max (BigFloat.negOne, RealBall.lower pEnd x)
              val hi = BigFloat.min (BigFloat.one, RealBall.upper pEnd x)
              val aLo = asinExact (wp, lo)
              val aHi = asinExact (wp, hi)
            in
              RealBall.fromInterval prec (RealBall.lower wp aLo, RealBall.upper wp aHi)
            end
        end
    end

  fun acosExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.ge (u, BigFloat.one) then RealBall.zero
    else if BigFloat.le (u, BigFloat.negOne) then RealConst.pi wp
    else if BigFloat.isZero u then RealConst.halfPi wp
    else if BigFloat.gt (u, halfBf) then
      let
        val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
        val uB = RealBall.fromBigFloat u
        val num = RealBall.sub pSub (RealBall.one, uB)
        val den = RealBall.add pSub (RealBall.one, uB)
        val sq = RealBall.sqrt wp (RealBall.divide wp (num, den))
      in
        RealBall.mul2Exp (atan wp sq, z1)
      end
    else if BigFloat.lt (u, BigFloat.neg halfBf) then
      let
        val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
        val uB = RealBall.fromBigFloat u
        val num = RealBall.add pSub (RealBall.one, uB)
        val den = RealBall.sub pSub (RealBall.one, uB)
        val sq = RealBall.sqrt wp (RealBall.divide wp (num, den))
      in
        RealBall.sub wp (RealConst.pi wp, RealBall.mul2Exp (atan wp sq, z1))
      end
    else
      RealBall.sub wp (RealConst.halfPi wp, asinExact (wp, u))

  fun acos (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if RealBall.ge (x, RealBall.negOne) <> RealBall.SurelyTrue orelse
         RealBall.le (x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else if RealBall.eq (x, RealBall.negOne) = RealBall.SurelyTrue then RealConst.pi prec
      else if RealBall.isZero x then RealConst.halfPi prec
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isExact x then
            RealBall.add prec (acosExact (wp, RealBall.mid x), RealBall.zero)
          else
            let
              val pEnd = endpointPrec (wp, x)
              val lo = BigFloat.max (BigFloat.negOne, RealBall.lower pEnd x)
              val hi = BigFloat.min (BigFloat.one, RealBall.upper pEnd x)
              val aLo = acosExact (wp, hi)
              val aHi = acosExact (wp, lo)
            in
              RealBall.fromInterval prec (RealBall.lower wp aLo, RealBall.upper wp aHi)
            end
        end
    end

  fun atan2 (prec : int) (y : RealBall.t, x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val my = RealBall.mid y and ry = RealBall.rad y
      val mx = RealBall.mid x and rx = RealBall.rad x
    in
      if BigFloat.isNan my orelse BigFloat.isNan mx then RealBall.indeterminate
      else if Mag.isInf ry orelse Mag.isInf rx then
        if BigFloat.isFinite my andalso BigFloat.isFinite mx then
          RealBall.fromMidRad (BigFloat.zero, piUpperMag)
        else RealBall.indeterminate
      else if BigFloat.isInf mx then
        if BigFloat.isInf my then
          let
            val p4 = RealBall.mul2Exp (RealConst.pi prec, IntInf.fromInt ~2)
            val sy = BigFloat.gt (my, BigFloat.zero)
            val sx = BigFloat.gt (mx, BigFloat.zero)
          in
            case (sx, sy) of
              (true, true) => p4
            | (true, false) => RealBall.neg p4
            | (false, true) => RealBall.mul prec (RealBall.fromInt 3, p4)
            | (false, false) => RealBall.neg (RealBall.mul prec (RealBall.fromInt 3, p4))
          end
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.zero
        else if RealBall.isNonNegative y then RealConst.pi prec
        else if RealBall.isNegative y then RealBall.neg (RealConst.pi prec)
        else RealBall.fromMidRad (BigFloat.zero, piUpperMag)
      else if BigFloat.isInf my then
        if BigFloat.gt (my, BigFloat.zero) then RealConst.halfPi prec
        else RealBall.neg (RealConst.halfPi prec)
      else if RealBall.containsZero x andalso RealBall.containsZero y then
        if RealBall.isZero x andalso RealBall.isZero y then RealBall.indeterminate
        else RealBall.fromMidRad (BigFloat.zero, piUpperMag)
      else if RealBall.isPositive x then
        let val wp = workPrec (prec, 0)
        in atan prec (RealBall.divide wp (y, x)) end
      else if RealBall.isPositive y then
        let val wp = workPrec (prec, 0)
        in RealBall.sub prec (RealConst.halfPi wp, atan wp (RealBall.divide wp (x, y))) end
      else if RealBall.isNegative y then
        let val wp = workPrec (prec, 0)
        in RealBall.sub prec (RealBall.neg (RealConst.halfPi wp), atan wp (RealBall.divide wp (x, y))) end
      else if RealBall.isNonNegative y then
        let val wp = workPrec (prec, 0)
        in RealBall.sub prec (RealConst.pi wp, atan wp (RealBall.divide wp (y, RealBall.neg x))) end
      else
        RealBall.fromMidRad (BigFloat.zero, piUpperMag)
    end

  fun acot (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if RealBall.containsZero x then RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x then
            if RealBall.provablyGe (x, RealBall.one) then
              atan prec (RealBall.inv wp x)
            else if RealBall.provablyLe (x, RealBall.one) then
              RealBall.sub prec (RealConst.halfPi wp, atan wp x)
            else
              atan prec (RealBall.inv wp x)
          else
            RealBall.neg (acot prec (RealBall.neg x))
        end
    end

  fun asecExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.le (u, BigFloat.one) then
      if BigFloat.ge (u, BigFloat.negOne) then RealBall.zero
      else RealConst.pi wp
    else
      let
        val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
        val uB = RealBall.fromBigFloat u
        val num = RealBall.sub pSub (uB, RealBall.one)
        val den = RealBall.add pSub (uB, RealBall.one)
        val sq = RealBall.sqrt wp (RealBall.divide wp (num, den))
      in
        RealBall.mul2Exp (atan wp sq, z1)
      end

  fun asec (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealConst.halfPi prec
      else if RealBall.ge (RealBall.abs x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else if RealBall.eq (x, RealBall.negOne) = RealBall.SurelyTrue then RealConst.pi prec
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x then
            if RealBall.isExact x then
              RealBall.add prec (asecExact (wp, mx), RealBall.zero)
            else
              let
                val pEnd = endpointPrec (wp, x)
                val lo = BigFloat.max (BigFloat.one, RealBall.lower pEnd x)
                val hi = RealBall.upper pEnd x
                val rLo = asecExact (wp, lo)
                val rHi = asecExact (wp, hi)
              in
                RealBall.fromInterval prec (RealBall.lower wp rLo, RealBall.upper wp rHi)
              end
          else
            RealBall.sub prec (RealConst.pi wp, asec wp (RealBall.neg x))
        end
    end

  fun acsc (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if RealBall.ge (RealBall.abs x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealConst.halfPi prec
      else if RealBall.eq (x, RealBall.negOne) = RealBall.SurelyTrue then RealBall.neg (RealConst.halfPi prec)
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x then
            RealBall.sub prec (RealConst.halfPi wp, asec wp x)
          else
            RealBall.neg (acsc prec (RealBall.neg x))
        end
    end

  (* ---- Hyperbolic functions ---- *)

  fun sinhCoshExact (wp : int, mx : BigFloat.t) : RealBall.t * RealBall.t =
    if BigFloat.isZero mx then (RealBall.zero, RealBall.one)
    else if Mag.compare (BigFloat.magUpper mx, Mag.fromReal 0.5) <> GREATER then
      let
        val y = expm1SmallBall (wp, RealBall.fromBigFloat mx)
        val onePy = RealBall.add wp (RealBall.one, y)
        val twoPy = RealBall.add wp (twoBall, y)
        val sh = RealBall.mul2Exp (RealBall.divide wp (RealBall.mul wp (y, twoPy), onePy), IntInf.~ z1)
        val ch = RealBall.add wp (RealBall.one,
                   RealBall.mul2Exp (RealBall.divide wp (RealBall.sqr wp y, onePy), IntInf.~ z1))
      in
        (sh, ch)
      end
    else
      let
        val ep = exp wp (RealBall.fromBigFloat mx)
      in
        if not (RealBall.isFinite ep) then (RealBall.indeterminate, RealBall.indeterminate)
        else
          let
            val em = RealBall.inv wp ep
            val sh = RealBall.mul2Exp (RealBall.sub wp (ep, em), IntInf.~ z1)
            val ch = RealBall.mul2Exp (RealBall.add wp (ep, em), IntInf.~ z1)
          in
            (sh, ch)
          end
      end

  fun sinhCosh (prec : int) (x : RealBall.t) : RealBall.t * RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then (RealBall.indeterminate, RealBall.indeterminate)
      else if BigFloat.isInf mx then
        if Mag.isInf rx then (RealBall.indeterminate, RealBall.indeterminate)
        else if BigFloat.gt (mx, BigFloat.zero) then (RealBall.posInf, RealBall.posInf)
        else (RealBall.negInf, RealBall.posInf)
      else if Mag.isInf rx then (RealBall.indeterminate, RealBall.indeterminate)
      else if RealBall.isZero x then (RealBall.zero, RealBall.one)
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.compare (ballMagUpper x, Mag.fromReal 0.5) <> GREATER then
            let
              val y = expm1SmallBall (wp, x)
              val onePy = RealBall.add wp (RealBall.one, y)
              val twoPy = RealBall.add wp (twoBall, y)
              val sh = RealBall.mul2Exp (RealBall.divide wp (RealBall.mul wp (y, twoPy), onePy), IntInf.~ z1)
              val ch = RealBall.add wp (RealBall.one,
                         RealBall.mul2Exp (RealBall.divide wp (RealBall.sqr wp y, onePy), IntInf.~ z1))
            in
              (RealBall.add prec (sh, RealBall.zero), RealBall.add prec (ch, RealBall.zero))
            end
          else if Mag.isZero rx then
            let val (s, c) = sinhCoshExact (wp, mx)
            in (RealBall.add prec (s, RealBall.zero), RealBall.add prec (c, RealBall.zero)) end
          else if Mag.compare (rx, Mag.fromReal 0.25) = GREATER then
            let
              val lo = RealBall.lower wp x
              val hi = RealBall.upper wp x
              val (sLo, cLo) = sinhCoshExact (wp, lo)
              val (sHi, cHi) = sinhCoshExact (wp, hi)
              val sh =
                if RealBall.isFinite sLo andalso RealBall.isFinite sHi then
                  RealBall.fromInterval prec (RealBall.lower wp sLo, RealBall.upper wp sHi)
                else RealBall.indeterminate
              val ch =
                if not (RealBall.isFinite cLo) orelse not (RealBall.isFinite cHi) then
                  RealBall.indeterminate
                else if RealBall.containsZero x then
                  RealBall.fromInterval prec (BigFloat.one, BigFloat.max (RealBall.upper wp cLo, RealBall.upper wp cHi))
                else
                  let
                    val cMin = BigFloat.min (RealBall.lower wp cLo, RealBall.lower wp cHi)
                    val cMax = BigFloat.max (RealBall.upper wp cLo, RealBall.upper wp cHi)
                  in
                    RealBall.fromInterval prec (cMin, cMax)
                  end
            in
              (sh, ch)
            end
          else
            let
              val ep = exp wp x
            in
              if not (RealBall.isFinite ep) then (RealBall.indeterminate, RealBall.indeterminate)
              else
                let
                  val em = RealBall.inv wp ep
                  val sh = RealBall.mul2Exp (RealBall.sub prec (ep, em), IntInf.~ z1)
                  val ch = RealBall.mul2Exp (RealBall.add prec (ep, em), IntInf.~ z1)
                in
                  (sh, ch)
                end
            end
        end
    end

  fun sinh (prec : int) (x : RealBall.t) : RealBall.t = #1 (sinhCosh prec x)
  fun cosh (prec : int) (x : RealBall.t) : RealBall.t = #2 (sinhCosh prec x)

  fun tanhExact (wp : int, mx : BigFloat.t) : RealBall.t =
    if BigFloat.isZero mx then RealBall.zero
    else if BigFloat.lt (mx, BigFloat.zero) then RealBall.neg (tanhExact (wp, BigFloat.neg mx))
    else if Mag.compare (BigFloat.magUpper mx, Mag.fromReal 0.5) <> GREATER then
      let
        val y = expm1SmallBall (wp, RealBall.fromBigFloat (BigFloat.mul2Exp (mx, z1)))
      in
        RealBall.divide wp (y, RealBall.add wp (twoBall, y))
      end
    else
      let
        val m2 = RealBall.mul2Exp (RealBall.fromBigFloat mx, z1)
      in
        if BigFloat.gt (mx, BigFloat.fromInt (Int.+ (wp, 32))) then
          let
            val err = Mag.mul2Exp (Mag.expNeg (ballAbsLower m2), z1)
          in
            RealBall.addError (RealBall.one, err)
          end
        else
          let
            val e2m = exp wp (RealBall.neg m2)
          in
            RealBall.divide wp (RealBall.sub wp (RealBall.one, e2m), RealBall.add wp (RealBall.one, e2m))
          end
      end

  fun tanh (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then unitBall
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.one
        else RealBall.negOne
      else if Mag.isInf rx then unitBall
      else if RealBall.isZero x then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.isZero rx then
            RealBall.add prec (tanhExact (wp, mx), RealBall.zero)
          else if Mag.compare (ballMagUpper x, Mag.fromReal 0.5) <> GREATER then
            let
              val y = expm1SmallBall (wp, RealBall.mul2Exp (x, z1))
            in
              RealBall.add prec (RealBall.divide wp (y, RealBall.add wp (twoBall, y)), RealBall.zero)
            end
          else if RealBall.isPositive x andalso
                  BigFloat.gt (RealBall.lower 64 x, BigFloat.fromInt (Int.+ (wp, 32))) then
            let
              val loMag = ballAbsLower x
              val err = Mag.mul2Exp (Mag.expNeg (Mag.mul2Exp (loMag, z1)), z1)
              val loBf = BigFloat.sub (wp, BigFloat.ToNegInf, BigFloat.one,
                           RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, err)))
            in
              RealBall.fromInterval prec (loBf, BigFloat.one)
            end
          else if RealBall.isNegative x then
            RealBall.neg (tanh prec (RealBall.neg x))
          else
            let
              val lo = RealBall.lower wp x
              val hi = RealBall.upper wp x
              val tLo = tanhExact (wp, lo)
              val tHi = tanhExact (wp, hi)
            in
              clampUnit (prec, RealBall.fromInterval prec (RealBall.lower wp tLo, RealBall.upper wp tHi))
            end
        end
    end

  fun coth (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.one
        else RealBall.negOne
      else if RealBall.containsZero x then RealBall.indeterminate
      else if RealBall.isNegative x then RealBall.neg (coth prec (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.compare (ballMagUpper x, Mag.fromReal 0.5) <> GREATER then
            let
              val y = expm1SmallBall (wp, RealBall.mul2Exp (x, z1))
            in
              RealBall.divide prec (RealBall.add wp (twoBall, y), y)
            end
          else if BigFloat.gt (RealBall.lower 64 x, BigFloat.fromInt (Int.+ (wp, 32))) then
            let
              val loMag = ballAbsLower x
              val err = Mag.mul2Exp (Mag.expNeg (Mag.mul2Exp (loMag, z1)), z2)
            in
              RealBall.add prec (RealBall.addError (RealBall.one, err), RealBall.zero)
            end
          else
            let
              val e2m = exp wp (RealBall.neg (RealBall.mul2Exp (x, z1)))
            in
              RealBall.divide prec (RealBall.add wp (RealBall.one, e2m), RealBall.sub wp (RealBall.one, e2m))
            end
        end
    end

  fun sech (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if Mag.isInf rx then
        RealBall.fromMidRad (halfBf, Mag.from2Exp (IntInf.~ z1))
      else if RealBall.isZero x then RealBall.one
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x andalso BigFloat.gt (RealBall.lower 64 x, BigFloat.fromInt 2) then
            if BigFloat.gt (RealBall.lower 64 x, BigFloat.fromIntInf expArgCap) then
              RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
            else
              let
                val em = exp wp (RealBall.neg x)
                val e2m = RealBall.sqr wp em
              in
                RealBall.divide prec (RealBall.mul2Exp (em, z1), RealBall.add wp (RealBall.one, e2m))
              end
          else if RealBall.isNegative x andalso BigFloat.lt (RealBall.upper 64 x, BigFloat.fromInt ~2) then
            sech prec (RealBall.neg x)
          else
            RealBall.inv prec (cosh wp x)
        end
    end

  fun csch (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if RealBall.containsZero x then RealBall.indeterminate
      else if RealBall.isNegative x then RealBall.neg (csch prec (RealBall.neg x))
      else
        let
          val wp = workPrec (prec, 0)
        in
          if BigFloat.gt (RealBall.lower 64 x, BigFloat.fromInt 2) then
            if BigFloat.gt (RealBall.lower 64 x, BigFloat.fromIntInf expArgCap) then
              RealBall.fromMidRad (BigFloat.zero, Mag.from2Exp (IntInf.~ maxExpLim))
            else
              let
                val em = exp wp (RealBall.neg x)
                val e2m = RealBall.sqr wp em
              in
                RealBall.divide prec (RealBall.mul2Exp (em, z1), RealBall.sub wp (RealBall.one, e2m))
              end
          else
            RealBall.inv prec (sinh wp x)
        end
    end

  (* ---- Inverse hyperbolic functions ---- *)

  fun asinhExact (wp : int, mx : BigFloat.t) : RealBall.t =
    if BigFloat.isZero mx then RealBall.zero
    else if BigFloat.lt (mx, BigFloat.zero) then RealBall.neg (asinhExact (wp, BigFloat.neg mx))
    else
      case topBit mx of
        NONE => RealBall.zero
      | SOME top =>
          if IntInf.compare (top, IntInf.fromInt (Int.+ (Int.quot (wp, 2), 16))) = GREATER then
            let
              val ln2x = ln wp (RealBall.mul2Exp (RealBall.fromBigFloat mx, z1))
              val xLo = BigFloat.magLower mx
              val err = Mag.inv (Mag.mul2Exp (Mag.mulLower (xLo, xLo), z2))
            in
              RealBall.addError (ln2x, err)
            end
          else if Mag.compare (BigFloat.magUpper mx, Mag.fromReal 0.5) <> GREATER then
            let
              val u = RealBall.fromBigFloat mx
              val u2 = RealBall.sqr wp u
              val sq = RealBall.sqrt wp (RealBall.add wp (RealBall.one, u2))
              val arg = RealBall.add wp (u, RealBall.divide wp (u2, RealBall.add wp (RealBall.one, sq)))
            in
              log1p wp arg
            end
          else
            let
              val u = RealBall.fromBigFloat mx
              val sq = RealBall.sqrt wp (RealBall.add wp (RealBall.one, RealBall.sqr wp u))
            in
              ln wp (RealBall.add wp (u, sq))
            end

  fun asinh (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.negInf
      else if Mag.isInf rx then RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if Mag.isZero rx then
            RealBall.add prec (asinhExact (wp, mx), RealBall.zero)
          else if Int.< (RealBall.relAccuracyBits x, Int.quot (prec, 2)) orelse RealBall.containsZero x then
            let
              val aLo = asinhExact (wp, RealBall.lower wp x)
              val aHi = asinhExact (wp, RealBall.upper wp x)
            in
              RealBall.fromInterval prec (RealBall.lower wp aLo, RealBall.upper wp aHi)
            end
          else
            let
              val aM = asinhExact (wp, mx)
              val xLo = ballAbsLower x
              val denLo = Mag.max (Mag.one, xLo)
              val prop = Mag.divide (rx, denLo)
            in
              RealBall.add prec (RealBall.addError (aM, prop), RealBall.zero)
            end
        end
    end

  fun acoshExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.le (u, BigFloat.one) then RealBall.zero
    else
      case topBit u of
        NONE => RealBall.zero
      | SOME top =>
          if IntInf.compare (top, IntInf.fromInt (Int.+ (Int.quot (wp, 2), 16))) = GREATER then
            let
              val ln2u = ln wp (RealBall.mul2Exp (RealBall.fromBigFloat u, z1))
              val loMag = Mag.subLower (BigFloat.magLower u, Mag.one)
              val err = Mag.inv (Mag.mul2Exp (Mag.mulLower (loMag, loMag), z1))
            in
              RealBall.addError (ln2u, err)
            end
          else
            let
              val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
              val uB = RealBall.fromBigFloat u
              val d = RealBall.sub pSub (uB, RealBall.one)
              val sq = RealBall.sqrt wp (RealBall.mul wp (d, RealBall.add pSub (d, twoBall)))
            in
              log1p wp (RealBall.add wp (d, sq))
            end

  fun acosh (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate
        else if BigFloat.gt (mx, BigFloat.zero) then RealBall.posInf
        else RealBall.indeterminate
      else if RealBall.ge (x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isExact x then
            RealBall.add prec (acoshExact (wp, mx), RealBall.zero)
          else
            let
              val pEnd = endpointPrec (wp, x)
              val lo = BigFloat.max (BigFloat.one, RealBall.lower pEnd x)
              val hi = RealBall.upper pEnd x
              val aLo = acoshExact (wp, lo)
              val aHi = acoshExact (wp, hi)
            in
              RealBall.fromInterval prec (RealBall.lower wp aLo, RealBall.upper wp aHi)
            end
        end
    end

  fun atanhExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.isZero u then RealBall.zero
    else if BigFloat.lt (u, BigFloat.zero) then RealBall.neg (atanhExact (wp, BigFloat.neg u))
    else
      let
        val uMag = BigFloat.magUpper u
        val uShift = magNegCeilBits uMag
      in
        if Mag.compare (uMag, Mag.fromReal 0.25) <> GREATER andalso
           (Int.<= (wp, 3072) orelse Int.>= (uShift, Int.quot (wp, 8))) then
          RealBall.mul2Exp (twoAtanhSmall (wp, RealBall.fromBigFloat u), IntInf.~ z1)
        else
          let
            val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
            val uB = RealBall.fromBigFloat u
            val num = RealBall.add pSub (RealBall.one, uB)
            val den = RealBall.sub pSub (RealBall.one, uB)
          in
            RealBall.mul2Exp (ln wp (RealBall.divide wp (num, den)), IntInf.~ z1)
          end
      end

  fun atanh (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if RealBall.gt (x, RealBall.negOne) <> RealBall.SurelyTrue orelse
         RealBall.lt (x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.isZero x then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isExact x then
            RealBall.add prec (atanhExact (wp, RealBall.mid x), RealBall.zero)
          else
            let
              val pEnd = endpointPrec (wp, x)
              val lo = RealBall.lower pEnd x
              val hi = RealBall.upper pEnd x
              val aLo = atanhExact (wp, lo)
              val aHi = atanhExact (wp, hi)
            in
              RealBall.fromInterval prec (RealBall.lower wp aLo, RealBall.upper wp aHi)
            end
        end
    end

  fun acoth (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if RealBall.gt (RealBall.abs x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isPositive x then
            if RealBall.provablyGe (x, twoBall) then
              atanh prec (RealBall.inv wp x)
            else
              let
                val pEnd = endpointPrec (wp, x)
                val lo = RealBall.lower pEnd x
                val hi = RealBall.upper pEnd x
                fun evalPos u =
                  let
                    val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
                    val uB = RealBall.fromBigFloat u
                    val num = RealBall.add pSub (uB, RealBall.one)
                    val den = RealBall.sub pSub (uB, RealBall.one)
                  in
                    RealBall.mul2Exp (ln wp (RealBall.divide wp (num, den)), IntInf.~ z1)
                  end
              in
                RealBall.fromInterval prec (RealBall.lower wp (evalPos hi), RealBall.upper wp (evalPos lo))
              end
          else
            RealBall.neg (acoth prec (RealBall.neg x))
        end
    end

  fun asechExact (wp : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.ge (u, BigFloat.one) then RealBall.zero
    else if BigFloat.gt (u, halfBf) then
      let
        val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength u, 64)))
        val uB = RealBall.fromBigFloat u
        val d = RealBall.sub pSub (RealBall.one, uB)
        val sq = RealBall.sqrt wp (RealBall.mul wp (d, RealBall.sub pSub (twoBall, d)))
      in
        log1p wp (RealBall.divide wp (RealBall.add wp (d, sq), uB))
      end
    else
      let
        val uB = RealBall.fromBigFloat u
        val sq = RealBall.sqrt wp (RealBall.sub wp (RealBall.one, RealBall.sqr wp uB))
      in
        ln wp (RealBall.divide wp (RealBall.add wp (RealBall.one, sq), uB))
      end

  fun asech (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isPositive x) orelse
         RealBall.le (x, RealBall.one) <> RealBall.SurelyTrue then
        RealBall.indeterminate
      else if RealBall.eq (x, RealBall.one) = RealBall.SurelyTrue then RealBall.zero
      else
        let
          val wp = workPrec (prec, 0)
        in
          if RealBall.isExact x then
            RealBall.add prec (asechExact (wp, RealBall.mid x), RealBall.zero)
          else
            let
              val pEnd = endpointPrec (wp, x)
              val lo = RealBall.lower pEnd x
              val hi = BigFloat.min (BigFloat.one, RealBall.upper pEnd x)
              val rLo = asechExact (wp, hi)
              val rHi = asechExact (wp, lo)
            in
              RealBall.fromInterval prec (RealBall.lower wp rLo, RealBall.upper wp rHi)
            end
        end
    end

  fun acsch (prec : int) (x : RealBall.t) : RealBall.t =
    let
      val () = checkPrec prec
      val mx = RealBall.mid x
      val rx = RealBall.rad x
    in
      if BigFloat.isNan mx then RealBall.indeterminate
      else if BigFloat.isInf mx then
        if Mag.isInf rx then RealBall.indeterminate else RealBall.zero
      else if RealBall.containsZero x then RealBall.indeterminate
      else
        let val wp = workPrec (prec, 0)
        in asinh prec (RealBall.inv wp x) end
    end
end
