(* Rigorous complex elementary functions on ComplexBall.t following NIST DLMF
   and Kahan (1987) principal branch cuts, with certified branch-cut crossing
   widening (docs/plans/lib/realinf.md, Section 5 & D7). *)

structure ComplexElem :> COMPLEX_ELEM =
struct
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  val twoBall : RealBall.t = RealBall.fromInt 2
  val halfPiUpperMag : Mag.t = Mag.fromReal 1.5707963267948968
  val piUpperMag : Mag.t = Mag.fromReal 3.1415926535897936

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
        let val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength mx, 64)))
        in BigFloat.magLower (RealBall.lower p (RealBall.abs x)) end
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
      Mag.max (lx, ly)
    end

  fun topBit (x : BigFloat.t) : IntInf.int option =
    case BigFloat.toManExp x of
      NONE => NONE
    | SOME {man, exp} => SOME (IntInf.+ (exp, IntInf.fromInt (IntInf.log2 (IntInf.abs man))))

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

  fun factMagLower (n : int) : Mag.t =
    let
      fun loop (k, acc) =
        if Int.> (k, n) then acc
        else loop (Int.+ (k, 1), Mag.mulLower (acc, Mag.fromInt k))
    in
      loop (2, Mag.one)
    end

  fun buildComplexPowers (wp : int, w : ComplexBall.t, m : int) : ComplexBall.t array =
    let
      val arr = Array.array (Int.+ (m, 1), ComplexBall.one)
      fun fill i =
        if Int.> (i, m) then ()
        else
          (Array.update (arr, i,
             if i = 1 then w else ComplexBall.mul wp (Array.sub (arr, Int.- (i, 1)), w));
           fill (Int.+ (i, 1)))
    in
      fill 1;
      arr
    end

  (* ---- Exponential, logarithmic, polar, power and AGM ---- *)

  fun exp (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.exp prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val ex = RealElem.exp wp (ComplexBall.re z)
          val (sy, cy) = RealElem.sinCos wp (ComplexBall.im z)
        in
          if not (RealBall.isFinite ex) orelse not (RealBall.isFinite sy) orelse not (RealBall.isFinite cy) then
            ComplexBall.indeterminate
          else
            ComplexBall.rect (RealBall.mul prec (ex, cy), RealBall.mul prec (ex, sy))
        end
    end

  fun expm1 (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.expm1 prec (ComplexBall.re z))
      else
        let
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val wp = workPrec (prec, 0)
        in
          if Mag.compare (realMagUpper x, Mag.fromReal 0.5) <> GREATER then
            let
              val exm1 = RealElem.expm1 wp x
              val ex = RealBall.add wp (RealBall.one, exm1)
              val halfY = RealBall.mul2Exp (y, IntInf.~ z1)
              val shY = RealElem.sin wp halfY
              val (sy, _) = RealElem.sinCos wp y
              val cosShift = RealBall.mul2Exp (RealBall.mul wp (ex, RealBall.sqr wp shY), z1)
              val rePart = RealBall.sub prec (exm1, cosShift)
              val imPart = RealBall.mul prec (ex, sy)
            in
              if not (RealBall.isFinite rePart) orelse not (RealBall.isFinite imPart) then
                ComplexBall.indeterminate
              else
                ComplexBall.rect (rePart, imPart)
            end
          else
            ComplexBall.sub prec (exp wp z, ComplexBall.one)
        end
    end

  fun expPiI (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.one
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val (sx, cx) = RealElem.sinCosPi wp x
        in
          if RealBall.isZero y then
            ComplexBall.rect (RealBall.add prec (cx, RealBall.zero), RealBall.add prec (sx, RealBall.zero))
          else
            let
              val ey = RealElem.exp wp (RealBall.neg (RealBall.mul wp (RealConst.pi wp, y)))
            in
              if not (RealBall.isFinite ey) then ComplexBall.indeterminate
              else ComplexBall.rect (RealBall.mul prec (ey, cx), RealBall.mul prec (ey, sx))
            end
        end
    end

  fun polar (prec : int) (r : RealBall.t, theta : RealBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (RealBall.isFinite r) orelse not (RealBall.isFinite theta) then
        ComplexBall.indeterminate
      else
        let
          val wp = workPrec (prec, 0)
          val (s, c) = RealElem.sinCos wp theta
        in
          ComplexBall.rect (RealBall.mul prec (r, c), RealBall.mul prec (r, s))
        end
    end

  fun ln (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse ComplexBall.containsZero z then
        ComplexBall.indeterminate
      else
        let
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val wp = workPrec (prec, 0)
        in
          if ComplexBall.isReal z andalso RealBall.isPositive x then
            ComplexBall.fromRealBall (RealElem.ln prec x)
          else
            let
              val xMinus1Mag = realMagUpper (RealBall.sub 64 (x, RealBall.one))
              val yMag = realMagUpper y
              val rePart =
                if Mag.compare (xMinus1Mag, Mag.fromReal 0.25) <> GREATER andalso
                   Mag.compare (yMag, Mag.fromReal 0.25) <> GREATER then
                  let
                    val pSub = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength (RealBall.mid x), 64)))
                    val dx = RealBall.sub pSub (x, RealBall.one)
                    val sx = RealBall.add pSub (x, RealBall.one)
                    val u = RealBall.add wp (RealBall.mul wp (dx, sx), RealBall.sqr wp y)
                  in
                    RealBall.mul2Exp (RealElem.log1p wp u, IntInf.~ z1)
                  end
                else
                  let
                    val absZ = ComplexBall.abs wp z
                    val tightAbs =
                      if RealBall.isPositive absZ andalso Int.>= (RealBall.relAccuracyBits absZ, 16) then absZ
                      else
                        let
                          val absX = RealBall.abs x
                          val absY = RealBall.abs y
                          val xMin = RealBall.fromBigFloat (RealBall.lower wp absX)
                          val yMin = RealBall.fromBigFloat (RealBall.lower wp absY)
                          val xMax = RealBall.fromBigFloat (RealBall.upper wp absX)
                          val yMax = RealBall.fromBigFloat (RealBall.upper wp absY)
                          val lo = RealBall.hypot wp (xMin, yMin)
                          val hi = RealBall.hypot wp (xMax, yMax)
                        in
                          RealBall.fromInterval wp (RealBall.lower wp lo, RealBall.upper wp hi)
                        end
                  in
                    RealElem.ln prec tightAbs
                  end
              val imPart = RealElem.atan2 prec (y, x)
            in
              ComplexBall.rect (rePart, imPart)
            end
        end
    end

  fun log1p (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.zero
      else if ComplexBall.isReal z andalso RealBall.gt (ComplexBall.re z, RealBall.negOne) = RealBall.SurelyTrue then
        ComplexBall.fromRealBall (RealElem.log1p prec (ComplexBall.re z))
      else
        let
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val wp = workPrec (prec, 0)
        in
          if Mag.compare (realMagUpper x, Mag.fromReal 0.25) <> GREATER andalso
             Mag.compare (realMagUpper y, Mag.fromReal 0.25) <> GREATER then
            let
              val u = RealBall.add wp (RealBall.mul2Exp (x, z1),
                        RealBall.add wp (RealBall.sqr wp x, RealBall.sqr wp y))
              val rePart = RealBall.mul2Exp (RealElem.log1p wp u, IntInf.~ z1)
              val imPart = RealElem.atan2 prec (y, RealBall.add wp (RealBall.one, x))
            in
              ComplexBall.rect (rePart, imPart)
            end
          else
            let
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength (RealBall.mid x), 64)))
            in
              ln prec (ComplexBall.add p1 (ComplexBall.one, z))
            end
        end
    end

  fun pow (prec : int) (z : ComplexBall.t, w : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse not (ComplexBall.isFinite w) then
        ComplexBall.indeterminate
      else if ComplexBall.isReal w andalso RealBall.isExact (ComplexBall.re w) andalso
              (case BigFloat.toManExp (RealBall.mid (ComplexBall.re w)) of
                 NONE => true
               | SOME {exp, ...} => IntInf.compare (exp, z0) <> LESS) then
        let
          val mw = RealBall.mid (ComplexBall.re w)
        in
          case BigFloat.toManExp mw of
            NONE => ComplexBall.one
          | SOME {exp, ...} =>
              if IntInf.compare (exp, IntInf.fromInt 30) = GREATER then
                if ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue then ComplexBall.one
                else ComplexBall.indeterminate
              else
                ComplexBall.powInt prec (z, BigFloat.trunc mw)
        end
      else if ComplexBall.containsZero z then
        ComplexBall.indeterminate
      else if ComplexBall.isReal z andalso RealBall.isPositive (ComplexBall.re z) andalso ComplexBall.isReal w then
        ComplexBall.fromRealBall (RealElem.pow prec (ComplexBall.re z, ComplexBall.re w))
      else
        let
          val wp0 = workPrec (prec, 0)
          val lnz = ln wp0 z
          val prodEst = complexMagUpper (ComplexBall.mul 64 (w, lnz))
          val extra =
            case Mag.toManExp prodEst of
              SOME {exp, ...} =>
                if IntInf.compare (exp, z0) <> GREATER then 0
                else if IntInf.compare (exp, IntInf.fromInt 2000) = GREATER then 2000
                else IntInf.toInt exp
            | NONE => 0
          val wp = workPrec (prec, extra)
        in
          exp prec (ComplexBall.mul wp (w, ln wp z))
        end
    end

  fun powReal (prec : int) (z : ComplexBall.t, p : RealBall.t) : ComplexBall.t =
    pow prec (z, ComplexBall.fromRealBall p)

  fun agm (prec : int) (a : ComplexBall.t, b : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite a) orelse not (ComplexBall.isFinite b) then
        ComplexBall.indeterminate
      else if ComplexBall.isZero a orelse ComplexBall.isZero b then
        ComplexBall.zero
      else if ComplexBall.isReal a andalso ComplexBall.isReal b andalso
              RealBall.isNonNegative (ComplexBall.re a) andalso RealBall.isNonNegative (ComplexBall.re b) then
        ComplexBall.fromRealBall (RealElem.agm prec (ComplexBall.re a, ComplexBall.re b))
      else if ComplexBall.containsZero a orelse ComplexBall.containsZero b then
        let
          val wp = workPrec (prec, 0)
          val aUp = RealBall.fromBigFloat (RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, complexMagUpper a)))
          val bUp = RealBall.fromBigFloat (RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, complexMagUpper b)))
          val bound = realMagUpper (RealElem.agm wp (aUp, bUp))
          val mb = RealBall.fromMidRad (BigFloat.zero, bound)
        in
          ComplexBall.rect (mb, mb)
        end
      else
        let
          val wp = workPrec (prec, 0)
          val sum0 = ComplexBall.add wp (a, b)
        in
          if ComplexBall.isZero sum0 then ComplexBall.zero
          else if ComplexBall.containsZero sum0 then
            let
              val a1Up = RealBall.fromBigFloat (RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, complexMagUpper (ComplexBall.mul2Exp (sum0, IntInf.~ z1)))))
              val b1Up = RealBall.fromBigFloat (RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, Mag.sqrt (Mag.mul (complexMagUpper a, complexMagUpper b)))))
              val bound = realMagUpper (RealElem.agm wp (a1Up, b1Up))
              val mb = RealBall.fromMidRad (BigFloat.zero, bound)
            in
              ComplexBall.rect (mb, mb)
            end
          else
            let
              val abMax = Mag.max (complexMagUpper a, complexMagUpper b)
              val eShift =
                case Mag.toManExp abMax of
                  SOME {exp, ...} => exp
                | NONE => z0
              val aS = ComplexBall.mul2Exp (a, IntInf.~ eShift)
              val bS = ComplexBall.mul2Exp (b, IntInf.~ eShift)
              (* Enforce Cox (1984) optimal branch cut symmetry when b/a is exact real < -1. *)
              val (a0, b0) =
                let
                  val r0 = ComplexBall.divide wp (bS, aS)
                in
                  if RealBall.isZero (ComplexBall.im r0) andalso
                     RealBall.lt (ComplexBall.re r0, RealBall.negOne) = RealBall.SurelyTrue then
                    (bS, aS)
                  else (aS, bS)
                end
              val halfTarget = Int.~ (Int.+ (Int.quot (wp, 2), 10))
              val qtrMag = Mag.fromReal 0.25
              fun loop (k, ak, bk) =
                let
                  val akLo = complexAbsLower ak
                  val diff = ComplexBall.sub wp (ak, bk)
                  val diffMag = complexMagUpper diff
                  val epsUp = if Mag.isZero akLo then Mag.posInf else Mag.divide (diffMag, akLo)
                  val midDiff =
                    Mag.sqrt (Mag.add (Mag.sqr (BigFloat.magUpper (RealBall.mid (ComplexBall.re diff))),
                                       Mag.sqr (BigFloat.magUpper (RealBall.mid (ComplexBall.im diff)))))
                  val midA =
                    Mag.max (BigFloat.magLower (RealBall.mid (ComplexBall.re ak)),
                             BigFloat.magLower (RealBall.mid (ComplexBall.im ak)))
                in
                  if Int.>= (k, 1) andalso Mag.compare (epsUp, qtrMag) <> GREATER andalso
                     (Mag.compare (epsUp, Mag.from2Exp (IntInf.fromInt halfTarget)) <> GREATER orelse
                      Mag.compare (midDiff, Mag.mul2Exp (midA, IntInf.fromInt halfTarget)) <> GREATER) then
                    let
                      val avg = ComplexBall.mul2Exp (ComplexBall.add wp (ak, bk), IntInf.~ z1)
                      val tail = Mag.mul (complexMagUpper ak, Mag.sqr epsUp)
                    in
                      ComplexBall.add prec (ComplexBall.addError (avg, tail), ComplexBall.zero)
                    end
                  else if Int.>= (k, 50) orelse ComplexBall.containsZero ak then
                    let
                      val aUp = RealBall.fromBigFloat (RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, complexMagUpper ak)))
                      val bUp = RealBall.fromBigFloat (RealBall.upper wp (RealBall.fromMidRad (BigFloat.zero, complexMagUpper bk)))
                      val bound = realMagUpper (RealElem.agm wp (aUp, bUp))
                      val mb = RealBall.fromMidRad (BigFloat.zero, bound)
                    in
                      ComplexBall.rect (mb, mb)
                    end
                  else
                    let
                      val aNext = ComplexBall.mul2Exp (ComplexBall.add wp (ak, bk), IntInf.~ z1)
                      val ratio = ComplexBall.divide wp (bk, ak)
                      val bNext = ComplexBall.mul wp (ak, ComplexBall.sqrt wp ratio)
                    in
                      loop (Int.+ (k, 1), aNext, bNext)
                    end
                end
            in
              ComplexBall.mul2Exp (loop (0, a0, b0), eShift)
            end
        end
    end

  (* ---- Trigonometric and hyperbolic functions ---- *)

  fun sinCos (prec : int) (z : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then (ComplexBall.indeterminate, ComplexBall.indeterminate)
      else if ComplexBall.isReal z then
        let val (s, c) = RealElem.sinCos prec (ComplexBall.re z)
        in (ComplexBall.fromRealBall s, ComplexBall.fromRealBall c) end
      else
        let
          val wp = workPrec (prec, 0)
          val (sx, cx) = RealElem.sinCos wp (ComplexBall.re z)
          val (shy, chy) = RealElem.sinhCosh wp (ComplexBall.im z)
          val sinZ = ComplexBall.rect (RealBall.mul prec (sx, chy), RealBall.mul prec (cx, shy))
          val cosZ = ComplexBall.rect (RealBall.mul prec (cx, chy), RealBall.neg (RealBall.mul prec (sx, shy)))
        in
          (sinZ, cosZ)
        end
    end

  fun sin (prec : int) (z : ComplexBall.t) : ComplexBall.t = #1 (sinCos prec z)
  fun cos (prec : int) (z : ComplexBall.t) : ComplexBall.t = #2 (sinCos prec z)

  fun sinhCosh (prec : int) (z : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then (ComplexBall.indeterminate, ComplexBall.indeterminate)
      else if ComplexBall.isReal z then
        let val (sh, ch) = RealElem.sinhCosh prec (ComplexBall.re z)
        in (ComplexBall.fromRealBall sh, ComplexBall.fromRealBall ch) end
      else
        let
          val wp = workPrec (prec, 0)
          val (shx, chx) = RealElem.sinhCosh wp (ComplexBall.re z)
          val (sy, cy) = RealElem.sinCos wp (ComplexBall.im z)
          val sinhZ = ComplexBall.rect (RealBall.mul prec (shx, cy), RealBall.mul prec (chx, sy))
          val coshZ = ComplexBall.rect (RealBall.mul prec (chx, cy), RealBall.mul prec (shx, sy))
        in
          (sinhZ, coshZ)
        end
    end

  fun sinh (prec : int) (z : ComplexBall.t) : ComplexBall.t = #1 (sinhCosh prec z)
  fun cosh (prec : int) (z : ComplexBall.t) : ComplexBall.t = #2 (sinhCosh prec z)

  fun tanh (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.tanh prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if RealBall.isPositive x andalso BigFloat.gt (RealBall.lower 64 x, BigFloat.one) then
            if BigFloat.gt (RealBall.lower 64 x, BigFloat.fromInt (Int.+ (wp, 32))) then
              let
                val err = Mag.mul2Exp (Mag.expNeg (Mag.mul2Exp (realAbsLower x, z1)), z2)
              in
                ComplexBall.add prec (ComplexBall.addError (ComplexBall.one, err), ComplexBall.zero)
              end
            else
              let
                val e2x = RealElem.exp wp (RealBall.neg (RealBall.mul2Exp (x, z1)))
                val e4x = RealBall.sqr wp e2x
                val (s2y, c2y) = RealElem.sinCos wp (RealBall.mul2Exp (y, z1))
                val den = RealBall.add wp (RealBall.add wp (RealBall.one, e4x),
                            RealBall.mul2Exp (RealBall.mul wp (e2x, c2y), z1))
                val reNum = RealBall.sub wp (RealBall.one, e4x)
                val imNum = RealBall.mul2Exp (RealBall.mul wp (e2x, s2y), z1)
              in
                ComplexBall.rect (RealBall.divide prec (reNum, den), RealBall.divide prec (imNum, den))
              end
          else if RealBall.isNegative x andalso BigFloat.lt (RealBall.upper 64 x, BigFloat.negOne) then
            ComplexBall.neg (tanh prec (ComplexBall.neg z))
          else
            let val (sh, ch) = sinhCosh wp z
            in ComplexBall.divide prec (sh, ch) end
        end
    end

  fun coth (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.coth prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
        in
          if RealBall.isPositive x andalso BigFloat.gt (RealBall.lower 64 x, BigFloat.one) then
            ComplexBall.inv prec (tanh wp z)
          else if RealBall.isNegative x andalso BigFloat.lt (RealBall.upper 64 x, BigFloat.negOne) then
            ComplexBall.inv prec (tanh wp z)
          else
            let val (sh, ch) = sinhCosh wp z
            in ComplexBall.divide prec (ch, sh) end
        end
    end

  fun tan (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.tan prec (ComplexBall.re z))
      else
        ComplexBall.divI (tanh prec (ComplexBall.mulI z))
    end

  fun cot (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.cot prec (ComplexBall.re z))
      else
        ComplexBall.mulI (coth prec (ComplexBall.mulI z))
    end

  fun sec (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.sec prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if RealBall.isPositive y andalso BigFloat.gt (RealBall.lower 64 y, BigFloat.fromInt 2) then
            if BigFloat.gt (RealBall.lower 64 y, BigFloat.fromInt 700000000) then
              let val err = Mag.from2Exp (IntInf.~ BigFloat.maxExpBits)
              in ComplexBall.addError (ComplexBall.zero, err) end
            else
              let
                val ey = RealElem.exp wp (RealBall.neg y)
                val e2y = RealBall.sqr wp ey
                val (sx, cx) = RealElem.sinCos wp x
                val (s2x, c2x) = RealElem.sinCos wp (RealBall.mul2Exp (x, z1))
                val num = ComplexBall.scale wp (RealBall.mul2Exp (ey, z1), ComplexBall.rect (cx, sx))
                val den = ComplexBall.add wp (ComplexBall.one,
                            ComplexBall.scale wp (e2y, ComplexBall.rect (c2x, s2x)))
              in
                ComplexBall.divide prec (num, den)
              end
          else if RealBall.isNegative y andalso BigFloat.lt (RealBall.upper 64 y, BigFloat.fromInt ~2) then
            sec prec (ComplexBall.neg z)
          else
            ComplexBall.inv prec (cos wp z)
        end
    end

  fun csc (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.csc prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
        in
          if RealBall.isPositive y andalso BigFloat.gt (RealBall.lower 64 y, BigFloat.fromInt 2) then
            if BigFloat.gt (RealBall.lower 64 y, BigFloat.fromInt 700000000) then
              let val err = Mag.from2Exp (IntInf.~ BigFloat.maxExpBits)
              in ComplexBall.addError (ComplexBall.zero, err) end
            else
              let
                val ey = RealElem.exp wp (RealBall.neg y)
                val e2y = RealBall.sqr wp ey
                val (sx, cx) = RealElem.sinCos wp x
                val (s2x, c2x) = RealElem.sinCos wp (RealBall.mul2Exp (x, z1))
                (* -2i * exp(-y) * (cx + i*sx) = 2 * exp(-y) * (sx - i*cx) *)
                val num = ComplexBall.scale wp (RealBall.mul2Exp (ey, z1), ComplexBall.rect (sx, RealBall.neg cx))
                val den = ComplexBall.sub wp (ComplexBall.one,
                            ComplexBall.scale wp (e2y, ComplexBall.rect (c2x, s2x)))
              in
                ComplexBall.divide prec (num, den)
              end
          else if RealBall.isNegative y andalso BigFloat.lt (RealBall.upper 64 y, BigFloat.fromInt ~2) then
            ComplexBall.neg (csc prec (ComplexBall.neg z))
          else
            ComplexBall.inv prec (sin wp z)
        end
    end

  fun sinCosPi (prec : int) (z : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then (ComplexBall.indeterminate, ComplexBall.indeterminate)
      else if ComplexBall.isReal z then
        let val (s, c) = RealElem.sinCosPi prec (ComplexBall.re z)
        in (ComplexBall.fromRealBall s, ComplexBall.fromRealBall c) end
      else
        let
          val wp = workPrec (prec, 0)
          val (sx, cx) = RealElem.sinCosPi wp (ComplexBall.re z)
          val piY = RealBall.mul wp (RealConst.pi wp, ComplexBall.im z)
          val (shy, chy) = RealElem.sinhCosh wp piY
          val sinZ = ComplexBall.rect (RealBall.mul prec (sx, chy), RealBall.mul prec (cx, shy))
          val cosZ = ComplexBall.rect (RealBall.mul prec (cx, chy), RealBall.neg (RealBall.mul prec (sx, shy)))
        in
          (sinZ, cosZ)
        end
    end

  fun sinPi (prec : int) (z : ComplexBall.t) : ComplexBall.t = #1 (sinCosPi prec z)
  fun cosPi (prec : int) (z : ComplexBall.t) : ComplexBall.t = #2 (sinCosPi prec z)

  fun tanPi (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.tanPi prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val y = ComplexBall.im z
        in
          if RealBall.isPositive y andalso BigFloat.gt (RealBall.lower 64 y, BigFloat.one) then
            let
              val e2 = expPiI wp (ComplexBall.mul2Exp (z, z1))
              val num = ComplexBall.mulI (ComplexBall.sub wp (ComplexBall.one, e2))
              val den = ComplexBall.add wp (ComplexBall.one, e2)
            in
              ComplexBall.divide prec (num, den)
            end
          else if RealBall.isNegative y andalso BigFloat.lt (RealBall.upper 64 y, BigFloat.negOne) then
            ComplexBall.neg (tanPi prec (ComplexBall.neg z))
          else
            let val (s, c) = sinCosPi wp z
            in ComplexBall.divide prec (s, c) end
        end
    end

  fun sincTaylorSmall (wp : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val zShift = magNegCeilBits zMag
      val bitsPerTerm = Int.max (3, Int.* (2, zShift))
      val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), bitsPerTerm), 3))
      val z2 = ComplexBall.sqr wp z
      val z2Mag = Mag.sqr zMag
      val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt n)))
      val numBlocks = Int.quot (Int.+ (n, Int.- (m, 1)), m)
      val wPow = buildComplexPowers (wp, z2, m)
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
                  val term = ComplexBall.scale wp (RealBall.fromIntInf c, Array.sub (wPow, Int.- (j, j0)))
                in
                  sumTerms (Int.+ (j, 1), ComplexBall.add wp (s, term))
                end
            val blockSum = ComplexBall.scale wp (RealBall.inv wp (RealBall.fromIntInf den), sumTerms (j0, ComplexBall.zero))
            val nextAcc =
              if b = Int.- (numBlocks, 1) then blockSum
              else ComplexBall.add wp (ComplexBall.mul wp (acc, wm), blockSum)
          in
            evalBlock (Int.- (b, 1), nextAcc)
          end
      val poly = evalBlock (Int.- (numBlocks, 1), ComplexBall.zero)
      val twoN = IntInf.fromInt (Int.* (2, n))
      val ratio = Mag.divide (z2Mag, Mag.fromIntInfLower (IntInf.* (IntInf.+ (twoN, IntInf.fromInt 2), IntInf.+ (twoN, IntInf.fromInt 3))))
      val tail = Mag.divide (Mag.divide (Mag.pow (zMag, Int.* (2, n)), factMagLower (Int.+ (Int.* (2, n), 1))),
                             Mag.subLower (Mag.one, ratio))
    in
      ComplexBall.addError (poly, tail)
    end

  fun sinc (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.one
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.sinc prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val zMag = complexMagUpper z
        in
          if Mag.compare (zMag, Mag.one) <> GREATER andalso
             (Int.<= (wp, 3072) orelse Int.>= (magNegCeilBits zMag, 16)) then
            ComplexBall.add prec (sincTaylorSmall (wp, z), ComplexBall.zero)
          else if not (ComplexBall.containsZero z) then
            ComplexBall.divide prec (sin wp z, z)
          else
            let
              val bound = RealElem.cosh wp (RealBall.abs (ComplexBall.im z))
            in
              if not (RealBall.isFinite bound) then ComplexBall.indeterminate
              else
                let val mb = RealBall.fromMidRad (BigFloat.zero, realMagUpper bound)
                in ComplexBall.rect (mb, mb) end
            end
        end
    end

  fun sincPi (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.one
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.sincPi prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val zMag = complexMagUpper z
        in
          if Mag.compare (zMag, Mag.fromReal 0.25) <> GREATER then
            sinc prec (ComplexBall.scale wp (RealConst.pi wp, z))
          else if not (ComplexBall.containsZero z) then
            ComplexBall.divide prec (sinPi wp z, ComplexBall.scale wp (RealConst.pi wp, z))
          else
            let
              val bound = RealElem.cosh wp (RealBall.mul wp (RealConst.pi wp, RealBall.abs (ComplexBall.im z)))
            in
              if not (RealBall.isFinite bound) then ComplexBall.indeterminate
              else
                let val mb = RealBall.fromMidRad (BigFloat.zero, realMagUpper bound)
                in ComplexBall.rect (mb, mb) end
            end
        end
    end

  (* ---- Inverse hyperbolic and inverse trigonometric functions (NIST DLMF / Kahan 1987) ---- *)

  fun atanhTaylorSmall (wp : int, z : ComplexBall.t) : ComplexBall.t =
    let
      val zMag = complexMagUpper z
      val zShift = Int.max (1, magNegCeilBits zMag)
      val n = Int.max (2, Int.+ (Int.quot (Int.+ (wp, 24), Int.* (2, zShift)), 2))
      val z2 = ComplexBall.sqr wp z
      val z2Mag = Mag.sqr zMag
      val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt n)))
      val numBlocks = Int.quot (Int.+ (n, Int.- (m, 1)), m)
      val wPow = buildComplexPowers (wp, z2, m)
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
                  val c = IntInf.quot (den, d)
                  val term = ComplexBall.scale wp (RealBall.fromIntInf c, Array.sub (wPow, Int.- (j, j0)))
                in
                  sumTerms (Int.+ (j, 1), ComplexBall.add wp (s, term))
                end
            val blockSum = ComplexBall.scale wp (RealBall.inv wp (RealBall.fromIntInf den), sumTerms (j0, ComplexBall.zero))
            val nextAcc =
              if b = Int.- (numBlocks, 1) then blockSum
              else ComplexBall.add wp (ComplexBall.mul wp (acc, wm), blockSum)
          in
            evalBlock (Int.- (b, 1), nextAcc)
          end
      val poly = evalBlock (Int.- (numBlocks, 1), ComplexBall.zero)
      val tail = Mag.divide (Mag.mul (zMag, Mag.pow (z2Mag, n)),
                             Mag.mulLower (Mag.fromInt (Int.+ (Int.* (2, n), 1)), Mag.subLower (Mag.one, z2Mag)))
    in
      ComplexBall.addError (ComplexBall.mul wp (z, poly), tail)
    end

  fun atanh (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.zero
      else if ComplexBall.isReal z andalso
              RealBall.gt (ComplexBall.re z, RealBall.negOne) = RealBall.SurelyTrue andalso
              RealBall.lt (ComplexBall.re z, RealBall.one) = RealBall.SurelyTrue then
        ComplexBall.fromRealBall (RealElem.atanh prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val zMag = complexMagUpper z
          val zShift = magNegCeilBits zMag
          val zLo = complexAbsLower z
        in
          if Mag.compare (zMag, Mag.fromReal 0.25) <> GREATER andalso
             (Int.<= (wp, 3072) orelse Int.>= (zShift, Int.quot (wp, 8))) then
            ComplexBall.add prec (atanhTaylorSmall (wp, z), ComplexBall.zero)
          else if Mag.compare (zLo, Mag.from2Exp (IntInf.fromInt (Int.+ (Int.quot (wp, 2), 8)))) = GREATER then
            (* Large |z|: atanh(z) = atanh(1/z) +/- i*pi/2 *)
            let
              val invZ = ComplexBall.inv wp z
              val base = atanh wp invZ
              val y = ComplexBall.im z
              val x = ComplexBall.re z
              val hp = RealConst.halfPi wp
              val shiftIm =
                if RealBall.isPositive y then hp
                else if RealBall.isNegative y then RealBall.neg hp
                else if RealBall.isZero y then
                  if RealBall.isPositive x then RealBall.neg hp
                  else if RealBall.isNegative x then hp
                  else RealBall.fromMidRad (BigFloat.zero, halfPiUpperMag)
                else
                  RealBall.fromMidRad (BigFloat.zero, halfPiUpperMag)
            in
              ComplexBall.add prec (base, ComplexBall.rect (RealBall.zero, shiftIm))
            end
          else
            let
              val mx = RealBall.mid (ComplexBall.re z)
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              val onePz = ComplexBall.add p1 (ComplexBall.one, z)
              val oneMz = ComplexBall.sub p1 (ComplexBall.one, z)
            in
              if ComplexBall.containsZero onePz orelse ComplexBall.containsZero oneMz then
                ComplexBall.indeterminate
              else
                ComplexBall.mul2Exp (ComplexBall.sub prec (ln wp onePz, ln wp oneMz), IntInf.~ z1)
            end
        end
    end

  fun atan (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.atan prec (ComplexBall.re z))
      else
        ComplexBall.divI (atanh prec (ComplexBall.mulI z))
    end

  fun acot (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) orelse ComplexBall.containsZero z then
        ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.acot prec (ComplexBall.re z))
      else
        let val wp = workPrec (prec, 0)
        in atan prec (ComplexBall.inv wp z) end
    end

  fun clampNonNeg (wp : int, b : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite b) then b
    else if RealBall.isNonNegative b then b
    else
      let val hi = RealBall.upper wp b
      in
        if BigFloat.le (hi, BigFloat.zero) then RealBall.zero
        else RealBall.abs (RealBall.fromMidRad (BigFloat.zero, BigFloat.magUpper hi))
      end

  (* Hull-Fairgrieve-Tang (1994) / Kahan (1987) core for complex asin & acos.
     Returns (reAsin, reAcos, absIm). *)
  fun asinAcosCore (wp : int, z : ComplexBall.t) : RealBall.t * RealBall.t * RealBall.t =
    let
      val x = ComplexBall.re z
      val y = ComplexBall.im z
      val u = RealBall.abs x
      val rPlus = RealBall.hypot wp (RealBall.add wp (u, RealBall.one), y)
      val rMinus = RealBall.hypot wp (RealBall.sub wp (u, RealBall.one), y)
      val alpha = RealBall.mul2Exp (RealBall.add wp (rPlus, rMinus), IntInf.~ z1)
      val y2Half = RealBall.mul2Exp (RealBall.sqr wp y, IntInf.~ z1)
      val t1 = RealBall.inv wp (RealBall.add wp (rPlus, RealBall.add wp (u, RealBall.one)))
      val alphaMinusU =
        clampNonNeg (wp,
          if RealBall.isZero y then
            if RealBall.ge (u, RealBall.one) = RealBall.SurelyTrue then
              RealBall.zero
            else if RealBall.le (u, RealBall.one) = RealBall.SurelyTrue then
              let
                val mx = RealBall.mid u
                val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              in
                RealBall.sub p1 (RealBall.one, u)
              end
            else
              RealBall.sub wp (alpha, u)
          else if RealBall.ge (u, RealBall.one) = RealBall.SurelyTrue then
            let
              val mx = RealBall.mid u
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              val uM1 = RealBall.sub p1 (u, RealBall.one)
              val denom = RealBall.add wp (rMinus, uM1)
            in
              if RealBall.containsZero denom then RealBall.sub wp (alpha, u)
              else RealBall.mul wp (y2Half, RealBall.add wp (t1, RealBall.inv wp denom))
            end
          else if RealBall.le (u, RealBall.one) = RealBall.SurelyTrue then
            let
              val mx = RealBall.mid u
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              val oneMu = RealBall.sub p1 (RealBall.one, u)
              val denom = RealBall.add wp (rMinus, oneMu)
            in
              if RealBall.containsZero denom then RealBall.sub wp (alpha, u)
              else RealBall.add wp (oneMu, RealBall.mul wp (y2Half, RealBall.add wp (t1, RealBall.inv wp denom)))
            end
          else
            RealBall.sub wp (alpha, u))
      val alphaMinus1 =
        clampNonNeg (wp,
          if RealBall.isZero y then
            if RealBall.ge (u, RealBall.one) = RealBall.SurelyTrue then
              let
                val mx = RealBall.mid u
                val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              in
                RealBall.sub p1 (u, RealBall.one)
              end
            else if RealBall.le (u, RealBall.one) = RealBall.SurelyTrue then
              RealBall.zero
            else
              RealBall.sub wp (alpha, RealBall.one)
          else if RealBall.ge (u, RealBall.one) = RealBall.SurelyTrue then
            let
              val mx = RealBall.mid u
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              val uM1 = RealBall.sub p1 (u, RealBall.one)
            in
              RealBall.add wp (uM1, alphaMinusU)
            end
          else if RealBall.le (u, RealBall.one) = RealBall.SurelyTrue then
            let
              val mx = RealBall.mid u
              val p1 = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength mx, 64)))
              val oneMu = RealBall.sub p1 (RealBall.one, u)
              val denom = RealBall.add wp (rMinus, oneMu)
            in
              if RealBall.containsZero denom then RealBall.sub wp (alpha, RealBall.one)
              else RealBall.mul wp (y2Half, RealBall.add wp (t1, RealBall.inv wp denom))
            end
          else
            RealBall.sub wp (alpha, RealBall.one))
      val sqAlphaU = RealBall.sqrt wp (clampNonNeg (wp, RealBall.mul wp (alphaMinusU, RealBall.add wp (alpha, u))))
      val reAsin = RealElem.atan2 wp (x, sqAlphaU)
      val reAcos = RealElem.atan2 wp (sqAlphaU, x)
      val sqAlpha1 = RealBall.sqrt wp (clampNonNeg (wp, RealBall.mul wp (alphaMinus1, RealBall.add wp (alpha, RealBall.one))))
      val absIm = RealElem.log1p wp (RealBall.add wp (alphaMinus1, sqAlpha1))
    in
      (reAsin, reAcos, absIm)
    end

  fun asinAcosIm (prec : int, x : RealBall.t, y : RealBall.t, absIm : RealBall.t) : RealBall.t =
    if RealBall.isPositive y then RealBall.add prec (absIm, RealBall.zero)
    else if RealBall.isNegative y then RealBall.neg (RealBall.add prec (absIm, RealBall.zero))
    else if RealBall.isZero y then
      if RealBall.provablyGt (x, RealBall.one) then RealBall.neg (RealBall.add prec (absIm, RealBall.zero))
      else if RealBall.provablyLt (x, RealBall.negOne) then RealBall.add prec (absIm, RealBall.zero)
      else if RealBall.ge (x, RealBall.negOne) = RealBall.SurelyTrue andalso
              RealBall.le (x, RealBall.one) = RealBall.SurelyTrue then
        RealBall.zero
      else
        RealBall.fromMidRad (BigFloat.zero, realMagUpper absIm)
    else
      RealBall.fromMidRad (BigFloat.zero, realMagUpper absIm)

  fun asin (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isZero z then ComplexBall.zero
      else if ComplexBall.isReal z andalso
              RealBall.ge (ComplexBall.re z, RealBall.negOne) = RealBall.SurelyTrue andalso
              RealBall.le (ComplexBall.re z, RealBall.one) = RealBall.SurelyTrue then
        ComplexBall.fromRealBall (RealElem.asin prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val (reAsin, _, absIm) = asinAcosCore (wp, z)
          val imPart = asinAcosIm (prec, ComplexBall.re z, ComplexBall.im z, absIm)
        in
          ComplexBall.rect (RealBall.add prec (reAsin, RealBall.zero), imPart)
        end
    end

  fun acos (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue then ComplexBall.zero
      else if ComplexBall.isReal z andalso
              RealBall.ge (ComplexBall.re z, RealBall.negOne) = RealBall.SurelyTrue andalso
              RealBall.le (ComplexBall.re z, RealBall.one) = RealBall.SurelyTrue then
        ComplexBall.fromRealBall (RealElem.acos prec (ComplexBall.re z))
      else
        let
          val wp = workPrec (prec, 0)
          val (_, reAcos, absIm) = asinAcosCore (wp, z)
          val imPart = RealBall.neg (asinAcosIm (prec, ComplexBall.re z, ComplexBall.im z, absIm))
        in
          ComplexBall.rect (RealBall.add prec (reAcos, RealBall.zero), imPart)
        end
    end

  fun asinh (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.isReal z then
        ComplexBall.fromRealBall (RealElem.asinh prec (ComplexBall.re z))
      else
        ComplexBall.divI (asin prec (ComplexBall.mulI z))
    end

  fun acosh (prec : int) (z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else if ComplexBall.eq (z, ComplexBall.one) = RealBall.SurelyTrue then ComplexBall.zero
      else if ComplexBall.eq (z, ComplexBall.fromInt ~1) = RealBall.SurelyTrue then
        ComplexBall.rect (RealBall.zero, RealConst.pi prec)
      else if ComplexBall.isReal z andalso
              RealBall.ge (ComplexBall.re z, RealBall.one) = RealBall.SurelyTrue then
        ComplexBall.fromRealBall (RealElem.acosh prec (ComplexBall.re z))
      else if ComplexBall.isReal z andalso
              RealBall.ge (ComplexBall.re z, RealBall.negOne) = RealBall.SurelyTrue andalso
              RealBall.le (ComplexBall.re z, RealBall.one) = RealBall.SurelyTrue then
        ComplexBall.rect (RealBall.zero, RealElem.acos prec (ComplexBall.re z))
      else if ComplexBall.isReal z andalso
              RealBall.le (ComplexBall.re z, RealBall.negOne) = RealBall.SurelyTrue then
        ComplexBall.rect (RealElem.acosh prec (RealBall.neg (ComplexBall.re z)), RealConst.pi prec)
      else
        let
          val wp = workPrec (prec, 0)
          val (_, reAcos, absIm) = asinAcosCore (wp, z)
          val x = ComplexBall.re z
          val y = ComplexBall.im z
          val imPart =
            if RealBall.isPositive y then RealBall.add prec (reAcos, RealBall.zero)
            else if RealBall.isNegative y then RealBall.neg (RealBall.add prec (reAcos, RealBall.zero))
            else if RealBall.isZero y then
              if RealBall.provablyGe (x, RealBall.one) then RealBall.zero
              else if RealBall.provablyLe (x, RealBall.one) then RealBall.add prec (reAcos, RealBall.zero)
              else RealBall.fromMidRad (BigFloat.zero, realMagUpper reAcos)
            else
              RealBall.fromMidRad (BigFloat.zero, realMagUpper reAcos)
        in
          ComplexBall.rect (RealBall.add prec (absIm, RealBall.zero), imPart)
        end
    end
end
