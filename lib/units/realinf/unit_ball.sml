(* Certified arbitrary-precision midpoint-radius ball (`RealBall.t`) and
   demand-driven exact real (`RealInf.t`) physical quantities over
   `lib/units`, `lib/rational`, and `lib/math/realinf`.

   Implements: UNIT_BALL *)
structure UnitBall :> UNIT_BALL =
struct
  type t = {
    ball : RealBall.t,
    unit : Unit.t
  }

  type point = {
    ball : RealBall.t,
    unit : Unit.t
  }

  type real_inf_qty = {
    value : RealInf.t,
    unit : Unit.t
  }

  (* ---- Internal Helpers ---- *)

  val radUnit = Unit.baseUnit {name = "radian", symbol = "rad", dim = Dimension.angle}

  val maxFormatDigits : int = 400000

  fun bitLenInf (x : IntInf.int) : int =
    let
      val ax = IntInf.abs x
    in
      if ax = 0 then 0 else IntInf.log2 ax + 1
    end

  fun checkPrec (opName : string, prec : int) : unit =
    if prec < 1 then
      UnitError.fail (UnitError.InvalidArgument,
        opName ^ ": precision must be >= 1, got " ^ Int.toString prec)
    else if prec > BigFloat.maxPrecBits then
      UnitError.fail (UnitError.LimitExceeded,
        opName ^ ": precision " ^ Int.toString prec ^ " exceeds BigFloat.maxPrecBits")
    else ()

  fun workPrecExtra (prec : int, extra : int) : int =
    let
      val e = Int.max (0, Int.min (256, extra))
      val room = BigFloat.maxPrecBits - prec
    in
      if room <= e then BigFloat.maxPrecBits else prec + e
    end

  fun workPrec (prec : int) : int = workPrecExtra (prec, 32)

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun ensureLinear (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " does not accept affine unit " ^ Unit.symbol u
          ^ "; use UnitBall.point or Unit.deltaOf")
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " does not accept affine unit " ^ Unit.symbol u
            ^ "; use UnitBall.point or Unit.deltaOf")
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)

  fun ensureValidPointUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ => ()
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then ()
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)

  fun raiseDimOrKind (d1 : Dimension.t, d2 : Dimension.t) : 'a =
    if Dimension.sameExponents (d1, d2) then
      UnitError.fail (UnitError.KindMismatch,
        "Incompatible quantity kinds: " ^ Dimension.toString d1 ^ " vs " ^ Dimension.toString d2)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        "Incompatible dimensions: " ^ Dimension.toString d1 ^ " vs " ^ Dimension.toString d2)

  fun ensureCompatible (u1 : Unit.t, u2 : Unit.t) : unit =
    if Unit.isCompatible (u1, u2) then ()
    else raiseDimOrKind (Unit.dimension u1, Unit.dimension u2)

  fun ensureAngleOrPlain (opName : string, d : Dimension.t) : unit =
    if Dimension.isAngle d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires angle or plain dimensionless operand, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires angle operand, got " ^ Dimension.toString d)

  fun ensurePlainDimensionless (opName : string, d : Dimension.t) : unit =
    if Dimension.isPlainDimensionless d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires plain dimensionless operand, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires dimensionless operand, got " ^ Dimension.toString d)

  fun roundBallToPrec (prec : int, b : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite b) then b
    else if BigFloat.bitLength (RealBall.mid b) <= prec then b
    else RealBall.add prec (b, RealBall.zero)

  fun checkNonNegFiniteReal (opName : string, label : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      UnitError.fail (UnitError.InvalidArgument,
        opName ^ ": " ^ label ^ " must be finite and non-negative")
    else ()

  fun checkPosFiniteReal (opName : string, label : string, x : real) : unit =
    if not (Real.isFinite x) orelse x <= 0.0 then
      UnitError.fail (UnitError.InvalidArgument,
        opName ^ ": " ^ label ^ " must be finite and strictly positive")
    else ()

  fun evalExactFactor (prec : int, rat : Rational.t, piExp : Rational.t) : RealBall.t =
    if Rational.sign rat <= 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitBall.evalFactor: ExactFactor rational multiplier must be strictly positive")
    else if Rational.isZero piExp then
      RealBall.fromRational prec rat
    else if rat = Rational.one andalso piExp = Rational.one then
      RealConst.pi prec
    else
      let
        val extra = 32 + Int.min (64, bitLenInf (Rational.num piExp))
        val wp = workPrecExtra (prec, extra)
        val rBall = RealBall.fromRational wp rat
        val piBall = RealConst.pi wp
        val piPow =
          if Rational.isInt piExp then
            RealBall.powInt wp (piBall, Rational.num piExp)
          else
            RealElem.pow wp (piBall, RealBall.fromRational wp piExp)
      in
        RealBall.mul prec (rBall, piPow)
      end

  fun evalFactor {prec : int} (f : Unit.factor) : RealBall.t =
    let
      val () = checkPrec ("UnitBall.evalFactor", prec)
    in
      case f of
        Unit.ExactFactor {rat, piExp} =>
          evalExactFactor (prec, rat, piExp)
      | Unit.MeasuredFactor {value, stdUnc} =>
          let
            val () = checkPosFiniteReal ("UnitBall.evalFactor", "value", value)
            val () = checkNonNegFiniteReal ("UnitBall.evalFactor", "stdUnc", stdUnc)
            val m = BigFloat.fromRealExact value
            val r = if Real.== (stdUnc, 0.0) then Mag.zero else Mag.fromReal stdUnc
          in
            roundBallToPrec (prec, RealBall.fromMidRad (m, r))
          end
    end

  (* Multiply a ball by an exact rational without materializing huge 2^exp rationals. *)
  fun scaleBallByExactRat (prec : int, b : RealBall.t, r : Rational.t) : RealBall.t =
    if r = Rational.one then roundBallToPrec (prec, b)
    else if RealBall.isExact b andalso BigFloat.isFinite (RealBall.mid b)
            andalso BigFloat.bitLength (RealBall.mid b) <= 4096 then
      case BigFloat.toManExp (RealBall.mid b) of
        NONE => RealBall.zero
      | SOME {man, exp} =>
          let
            val scaledQ = Rational.* (Rational.fromIntInf man, r)
          in
            RealBall.mul2Exp (RealBall.fromRational prec scaledQ, exp)
          end
    else
      let
        val wp = workPrec prec
        val scaleBall = RealBall.fromRational wp r
      in
        RealBall.mul prec (b, scaleBall)
      end

  (* Certified factor ratio fs / fd preserving exact symbolic cancellation when
     both are ExactFactor and performing rigorous RealBall division otherwise. *)
  fun evalFactorRatio (prec : int, fs : Unit.factor, fd : Unit.factor) : RealBall.t =
    case (fs, fd) of
      (Unit.ExactFactor {rat = r1, piExp = p1}, Unit.ExactFactor {rat = r2, piExp = p2}) =>
        evalExactFactor (prec, Rational./ (r1, r2), Rational.- (p1, p2))
    | _ =>
        let
          val wp = workPrec prec
          val fsB = evalFactor {prec = wp} fs
          val fdB = evalFactor {prec = wp} fd
        in
          RealBall.divide prec (fsB, fdB)
        end

  (* Coherent factor-1 linear unit for any dimension (used when a compound op
     must fold an empirical or non-square factor rigorously into the ball). *)
  fun coherentBaseAtom (b : Dimension.base_dim) : Unit.t =
    case b of
      Dimension.Length => SiUnits.meter
    | Dimension.Mass => SiUnits.kilogram
    | Dimension.Time => SiUnits.second
    | Dimension.Current => SiUnits.ampere
    | Dimension.Temperature => SiUnits.kelvin
    | Dimension.Amount => SiUnits.mole
    | Dimension.LuminousIntensity => SiUnits.candela
    | Dimension.Information => SiUnits.bit
    | Dimension.Custom s =>
        Unit.baseUnit {name = s, symbol = s, dim = Dimension.base (Dimension.Custom s)}

  fun coherentUnitFor (d : Dimension.t) : Unit.t =
    let
      val baseU =
        List.foldl (fn ((b, e), acc) =>
          let val termU = Unit.powRat (coherentBaseAtom b, e)
          in Unit.mul (acc, termU) end)
          Unit.dimensionless (Dimension.exponents d)
    in
      Unit.withKind (Dimension.kind d, baseU)
    end

  (* Exact power-of-two recovery of affine_neg slope & offset without cancellation. *)
  fun recoverAffineNegParams (opName : string, toLinear : real -> real, fromLinear : real -> real)
      : {slopeBall : RealBall.t, slopeReal : real, offsetBall : RealBall.t} =
    let
      val o0 = toLinear 0.0
      val () =
        if not (Real.isFinite o0) then
          UnitError.fail (UnitError.Overflow, opName ^ ": non-finite affine offset")
        else ()
      val x0 = fromLinear 0.0
      val sEst =
        if Real.isFinite x0 andalso not (Real.== (x0, 0.0)) andalso not (Real.== (o0, 0.0)) then
          (~o0) / x0
        else
          toLinear 1.0 - o0
      val () = checkPosFiniteReal (opName, "affine slope", sEst)
      val (sExact, isBitExact) =
        if Real.== (o0, 0.0) then (sEst, true)
        else
          let
            val {exp = eO, ...} = Real.toManExp (Real.abs o0)
            val {exp = eS, ...} = Real.toManExp (Real.abs sEst)
            val k = (eO - eS) + 60
          in
            if eS + k < 1020 andalso eS + k > ~1000 then
              let
                val x = Real.fromManExp {man = 1.0, exp = k}
                val y = toLinear x
              in
                if Real.isFinite y andalso y > 0.0 then
                  (Real.fromManExp {man = y, exp = ~k}, true)
                else (sEst, false)
              end
            else (sEst, false)
          end
      val () = checkPosFiniteReal (opName, "affine slope", sExact)
      val sBall0 = RealBall.fromRealExact sExact
      val sBall =
        if isBitExact then sBall0
        else
          let
            val err = Mag.mul (Mag.fromInt 4,
                        Mag.mul2Exp (BigFloat.magUpper (RealBall.mid sBall0), IntInf.fromInt ~52))
          in
            RealBall.addError (sBall0, err)
          end
    in
      {slopeBall = sBall, slopeReal = sExact, offsetBall = RealBall.fromRealExact o0}
    end

  fun deltaOfSafe (opName : string, u : Unit.t) : Unit.t =
    case Unit.scale u of
      Unit.ScaleSpecial {id, toLinear, fromLinear, ...} =>
        if String.isPrefix "affine_neg:" id then
          let
            val {slopeReal, ...} = recoverAffineNegParams (opName, toLinear, fromLinear)
            val fac =
              if Real.== (slopeReal, 1.0) then Unit.factorOne
              else
                case Rational.fromRealExact slopeReal of
                  SOME q => Unit.factorFromRational q
                | NONE => Unit.factorMeasured (slopeReal, 0.0)
          in
            Unit.derived {
              name = "delta_" ^ Unit.name u,
              symbol = "delta_" ^ Unit.symbol u,
              factor = fac,
              dim = Unit.dimension u
            }
          end
        else Unit.deltaOf u
    | _ => Unit.deltaOf u

  (* ---- Construction & CODATA Enclosures ---- *)

  fun make (b : RealBall.t, u : Unit.t) : t =
    let
      val () = ensureLinear ("UnitBall.make", u)
    in
      {ball = b, unit = u}
    end

  fun fromMidRad {mid : BigFloat.t, rad : Mag.t, unit : Unit.t} : t =
    make (RealBall.fromMidRad (mid, rad), unit)

  fun fromQuantity (q : Quantity.t) : t =
    make (RealBall.fromRealExact (Quantity.value q), Quantity.unit q)

  fun fromExact {prec : int} (q : ExactQuantity.t) : t =
    let
      val () = checkPrec ("UnitBall.fromExact", prec)
    in
      make (RealBall.fromRational prec (ExactQuantity.value q), ExactQuantity.unit q)
    end

  fun fromUncertain {prec : int, k : real} (q : UncertainQuantity.t) : t =
    let
      val () = checkPrec ("UnitBall.fromUncertain", prec)
      val () = checkNonNegFiniteReal ("UnitBall.fromUncertain", "k", k)
      val v = UncertainQuantity.value q
      val u = UncertainQuantity.stdUnc q
      val b =
        if Real.isNan v orelse Real.isNan u orelse u < 0.0 then
          RealBall.indeterminate
        else
          let
            val m = BigFloat.fromRealExact v
            val r =
              if not (Real.isFinite u) then Mag.posInf
              else if Real.== (u, 0.0) orelse Real.== (k, 0.0) then Mag.zero
              else Mag.mul (Mag.fromReal k, Mag.fromReal u)
          in
            roundBallToPrec (prec, RealBall.fromMidRad (m, r))
          end
    in
      make (b, UncertainQuantity.unit q)
    end

  fun fromCodata {prec : int, k : real} (entry : PhysConst.const_entry) : t =
    let
      val () = checkPrec ("UnitBall.fromCodata", prec)
      val () = checkNonNegFiniteReal ("UnitBall.fromCodata", "k", k)
      val b =
        if #isExact entry then
          case #exactFactor entry of
            SOME f => evalFactor {prec = prec} f
          | NONE => roundBallToPrec (prec, RealBall.fromRealExact (#value entry))
        else
          let
            val u = #stdUnc entry
            val () = checkNonNegFiniteReal ("UnitBall.fromCodata", "stdUnc", u)
            val m = BigFloat.fromRealExact (#value entry)
            val r =
              if Real.== (u, 0.0) orelse Real.== (k, 0.0) then Mag.zero
              else Mag.mul (Mag.fromReal k, Mag.fromReal u)
          in
            roundBallToPrec (prec, RealBall.fromMidRad (m, r))
          end
    in
      make (b, #unit entry)
    end

  fun ball (q : t) : RealBall.t = #ball q
  fun mid (q : t) : BigFloat.t = RealBall.mid (#ball q)
  fun rad (q : t) : Mag.t = RealBall.rad (#ball q)
  fun unit (q : t) : Unit.t = #unit q
  fun dimension (q : t) : Dimension.t = Unit.dimension (#unit q)

  (* ---- Precision-Controlled Certified Conversions & Arithmetic ---- *)

  fun to {prec : int} (q : t, dst : Unit.t) : t =
    let
      val () = checkPrec ("UnitBall.to", prec)
      val () = ensureLinear ("UnitBall.to", dst)
      val () = ensureCompatible (#unit q, dst)
    in
      if Unit.sameUnit (#unit q, dst) then q
      else
        let
          val fs = Unit.factor (#unit q)
          val fd = Unit.factor dst
        in
          case (fs, fd) of
            (Unit.ExactFactor {rat = r1, piExp = p1}, Unit.ExactFactor {rat = r2, piExp = p2}) =>
              let
                val piDiff = Rational.- (p1, p2)
                val rRatio = Rational./ (r1, r2)
              in
                if Rational.isZero piDiff then
                  if rRatio = Rational.one then {ball = #ball q, unit = dst}
                  else {ball = scaleBallByExactRat (prec, #ball q, rRatio), unit = dst}
                else
                  let
                    val wp = workPrec prec
                    val scaleBall = evalExactFactor (wp, rRatio, piDiff)
                  in
                    {ball = RealBall.mul prec (#ball q, scaleBall), unit = dst}
                  end
              end
          | _ =>
              let
                val wp = workPrec prec
                val scaleBall = evalFactorRatio (wp, fs, fd)
              in
                {ball = RealBall.mul prec (#ball q, scaleBall), unit = dst}
              end
        end
    end

  fun toBase {prec : int} (reg : UnitRegistry.t, q : t) : t =
    let
      val () = checkPrec ("UnitBall.toBase", prec)
    in
      to {prec = prec} (q, UnitConvert.toBaseUnit (reg, #unit q))
    end

  fun add {prec : int} (a : t, b : t) : t =
    let
      val () = checkPrec ("UnitBall.add", prec)
      val wp = workPrec prec
      val bInA = to {prec = wp} (b, #unit a)
    in
      {ball = RealBall.add prec (#ball a, #ball bInA), unit = #unit a}
    end

  fun sub {prec : int} (a : t, b : t) : t =
    let
      val () = checkPrec ("UnitBall.sub", prec)
      val wp = workPrec prec
      val bInA = to {prec = wp} (b, #unit a)
    in
      {ball = RealBall.sub prec (#ball a, #ball bInA), unit = #unit a}
    end

  fun mul {prec : int} (a : t, b : t) : t =
    let
      val () = checkPrec ("UnitBall.mul", prec)
      val fa = Unit.factor (#unit a)
      val fb = Unit.factor (#unit b)
    in
      if Unit.factorIsExact fa andalso Unit.factorIsExact fb then
        {
          ball = RealBall.mul prec (#ball a, #ball b),
          unit = Unit.mul (#unit a, #unit b)
        }
      else
        let
          val wp = workPrec prec
          val aBase = RealBall.mul wp (#ball a, evalFactor {prec = wp} fa)
          val bBase = RealBall.mul wp (#ball b, evalFactor {prec = wp} fb)
        in
          {
            ball = RealBall.mul prec (aBase, bBase),
            unit = coherentUnitFor (Dimension.mul (dimension a, dimension b))
          }
        end
    end

  fun divOp {prec : int} (a : t, b : t) : t =
    let
      val () = checkPrec ("UnitBall.divOp", prec)
      val fa = Unit.factor (#unit a)
      val fb = Unit.factor (#unit b)
    in
      if Unit.sameUnit (#unit a, #unit b) then
        {
          ball = RealBall.divide prec (#ball a, #ball b),
          unit = Unit.dimensionless
        }
      else if Unit.factorIsExact fa andalso Unit.factorIsExact fb then
        {
          ball = RealBall.divide prec (#ball a, #ball b),
          unit = Unit.divOp (#unit a, #unit b)
        }
      else
        let
          val wp = workPrec prec
          val aBase = RealBall.mul wp (#ball a, evalFactor {prec = wp} fa)
          val bBase = RealBall.mul wp (#ball b, evalFactor {prec = wp} fb)
        in
          {
            ball = RealBall.divide prec (aBase, bBase),
            unit = coherentUnitFor (Dimension.divOp (dimension a, dimension b))
          }
        end
    end

  fun neg (q : t) : t =
    {ball = RealBall.neg (#ball q), unit = #unit q}

  fun abs (q : t) : t =
    {ball = RealBall.abs (#ball q), unit = #unit q}

  fun pow {prec : int} (q : t, n : int) : t =
    let
      val () = checkPrec ("UnitBall.pow", prec)
      val fu = Unit.factor (#unit q)
    in
      if n = 0 then
        {ball = RealBall.powInt prec (#ball q, IntInf.fromInt 0), unit = Unit.dimensionless}
      else if n = 1 then
        {ball = roundBallToPrec (prec, #ball q), unit = #unit q}
      else if Unit.factorIsExact fu then
        let
          val u' = Unit.pow (#unit q, n)
          val b' = RealBall.powInt prec (#ball q, IntInf.fromInt n)
        in
          {ball = b', unit = u'}
        end
      else
        let
          val wp = workPrec prec
          val baseB = RealBall.mul wp (#ball q, evalFactor {prec = wp} fu)
          val dim' = Dimension.pow (dimension q, n)
        in
          {
            ball = RealBall.powInt prec (baseB, IntInf.fromInt n),
            unit = coherentUnitFor dim'
          }
        end
    end

  fun sqrt {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.sqrt", prec)
      val halfQ = Rational.make (1, 2)
      val fu = Unit.factor (#unit q)
      val dim' = Dimension.powRat (dimension q, halfQ)
      val uExactOpt =
        if Unit.factorIsExact fu then
          (let val u' = Unit.powRat (#unit q, halfQ)
           in if Unit.factorIsExact (Unit.factor u') then SOME u' else NONE end
           handle UnitError.Error {code = UnitError.Overflow, ...} => NONE)
        else NONE
    in
      case uExactOpt of
        SOME u' =>
          {ball = RealBall.sqrt prec (#ball q), unit = u'}
      | NONE =>
          let
            val wp = workPrec prec
            val baseB = RealBall.mul wp (#ball q, evalFactor {prec = wp} fu)
          in
            {
              ball = RealBall.sqrt prec baseB,
              unit = coherentUnitFor dim'
            }
          end
    end

  (* Compute (2^e) mod m for e >= 0, m > 0 in O(log e) IntInf operations. *)
  fun modPow2 (e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun lp (base, exp, acc) =
        if exp = 0 then acc
        else
          let
            val acc' = if IntInf.rem (exp, 2) <> 0 then IntInf.mod (IntInf.* (acc, base), m) else acc
            val e' = IntInf.~>> (exp, 0w1)
          in
            if e' = 0 then acc'
            else lp (IntInf.mod (IntInf.* (base, base), m), e', acc')
          end
    in
      if m <= 1 then 0 else lp (IntInf.mod (2, m), e, 1)
    end

  (* Reduce exact dyadic x * rat modulo 2 when computing sin(pi * x * rat) / cos(pi * x * rat). *)
  fun reducePiRatioMod2 (prec : int, b : RealBall.t, rat : Rational.t) : RealBall.t =
    if RealBall.isExact b andalso BigFloat.isFinite (RealBall.mid b)
       andalso BigFloat.bitLength (RealBall.mid b) <= 4096 then
      case BigFloat.toManExp (RealBall.mid b) of
        NONE => RealBall.zero
      | SOME {man, exp} =>
          let
            val num = Rational.num rat
            val den = Rational.den rat
          in
            if exp >= 0 then
              let
                val m = IntInf.* (2, den)
                val p = IntInf.mod (IntInf.* (man, num), m)
                val r = IntInf.mod (IntInf.* (p, modPow2 (exp, m)), m)
              in
                RealBall.fromRational prec (Rational.make (r, den))
              end
            else if IntInf.~ exp <= 4096 then
              let
                val den' = IntInf.<< (den, Word.fromInt (IntInf.toInt (IntInf.~ exp)))
                val m = IntInf.* (2, den')
                val r = IntInf.mod (IntInf.* (man, num), m)
              in
                RealBall.fromRational prec (Rational.make (r, den'))
              end
            else
              scaleBallByExactRat (prec, b, rat)
          end
    else
      scaleBallByExactRat (prec, b, rat)

  fun sin {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.sin", prec)
      val () = ensureAngleOrPlain ("UnitBall.sin", dimension q)
    in
      case Unit.factor (#unit q) of
        Unit.ExactFactor {rat, piExp} =>
          if piExp = Rational.one then
            let val piArg = reducePiRatioMod2 (workPrec prec, #ball q, rat)
            in {ball = RealElem.sinPi prec piArg, unit = Unit.dimensionless} end
          else
            let val qRad = to {prec = workPrec prec} (q, radUnit)
            in {ball = RealElem.sin prec (#ball qRad), unit = Unit.dimensionless} end
      | _ =>
          let val qRad = to {prec = workPrec prec} (q, radUnit)
          in {ball = RealElem.sin prec (#ball qRad), unit = Unit.dimensionless} end
    end

  fun cos {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.cos", prec)
      val () = ensureAngleOrPlain ("UnitBall.cos", dimension q)
    in
      case Unit.factor (#unit q) of
        Unit.ExactFactor {rat, piExp} =>
          if piExp = Rational.one then
            let val piArg = reducePiRatioMod2 (workPrec prec, #ball q, rat)
            in {ball = RealElem.cosPi prec piArg, unit = Unit.dimensionless} end
          else
            let val qRad = to {prec = workPrec prec} (q, radUnit)
            in {ball = RealElem.cos prec (#ball qRad), unit = Unit.dimensionless} end
      | _ =>
          let val qRad = to {prec = workPrec prec} (q, radUnit)
          in {ball = RealElem.cos prec (#ball qRad), unit = Unit.dimensionless} end
    end

  fun exp {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.exp", prec)
      val () = ensurePlainDimensionless ("UnitBall.exp", dimension q)
      val qDimless = to {prec = workPrec prec} (q, Unit.dimensionless)
    in
      {ball = RealElem.exp prec (#ball qDimless), unit = Unit.dimensionless}
    end

  fun ln {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.ln", prec)
      val () = ensurePlainDimensionless ("UnitBall.ln", dimension q)
      val qDimless = to {prec = workPrec prec} (q, Unit.dimensionless)
    in
      {ball = RealElem.ln prec (#ball qDimless), unit = Unit.dimensionless}
    end

  fun lt {prec : int} (a : t, b : t) : RealBall.tri =
    let
      val () = checkPrec ("UnitBall.lt", prec)
      val bInA = to {prec = workPrec prec} (b, #unit a)
    in
      RealBall.lt (#ball a, #ball bInA)
    end

  (* ---- Certified Affine Points ---- *)

  fun point (b : RealBall.t, u : Unit.t) : point =
    let
      val () = ensureValidPointUnit ("UnitBall.point", u)
    in
      {ball = b, unit = u}
    end

  fun pointBall (p : point) : RealBall.t = #ball p
  fun pointUnit (p : point) : Unit.t = #unit p

  fun affineParamsOf (u : Unit.t) : Unit.factor * Unit.factor option =
    case Unit.scale u of
      Unit.ScaleLinear => (Unit.factor u, NONE)
    | Unit.ScaleAffine {offset} => (Unit.factor u, SOME offset)
    | _ => (Unit.factor u, NONE)

  fun exactBigFloatToSmallRat (m : BigFloat.t) : Rational.t option =
    if not (BigFloat.isFinite m) orelse BigFloat.bitLength m > 4096 then NONE
    else
      case BigFloat.toManExp m of
        NONE => SOME Rational.zero
      | SOME {exp, ...} =>
          if IntInf.abs exp <= 4096 then BigFloat.toRational m
          else NONE

  fun pointTo {prec : int} (p : point, dst : Unit.t) : point =
    let
      val () = checkPrec ("UnitBall.pointTo", prec)
      val () = ensureValidPointUnit ("UnitBall.pointTo", dst)
      val () = ensureCompatible (#unit p, dst)
    in
      if Unit.sameUnit (#unit p, dst) then p
      else
        let
          val wp = workPrec prec
        in
          if isAffineNegScale (Unit.scale (#unit p))
             orelse isAffineNegScale (Unit.scale dst) then
            let
              fun unitLinearMap u =
                case Unit.scale u of
                  Unit.ScaleSpecial {toLinear, fromLinear, ...} =>
                    let
                      val {slopeBall, offsetBall, ...} =
                        recoverAffineNegParams ("UnitBall.pointTo", toLinear, fromLinear)
                    in
                      (slopeBall, offsetBall)
                    end
                | Unit.ScaleAffine {offset} =>
                    (evalFactor {prec = wp} (Unit.factor u), evalFactor {prec = wp} offset)
                | _ =>
                    (evalFactor {prec = wp} (Unit.factor u), RealBall.zero)
              val (fsB, osB) = unitLinearMap (#unit p)
              val (fdB, odB) = unitLinearMap dst
              val baseB = RealBall.add wp (RealBall.mul wp (#ball p, fsB), osB)
              val dstB = RealBall.divide prec (RealBall.sub wp (baseB, odB), fdB)
            in
              {ball = dstB, unit = dst}
            end
          else
            let
              val (fs, osOpt) = affineParamsOf (#unit p)
              val (fd, odOpt) = affineParamsOf dst
              val exactRatResOpt : RealBall.t option =
                if RealBall.isExact (#ball p) then
                  let
                    val fsRatOpt = Unit.factorToRationalOpt fs
                    val fdRatOpt = Unit.factorToRationalOpt fd
                    val osRatOpt =
                      case osOpt of
                        NONE => SOME Rational.zero
                      | SOME f => Unit.factorToRationalOpt f
                    val odRatOpt =
                      case odOpt of
                        NONE => SOME Rational.zero
                      | SOME f => Unit.factorToRationalOpt f
                  in
                    case (exactBigFloatToSmallRat (RealBall.mid (#ball p)),
                          fsRatOpt, fdRatOpt, osRatOpt, odRatOpt) of
                      (SOME qVal, SOME qFs, SOME qFd, SOME qOs, SOME qOd) =>
                        let
                          val qScale = Rational./ (qFs, qFd)
                          val netOffQ = Rational./ (Rational.- (qOs, qOd), qFd)
                          val resQ = Rational.+ (Rational.* (qVal, qScale), netOffQ)
                        in
                          SOME (RealBall.fromRational prec resQ)
                        end
                    | _ => NONE
                  end
                else NONE
            in
              case exactRatResOpt of
                SOME dstB => {ball = dstB, unit = dst}
              | NONE =>
                  let
                    val scaleB = evalFactorRatio (wp, fs, fd)
                    val offBOpt : RealBall.t option =
                      case (osOpt, odOpt) of
                        (NONE, NONE) => NONE
                      | _ =>
                          let
                            val fdRatOpt = Unit.factorToRationalOpt fd
                            val osRatOpt =
                              case osOpt of
                                NONE => SOME Rational.zero
                              | SOME f => Unit.factorToRationalOpt f
                            val odRatOpt =
                              case odOpt of
                                NONE => SOME Rational.zero
                              | SOME f => Unit.factorToRationalOpt f
                          in
                            case (fdRatOpt, osRatOpt, odRatOpt) of
                              (SOME qFd, SOME qOs, SOME qOd) =>
                                let
                                  val netOffQ = Rational./ (Rational.- (qOs, qOd), qFd)
                                in
                                  if Rational.isZero netOffQ then NONE
                                  else SOME (RealBall.fromRational wp netOffQ)
                                end
                            | _ =>
                                let
                                  val osB =
                                    case osOpt of
                                      NONE => RealBall.zero
                                    | SOME f => evalFactor {prec = wp} f
                                  val odB =
                                    case odOpt of
                                      NONE => RealBall.zero
                                    | SOME f => evalFactor {prec = wp} f
                                  val fdB = evalFactor {prec = wp} fd
                                in
                                  SOME (RealBall.divide wp (RealBall.sub wp (osB, odB), fdB))
                                end
                          end
                    val scaledB = RealBall.mul wp (#ball p, scaleB)
                    val dstB =
                      case offBOpt of
                        NONE => roundBallToPrec (prec, scaledB)
                      | SOME offB => RealBall.add prec (scaledB, offB)
                  in
                    {ball = dstB, unit = dst}
                  end
            end
        end
    end

  fun pointAdd {prec : int} (p : point, d : t) : point =
    let
      val () = checkPrec ("UnitBall.pointAdd", prec)
      val wp = workPrec prec
      val deltaU = deltaOfSafe ("UnitBall.pointAdd", #unit p)
      val dInDelta = to {prec = wp} (d, deltaU)
    in
      {ball = RealBall.add prec (#ball p, #ball dInDelta), unit = #unit p}
    end

  fun pointSub {prec : int} (p1 : point, p2 : point) : t =
    let
      val () = checkPrec ("UnitBall.pointSub", prec)
      val wp = workPrec prec
      val u1 = #unit p1
      val deltaU = deltaOfSafe ("UnitBall.pointSub", u1)
      val p2InU1 = pointTo {prec = wp} (p2, u1)
    in
      make (RealBall.sub prec (#ball p1, #ball p2InU1), deltaU)
    end

  (* ---- Demand-Driven Exact Real Quantities (`RealInf.t`) ---- *)

  fun makeRealInf (x : RealInf.t, u : Unit.t) : real_inf_qty =
    let
      val () = ensureLinear ("UnitBall.makeRealInf", u)
    in
      {value = x, unit = u}
    end

  fun realInfValue (q : real_inf_qty) : RealInf.t = #value q
  fun realInfUnit (q : real_inf_qty) : Unit.t = #unit q

  fun factorToRealInf (f : Unit.factor) : RealInf.t =
    case f of
      Unit.ExactFactor {rat, piExp} =>
        if Rational.sign rat <= 0 then
          UnitError.fail (UnitError.InvalidArgument,
            "UnitBall.realInfTo: ExactFactor rational multiplier must be strictly positive")
        else
          let
            val rInf = RealInf.fromRational rat
          in
            if Rational.isZero piExp then rInf
            else if Rational.isInt piExp then
              RealInf.* (rInf, RealInf.powInt (RealInf.pi, Rational.num piExp))
            else
              RealInf.* (rInf, RealInf.pow (RealInf.pi, RealInf.fromRational piExp))
          end
    | Unit.MeasuredFactor {value, stdUnc} =>
        let
          val () = checkPosFiniteReal ("UnitBall.realInfTo", "value", value)
          val () = checkNonNegFiniteReal ("UnitBall.realInfTo", "stdUnc", stdUnc)
        in
          if Real.== (stdUnc, 0.0) then RealInf.fromRealExact value
          else
            UnitError.fail (UnitError.NonExactConversion,
              "Cannot convert empirical unit factor with non-zero uncertainty into exact RealInf.t")
        end

  fun realInfTo (q : real_inf_qty, dst : Unit.t) : real_inf_qty =
    let
      val () = ensureLinear ("UnitBall.realInfTo", dst)
      val () = ensureCompatible (#unit q, dst)
    in
      if Unit.sameUnit (#unit q, dst) then q
      else
        let
          val fs = Unit.factor (#unit q)
          val fd = Unit.factor dst
        in
          case (fs, fd) of
            (Unit.ExactFactor {rat = r1, piExp = p1}, Unit.ExactFactor {rat = r2, piExp = p2}) =>
              let
                val rRatio = Rational./ (r1, r2)
                val piDiff = Rational.- (p1, p2)
              in
                if rRatio = Rational.one andalso Rational.isZero piDiff then
                  {value = #value q, unit = dst}
                else
                  let
                    val scaleInf = factorToRealInf (Unit.ExactFactor {rat = rRatio, piExp = piDiff})
                  in
                    {value = RealInf.* (#value q, scaleInf), unit = dst}
                  end
              end
          | _ =>
              let
                val fsInf = factorToRealInf fs
                val fdInf = factorToRealInf fd
              in
                {value = RealInf./ (RealInf.* (#value q, fsInf), fdInf), unit = dst}
              end
        end
    end

  fun realInfToBall {prec : int} (q : real_inf_qty) : t =
    let
      val () = checkPrec ("UnitBall.realInfToBall", prec)
    in
      make (RealInf.approxBall prec (#value q), #unit q)
    end

  fun formatBall {mode : RealBall.fmt_mode, digits : int} (q : t) : string =
    if digits < 1 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitBall.formatBall: digits must be >= 1, got " ^ Int.toString digits)
    else if digits > maxFormatDigits then
      UnitError.fail (UnitError.LimitExceeded,
        "UnitBall.formatBall: digits " ^ Int.toString digits
        ^ " exceeds maximum " ^ Int.toString maxFormatDigits)
    else
      let
        val bStr = RealBall.toString {digits = digits, mode = mode} (#ball q)
        val sym = Unit.symbol (#unit q)
      in
        if sym = "1" andalso List.null (Unit.terms (#unit q)) then bStr
        else bStr ^ " " ^ sym
      end
end
