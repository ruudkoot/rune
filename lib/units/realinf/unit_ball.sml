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

  fun checkPrec (opName : string, prec : int) : unit =
    if prec < 1 then
      UnitError.fail (UnitError.InvalidArgument,
        opName ^ ": precision must be >= 1, got " ^ Int.toString prec)
    else if prec > BigFloat.maxPrecBits then
      UnitError.fail (UnitError.LimitExceeded,
        opName ^ ": precision " ^ Int.toString prec ^ " exceeds BigFloat.maxPrecBits")
    else ()

  fun workPrec (prec : int) : int =
    Int.min (BigFloat.maxPrecBits, prec + 32)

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

  fun evalFactor {prec : int} (f : Unit.factor) : RealBall.t =
    let
      val () = checkPrec ("UnitBall.evalFactor", prec)
    in
      case f of
        Unit.ExactFactor {rat, piExp} =>
          if Rational.isZero piExp then
            RealBall.fromRational prec rat
          else if rat = Rational.one andalso piExp = Rational.one then
            RealConst.pi prec
          else
            let
              val wp = workPrec prec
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
      | Unit.MeasuredFactor {value, stdUnc} =>
          let
            val m = BigFloat.fromRealExact value
            val r = Mag.fromReal stdUnc
          in
            roundBallToPrec (prec, RealBall.fromMidRad (m, r))
          end
    end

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
      val m = BigFloat.fromRealExact (UncertainQuantity.value q)
      val u = UncertainQuantity.stdUnc q
      val r =
        if Real.== (u, 0.0) orelse Real.== (k, 0.0) then Mag.zero
        else Mag.mul (Mag.fromReal k, Mag.fromReal u)
    in
      make (roundBallToPrec (prec, RealBall.fromMidRad (m, r)), UncertainQuantity.unit q)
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
            val m = BigFloat.fromRealExact (#value entry)
            val u = #stdUnc entry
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
          val fac = Unit.factorDiv (Unit.factor (#unit q), Unit.factor dst)
        in
          case Unit.factorToRationalOpt fac of
            SOME r =>
              if r = Rational.one then {ball = #ball q, unit = dst}
              else if RealBall.isExact (#ball q)
                      andalso BigFloat.isFinite (RealBall.mid (#ball q))
                      andalso BigFloat.bitLength (RealBall.mid (#ball q)) <= 4096 then
                (case BigFloat.toRational (RealBall.mid (#ball q)) of
                  SOME qVal => {ball = RealBall.fromRational prec (Rational.* (qVal, r)), unit = dst}
                | NONE =>
                    let
                      val wp = workPrec prec
                      val scaleBall = RealBall.fromRational wp r
                    in
                      {ball = RealBall.mul prec (#ball q, scaleBall), unit = dst}
                    end)
              else
                let
                  val wp = workPrec prec
                  val scaleBall = RealBall.fromRational wp r
                in
                  {ball = RealBall.mul prec (#ball q, scaleBall), unit = dst}
                end
          | NONE =>
              let
                val wp = workPrec prec
                val scaleBall = evalFactor {prec = wp} fac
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
    in
      {
        ball = RealBall.mul prec (#ball a, #ball b),
        unit = Unit.mul (#unit a, #unit b)
      }
    end

  fun divOp {prec : int} (a : t, b : t) : t =
    let
      val () = checkPrec ("UnitBall.divOp", prec)
    in
      {
        ball = RealBall.divide prec (#ball a, #ball b),
        unit = Unit.divOp (#unit a, #unit b)
      }
    end

  fun neg (q : t) : t =
    {ball = RealBall.neg (#ball q), unit = #unit q}

  fun abs (q : t) : t =
    {ball = RealBall.abs (#ball q), unit = #unit q}

  fun pow {prec : int} (q : t, n : int) : t =
    let
      val () = checkPrec ("UnitBall.pow", prec)
      val u' = Unit.pow (#unit q, n)
      val b' = RealBall.powInt prec (#ball q, IntInf.fromInt n)
    in
      {ball = b', unit = u'}
    end

  fun sqrt {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.sqrt", prec)
      val u' = Unit.powRat (#unit q, Rational.make (1, 2))
      val b' = RealBall.sqrt prec (#ball q)
    in
      {ball = b', unit = u'}
    end

  fun sin {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.sin", prec)
      val () = ensureAngleOrPlain ("UnitBall.sin", dimension q)
      val qRad = to {prec = workPrec prec} (q, radUnit)
    in
      {ball = RealElem.sin prec (#ball qRad), unit = Unit.dimensionless}
    end

  fun cos {prec : int} (q : t) : t =
    let
      val () = checkPrec ("UnitBall.cos", prec)
      val () = ensureAngleOrPlain ("UnitBall.cos", dimension q)
      val qRad = to {prec = workPrec prec} (q, radUnit)
    in
      {ball = RealElem.cos prec (#ball qRad), unit = Unit.dimensionless}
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
                  Unit.ScaleSpecial {toLinear, ...} =>
                    let
                      val o0 = toLinear 0.0
                      val s = toLinear 1.0 - o0
                    in
                      (RealBall.fromRealExact s, RealBall.fromRealExact o0)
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
              val scaleFac = Unit.factorDiv (fs, fd)
              val exactRatResOpt : RealBall.t option =
                if RealBall.isExact (#ball p)
                   andalso BigFloat.isFinite (RealBall.mid (#ball p))
                   andalso BigFloat.bitLength (RealBall.mid (#ball p)) <= 4096 then
                  let
                    val scaleRatOpt = Unit.factorToRationalOpt scaleFac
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
                    case (BigFloat.toRational (RealBall.mid (#ball p)),
                          scaleRatOpt, fdRatOpt, osRatOpt, odRatOpt) of
                      (SOME qVal, SOME qScale, SOME qFd, SOME qOs, SOME qOd) =>
                        let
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
                    val scaleB = evalFactor {prec = wp} scaleFac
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
      val deltaU = Unit.deltaOf (#unit p)
      val dInDelta = to {prec = wp} (d, deltaU)
    in
      {ball = RealBall.add prec (#ball p, #ball dInDelta), unit = #unit p}
    end

  fun pointSub {prec : int} (p1 : point, p2 : point) : t =
    let
      val () = checkPrec ("UnitBall.pointSub", prec)
      val wp = workPrec prec
      val u1 = #unit p1
      val deltaU = Unit.deltaOf u1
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
        if Real.== (stdUnc, 0.0) then RealInf.fromRealExact value
        else
          UnitError.fail (UnitError.NonExactConversion,
            "Cannot convert empirical unit factor with non-zero uncertainty into exact RealInf.t")

  fun realInfTo (q : real_inf_qty, dst : Unit.t) : real_inf_qty =
    let
      val () = ensureLinear ("UnitBall.realInfTo", dst)
      val () = ensureCompatible (#unit q, dst)
    in
      if Unit.sameUnit (#unit q, dst) then q
      else
        let
          val fac = Unit.factorDiv (Unit.factor (#unit q), Unit.factor dst)
          val scaleInf = factorToRealInf fac
        in
          {value = RealInf.* (#value q, scaleInf), unit = dst}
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
    else
      let
        val bStr = RealBall.toString {digits = digits, mode = mode} (#ball q)
        val sym = Unit.symbol (#unit q)
      in
        if sym = "1" andalso List.null (Unit.terms (#unit q)) then bStr
        else bStr ^ " " ^ sym
      end
end
