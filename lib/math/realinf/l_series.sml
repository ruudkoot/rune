(* Pure analytic Dokchitser / Cohen-Molin functional-equation L-series engine
   over `BallAnalysis` and `SpecialBall.gammaMellinInv*`.

   Implements approximate functional equation evaluation (`eval`, `lambda`,
   `hardy`), cost sizing (`cost`, `thetaCost`), theta-series evaluation
   (`thetaInit`, `theta`), functional-equation verification (`checkFeq`),
   root-number and polar-residue recovery (`rootRes`), central vanishing
   order (`orderZero`), critical-line zero isolation (`zeros`), and algebraic
   combinators (`mul`, `divL`, `dual`, `shift`). *)

structure LSeries :> L_SERIES =
struct
  type polar_part = {
    pole : ComplexBall.t,
    principalPart : ComplexBall.t list
  }

  type spec = {
    an : int -> int -> ComplexBall.t vector,
    dualAn : (int -> int -> ComplexBall.t vector) option,
    gammaShifts : ComplexBall.t list,
    weight : int,
    conductor : RealBall.t,
    rootNumber : ComplexBall.t option,
    poles : polar_part list
  }

  type domain_box = {
    center : RealBall.t,
    halfWidth : RealBall.t,
    tMax : RealBall.t,
    derivOrder : int
  }

  type theta_data = {
    spec : spec,
    tMin : RealBall.t,
    derivOrder : int,
    prec : int,
    workBits : int,
    isqrtN : RealBall.t,
    anVec : ComplexBall.t vector,
    mellinData : SpecialBall.gamma_mellin_data
  }

  type ldata = {
    spec : spec,
    resolvedSpec : spec,
    box : domain_box,
    prec : int,
    workBits : int,
    h : RealBall.t,
    m0 : int,
    mLim : int,
    kHalf : ComplexBall.t,
    eps : ComplexBall.t,
    polyA : BallSeries.complex_series,
    polyBOpt : BallSeries.complex_series option,
    resolvedPoles : polar_part list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  val twoBall : RealBall.t = RealBall.fromInt 2
  val maxLSeriesTerms : int = 2000000
  val maxDerivOrder : int = 64

  fun realFloorBounded (oper : string, x : real, lo : int, hi : int) : int =
    if not (Real.isFinite x) then
      MathError.raiseError (MathError.Budget, oper, "estimated count is not finite")
    else if x > Real.fromInt hi then
      MathError.raiseError (MathError.Budget, oper, "estimated count exceeds budget")
    else if x < Real.fromInt lo then lo
    else Real.floor x

  fun realCeilBounded (oper : string, x : real, lo : int, hi : int) : int =
    if not (Real.isFinite x) then
      MathError.raiseError (MathError.Budget, oper, "estimated count is not finite")
    else if x > Real.fromInt hi then
      MathError.raiseError (MathError.Budget, oper, "estimated count exceeds budget")
    else if x < Real.fromInt lo then lo
    else Real.ceil x

  fun checkPrec (oper : string, prec : int) : unit =
    if Int.<= (prec, 0) then
      MathError.raiseError (MathError.Precision, oper, "precision must be positive")
    else if Int.> (prec, BigFloat.maxPrecBits) then
      MathError.raiseError (MathError.Budget, oper, "precision exceeds BigFloat.maxPrecBits")
    else
      ()

  fun realApprox64 (x : RealBall.t) : real =
    BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid x)

  fun realMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    Mag.sqrt (Mag.add (Mag.sqr (realMagUpper (ComplexBall.re z)),
                       Mag.sqr (realMagUpper (ComplexBall.im z))))

  fun factIntInf (n : int) : IntInf.int =
    let
      fun loop (k, acc) =
        if Int.> (k, n) then acc
        else loop (Int.+ (k, 1), IntInf.* (acc, IntInf.fromInt k))
    in
      loop (2, z1)
    end

  fun validateSpec (oper : string, s : spec) : unit =
    if List.null (#gammaShifts s) then
      MathError.raiseError (MathError.Domain, oper, "gammaShifts cannot be empty")
    else if not (List.all ComplexBall.isFinite (#gammaShifts s)) then
      MathError.raiseError (MathError.Domain, oper, "gammaShifts must be finite")
    else if not (RealBall.isFinite (#conductor s)) orelse not (RealBall.isPositive (#conductor s)) then
      MathError.raiseError (MathError.Domain, oper, "conductor must be finite and positive")
    else ()

  (* Solve 2*pi*c * x^(1/c) - a * ln(x) = B for x >= 1 (Cohen-Molin Prop. 5.26) *)
  fun dblCoro526 (a : real, c : real, bVal : real) : real =
    if bVal <= 0.0 then 0.0
    else
      let
        val pi2c = 6.283185307179586 * c
        val ac = a * c
        val bTilde = bVal - ac * Math.ln pi2c
        val uFloor = Real.max (1.5, ac * 1.1 + 1.0)
        val uInit = Real.max (uFloor, bTilde + Real.abs ac * Math.ln (Real.max (2.0, bVal)) + 2.0)
        fun newton (iter, u) =
          if Int.>= (iter, 12) then u
          else
            let
              val f = u - ac * Math.ln u - bTilde
              val df = 1.0 - ac / u
              val step = if Real.abs df < 0.05 then f else f / df
              val uNext = Real.max (uFloor, u - step)
            in
              if Real.abs step <= 1e~12 * Real.max (1.0, uNext) then uNext
              else newton (Int.+ (iter, 1), uNext)
            end
        val uSol = newton (0, uInit)
      in
        Math.pow (uSol / pi2c, c)
      end

  fun isEasyThetaVga (vga : ComplexBall.t list) : ComplexBall.t option =
    case vga of
      [a] => SOME a
    | [a1, a2] =>
        let
          val d = ComplexBall.sub 64 (a1, a2)
        in
          if ComplexBall.eq (d, ComplexBall.one) = RealBall.SurelyTrue then SOME a2
          else if ComplexBall.eq (d, ComplexBall.neg ComplexBall.one) = RealBall.SurelyTrue then SOME a1
          else NONE
        end
    | _ => NONE

  fun sumVgaRe (vga : ComplexBall.t list) : real =
    List.foldl (fn (v, acc) => acc + realApprox64 (ComplexBall.re v)) 0.0 vga

  fun sumVgaImPos (vga : ComplexBall.t list) : real =
    List.foldl (fn (v, acc) =>
      let val im = realApprox64 (ComplexBall.im v)
      in if im > 0.0 then acc + im else acc end) 0.0 vga

  fun specK1 (s : spec) : real =
    let
      val kR = Real.fromInt (#weight s)
      val raw = if List.null (#poles s) then 0.5 * (kR - 1.0) else kR - 1.0
    in
      Real.max (0.0, raw)
    end

  (* ---- Theta cost, init, evaluation ---- *)

  fun thetaCostInternal (prec : int, s : spec, rho : real, alpha : real, m : int) : int * int =
    let
      val vga = #gammaShifts s
      val d = List.length vga
      val c = Real.fromInt d * 0.5
      val k1 = specK1 s
      val nVal = Real.max (1e~30, realApprox64 (#conductor s))
      val suma = sumVgaRe vga
      val aBig = (Real.fromInt (Int.- (1, d)) + suma) / Real.fromInt d
      val a0 = (aBig + k1 + 1.0) + Real.fromInt (Int.- (m, 1)) / c
      val a = if Real.abs a0 < 1e~10 then 0.0 else a0
      val logC = c * 0.6931471805599453 - 0.5 * Math.ln c
      val bVal = 0.6931471805599453 * Real.fromInt prec + logC + Real.fromInt m * 1.8378770664093453
                 + 1.0 + 0.5 * (k1 + 1.0) * Math.ln nVal - (k1 + Real.fromInt (Int.+ (m, 1))) * Math.ln rho
      val (tEff, bAdj) =
        if alpha > 0.0 then
          if not (Real.isFinite alpha) orelse alpha >= c * 1.5707963267948966 then
            MathError.raiseError (MathError.Domain, "thetaCost", "argument of t exceeds convergence cone")
          else
            let
              val z = Math.cos (alpha / c)
            in
              if z <= 0.0 then
                MathError.raiseError (MathError.Domain, "thetaCost", "argument of t exceeds convergence cone")
              else
                (rho * Math.pow (z, c), bVal - Math.ln z * (c * (k1 + aBig + 1.0) + Real.fromInt m))
            end
        else (rho, bVal)
    in
      if bAdj <= 0.0 then (1, prec)
      else
        let
          val x = dblCoro526 (a, c, bAdj)
          val nTerms = realFloorBounded ("thetaCost", 0.9 + x / tEff * Math.sqrt nVal, 1, maxLSeriesTerms)
          val extraBit = if a > 0.0 andalso nTerms > 1 then
                           realCeilBounded ("thetaCost", a * Math.ln (Real.fromInt nTerms) / 0.6931471805599453,
                                            0, BigFloat.maxPrecBits)
                         else 0
        in
          (nTerms, Int.min (BigFloat.maxPrecBits, Int.+ (prec, extraBit)))
        end
    end

  fun thetaCost (prec : int) (s : spec, tMin : RealBall.t, derivOrder : int) : int =
    let
      val () = checkPrec ("thetaCost", prec)
      val () = validateSpec ("thetaCost", s)
    in
      if Int.< (derivOrder, 0) then
        MathError.raiseError (MathError.Domain, "thetaCost", "derivOrder must be non-negative")
      else if Int.> (derivOrder, maxDerivOrder) then
        MathError.raiseError (MathError.Budget, "thetaCost", "derivOrder exceeds budget")
      else if not (RealBall.isFinite tMin) orelse not (RealBall.isPositive tMin) then
        MathError.raiseError (MathError.Domain, "thetaCost", "tMin must be finite and positive")
      else
        let
          val rho = Real.max (1e~12, realApprox64 tMin)
          val (nTerms, _) = thetaCostInternal (prec, s, rho, 0.0, derivOrder)
        in
          nTerms
        end
    end

  fun thetaInit (prec : int) (s : spec, tMin : RealBall.t, derivOrder : int) : theta_data =
    let
      val () = checkPrec ("thetaInit", prec)
      val () = validateSpec ("thetaInit", s)
    in
      if Int.< (derivOrder, 0) then
        MathError.raiseError (MathError.Domain, "thetaInit", "derivOrder must be non-negative")
      else if Int.> (derivOrder, maxDerivOrder) then
        MathError.raiseError (MathError.Budget, "thetaInit", "derivOrder exceeds budget")
      else if not (RealBall.isFinite tMin) orelse not (RealBall.isPositive tMin) then
        MathError.raiseError (MathError.Domain, "thetaInit", "tMin must be finite and positive")
      else
        let
          val rho = Real.max (1e~12, realApprox64 tMin - 1e~10)
          val (nTerms, workBits0) = thetaCostInternal (prec, s, rho, 0.0, derivOrder)
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (workBits0, 48))
          val anVec = #an s wp nTerms
          val isqrtN = RealBall.rsqrt wp (#conductor s)
          val mellinData = SpecialBall.gammaMellinInvInit wp {gammaShifts = #gammaShifts s, derivOrder = derivOrder}
        in
          {spec = s, tMin = tMin, derivOrder = derivOrder, prec = prec, workBits = wp,
           isqrtN = isqrtN, anVec = anVec, mellinData = mellinData}
        end
    end

  val z4 : IntInf.int = IntInf.fromInt 4

  fun complexRadMax (z : ComplexBall.t) : Mag.t =
    Mag.max (RealBall.rad (ComplexBall.re z), RealBall.rad (ComplexBall.im z))

  fun evalMellinPrecise (wp : int, vga : ComplexBall.t list, m : int,
                         mellinData : SpecialBall.gamma_mellin_data,
                         mCache : (int * SpecialBall.gamma_mellin_data) list ref,
                         arg : ComplexBall.t) : ComplexBall.t =
    let
      val d = List.length vga
    in
      if Int.<= (d, 1) then
        SpecialBall.gammaMellinInv wp (mellinData, arg)
      else
        let
          val argAbs = ComplexBall.abs 64 arg
          val argLo = Mag.subLower (BigFloat.magLower (RealBall.mid argAbs), RealBall.rad argAbs)
          val argRad = Mag.add (RealBall.rad (ComplexBall.re arg), RealBall.rad (ComplexBall.im arg))
          val isWide = Mag.isZero argLo orelse
                       Mag.compare (argRad, Mag.mul (argLo, Mag.from2Exp (IntInf.fromInt ~20))) = GREATER
        in
          if isWide then
            SpecialBall.gammaMellinInv wp (mellinData, arg)
          else
            let
              val zRe =
                if d = 2 then
                  6.283185307179586 *
                  (realApprox64 (ComplexBall.re arg) - Mag.toReal (RealBall.rad (ComplexBall.re arg)))
                else
                  let
                    val z = ComplexBall.mul 64 (ComplexBall.fromRealBall (RealConst.pi 64),
                              ComplexElem.pow 64 (arg, ComplexBall.fromRational 64 (Rational.make (z2, IntInf.fromInt d))))
                    val zReLo = realApprox64 (ComplexBall.re z) - Mag.toReal (RealBall.rad (ComplexBall.re z))
                  in
                    Real.fromInt d * zReLo
                  end
              val decayBits = if zRe > 0.0 then Real.floor (zRe / 0.6931471805599453) else 0
              val pNeed = Int.max (24, Int.+ (Int.- (wp, decayBits), 24))
              val targetRad = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 4))))
              fun lookupMellin pUse =
                if Int.<= (pUse, wp) then mellinData
                else
                  let
                    val pKey = Int.* (Int.quot (Int.+ (pUse, 63), 64), 64)
                    fun find [] =
                          let
                            val md = SpecialBall.gammaMellinInvInit pKey {gammaShifts = vga, derivOrder = m}
                          in
                            mCache := (pKey, md) :: (!mCache);
                            md
                          end
                      | find ((k, v) :: rest) = if k = pKey then v else find rest
                  in
                    find (!mCache)
                  end
              fun boostMid () =
                let
                  val pBoost = Int.min (BigFloat.maxPrecBits,
                                 Int.+ (Int.+ (pNeed, Int.max (32, Int.* (2, decayBits))), 48))
                  val mBoost = lookupMellin pBoost
                  val argMid = ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re arg)),
                                                 RealBall.fromBigFloat (RealBall.mid (ComplexBall.im arg)))
                  val kMid = SpecialBall.gammaMellinInv pBoost (mBoost, argMid)
                in
                  if Mag.isZero argRad then kMid
                  else
                    let
                      val invArg = Mag.max (Mag.one, Mag.inv (Mag.max (Mag.fromReal 1e~30, argLo)))
                      val lipScale = Mag.mul (Mag.max (Mag.fromInt 16, Mag.mul2Exp (complexMagUpper kMid, z4)), invArg)
                    in
                      ComplexBall.addError (kMid, Mag.mul (lipScale, argRad))
                    end
                end
            in
              if Int.>= (decayBits, 24) andalso Int.<= (pNeed, Int.quot (decayBits, 2)) then
                let
                  val mUse = lookupMellin pNeed
                  val k0 = SpecialBall.gammaMellinInv pNeed (mUse, ComplexBall.add pNeed (arg, ComplexBall.zero))
                in
                  if ComplexBall.isFinite k0 andalso Mag.compare (complexRadMax k0, targetRad) <> GREATER then k0
                  else boostMid ()
                end
              else if Int.< (decayBits, 12) then
                let
                  val k0 = SpecialBall.gammaMellinInv wp (mellinData, arg)
                in
                  if ComplexBall.isFinite k0 andalso Mag.compare (complexRadMax k0, targetRad) <> GREATER then k0
                  else boostMid ()
                end
              else
                boostMid ()
            end
        end
    end

  fun evalKernelM0 (wp : int, vga : ComplexBall.t list, mellinData : SpecialBall.gamma_mellin_data,
                    t : ComplexBall.t) : ComplexBall.t =
    case isEasyThetaVga vga of
      SOME a0 =>
        let
          val d = List.length vga
        in
          if d = 1 then
            let
              val piC = ComplexBall.fromRealBall (RealConst.pi wp)
              val tPow = if ComplexBall.isZero a0 then ComplexBall.one else ComplexElem.pow wp (t, a0)
              val eTerm = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.mul wp (piC, ComplexBall.sqr wp t)))
            in
              ComplexBall.mul2Exp (ComplexBall.mul wp (tPow, eTerm), z1)
            end
          else
            let
              val twoPiC = ComplexBall.fromRealBall (RealConst.tau wp)
              val tPow = if ComplexBall.isZero a0 then ComplexBall.one else ComplexElem.pow wp (t, a0)
              val eTerm = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.mul wp (twoPiC, t)))
            in
              ComplexBall.mul2Exp (ComplexBall.mul wp (tPow, eTerm), z1)
            end
        end
    | NONE => SpecialBall.gammaMellinInv wp (mellinData, t)

  fun thetaEvalCore (wp : int, s : spec, isqrtN : RealBall.t, anVec : ComplexBall.t vector,
                     mellinData : SpecialBall.gamma_mellin_data, nLim : int,
                     t : ComplexBall.t, m : int) : ComplexBall.t =
    let
      val vga = #gammaShifts s
      val tScaled = ComplexBall.scale wp (isqrtN, t)
      val lim = Int.min (nLim, Vector.length anVec)
    in
      if m = 0 andalso Option.isSome (isEasyThetaVga vga) then
        let
          val a0 = valOf (isEasyThetaVga vga)
          val d = List.length vga
        in
          if d = 1 then
            let
              val piC = ComplexBall.fromRealBall (RealConst.pi wp)
              val q = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.mul wp (piC, ComplexBall.sqr wp tScaled)))
              fun sumLoop (n, qPow, qStep, acc) =
                if Int.> (n, lim) then acc
                else
                  let
                    val an = Vector.sub (anVec, Int.- (n, 1))
                    val coeff = if ComplexBall.isZero a0 then an
                                else ComplexBall.mul wp (an, ComplexElem.pow wp (ComplexBall.fromInt n, a0))
                    val nextAcc = if ComplexBall.isZero coeff then acc
                                  else ComplexBall.add wp (acc, ComplexBall.mul wp (coeff, qPow))
                    val nextQStep = ComplexBall.mul wp (qStep, ComplexBall.sqr wp q)
                  in
                    sumLoop (Int.+ (n, 1), ComplexBall.mul wp (qPow, nextQStep), nextQStep, nextAcc)
                  end
              val sVal = sumLoop (1, q, q, ComplexBall.zero)
              val tPow = if ComplexBall.isZero a0 then ComplexBall.one else ComplexElem.pow wp (tScaled, a0)
            in
              ComplexBall.mul2Exp (ComplexBall.mul wp (tPow, sVal), z1)
            end
          else
            let
              val twoPiC = ComplexBall.fromRealBall (RealConst.tau wp)
              val q = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.mul wp (twoPiC, tScaled)))
              fun horner (n, acc) =
                if Int.< (n, 1) then acc
                else
                  let
                    val an = Vector.sub (anVec, Int.- (n, 1))
                    val coeff = if ComplexBall.isZero a0 then an
                                else ComplexBall.mul wp (an, ComplexElem.pow wp (ComplexBall.fromInt n, a0))
                  in
                    horner (Int.- (n, 1), ComplexBall.add wp (coeff, ComplexBall.mul wp (q, acc)))
                  end
              val sVal = ComplexBall.mul wp (q, horner (lim, ComplexBall.zero))
              val tPow = if ComplexBall.isZero a0 then ComplexBall.one else ComplexElem.pow wp (tScaled, a0)
            in
              ComplexBall.mul2Exp (ComplexBall.mul wp (tPow, sVal), z1)
            end
        end
      else
        let
          val mCache = ref ([] : (int * SpecialBall.gamma_mellin_data) list)
          fun loop (n, acc) =
            if Int.> (n, lim) then acc
            else
              let
                val an = Vector.sub (anVec, Int.- (n, 1))
              in
                if ComplexBall.isZero an then loop (Int.+ (n, 1), acc)
                else
                  let
                    val nt = ComplexBall.scale wp (RealBall.fromInt n, tScaled)
                    val km = evalMellinPrecise (wp, vga, m, mellinData, mCache, nt)
                    val anM = if m = 0 then an
                              else ComplexBall.mul wp (an, ComplexBall.powInt wp (ComplexBall.fromInt n, IntInf.fromInt m))
                  in
                    loop (Int.+ (n, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (anM, km)))
                  end
              end
          val raw = loop (1, ComplexBall.zero)
        in
          if m = 0 then raw
          else ComplexBall.scale wp (RealBall.powInt wp (isqrtN, IntInf.fromInt m), raw)
        end
    end

  fun theta (prec : int) (th : theta_data, t : ComplexBall.t, derivOrder : int) : ComplexBall.t BallAnalysis.approx =
    let
      val () = checkPrec ("theta", prec)
    in
      if Int.< (derivOrder, 0) then
        MathError.raiseError (MathError.Domain, "theta", "derivOrder must be non-negative")
      else if Int.> (derivOrder, maxDerivOrder) then
        MathError.raiseError (MathError.Budget, "theta", "derivOrder exceeds budget")
      else if not (ComplexBall.isFinite t) orelse ComplexBall.containsZero t then
        MathError.raiseError (MathError.Domain, "theta", "t must be finite and nonzero")
      else
        let
          val tAbs = ComplexBall.abs 64 t
          val tArg = RealBall.abs (ComplexBall.arg 64 t)
          val alphaUp = realApprox64 tArg + Mag.toReal (RealBall.rad tArg)
          val (nCost, workBitsNeed) = thetaCostInternal (prec, #spec th,
                                        Real.max (1e~12, realApprox64 tAbs - 1e~10),
                                        if Real.isFinite alphaUp then Real.max (0.0, alphaUp) else 4.0, derivOrder)
          val wpTarget = Int.min (BigFloat.maxPrecBits, Int.+ (workBitsNeed, 48))
          val thBase =
            if derivOrder <> #derivOrder th orelse Int.> (prec, #prec th) orelse
               RealBall.lt (tAbs, #tMin th) = RealBall.SurelyTrue orelse
               Int.> (wpTarget, #workBits th) then
              let
                val pInit = Int.max (prec, #prec th)
                val wpInit = Int.max (#workBits th, wpTarget)
                val tMinInit = RealBall.min 64 (tAbs, #tMin th)
                val nInit = Int.max (nCost, Vector.length (#anVec th))
                val anVec = #an (#spec th) wpInit nInit
                val isqrtN = RealBall.rsqrt wpInit (#conductor (#spec th))
                val mellinData = SpecialBall.gammaMellinInvInit wpInit
                                   {gammaShifts = #gammaShifts (#spec th), derivOrder = derivOrder}
              in
                {spec = #spec th, tMin = tMinInit, derivOrder = derivOrder,
                 prec = pInit, workBits = wpInit,
                 isqrtN = isqrtN, anVec = anVec, mellinData = mellinData}
              end
            else th
          val thUse =
            if Int.> (nCost, Vector.length (#anVec thBase)) then
              {spec = #spec thBase, tMin = #tMin thBase, derivOrder = #derivOrder thBase,
               prec = #prec thBase, workBits = #workBits thBase,
               isqrtN = #isqrtN thBase,
               anVec = #an (#spec thBase) (#workBits thBase) nCost,
               mellinData = #mellinData thBase}
            else thBase
          val wp = Int.max (Int.+ (prec, 32), #workBits thUse)
          val res = thetaEvalCore (wp, #spec thUse, #isqrtN thUse, #anVec thUse,
                                   #mellinData thUse, nCost, t, derivOrder)
        in
          {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
        end
    end

  (* ---- Approximate functional equation planning (cost / init) ---- *)

  type feq_plan = {
    d : int,
    workBits : int,
    dNeed : int,
    m0 : int,
    mLim : int,
    lVec : int vector,
    nMax : int,
    h : RealBall.t,
    kHalf : ComplexBall.t
  }

  fun computeFeqPlan (prec : int, s : spec, box : domain_box) : feq_plan =
    let
      val () = checkPrec ("cost", prec)
      val () = validateSpec ("cost", s)
      val () =
        if not (RealBall.isFinite (#center box)) orelse
           not (RealBall.isFinite (#halfWidth box)) orelse RealBall.isNegative (#halfWidth box) orelse
           not (RealBall.isFinite (#tMax box)) orelse RealBall.isNegative (#tMax box) orelse
           Int.< (#derivOrder box, 0) then
          MathError.raiseError (MathError.Domain, "cost", "invalid domain_box")
        else ()
      val vga = #gammaShifts s
      val d = List.length vga
      val d2 = Real.fromInt d * 0.5
      val dc = realApprox64 (#center box)
      val dw = realApprox64 (#halfWidth box)
      val dh = realApprox64 (#tMax box)
      val kR = Real.fromInt (#weight s)
      val maxs = dc + dw
      val mins = dc - dw
      val maxS = Real.max (maxs, kR - mins)
      val der = #derivOrder box
      val () =
        if Int.> (der, maxDerivOrder) then
          MathError.raiseError (MathError.Budget, "cost", "derivOrder exceeds budget")
        else ()
      val derPrec = if Int.> (der, 1) then
                      Int.+ (IntInf.log2 (factIntInf der), 1)
                    else 0
      val aGamma = (3.1415926535897932 / (4.0 * 0.6931471805599453)) * (Real.fromInt d * dh + sumVgaImPos vga)
      val dNeed = realCeilBounded ("cost", Real.fromInt (Int.+ (prec, derPrec)) + Real.max (aGamma, 1.0),
                                   1, BigFloat.maxPrecBits)
      val eVal = 0.6931471805599453 * Real.fromInt dNeed
      val suma = sumVgaRe vga
      val ep = eVal + Real.max (3.1415926535897932 * dh * d2,
                                (Real.fromInt d * maxS + suma - 1.0) * Math.ln (Real.max (2.0, eVal)))
      val hd0 = d2 * 9.869604401089358 / Real.max (1.0, ep)
      val m0 = realCeilBounded ("cost", 0.6931471805599453 / hd0, 1, 100000)
      val hd = 0.6931471805599453 / Real.fromInt m0
      val logC = d2 * 0.6931471805599453 - 0.5 * Math.ln d2
      val k1 = specK1 s
      val aBig = (Real.fromInt (Int.- (1, d)) + suma) / Real.fromInt d
      val aParam = k1 + aBig
      val nVal = Real.max (1e~30, realApprox64 (#conductor s))
      val logN2 = 0.5 * Math.ln nVal
      val sub = if mins > 1.0 then logN2 * mins else 0.0
      val b0 = 5.0 + eVal - sub + logC + k1 * logN2
      val b1 = hd * (maxS - k1)
      val lEst = dblCoro526 (aParam + maxS - 2.0 / Real.fromInt d, d2,
                   eVal - sub + logC - Math.ln (6.283185307179586 * hd) + maxS * logN2)
      val mEst = ((if lEst > 0.0 then Math.ln lEst else 0.0) + logN2) / hd
      fun buildL (m, zeroStreak, nMx, acc) =
        if Int.> (m, 20000) then (Int.- (m, 1), nMx, List.rev acc)
        else
          let
            val hLog = logN2 - Real.fromInt m * hd
            val bM = b0 + Real.fromInt m * b1
            val x = dblCoro526 (aParam, d2, bM)
            val n = realFloorBounded ("cost", x * Math.exp hLog, 0, maxLSeriesTerms)
            val nextMx = Int.max (nMx, n)
          in
            if n = 0 then
              if Int.>= (zeroStreak, 2) andalso Real.fromInt m > mEst then
                (Int.- (m, 3), nextMx, List.rev acc)
              else buildL (Int.+ (m, 1), Int.+ (zeroStreak, 1), nextMx, n :: acc)
            else
              buildL (Int.+ (m, 1), 0, nextMx, n :: acc)
          end
      val (mLimRaw, nMax0, lListRaw) = buildL (0, 0, 0, [])
      val _ = mLimRaw
      val lRev =
        let
          fun dropZ [] = [1]
            | dropZ (0 :: rest) = dropZ rest
            | dropZ xs = xs
        in
          dropZ (List.rev lListRaw)
        end
      val lVec = Vector.fromList (List.rev lRev)
      val mLim = Int.- (Vector.length lVec, 1)
      val nMax = Int.max (1, nMax0)
      val dExtra = realCeilBounded ("cost", (Real.fromInt mLim * hd * maxS - sub) / 0.6931471805599453,
                                    0, BigFloat.maxPrecBits)
      val dMax = Int.min (BigFloat.maxPrecBits, Int.+ (dNeed, dExtra))
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (dMax, 48))
      val hBall = RealBall.divide wp (RealConst.ln2 wp, RealBall.fromInt m0)
      val kHalf = ComplexBall.fromRational wp (Rational.make (IntInf.fromInt (#weight s), z2))
    in
      {d = d, workBits = wp, dNeed = dNeed, m0 = m0, mLim = mLim, lVec = lVec,
       nMax = nMax, h = hBall, kHalf = kHalf}
    end

  fun cost (prec : int) (s : spec, box : domain_box) : {terms : int, workBits : int} =
    let
      val plan = computeFeqPlan (prec, s, box)
      val needUnknown = not (Option.isSome (#rootNumber s)) orelse
                        List.exists (fn p => List.null (#principalPart p)) (#poles s)
      val nTerms =
        if needUnknown then
          let
            val (nTh, _) = thetaCostInternal (Int.+ (prec, 8), s, 0.7071067811865475, 0.0, 0)
          in
            Int.max (#nMax plan, nTh)
          end
        else #nMax plan
    in
      {terms = nTerms, workBits = #workBits plan}
    end

  (* ---- Root number and polar residue solver (rootRes) ---- *)

  fun evalThetaPolarContrib (wp : int, poles : polar_part list, t : ComplexBall.t) : ComplexBall.t =
    if List.null poles then ComplexBall.zero
    else
      let
        val logT = ComplexElem.ln wp t
        fun foldP ([], acc) = acc
          | foldP ({pole, principalPart} :: rest, acc) =
              let
                (* sum_{j=0}^{v-1} c_{j+1} * (ln t)^j / j! *)
                val v = List.length principalPart
                val cVec = Vector.fromList principalPart
                fun horner (j, sAcc) =
                  if Int.< (j, 0) then sAcc
                  else
                    let
                      val cj = Vector.sub (cVec, j)
                      val next = if j = Int.- (v, 1) then cj
                                 else ComplexBall.add wp (cj, ComplexBall.divide wp (ComplexBall.mul wp (sAcc, logT),
                                                                                     ComplexBall.fromInt (Int.+ (j, 1))))
                    in
                      horner (Int.- (j, 1), next)
                    end
                val poly = if v = 0 then ComplexBall.zero else horner (Int.- (v, 1), ComplexBall.zero)
                val term = ComplexBall.mul wp (poly, ComplexElem.pow wp (t, pole))
              in
                foldP (rest, ComplexBall.add wp (acc, term))
              end
      in
        foldP (poles, ComplexBall.zero)
      end

  fun completeReflectedPoles (wp : int, s : spec, eps : ComplexBall.t) : polar_part list =
    let
      val ps = #poles s
    in
      if List.null ps then []
      else if Option.isSome (#dualAn s) then ps
      else
        let
          val kBall = ComplexBall.fromInt (#weight s)
          fun hasPole q = List.exists (fn p => ComplexBall.overlaps (#pole p, q)) ps
          fun addDual ([], acc) = List.rev acc
            | addDual ((p as {pole, principalPart}) :: rest, acc) =
                let
                  val dualPole = ComplexBall.sub wp (kBall, ComplexBall.conj pole)
                  val acc1 = p :: acc
                in
                  if hasPole dualPole then addDual (rest, acc1)
                  else
                    let
                      val (_, revCs) =
                        List.foldl (fn (cj, (sgn, cs)) =>
                          let
                            val cjConj = ComplexBall.conj cj
                            val scaled = ComplexBall.mul wp (eps, cjConj)
                            val signed = if sgn < 0 then ComplexBall.neg scaled else scaled
                          in
                            (Int.~ sgn, signed :: cs)
                          end) (~1, []) principalPart
                      val dualPart = {pole = dualPole, principalPart = List.rev revCs}
                    in
                      addDual (rest, dualPart :: acc1)
                    end
                end
        in
          addDual (ps, [])
        end
    end

  fun solveRootAndRes (wp : int, s : spec, isqrtN : RealBall.t, anVec : ComplexBall.t vector,
                       mellinData : SpecialBall.gamma_mellin_data, nTerms : int)
      : ComplexBall.t * polar_part list =
    let
      val k = #weight s
      val kBall = ComplexBall.fromInt k
      val ps = #poles s
      val unknownPoles = List.filter (fn p => List.null (#principalPart p)) ps
      val knownPoles = List.filter (fn p => not (List.null (#principalPart p))) ps
      fun evalTh t = thetaEvalCore (wp, s, isqrtN, anVec, mellinData, nTerms, t, 0)
      fun evalThDual t =
        case #dualAn s of
          NONE => ComplexBall.conj (evalTh (ComplexBall.conj t))
        | SOME fDual =>
            let
              val bnVec = fDual wp nTerms
            in
              thetaEvalCore (wp, s, isqrtN, bnVec, mellinData, nTerms, t, 0)
            end
    in
      if List.null unknownPoles then
        (* All poles known (or entire); solve for rootNumber if NONE *)
        case #rootNumber s of
          SOME eps => (eps, completeReflectedPoles (wp, s, eps))
        | NONE =>
            let
              val testTs = [
                ComplexBall.one,
                ComplexBall.fromRealBall (RealBall.sqrt wp twoBall),
                ComplexBall.fromRational wp (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10)),
                ComplexBall.fromRational wp (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11))
              ]
              fun tryT [] =
                    MathError.raiseError (MathError.Precision, "rootRes", "cannot determine root number (theta vanishes)")
                | tryT (t :: ts) =
                    let
                      val v = evalThDual t
                      val vi = evalTh (ComplexBall.inv wp t)
                      val tk = ComplexBall.powInt wp (t, IntInf.fromInt k)
                      (* Check if known poles have unreflected partners whose residue scales linearly with eps *)
                      val unreflected =
                        if Option.isSome (#dualAn s) then []
                        else
                          List.filter (fn p =>
                            let
                              val dp = ComplexBall.sub wp (kBall, ComplexBall.conj (#pole p))
                            in
                              not (List.exists (fn q => ComplexBall.overlaps (#pole q, dp)) knownPoles)
                            end) knownPoles
                      val knownContrib = evalThetaPolarContrib (wp, knownPoles, t)
                      val reflContribUnit =
                        if List.null unreflected then ComplexBall.zero
                        else
                          let
                            val reflPoles = List.map (fn {pole, principalPart} =>
                              let
                                val dp = ComplexBall.sub wp (kBall, ComplexBall.conj pole)
                                val (_, rcs) = List.foldl (fn (cj, (sgn, acc)) =>
                                  let
                                    val c0 = ComplexBall.conj cj
                                  in
                                    (Int.~ sgn, (if sgn < 0 then ComplexBall.neg c0 else c0) :: acc)
                                  end) (~1, []) principalPart
                              in
                                {pole = dp, principalPart = List.rev rcs}
                              end) unreflected
                          in
                            evalThetaPolarContrib (wp, reflPoles, t)
                          end
                      (* vi - knownContrib = eps * (tk * v + reflContribUnit) *)
                      val denom = ComplexBall.add wp (ComplexBall.mul wp (tk, v), reflContribUnit)
                      val num = ComplexBall.sub wp (vi, knownContrib)
                    in
                      if not (ComplexBall.isFinite denom) orelse ComplexBall.containsZero denom then
                        tryT ts
                      else
                        let
                          val epsRaw = ComplexBall.divide wp (num, denom)
                          (* Snap to +/-1 if close to +/-1 *)
                          val epsFinal =
                            if Mag.compare (complexMagUpper (ComplexBall.sub wp (epsRaw, ComplexBall.one)),
                                            Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 2))))) <> GREATER then
                              ComplexBall.one
                            else if Mag.compare (complexMagUpper (ComplexBall.add wp (epsRaw, ComplexBall.one)),
                                                 Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 2))))) <> GREATER then
                              ComplexBall.neg ComplexBall.one
                            else epsRaw
                        in
                          (epsFinal, completeReflectedPoles (wp, s, epsFinal))
                        end
                    end
            in
              tryT testTs
            end
      else if Int.> (List.length unknownPoles, 1) orelse not (List.null knownPoles) then
        MathError.raiseError (MathError.Unsupported, "rootRes", "at most one unknown simple pole is supported")
      else if Option.isSome (#dualAn s) then
        MathError.raiseError (MathError.Unsupported, "rootRes", "unknown pole recovery requires dualAn = NONE")
      else
        let
          val be = #pole (List.hd unknownPoles)
          val twoBe = ComplexBall.mul2Exp (be, z1)
        in
          if ComplexBall.overlaps (twoBe, kBall) then
            MathError.raiseError (MathError.Unsupported, "rootRes", "unknown pole at critical point k/2")
          else
            let
              (* Compute equation a(t)*w + b(t)*R = e(t) where t1 = sqrt(2), t2 = 11/10 *)
              fun eqAt t =
                let
                  val s1 = evalTh t
                  val s2 = evalTh (ComplexBall.inv wp t)
                  val tbe = ComplexElem.pow wp (t, twoBe)
                  val tkbe = ComplexElem.pow wp (t, ComplexBall.sub wp (kBall, be))
                  val tk = ComplexElem.pow wp (t, kBall)
                  val a = ComplexBall.conj (ComplexBall.sub wp (ComplexBall.mul wp (tbe, s1), s2))
                  val b = ComplexBall.sub wp (ComplexBall.divide wp (tbe, tkbe), tkbe)
                  val e = ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.divide wp (tbe, tk), s2),
                                              ComplexBall.mul wp (tk, s1))
                in
                  (a, b, e)
                end
              val t1 = ComplexBall.fromRealBall (RealBall.sqrt wp twoBall)
              val (a1, b1, e1) = eqAt t1
              val () =
                if not (ComplexBall.isFinite b1) orelse ComplexBall.containsZero b1 then
                  MathError.raiseError (MathError.Precision, "rootRes", "degenerate pole equation at t1")
                else ()
              val (eps, resLambda) =
                case #rootNumber s of
                  SOME epsKnown =>
                    let
                      val epsClean = epsKnown
                      val rVal = ComplexBall.divide wp (ComplexBall.sub wp (e1, ComplexBall.mul wp (a1, epsClean)), b1)
                    in
                      (epsClean, rVal)
                    end
                | NONE =>
                    let
                      val candT2 = [
                        ComplexBall.fromRational wp (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10)),
                        ComplexBall.fromRational wp (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11)),
                        ComplexBall.fromRational wp (Rational.make (IntInf.fromInt 7, IntInf.fromInt 5))
                      ]
                      fun solvePair [] =
                            MathError.raiseError (MathError.Precision, "rootRes", "singular root-residue system")
                        | solvePair (t2 :: rest) =
                            let
                              val (a2, b2, e2) = eqAt t2
                              val det = ComplexBall.sub wp (ComplexBall.mul wp (a1, b2), ComplexBall.mul wp (a2, b1))
                            in
                              if not (ComplexBall.isFinite det) orelse ComplexBall.containsZero det then
                                solvePair rest
                              else
                                ComplexBall.divide wp
                                  (ComplexBall.sub wp (ComplexBall.mul wp (b2, e1), ComplexBall.mul wp (b1, e2)), det)
                            end
                      val wRaw = solvePair candT2
                      val epsClean =
                        if Mag.compare (complexMagUpper (ComplexBall.sub wp (wRaw, ComplexBall.one)),
                                        Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 2))))) <> GREATER then
                          ComplexBall.one
                        else if Mag.compare (complexMagUpper (ComplexBall.add wp (wRaw, ComplexBall.one)),
                                             Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 2))))) <> GREATER then
                          ComplexBall.neg ComplexBall.one
                        else wRaw
                      val rVal = ComplexBall.divide wp (ComplexBall.sub wp (e1, ComplexBall.mul wp (a1, epsClean)), b1)
                    in
                      (epsClean, rVal)
                    end
              val sWithPole = {
                an = #an s, dualAn = #dualAn s, gammaShifts = #gammaShifts s,
                weight = #weight s, conductor = #conductor s,
                rootNumber = SOME eps,
                poles = [{pole = be, principalPart = [resLambda]}]
              }
            in
              (eps, completeReflectedPoles (wp, sWithPole, eps))
            end
        end
    end

  (* ---- Initialization (init) ---- *)

  fun init (prec : int) (s : spec, box : domain_box) : ldata =
    let
      val plan = computeFeqPlan (prec, s, box)
      val wp = #workBits plan
      val d = #d plan
      val m0 = #m0 plan
      val mLim = #mLim plan
      val lVec = #lVec plan
      val nMax = #nMax plan
      val h = #h plan
      val kHalf = #kHalf plan
      val vga = #gammaShifts s
      val needUnknown = not (Option.isSome (#rootNumber s)) orelse
                        List.exists (fn p => List.null (#principalPart p)) (#poles s)
      val (nTh, wpTh) = if needUnknown then thetaCostInternal (Int.+ (wp, 16), s, 0.7071067811865475, 0.0, 0)
                        else (nMax, wp)
      val wpAll = Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (wpTh, 32)))
      val nFetch = Int.max (nMax, nTh)
      val anVec = #an s wpAll nFetch
      val bnVecOpt = Option.map (fn fDual => fDual wpAll nMax) (#dualAn s)
      val isqrtN = RealBall.rsqrt wpAll (#conductor s)
      val mellinData = SpecialBall.gammaMellinInvInit wpAll {gammaShifts = vga, derivOrder = 0}
      val (eps, resolvedPoles) =
        if needUnknown then
          solveRootAndRes (wpAll, s, isqrtN, anVec, mellinData, nFetch)
        else
          let
            val e = valOf (#rootNumber s)
          in
            (e, completeReflectedPoles (wpAll, s, e))
          end
      val resolvedSpec : spec = {
        an = #an s, dualAn = #dualAn s, gammaShifts = #gammaShifts s,
        weight = #weight s, conductor = #conductor s,
        rootNumber = SOME eps, poles = resolvedPoles
      }
      (* Precompute A_m = theta(e^(m*h)) * e^(m*k*h/2) for m = 0..mLim *)
      val hasDual = Option.isSome bnVecOpt
      val aArr = Array.array (Int.+ (mLim, 1), ComplexBall.zero)
      val bArr = Array.array (Int.+ (mLim, 1), ComplexBall.zero)
      val expH = RealElem.exp wpAll h
      val expKH2 = RealElem.exp wpAll (RealBall.mul wpAll (ComplexBall.re kHalf, h))
      val expMH = Array.array (Int.+ (mLim, 1), RealBall.one)
      val expMKH2 = Array.array (Int.+ (mLim, 1), RealBall.one)
      fun fillExp m =
        if Int.> (m, mLim) then ()
        else
          (Array.update (expMH, m, RealBall.mul wpAll (Array.sub (expMH, Int.- (m, 1)), expH));
           Array.update (expMKH2, m, RealBall.mul wpAll (Array.sub (expMKH2, Int.- (m, 1)), expKH2));
           fillExp (Int.+ (m, 1)))
      val () = fillExp 1
      val () =
        case isEasyThetaVga vga of
          SOME _ =>
            let
              fun loopM m =
                if Int.> (m, mLim) then ()
                else
                  let
                    val t = ComplexBall.fromRealBall (Array.sub (expMH, m))
                    val lm = Vector.sub (lVec, m)
                    val thA = thetaEvalCore (wpAll, s, isqrtN, anVec, mellinData, lm, t, 0)
                    val wM = Array.sub (expMKH2, m)
                    val aVal = ComplexBall.scale wpAll (wM, thA)
                    val aAdj = if m = 0 then ComplexBall.mul2Exp (aVal, IntInf.fromInt ~1) else aVal
                    val () = Array.update (aArr, m, aAdj)
                  in
                    (case bnVecOpt of
                       NONE => ()
                     | SOME bnVec =>
                         let
                           val thB = thetaEvalCore (wpAll, s, isqrtN, bnVec, mellinData, lm, t, 0)
                           val bVal = ComplexBall.scale wpAll (wM, thB)
                           val bAdj = if m = 0 then ComplexBall.mul2Exp (bVal, IntInf.fromInt ~1) else bVal
                         in
                           Array.update (bArr, m, bAdj)
                         end);
                    loopM (Int.+ (m, 1))
                  end
            in
              loopM 0
            end
        | NONE =>
            (* Use K(n * e^(m*h)/sqrt(N)) = K((2n) * e^((m-m0)*h)/sqrt(N)) caching *)
            let
              val mCache = ref ([] : (int * SpecialBall.gamma_mellin_data) list)
              val kCache = Array.tabulate (Int.+ (mLim, 1), fn m =>
                             Array.array (Int.+ (Vector.sub (lVec, m), 1), NONE : ComplexBall.t option))
              fun fillResidue r =
                if Int.>= (r, m0) then ()
                else
                  let
                    val qMax = Int.quot (Int.- (mLim, r), m0)
                    fun walkDown q =
                      if Int.< (q, 0) then ()
                      else
                        let
                          val m = Int.+ (Int.* (q, m0), r)
                          val lm = Vector.sub (lVec, m)
                          val row = Array.sub (kCache, m)
                          val tBase = RealBall.mul wpAll (Array.sub (expMH, m), isqrtN)
                          fun loopN n =
                            if Int.> (n, lm) then ()
                            else
                              (case Array.sub (row, n) of
                                 SOME _ => ()
                               | NONE =>
                                   let
                                     val arg = ComplexBall.fromRealBall (RealBall.mul wpAll (RealBall.fromInt n, tBase))
                                     val kVal = evalMellinPrecise (wpAll, vga, 0, mellinData, mCache, arg)
                                     fun prop (mm, nn) =
                                       if Int.< (mm, 0) orelse Int.> (nn, Vector.sub (lVec, mm)) then ()
                                       else (Array.update (Array.sub (kCache, mm), nn, SOME kVal);
                                             prop (Int.- (mm, m0), Int.* (2, nn)))
                                   in
                                     prop (m, n)
                                   end;
                               loopN (Int.+ (n, 1)))
                        in
                          loopN 1;
                          walkDown (Int.- (q, 1))
                        end
                    val () = walkDown qMax
                    fun sumM q =
                      if Int.> (q, qMax) then ()
                      else
                        let
                          val m = Int.+ (Int.* (q, m0), r)
                          val lm = Vector.sub (lVec, m)
                          val row = Array.sub (kCache, m)
                          fun accSum (vec, n, acc) =
                            if Int.> (n, lm) then acc
                            else
                              let
                                val an = Vector.sub (vec, Int.- (n, 1))
                              in
                                if ComplexBall.isZero an then accSum (vec, Int.+ (n, 1), acc)
                                else
                                  let
                                    val kv = valOf (Array.sub (row, n))
                                  in
                                    accSum (vec, Int.+ (n, 1), ComplexBall.add wpAll (acc, ComplexBall.mul wpAll (an, kv)))
                                  end
                              end
                          val wM = Array.sub (expMKH2, m)
                          val a0 = ComplexBall.scale wpAll (wM, accSum (anVec, 1, ComplexBall.zero))
                          val aAdj = if m = 0 then ComplexBall.mul2Exp (a0, IntInf.fromInt ~1) else a0
                        in
                          Array.update (aArr, m, aAdj);
                          (case bnVecOpt of
                             NONE => ()
                           | SOME bnVec =>
                               let
                                 val b0 = ComplexBall.scale wpAll (wM, accSum (bnVec, 1, ComplexBall.zero))
                                 val bAdj = if m = 0 then ComplexBall.mul2Exp (b0, IntInf.fromInt ~1) else b0
                               in
                                 Array.update (bArr, m, bAdj)
                               end);
                          sumM (Int.+ (q, 1))
                        end
                  in
                    sumM 0;
                    fillResidue (Int.+ (r, 1))
                  end
            in
              fillResidue 0
            end
      val _ = d
      val polyA = BallSeries.complexFromList (Array.foldr op:: [] aArr)
      val polyBOpt = if hasDual then SOME (BallSeries.complexFromList (Array.foldr op:: [] bArr))
                     else NONE
    in
      {spec = s, resolvedSpec = resolvedSpec, box = box, prec = prec, workBits = wpAll,
       h = h, m0 = m0, mLim = mLim, kHalf = kHalf, eps = eps,
       polyA = polyA, polyBOpt = polyBOpt, resolvedPoles = resolvedPoles}
    end

  fun specOf (h : ldata) : spec = #spec h

  (* ---- Laurent series arithmetic helpers for Lambda(s) and L(s) ---- *)

  type laurent_jet = {
    valExp : int,
    coeffs : ComplexBall.t vector
  }

  fun hornerPolySeries (wp : int, serLen : int, poly : BallSeries.complex_series,
                        zJet : BallSeries.complex_series) : BallSeries.complex_series =
    let
      val deg = Int.- (BallSeries.complexLength poly, 1)
      fun loop (m, acc) =
        if Int.< (m, 0) then acc
        else
          let
            val cm = BallSeries.complexConst (BallSeries.complexCoeff (poly, m))
            val prod = BallSeries.complexMul wp (serLen, acc, zJet)
          in
            loop (Int.- (m, 1), BallSeries.complexAdd wp (cm, prod))
          end
    in
      loop (deg, BallSeries.complexZero)
    end

  fun expShiftSeries (wp : int, serLen : int, z0 : ComplexBall.t, h : ComplexBall.t) : BallSeries.complex_series =
    let
      (* z0 * exp(h * t) *)
      val arg = BallSeries.complexFromList [ComplexBall.zero, h]
      val eJet = BallSeries.complexExp wp (serLen, arg)
    in
      BallSeries.complexScale wp (z0, eJet)
    end

  (* Evaluate regular + singular parts of coth poles sum at s + t *)
  fun cothPolesJet (wp : int, serLen : int, poles : polar_part list, s : ComplexBall.t,
                    h : RealBall.t) : laurent_jet =
    if List.null poles then {valExp = 0, coeffs = Vector.tabulate (serLen, fn _ => ComplexBall.zero)}
    else
      let
        val hC = ComplexBall.fromRealBall h
        val halfHC = ComplexBall.mul2Exp (hC, IntInf.fromInt ~1)
        val regAcc = Array.array (serLen, ComplexBall.zero)
        val singList : (int * ComplexBall.t) list ref = ref []
        val maxSingOrder = ref 0
        fun addToReg ser =
          let
            fun loop i =
              if Int.>= (i, serLen) then ()
              else (Array.update (regAcc, i, ComplexBall.add wp (Array.sub (regAcc, i), BallSeries.complexCoeff (ser, i)));
                    loop (Int.+ (i, 1)))
          in
            loop 0
          end
        fun polyCothDeriv (ySer : BallSeries.complex_series, n : int) : BallSeries.complex_series =
          (* P_0(y) = y, P_k(y) = P'_{k-1}(y) * (y^2 - 1), returns P_{n-1}(y)/(n-1)! *)
          let
            val cp = [ComplexBall.neg ComplexBall.one, ComplexBall.zero, ComplexBall.one] (* y^2 - 1 *)
            fun derivList [] = []
              | derivList (_ :: rest) =
                  let
                    fun loop (_, []) = []
                      | loop (k, c :: cs) = ComplexBall.scale wp (RealBall.fromInt k, c) :: loop (Int.+ (k, 1), cs)
                  in
                    loop (1, rest)
                  end
            fun mulPoly (a, b) =
              let
                val la = List.length a
                val lb = List.length b
                val arr = Array.array (Int.- (Int.+ (la, lb), 1), ComplexBall.zero)
                val av = Vector.fromList a
                val bv = Vector.fromList b
                fun li i =
                  if Int.>= (i, la) then ()
                  else
                    let
                      val ai = Vector.sub (av, i)
                      fun lj j =
                        if Int.>= (j, lb) then ()
                        else (Array.update (arr, Int.+ (i, j),
                                ComplexBall.add wp (Array.sub (arr, Int.+ (i, j)),
                                                    ComplexBall.mul wp (ai, Vector.sub (bv, j))));
                              lj (Int.+ (j, 1)))
                    in
                      lj 0; li (Int.+ (i, 1))
                    end
                val () = li 0
              in
                Array.foldr op:: [] arr
              end
            fun evalPolySer (coeffs, yS) =
              List.foldr (fn (c, acc) =>
                BallSeries.complexAdd wp (BallSeries.complexConst c,
                                          BallSeries.complexMul wp (serLen, acc, yS)))
                BallSeries.complexZero coeffs
            fun getPoly (k, curP) =
              if Int.>= (k, n) then curP
              else getPoly (Int.+ (k, 1), mulPoly (derivList curP, cp))
            val pCoeffs = getPoly (1, [ComplexBall.zero, ComplexBall.one])
            val invFact = ComplexBall.fromRealBall (RealBall.inv wp (RealBall.fromIntInf (factIntInf (Int.- (n, 1)))))
          in
            BallSeries.complexScale wp (invFact, evalPolySer (pCoeffs, ySer))
          end
        fun processPole {pole, principalPart} =
          let
            val v = List.length principalPart
          in
            if v = 0 then ()
            else if ComplexBall.overlaps (s, pole) then
              (* s = pole: record singular coeffs c_j / t^j and add regular part of (h/2)*coth(h*t/2) - 1/t *)
              let
                val maxOrder = Int.+ (serLen, Int.+ (v, 4))
                (* (h/2)*coth(h*t/2) - 1/t = sum_{m>=1} B_{2m}/(2m)! * h^(2m) * t^(2m - 1) *)
                val halfReg =
                  let
                    val arr = Array.array (maxOrder, ComplexBall.zero)
                    fun fillM m =
                      let
                        val expT = Int.- (Int.* (2, m), 1)
                      in
                        if Int.>= (expT, maxOrder) then ()
                        else
                          let
                            val b2m = SpecialBall.bernoulli wp (Int.* (2, m))
                            val hPow = RealBall.powInt wp (h, IntInf.fromInt (Int.* (2, m)))
                            val fac = RealBall.fromIntInf (factIntInf (Int.* (2, m)))
                            val cm = ComplexBall.fromRealBall (RealBall.divide wp (RealBall.mul wp (b2m, hPow), fac))
                          in
                            Array.update (arr, expT, cm);
                            fillM (Int.+ (m, 1))
                          end
                      end
                    val () = fillM 1
                  in
                    BallSeries.complexFromList (Array.foldr op:: [] arr)
                  end
                fun addDeriv (j, cj, regSer) =
                  let
                    val () = singList := (j, cj) :: (!singList)
                    val () = if Int.> (j, !maxSingOrder) then maxSingOrder := j else ()
                    (* (-1)^(j-1)/(j-1)! * d^(j-1)/dt^(j-1) halfReg *)
                    fun diffK (k, cur) =
                      if Int.>= (k, Int.- (j, 1)) then cur
                      else diffK (Int.+ (k, 1), BallSeries.complexDeriv wp cur)
                    val dj = diffK (0, halfReg)
                    val scale = RealBall.inv wp (RealBall.fromIntInf (factIntInf (Int.- (j, 1))))
                    val signedScale = if Int.rem (j, 2) = 0 then RealBall.neg scale else scale
                    val term = BallSeries.complexScale wp (ComplexBall.scale wp (signedScale, cj), dj)
                  in
                    addToReg term;
                    regSer
                  end
                fun foldCs (_, []) = ()
                  | foldCs (j, c :: cs) = (ignore (addDeriv (j, c, halfReg)); foldCs (Int.+ (j, 1), cs))
              in
                foldCs (1, principalPart)
              end
            else
              (* Regular point s <> pole: compute (h/2)*sum c_j * (-h/2)^(j-1) * C_j(t) *)
              let
                val diff = ComplexBall.sub wp (s, pole)
                val expArg = expShiftSeries (wp, serLen, ComplexElem.exp wp (ComplexBall.mul wp (hC, diff)), hC)
                val denom = BallSeries.complexSub wp (expArg, BallSeries.complexConst ComplexBall.one)
                val c1 = BallSeries.complexAdd wp (BallSeries.complexConst ComplexBall.one,
                           BallSeries.complexDivide wp (serLen, BallSeries.complexConst (ComplexBall.fromInt 2), denom))
                fun foldCs (_, []) = ()
                  | foldCs (j, cj :: cs) =
                      let
                        val cjSer = polyCothDeriv (c1, j)
                        val h2Pow = ComplexBall.powInt wp (halfHC, IntInf.fromInt (Int.- (j, 1)))
                        val fac = ComplexBall.mul wp (ComplexBall.mul wp (halfHC, h2Pow), cj)
                        val term = BallSeries.complexScale wp (fac, cjSer)
                      in
                        addToReg term;
                        foldCs (Int.+ (j, 1), cs)
                      end
              in
                foldCs (1, principalPart)
              end
          end
        val () = List.app processPole poles
        val maxV = !maxSingOrder
      in
        if maxV = 0 then
          {valExp = 0, coeffs = Array.vector regAcc}
        else
          let
            val totLen = Int.+ (maxV, serLen)
            val out = Array.array (totLen, ComplexBall.zero)
            val () = List.app (fn (j, cj) =>
              let
                val idx = Int.- (maxV, j)
              in
                Array.update (out, idx, ComplexBall.add wp (Array.sub (out, idx), cj))
              end) (!singList)
            fun copyReg i =
              if Int.>= (i, serLen) then ()
              else (Array.update (out, Int.+ (maxV, i), Array.sub (regAcc, i)); copyReg (Int.+ (i, 1)))
            val () = copyReg 0
          in
            {valExp = Int.~ maxV, coeffs = Array.vector out}
          end
      end

  fun lambdaJet (wp : int, hData : ldata, s : ComplexBall.t, jetLen : int) : laurent_jet =
    let
      val h = #h hData
      val hC = ComplexBall.fromRealBall h
      val sShift = ComplexBall.sub wp (s, #kHalf hData)
      val z0 = ComplexElem.exp wp (ComplexBall.mul wp (hC, sShift))
      val zJet = expShiftSeries (wp, jetLen, z0, hC)
      val zInvJet = expShiftSeries (wp, jetLen, ComplexBall.inv wp z0, ComplexBall.neg hC)
      val valA = hornerPolySeries (wp, jetLen, #polyA hData, zJet)
      val valB =
        case #polyBOpt hData of
          SOME pB => hornerPolySeries (wp, jetLen, pB, zInvJet)
        | NONE =>
            let
              val conjA = BallSeries.complexFromList (List.map ComplexBall.conj (BallSeries.complexToList (#polyA hData)))
            in
              hornerPolySeries (wp, jetLen, conjA, zInvJet)
            end
      val sumAB = BallSeries.complexAdd wp (valA, BallSeries.complexScale wp (#eps hData, valB))
      val cothJ = cothPolesJet (wp, jetLen, #resolvedPoles hData, s, h)
      val regAB = Vector.tabulate (jetLen, fn i =>
                    ComplexBall.scale wp (h, BallSeries.complexCoeff (sumAB, i)))
      val vExp = #valExp cothJ
      val cCoeffs = #coeffs cothJ
      val cLen = Vector.length cCoeffs
      val shift = Int.~ vExp
      val outCoeffs = Vector.tabulate (cLen, fn i =>
        if Int.< (i, shift) then Vector.sub (cCoeffs, i)
        else ComplexBall.add wp (Vector.sub (cCoeffs, i), Vector.sub (regAB, Int.- (i, shift))))
    in
      {valExp = vExp, coeffs = outCoeffs}
    end

  (* Laurent series of N^((s+t)/2) * prod Gamma_R(s + V_j + t) *)
  fun gammaProductJet (wp : int, sSpec : spec, s : ComplexBall.t, jetLen : int) : laurent_jet =
    let
      val piR = RealConst.pi wp
      val lnPi = ComplexBall.fromRealBall (RealElem.ln wp piR)
      val halfC = ComplexBall.fromRational wp (Rational.make (z1, z2))
      val negHalfLnPi = ComplexBall.mul wp (ComplexBall.neg halfC, lnPi)
      val cond = #conductor sSpec
      val halfLnN = ComplexBall.fromRealBall (RealBall.mul2Exp (RealElem.ln wp cond, IntInf.fromInt ~1))
      fun gammaRJets ([], accSer, accPoleOrder) =
            let
              (* Multiply by N^((s+t)/2) *)
              val n0 = ComplexElem.pow wp (ComplexBall.fromRealBall cond, ComplexBall.mul2Exp (s, IntInf.fromInt ~1))
              val nExpArg = BallSeries.complexFromList [ComplexBall.zero, halfLnN]
              val nJet = BallSeries.complexScale wp (n0, BallSeries.complexExp wp (jetLen, nExpArg))
              val full = BallSeries.complexMul wp (jetLen, accSer, nJet)
            in
              {valExp = Int.~ accPoleOrder,
               coeffs = Vector.tabulate (jetLen, fn i => BallSeries.complexCoeff (full, i))}
            end
        | gammaRJets (vj :: rest, accSer, accPoleOrder) =
            let
              val w = ComplexBall.add wp (s, vj)
              val exactNonPosEven =
                if ComplexBall.isReal w then
                  case RealBall.roundInt (ComplexBall.re w) of
                    SOME k =>
                      if IntInf.<= (k, z0) andalso IntInf.rem (k, z2) = z0 andalso
                         ComplexBall.eq (w, ComplexBall.fromIntInf k) = RealBall.SurelyTrue then
                        if IntInf.< (k, IntInf.fromInt ~8192) then
                          MathError.raiseError (MathError.Budget, "eval", "gamma pole shift exceeds budget")
                        else
                          SOME (IntInf.toInt (IntInf.quot (IntInf.~ k, z2)))
                      else NONE
                  | NONE => NONE
                else NONE
            in
              case exactNonPosEven of
                SOME m =>
                  (* w = -2m: Gamma_R(-2m + t) = pi^(m - t/2) * (2/t) * Gamma(1 + t/2) / prod_{r=0}^{m-1} (-m + r + t/2) *)
                  let
                    val lg1 = SpecialBall.lgammaComplex wp ComplexBall.one
                    fun lgCoeffs (k, hPow, factK, acc) =
                      if Int.>= (k, jetLen) then List.rev acc
                      else if k = 0 then lgCoeffs (1, halfC, z1, lg1 :: acc)
                      else
                        let
                          val pk = SpecialBall.polygammaComplex wp (Int.- (k, 1), ComplexBall.one)
                          val nf = IntInf.* (factK, IntInf.fromInt k)
                          val c = ComplexBall.divide wp (ComplexBall.mul wp (pk, hPow),
                                    ComplexBall.fromRealBall (RealBall.fromIntInf nf))
                        in
                          lgCoeffs (Int.+ (k, 1), ComplexBall.mul wp (hPow, halfC), nf, c :: acc)
                        end
                    val g1Jet = BallSeries.complexExp wp (jetLen, BallSeries.complexFromList (lgCoeffs (0, halfC, z1, [])))
                    val piArg = BallSeries.complexFromList [ComplexBall.mul wp (ComplexBall.fromInt m, lnPi), negHalfLnPi]
                    val piJet = BallSeries.complexExp wp (jetLen, piArg)
                    fun divShifts (r, cur) =
                      if Int.>= (r, m) then cur
                      else
                        let
                          val lin = BallSeries.complexFromList [ComplexBall.fromInt (Int.- (r, m)), halfC]
                        in
                          divShifts (Int.+ (r, 1), BallSeries.complexDivide wp (jetLen, cur, lin))
                        end
                    val analPart = BallSeries.complexScale wp (ComplexBall.fromInt 2,
                                     divShifts (0, BallSeries.complexMul wp (jetLen, piJet, g1Jet)))
                  in
                    gammaRJets (rest, BallSeries.complexMul wp (jetLen, accSer, analPart), Int.+ (accPoleOrder, 1))
                  end
              | NONE =>
                  (* Regular point: shift right until Re(w/2 + r) >= 1 *)
                  let
                    val wRe = realApprox64 (ComplexBall.re w)
                    val () =
                      if not (Real.isFinite wRe) orelse wRe < ~8192.0 then
                        MathError.raiseError (MathError.Budget, "eval", "gamma recurrence shift exceeds budget")
                      else ()
                    val rNeed = if wRe >= 2.0 then 0
                                else Int.max (0, Real.ceil (0.5 * (2.0 - wRe)))
                    val wShift = ComplexBall.add wp (w, ComplexBall.fromInt (Int.* (2, rNeed)))
                    val z0 = ComplexBall.mul2Exp (wShift, IntInf.fromInt ~1)
                    val lg0 = SpecialBall.lgammaComplex wp z0
                    fun lgCoeffs (k, hPow, factK, acc) =
                      if Int.>= (k, jetLen) then List.rev acc
                      else if k = 0 then lgCoeffs (1, halfC, z1, lg0 :: acc)
                      else
                        let
                          val pk = SpecialBall.polygammaComplex wp (Int.- (k, 1), z0)
                          val nf = IntInf.* (factK, IntInf.fromInt k)
                          val c = ComplexBall.divide wp (ComplexBall.mul wp (pk, hPow),
                                    ComplexBall.fromRealBall (RealBall.fromIntInf nf))
                        in
                          lgCoeffs (Int.+ (k, 1), ComplexBall.mul wp (hPow, halfC), nf, c :: acc)
                        end
                    val gShift = BallSeries.complexExp wp (jetLen, BallSeries.complexFromList (lgCoeffs (0, halfC, z1, [])))
                    val piArg = BallSeries.complexFromList [ComplexBall.mul wp (ComplexBall.mul2Exp (w, IntInf.fromInt ~1),
                                                                                 ComplexBall.neg lnPi),
                                                            negHalfLnPi]
                    val piJet = BallSeries.complexExp wp (jetLen, piArg)
                    fun divShifts (r, cur) =
                      if Int.>= (r, rNeed) then cur
                      else
                        let
                          val lin = BallSeries.complexFromList [
                                      ComplexBall.mul2Exp (ComplexBall.add wp (w, ComplexBall.fromInt (Int.* (2, r))),
                                                           IntInf.fromInt ~1),
                                      halfC]
                        in
                          divShifts (Int.+ (r, 1), BallSeries.complexDivide wp (jetLen, cur, lin))
                        end
                    val factor = divShifts (0, BallSeries.complexMul wp (jetLen, piJet, gShift))
                  in
                    gammaRJets (rest, BallSeries.complexMul wp (jetLen, accSer, factor), accPoleOrder)
                  end
            end
    in
      gammaRJets (#gammaShifts sSpec, BallSeries.complexConst ComplexBall.one, 0)
    end

  fun ensureBoxCovers (prec : int, h : ldata, s : ComplexBall.t, derivOrder : int) : ldata =
    let
      val reS = ComplexBall.re s
      val imS = RealBall.abs (ComplexBall.im s)
      val box = #box h
      val lo = RealBall.sub 64 (#center box, #halfWidth box)
      val hi = RealBall.add 64 (#center box, #halfWidth box)
      val inDomain =
        Int.<= (prec, #prec h) andalso
        Int.<= (derivOrder, #derivOrder box) andalso
        RealBall.ge (reS, lo) = RealBall.SurelyTrue andalso
        RealBall.le (reS, hi) = RealBall.SurelyTrue andalso
        RealBall.le (imS, #tMax box) = RealBall.SurelyTrue
    in
      if inDomain then h
      else
        let
          val newHalf = RealBall.max 64 (#halfWidth box, RealBall.abs (RealBall.sub 64 (reS, #center box)))
          val newTMax = RealBall.max 64 (#tMax box, imS)
          val newDer = Int.max (#derivOrder box, derivOrder)
          val newPrec = Int.max (prec, #prec h)
        in
          init newPrec (#spec h, {center = #center box, halfWidth = newHalf, tMax = newTMax, derivOrder = newDer})
        end
    end

  fun lambda (prec : int) (h : ldata, s : ComplexBall.t, derivOrder : int) : ComplexBall.t BallAnalysis.approx =
    let
      val () = checkPrec ("lambda", prec)
    in
      if Int.< (derivOrder, 0) then
        MathError.raiseError (MathError.Domain, "lambda", "derivOrder must be non-negative")
      else if Int.> (derivOrder, maxDerivOrder) then
        MathError.raiseError (MathError.Budget, "lambda", "derivOrder exceeds budget")
      else if not (ComplexBall.isFinite s) then
        MathError.raiseError (MathError.Domain, "lambda", "s must be finite")
      else
        let
          val hUse = ensureBoxCovers (prec, h, s, derivOrder)
          val wp = Int.max (#workBits hUse, Int.+ (prec, 32))
          val jLam = lambdaJet (wp, hUse, s, Int.+ (derivOrder, 2))
        in
          if Int.< (#valExp jLam, 0) then
            {value = ComplexBall.indeterminate, rigor = MathError.Heuristic}
          else
            let
              val c = Vector.sub (#coeffs jLam, derivOrder)
              val res = ComplexBall.scale prec (RealBall.fromIntInf (factIntInf derivOrder), c)
            in
              {value = res, rigor = MathError.Heuristic}
            end
        end
    end

  fun eval (prec : int) (h : ldata, s : ComplexBall.t, derivOrder : int) : ComplexBall.t BallAnalysis.approx =
    let
      val () = checkPrec ("eval", prec)
    in
      if Int.< (derivOrder, 0) then
        MathError.raiseError (MathError.Domain, "eval", "derivOrder must be non-negative")
      else if Int.> (derivOrder, maxDerivOrder) then
        MathError.raiseError (MathError.Budget, "eval", "derivOrder exceeds budget")
      else if not (ComplexBall.isFinite s) then
        MathError.raiseError (MathError.Domain, "eval", "s must be finite")
      else
        let
          val hUse = ensureBoxCovers (prec, h, s, derivOrder)
          val wp = Int.max (#workBits hUse, Int.+ (prec, 32))
          (* Extra jet terms in case Lambda and Gamma both have poles that cancel *)
          val maxPole = List.length (#gammaShifts (#spec hUse)) + 4
          val serLen = Int.+ (derivOrder, Int.+ (maxPole, 2))
          val jLam = lambdaJet (wp, hUse, s, serLen)
          val jGam = gammaProductJet (wp, #resolvedSpec hUse, s, serLen)
          val vDiff = Int.- (#valExp jLam, #valExp jGam)
        in
          if Int.< (vDiff, 0) then
            {value = ComplexBall.indeterminate, rigor = MathError.Heuristic}
          else if Int.> (vDiff, derivOrder) then
            {value = ComplexBall.zero, rigor = MathError.Heuristic}
          else
            let
              val lSer = BallSeries.complexFromList (Vector.foldr op:: [] (#coeffs jLam))
              val gSer = BallSeries.complexFromList (Vector.foldr op:: [] (#coeffs jGam))
              val qSer = BallSeries.complexDivide wp (Int.+ (derivOrder, 2), lSer, gSer)
              val idx = Int.- (derivOrder, vDiff)
              val c = BallSeries.complexCoeff (qSer, idx)
              val res = ComplexBall.scale prec (RealBall.fromIntInf (factIntInf derivOrder), c)
            in
              {value = res, rigor = MathError.Heuristic}
            end
        end
    end

  (* ---- Hardy Z-function, central vanishing order, critical-line zeros ---- *)

  fun hardyOnData (outPrec : int, hUse : ldata, t : RealBall.t) : RealBall.t BallAnalysis.approx =
    let
      val wp = Int.max (#workBits hUse, Int.+ (outPrec, 32))
      val k2Real = RealBall.fromRational wp (Rational.make (IntInf.fromInt (#weight (#spec hUse)), z2))
      val s = ComplexBall.rect (k2Real, t)
      val jLam = lambdaJet (wp, hUse, s, 2)
    in
      if Int.< (#valExp jLam, 0) then
        {value = RealBall.indeterminate, rigor = MathError.Heuristic}
      else
        let
          val lamVal = Vector.sub (#coeffs jLam, 0)
        in
          if not (ComplexBall.isFinite lamVal) then
            {value = RealBall.indeterminate, rigor = MathError.Heuristic}
          else
            let
              val eps = #eps hUse
              val w2 = if Option.isSome (#dualAn (#spec hUse)) orelse
                          ComplexBall.eq (eps, ComplexBall.one) = RealBall.SurelyTrue then
                         ComplexBall.one
                       else if RealBall.isNegative (ComplexBall.re eps) then
                         (* Avoid principal sqrt branch cut across negative real axis:
                            1/sqrt(eps) = -i / sqrt(-eps) when Re(eps) < 0. *)
                         ComplexBall.divI (ComplexBall.inv wp (ComplexBall.sqrt wp (ComplexBall.neg eps)))
                       else
                         ComplexBall.inv wp (ComplexBall.sqrt wp eps)
              val lamRot = ComplexBall.mul wp (lamVal, w2)
              val d = List.length (#gammaShifts (#spec hUse))
              val k2 = k2Real
              val expFactor =
                if RealBall.isZero k2 andalso RealBall.isZero t then RealBall.one
                else
                  let
                    val tArgZ =
                      if RealBall.isZero k2 then
                        RealBall.mul wp (RealBall.abs t, RealConst.halfPi wp)
                      else
                        RealBall.mul wp (t, RealElem.atan wp (RealBall.divide wp (t, RealBall.abs k2)))
                    val suma = List.foldl (fn (v, acc) => RealBall.add wp (acc, ComplexBall.re v))
                                 RealBall.zero (#gammaShifts (#spec hUse))
                    val fourE = RealBall.add wp (RealBall.mul wp (RealBall.fromInt d, RealBall.sub wp (k2, RealBall.one)), suma)
                    val bigE = RealBall.mul2Exp (fourE, IntInf.fromInt ~2)
                    val t1 = RealBall.mul wp (RealBall.fromInt d, RealBall.mul2Exp (tArgZ, IntInf.fromInt ~1))
                    val t2 =
                      if RealBall.isZero bigE then RealBall.zero
                      else
                        let
                          val normZ = RealBall.add wp (RealBall.sqr wp k2, RealBall.sqr wp t)
                        in
                          RealBall.mul wp (bigE, RealElem.ln wp normZ)
                        end
                  in
                    RealElem.exp wp (RealBall.sub wp (t1, t2))
                  end
              val zVal = RealBall.mul outPrec (ComplexBall.re lamRot, expFactor)
            in
              {value = zVal, rigor = MathError.Heuristic}
            end
        end
    end

  fun hardy (prec : int) (h : ldata, t : RealBall.t) : RealBall.t BallAnalysis.approx =
    let
      val () = checkPrec ("hardy", prec)
    in
      if not (RealBall.isFinite t) then
        MathError.raiseError (MathError.Domain, "hardy", "t must be finite")
      else
        let
          val k2Real = RealBall.fromRational prec (Rational.make (IntInf.fromInt (#weight (#spec h)), z2))
          val s = ComplexBall.rect (k2Real, t)
          val hUse = ensureBoxCovers (prec, h, s, 0)
        in
          hardyOnData (prec, hUse, t)
        end
    end

  fun orderZero (prec : int) (h : ldata, tolBitsOpt : int option)
      : {order : int, leadingCoeff : ComplexBall.t} BallAnalysis.approx =
    let
      val () = checkPrec ("orderZero", prec)
      val tolBits = case tolBitsOpt of SOME b => Int.max (4, b) | NONE => Int.max (8, Int.quot (prec, 2))
      val tol = Mag.from2Exp (IntInf.fromInt (Int.~ tolBits))
      val sSpec = #resolvedSpec h
      val k2 = ComplexBall.fromRational prec (Rational.make (IntInf.fromInt (#weight sSpec), z2))
      val eps = #eps h
      val isSelfDual = not (Option.isSome (#dualAn sSpec))
      val (c0, step) =
        if isSelfDual then
          if ComplexBall.contains (eps, ComplexBall.one) then (0, 2)
          else if ComplexBall.contains (eps, ComplexBall.neg ComplexBall.one) then (1, 2)
          else (0, 1)
        else (0, 1)
      val maxOrder = 16
      fun search c =
        if Int.> (c, maxOrder) then
          {order = c, leadingCoeff = ComplexBall.zero}
        else
          let
            val {value = lv, ...} = eval prec (h, k2, c)
          in
            if ComplexBall.isFinite lv andalso Mag.compare (complexMagUpper lv, tol) = GREATER andalso
               not (ComplexBall.containsZero lv) then
              {order = c, leadingCoeff = lv}
            else
              search (Int.+ (c, step))
          end
    in
      {value = search c0, rigor = MathError.Heuristic}
    end

  fun zeros (prec : int) (h : ldata, (tMin : RealBall.t, tMax : RealBall.t)) : RealBall.t list BallAnalysis.approx =
    let
      val () = checkPrec ("zeros", prec)
    in
      if not (RealBall.isFinite tMin) orelse not (RealBall.isFinite tMax) orelse
         RealBall.gt (tMin, tMax) = RealBall.SurelyTrue then
        MathError.raiseError (MathError.Domain, "zeros", "invalid [tMin, tMax] range")
      else
        let
          val maxT = RealBall.max 64 (RealBall.abs tMin, RealBall.abs tMax)
          val k2 = ComplexBall.fromRational prec (Rational.make (IntInf.fromInt (#weight (#spec h)), z2))
          val hUse = ensureBoxCovers (prec, h, ComplexBall.rect (ComplexBall.re k2, maxT), 1)
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 24))
          val sSpec = #resolvedSpec hUse
          val d = List.length (#gammaShifts sSpec)
          val pi2 = 6.283185307179586
          val halfPiD = Math.pow (1.5707963267948966, Real.fromInt d)
          val cN0 = realApprox64 (#conductor sSpec) / halfPiD
          val cN = if cN0 >= 1.0 then Real.fromInt d + 2.0 * Math.ln cN0 else Real.fromInt d
          val divz = 8.0
          fun evalZ p t = #value (hardyOnData (p, hUse, t))
          fun stepAt tR =
            let
              val tAbs = Real.abs tR
              val density = if tAbs < pi2 then cN else cN + Real.fromInt d * Math.ln (tAbs / pi2)
              val dt = (pi2 / divz) / (Real.fromInt d * Real.max (1.0, density))
            in
              RealBall.fromBigFloat (BigFloat.fromRealExact (Real.max (1e~4, dt)))
            end
          val maxScanSteps = 100000
          fun scanRange (tLo : RealBall.t, tHi : RealBall.t) : RealBall.t list =
            if BigFloat.compare (RealBall.mid tLo, RealBall.mid tHi) <> LESS then []
            else
              let
                fun loop (steps, tCur, fCur, acc) =
                  if Int.>= (steps, maxScanSteps) then
                    MathError.raiseError (MathError.Budget, "zeros", "zero-search step count exceeds budget")
                  else
                    let
                      val dT = stepAt (realApprox64 tCur)
                      val tNext0 = RealBall.add wp (tCur, dT)
                      val noProgress = BigFloat.compare (RealBall.mid tNext0, RealBall.mid tCur) <> GREATER
                      val atEnd = noProgress orelse
                                  BigFloat.compare (RealBall.mid tNext0, RealBall.mid tHi) <> LESS
                      val tNext = if atEnd then tHi else tNext0
                      val fNext = evalZ wp tNext
                      val acc' =
                        if (RealBall.isPositive fCur andalso RealBall.isNegative fNext) orelse
                           (RealBall.isNegative fCur andalso RealBall.isPositive fNext) then
                          let
                            val {value = r, ...} = BallAnalysis.solveReal prec (evalZ, tCur, tNext)
                          in
                            r :: acc
                          end
                        else if RealBall.containsZero fNext andalso
                                Mag.compare (realMagUpper fNext,
                                             Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (prec, 2))))) <> GREATER then
                          RealBall.add prec (tNext, RealBall.zero) :: acc
                        else acc
                    in
                      if atEnd then List.rev acc'
                      else loop (Int.+ (steps, 1), tNext, fNext, acc')
                    end
              in
                loop (0, tLo, evalZ wp tLo, [])
              end
          val crossesZero = RealBall.le (tMin, RealBall.zero) = RealBall.SurelyTrue andalso
                            RealBall.ge (tMax, RealBall.zero) = RealBall.SurelyTrue
          val (zeroList, epsSkip) =
            if crossesZero andalso List.null (#poles sSpec) then
              let
                val {value = {order, ...}, ...} = orderZero prec (hUse, NONE)
                val skip = RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt (Int.~ (Int.max (8, Int.quot (prec, 4))))))
              in
                (List.tabulate (order, fn _ => RealBall.zero), skip)
              end
            else ([], RealBall.zero)
          val negZeros =
            if RealBall.lt (tMin, RealBall.neg epsSkip) = RealBall.SurelyTrue then
              let
                val hi = if crossesZero then RealBall.neg epsSkip else tMax
              in
                scanRange (tMin, hi)
              end
            else []
          val posZeros =
            if RealBall.gt (tMax, epsSkip) = RealBall.SurelyTrue then
              let
                val lo = if crossesZero then epsSkip else tMin
              in
                scanRange (lo, tMax)
              end
            else []
        in
          {value = negZeros @ zeroList @ posZeros, rigor = MathError.Heuristic}
        end
    end

  (* ---- Functional equation check (checkFeq) and rootRes ---- *)

  fun checkFeq (prec : int) (h : ldata, tOpt : RealBall.t option) : int =
    let
      val () = checkPrec ("checkFeq", prec)
      val sSpec = #resolvedSpec h
      val k = #weight sSpec
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val (t0, t0i) =
        case tOpt of
          NONE =>
            let
              val t = ComplexBall.fromRationalPair wp
                        (Rational.make (IntInf.fromInt 355, IntInf.fromInt 339),
                         Rational.make (z1, IntInf.fromInt 7))
            in
              (t, ComplexBall.inv wp t)
            end
        | SOME tv =>
            if not (RealBall.isFinite tv) orelse not (RealBall.isPositive tv) then
              MathError.raiseError (MathError.Domain, "checkFeq", "test point t must be finite and positive")
            else
              let
                val tc = ComplexBall.fromRealBall tv
              in
                if RealBall.lt (tv, RealBall.one) = RealBall.SurelyTrue then
                  (ComplexBall.inv wp tc, tc)
                else
                  (tc, ComplexBall.inv wp tc)
              end
      val t0Abs = ComplexBall.abs 64 t0i
      val th = thetaInit wp (sSpec, RealBall.mul2Exp (t0Abs, IntInf.fromInt ~1), 0)
      val s0i = #value (theta wp (th, t0i, 0))
      val s0 =
        case #dualAn sSpec of
          NONE => ComplexBall.conj (#value (theta wp (th, ComplexBall.conj t0, 0)))
        | SOME fDual =>
            let
              val dualSpec = {
                an = fDual, dualAn = NONE, gammaShifts = #gammaShifts sSpec,
                weight = #weight sSpec, conductor = #conductor sSpec,
                rootNumber = NONE, poles = []
              }
              val thD = thetaInit wp (dualSpec, RealBall.mul2Exp (t0Abs, IntInf.fromInt ~1), 0)
            in
              #value (theta wp (thD, t0, 0))
            end
      val s0iSub = ComplexBall.sub wp (s0i, evalThetaPolarContrib (wp, #resolvedPoles h, t0))
      val denom = ComplexBall.mul wp (s0, ComplexBall.powInt wp (t0, IntInf.fromInt k))
    in
      if not (ComplexBall.isFinite denom) orelse ComplexBall.containsZero denom then prec
      else
        let
          val w = ComplexBall.divide wp (s0iSub, denom)
          val eps = #eps h
          val diff0 = ComplexBall.sub wp (w, eps)
          val diff = if Option.isSome (#dualAn sSpec) then ComplexBall.divide wp (diff0, eps) else diff0
          val dMag = complexMagUpper diff
        in
          if not (ComplexBall.isFinite diff) orelse Mag.isInf dMag then prec
          else if Mag.isZero dMag then Int.~ prec
          else
            case Mag.toManExp dMag of
              NONE => prec
            | SOME {exp, ...} =>
                let
                  val loClamp = IntInf.fromInt (Int.~ (Int.max (prec, 1000000)))
                  val hiClamp = IntInf.fromInt 1000000
                in
                  if IntInf.< (exp, loClamp) then IntInf.toInt loClamp
                  else if IntInf.> (exp, hiClamp) then IntInf.toInt hiClamp
                  else IntInf.toInt exp
                end
        end
    end

  fun rootRes (prec : int) (h : ldata) : {rootNumber : ComplexBall.t, poles : polar_part list} BallAnalysis.approx =
    let
      val () = checkPrec ("rootRes", prec)
      val s = #spec h
      val needSolve = not (Option.isSome (#rootNumber s)) orelse
                      List.exists (fn p => List.null (#principalPart p)) (#poles s)
    in
      if not needSolve then
        {value = {rootNumber = #eps h, poles = #resolvedPoles h}, rigor = MathError.Heuristic}
      else
        let
          val (nTh, wpTh) = thetaCostInternal (Int.+ (prec, 16), s, 0.7071067811865475, 0.0, 0)
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (wpTh, 48))
          val anVec = #an s wp nTh
          val isqrtN = RealBall.rsqrt wp (#conductor s)
          val mellinData = SpecialBall.gammaMellinInvInit wp {gammaShifts = #gammaShifts s, derivOrder = 0}
          val (eps, poles) = solveRootAndRes (wp, s, isqrtN, anVec, mellinData, nTh)
        in
          {value = {rootNumber = ComplexBall.add prec (eps, ComplexBall.zero), poles = poles},
           rigor = MathError.Heuristic}
        end
    end

  (* ---- Algebraic combinators (mul, divL, dual, shift) ---- *)

  fun dirConvolve (wp : int, aFn : int -> int -> ComplexBall.t vector,
                   bFn : int -> int -> ComplexBall.t vector) : int -> int -> ComplexBall.t vector =
    fn p => fn n =>
      let
        val wpUse = Int.max (wp, p)
        val a = aFn wpUse n
        val b = bFn wpUse n
        val c = Array.array (n, ComplexBall.zero)
        fun loopI i =
          if Int.> (i, n) then ()
          else
            let
              val ai = Vector.sub (a, Int.- (i, 1))
              val jMax = Int.quot (n, i)
              fun loopJ j =
                if Int.> (j, jMax) then ()
                else
                  let
                    val ij = Int.- (Int.* (i, j), 1)
                    val bj = Vector.sub (b, Int.- (j, 1))
                  in
                    Array.update (c, ij, ComplexBall.add p (Array.sub (c, ij), ComplexBall.mul wpUse (ai, bj)));
                    loopJ (Int.+ (j, 1))
                  end
            in
              if not (ComplexBall.isZero ai) then loopJ 1 else ();
              loopI (Int.+ (i, 1))
            end
        val () = loopI 1
      in
        Array.vector c
      end

  fun dirDivide (wp : int, aFn : int -> int -> ComplexBall.t vector,
                 bFn : int -> int -> ComplexBall.t vector) : int -> int -> ComplexBall.t vector =
    fn p => fn n =>
      if Int.<= (n, 0) then Vector.fromList []
      else
        let
          val wpUse = Int.max (wp, p)
          val a = aFn wpUse n
          val b = bFn wpUse n
          val b1 = Vector.sub (b, 0)
        in
          if ComplexBall.containsZero b1 then
            MathError.raiseError (MathError.DivByZero, "LSeries.divL", "divisor L-series has b_1 = 0")
          else
            let
              val acc = Array.tabulate (n, fn i => Vector.sub (a, i))
              val c = Array.array (n, ComplexBall.zero)
              fun loopM m =
                if Int.> (m, n) then ()
                else
                  let
                    val cm = ComplexBall.divide wpUse (Array.sub (acc, Int.- (m, 1)), b1)
                    val () = Array.update (c, Int.- (m, 1), ComplexBall.add p (cm, ComplexBall.zero))
                    val kMax = Int.quot (n, m)
                    fun elim k =
                      if Int.> (k, kMax) then ()
                      else
                        let
                          val bk = Vector.sub (b, Int.- (k, 1))
                        in
                          if not (ComplexBall.isZero bk) then
                            let
                              val idx = Int.- (Int.* (m, k), 1)
                            in
                              Array.update (acc, idx,
                                ComplexBall.sub wpUse (Array.sub (acc, idx), ComplexBall.mul wpUse (cm, bk)))
                            end
                          else ();
                          elim (Int.+ (k, 1))
                        end
                  in
                    if not (ComplexBall.isZero cm) then elim 2 else ();
                    loopM (Int.+ (m, 1))
                  end
              val () = loopM 1
            in
              Array.vector c
            end
        end

  fun normLaurentJet (tolExp : int, j : laurent_jet) : laurent_jet =
    let
      val coeffs = #coeffs j
      val len = Vector.length coeffs
      val tol = Mag.from2Exp (IntInf.fromInt tolExp)
      fun countZero i =
        if Int.>= (i, len) then i
        else
          let
            val c = Vector.sub (coeffs, i)
          in
            if ComplexBall.containsZero c andalso Mag.compare (complexMagUpper c, tol) <> GREATER then
              countZero (Int.+ (i, 1))
            else i
          end
      val k = countZero 0
    in
      if k = 0 then j
      else
        {valExp = Int.+ (#valExp j, k),
         coeffs = Vector.tabulate (Int.- (len, k), fn i => Vector.sub (coeffs, Int.+ (i, k)))}
    end

  fun conjAn (f : int -> int -> ComplexBall.t vector) : int -> int -> ComplexBall.t vector =
    fn p => fn n => Vector.map ComplexBall.conj (f p n)

  fun polesBoundingBox (poles : polar_part list) : domain_box =
    case poles of
      [] => {center = RealBall.zero, halfWidth = RealBall.one, tMax = RealBall.one, derivOrder = 4}
    | p0 :: ps =>
        let
          val r0 = ComplexBall.re (#pole p0)
          val i0 = RealBall.abs (ComplexBall.im (#pole p0))
          val (minR, maxR, maxI) =
            List.foldl (fn (p, (lo, hi, ti)) =>
              let
                val r = ComplexBall.re (#pole p)
                val im = RealBall.abs (ComplexBall.im (#pole p))
              in
                (RealBall.min 64 (lo, r), RealBall.max 64 (hi, r), RealBall.max 64 (ti, im))
              end) (r0, r0, i0) ps
          val midR = RealBall.mul2Exp (RealBall.add 64 (minR, maxR), IntInf.fromInt ~1)
          val spanHalf = RealBall.mul2Exp (RealBall.sub 64 (maxR, minR), IntInf.fromInt ~1)
          val halfW = RealBall.add 64 (RealBall.max 64 (RealBall.zero, spanHalf), RealBall.one)
          val tMax = RealBall.add 64 (maxI, RealBall.one)
        in
          {center = RealBall.fromBigFloat (RealBall.mid midR),
           halfWidth = RealBall.fromBigFloat (RealBall.upper 64 halfW),
           tMax = RealBall.fromBigFloat (RealBall.upper 64 tMax),
           derivOrder = 4}
        end

  fun mul (s1 : spec, s2 : spec) : spec =
    let
      val () = validateSpec ("LSeries.mul", s1)
      val () = validateSpec ("LSeries.mul", s2)
    in
      if #weight s1 <> #weight s2 then
        MathError.raiseError (MathError.Domain, "LSeries.mul", "weights of L-series must match")
      else
        let
          val wp = 256
          val anComb = dirConvolve (wp, #an s1, #an s2)
          val dualComb =
            case (#dualAn s1, #dualAn s2) of
              (NONE, NONE) => NONE
            | (d1, d2) =>
                let
                  val f1 = case d1 of SOME f => f | NONE => conjAn (#an s1)
                  val f2 = case d2 of SOME f => f | NONE => conjAn (#an s2)
                in
                  SOME (dirConvolve (wp, f1, f2))
                end
          val epsComb =
            case (#rootNumber s1, #rootNumber s2) of
              (SOME e1, SOME e2) => SOME (ComplexBall.mul wp (e1, e2))
            | _ => NONE
          val polesComb =
            if List.null (#poles s1) andalso List.null (#poles s2) then []
            else
              (* Approximate product poles via L1, L2 evaluation at each pole *)
              let
                val allPoles = #poles s1 @ #poles s2
                val dBox = polesBoundingBox allPoles
                val h1 = init 128 (s1, dBox)
                val h2 = init 128 (s2, dBox)
                fun mergePoles (ps, acc) =
                  case ps of
                    [] => List.rev acc
                  | (p : polar_part) :: rest =>
                      if List.exists (fn q => ComplexBall.overlaps (#pole q, #pole p)) acc then
                        mergePoles (rest, acc)
                      else
                        let
                          val z = #pole p
                          val jLen = Int.max (10, Int.+ (Int.* (2, List.length (#principalPart p)), 6))
                          val j1 = normLaurentJet (~64, lambdaJet (128, h1, z, jLen))
                          val j2 = normLaurentJet (~64, lambdaJet (128, h2, z, jLen))
                          val vTot = Int.+ (#valExp j1, #valExp j2)
                        in
                          if Int.>= (vTot, 0) orelse Vector.length (#coeffs j1) = 0 orelse Vector.length (#coeffs j2) = 0 then
                            mergePoles (rest, acc)
                          else
                            let
                              val s1Ser = BallSeries.complexFromList (Vector.foldr op:: [] (#coeffs j1))
                              val s2Ser = BallSeries.complexFromList (Vector.foldr op:: [] (#coeffs j2))
                              val prodSer = BallSeries.complexMul 128 (Int.+ (Int.~ vTot, 1), s1Ser, s2Ser)
                              val pOrder = Int.~ vTot
                              val pp = List.tabulate (pOrder, fn j =>
                                         BallSeries.complexCoeff (prodSer, Int.- (Int.- (pOrder, 1), j)))
                            in
                              mergePoles (rest, {pole = z, principalPart = pp} :: acc)
                            end
                        end
              in
                mergePoles (allPoles, [])
              end
        in
          {an = anComb,
           dualAn = dualComb,
           gammaShifts = #gammaShifts s1 @ #gammaShifts s2,
           weight = #weight s1,
           conductor = RealBall.mul wp (#conductor s1, #conductor s2),
           rootNumber = epsComb,
           poles = polesComb}
        end
    end

  fun removeGammaShifts (v1 : ComplexBall.t list, v2 : ComplexBall.t list) : ComplexBall.t list =
    let
      fun removeOne (x, []) =
            MathError.raiseError (MathError.Domain, "LSeries.divL", "gammaShifts of divisor do not divide dividend")
        | removeOne (x, y :: ys) =
            if ComplexBall.overlaps (x, y) then ys
            else y :: removeOne (x, ys)
    in
      List.foldl (fn (x, acc) => removeOne (x, acc)) v1 v2
    end

  fun divL (s1 : spec, s2 : spec) : spec =
    let
      val () = validateSpec ("LSeries.divL", s1)
      val () = validateSpec ("LSeries.divL", s2)
    in
      if #weight s1 <> #weight s2 then
        MathError.raiseError (MathError.Domain, "LSeries.divL", "weights of L-series must match")
      else
        let
          val wp = 256
          val newGamma = removeGammaShifts (#gammaShifts s1, #gammaShifts s2)
          val () =
            if List.null newGamma then
              MathError.raiseError (MathError.Domain, "LSeries.divL", "quotient L-series has empty gammaShifts")
            else ()
          val anDiv = dirDivide (wp, #an s1, #an s2)
          val dualDiv =
            case (#dualAn s1, #dualAn s2) of
              (NONE, NONE) => NONE
            | (d1, d2) =>
                let
                  val f1 = case d1 of SOME f => f | NONE => conjAn (#an s1)
                  val f2 = case d2 of SOME f => f | NONE => conjAn (#an s2)
                in
                  SOME (dirDivide (wp, f1, f2))
                end
          val epsDiv =
            case (#rootNumber s1, #rootNumber s2) of
              (SOME e1, SOME e2) =>
                if ComplexBall.containsZero e2 then NONE
                else SOME (ComplexBall.divide wp (e1, e2))
            | _ => NONE
          val polesDiv =
            if List.null (#poles s1) then []
            else
              let
                val dBox = polesBoundingBox (#poles s1)
                val h1 = init 128 (s1, dBox)
                val h2 = init 128 (s2, dBox)
                fun filterPoles ([], acc) = List.rev acc
                  | filterPoles ((p : polar_part) :: rest, acc) =
                      let
                        val z = #pole p
                        val jLen = Int.max (10, Int.+ (List.length (#principalPart p), 6))
                        val j1 = normLaurentJet (~64, lambdaJet (128, h1, z, jLen))
                        val j2 = normLaurentJet (~64, lambdaJet (128, h2, z, jLen))
                        val vDiff = Int.- (#valExp j1, #valExp j2)
                      in
                        if Vector.length (#coeffs j2) = 0 then
                          MathError.raiseError (MathError.Precision, "LSeries.divL",
                            "divisor L-series vanishes to high order at dividend pole")
                        else if Int.>= (vDiff, 0) orelse Vector.length (#coeffs j1) = 0 then
                          filterPoles (rest, acc)
                        else
                          let
                            val pOrder = Int.~ vDiff
                            val (j1Use, j2Use) =
                              if Int.< (Vector.length (#coeffs j1), pOrder) orelse
                                 Int.< (Vector.length (#coeffs j2), pOrder) then
                                let
                                  val jLen2 = Int.+ (jLen, Int.+ (pOrder, 4))
                                in
                                  (normLaurentJet (~64, lambdaJet (128, h1, z, jLen2)),
                                   normLaurentJet (~64, lambdaJet (128, h2, z, jLen2)))
                                end
                              else (j1, j2)
                            val s1Ser = BallSeries.complexFromList (Vector.foldr op:: [] (#coeffs j1Use))
                            val s2Ser = BallSeries.complexFromList (Vector.foldr op:: [] (#coeffs j2Use))
                            val quotSer = BallSeries.complexDivide 128 (Int.+ (pOrder, 1), s1Ser, s2Ser)
                            val pp = List.tabulate (pOrder, fn j =>
                                       BallSeries.complexCoeff (quotSer, Int.- (Int.- (pOrder, 1), j)))
                          in
                            filterPoles (rest, {pole = z, principalPart = pp} :: acc)
                          end
                      end
              in
                filterPoles (#poles s1, [])
              end
        in
          {an = anDiv,
           dualAn = dualDiv,
           gammaShifts = newGamma,
           weight = #weight s1,
           conductor = RealBall.divide wp (#conductor s1, #conductor s2),
           rootNumber = epsDiv,
           poles = polesDiv}
        end
    end

  fun dual (s : spec) : spec =
    let
      val () = validateSpec ("LSeries.dual", s)
      val wp = 256
      val (anDual, dualDual, gammaDual) =
        case #dualAn s of
          NONE => (conjAn (#an s), NONE, List.map ComplexBall.conj (#gammaShifts s))
        | SOME fDual => (fDual, SOME (#an s), #gammaShifts s)
      val epsOpt =
        case #rootNumber s of
          SOME e =>
            if ComplexBall.containsZero e then NONE
            else SOME (ComplexBall.inv wp e)
        | NONE =>
            if List.null (#poles s) then NONE
            else
              let
                val h = init 128 (s, {center = RealBall.zero, halfWidth = RealBall.one,
                                      tMax = RealBall.one, derivOrder = 0})
              in
                if ComplexBall.containsZero (#eps h) then NONE
                else SOME (ComplexBall.inv wp (#eps h))
              end
      val kBall = ComplexBall.fromInt (#weight s)
      val polesDual =
        case epsOpt of
          NONE => []
        | SOME epsInv =>
            List.map (fn {pole, principalPart} =>
              let
                val newPole = ComplexBall.sub wp (kBall, pole)
                val (_, newCs) =
                  List.foldl (fn (cj, (sgn, acc)) =>
                    let
                      val scaled = ComplexBall.mul wp (epsInv, cj)
                      val signed = if sgn < 0 then ComplexBall.neg scaled else scaled
                    in
                      (Int.~ sgn, signed :: acc)
                    end) (~1, []) principalPart
              in
                {pole = newPole, principalPart = List.rev newCs}
              end) (#poles s)
    in
      {an = anDual,
       dualAn = dualDual,
       gammaShifts = gammaDual,
       weight = #weight s,
       conductor = #conductor s,
       rootNumber = epsOpt,
       poles = polesDual}
    end

  fun shift (s : spec, d : Rational.t) : spec =
    let
      val () = validateSpec ("LSeries.shift", s)
      val twoD = Rational.+ (d, d)
    in
      if not (Rational.isInt twoD) then
        MathError.raiseError (MathError.Domain, "LSeries.shift", "shift 2*d must be an integer to preserve integer weight")
      else if IntInf.> (IntInf.abs (Rational.num twoD), IntInf.fromInt 1000000) then
        MathError.raiseError (MathError.Domain, "LSeries.shift", "shift magnitude exceeds supported range")
      else
        let
          val wp = 256
          val dBall = RealBall.fromRational wp d
          val dC = ComplexBall.fromRealBall dBall
          fun shiftAn f =
            fn p => fn n =>
              let
                val wpUse = Int.max (wp, p)
                val dP = RealBall.fromRational wpUse d
                val v = f wpUse n
              in
                Vector.tabulate (Vector.length v, fn i =>
                  let
                    val ai = Vector.sub (v, i)
                  in
                    if ComplexBall.isZero ai orelse Rational.isZero d then ai
                    else
                      let
                        val nPow = RealElem.pow wpUse (RealBall.fromInt (Int.+ (i, 1)), dP)
                      in
                        ComplexBall.scale p (nPow, ai)
                      end
                  end)
              end
          val newWeight = Int.+ (#weight s, IntInf.toInt (Rational.num twoD))
          val newGamma = List.map (fn v => ComplexBall.sub wp (v, dC)) (#gammaShifts s)
          val nHalfD = RealElem.pow wp (#conductor s, RealBall.mul2Exp (dBall, IntInf.fromInt ~1))
          val newPoles = List.map (fn {pole, principalPart} =>
            {pole = ComplexBall.add wp (pole, dC),
             principalPart = List.map (fn c => ComplexBall.scale wp (nHalfD, c)) principalPart}) (#poles s)
        in
          {an = shiftAn (#an s),
           dualAn = Option.map shiftAn (#dualAn s),
           gammaShifts = newGamma,
           weight = newWeight,
           conductor = #conductor s,
           rootNumber = #rootNumber s,
           poles = newPoles}
        end
    end
end
