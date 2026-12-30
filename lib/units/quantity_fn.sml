(* Dynamically checked physical quantities parameterized over `UNIT_SCALAR`.

   Enforces unit compatibility, ISO 80000 quantity-kind policies, and strict
   separation of linear/relative quantities (`t`) from affine absolute-scale
   points (`point`).

   Implements: QUANTITY_POLY *)
functor QuantityFn (S : UNIT_SCALAR) :> QUANTITY_POLY where type scalar = S.t =
struct
  type scalar = S.t

  type t = {
    value : S.t,
    unit : Unit.t
  }

  type point = {
    value : S.t,
    unit : Unit.t
  }

  (* ---- Internal Helpers ---- *)

  val radUnit = Unit.baseUnit {name = "radian", symbol = "rad", dim = Dimension.angle}

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun isAffineLike (u : Unit.t) : bool =
    Unit.isAffine u orelse isAffineNegScale (Unit.scale u)

  fun ensureLinearUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " is not permitted on affine unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " is not permitted on logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " is not permitted on affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " is not permitted on special non-linear unit " ^ Unit.symbol u)

  fun ensureValidPointUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ => ()
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then ()
        else UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)

  fun ensureFiniteScalar (opName : string, v : S.t) : S.t =
    if S.isFinite v then v
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

  fun raiseDimOrKind (d1 : Dimension.t, d2 : Dimension.t) : 'a =
    if Dimension.sameExponents (d1, d2) then
      UnitError.fail (UnitError.KindMismatch,
        "Incompatible quantity kinds: " ^ Dimension.toString d1 ^ " vs " ^ Dimension.toString d2)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        "Incompatible dimensions: " ^ Dimension.toString d1 ^ " vs " ^ Dimension.toString d2)

  fun ensurePlainDimensionless (opName : string, d : Dimension.t) : unit =
    if Dimension.isPlainDimensionless d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires plain dimensionless operand, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires dimensionless operand, got " ^ Dimension.toString d)

  fun ensureAngleOrPlain (opName : string, d : Dimension.t) : unit =
    if Dimension.isAngle d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires angle or plain dimensionless operand, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires angle operand, got " ^ Dimension.toString d)

  fun convertScalarWith (policy : UnitConvert.policy, src : Unit.t, dst : Unit.t, v : S.t) : S.t =
    if Unit.sameUnit (src, dst) then v
    else
      let
        val pl = UnitConvert.plan {src = src, dst = dst, policy = policy}
      in
        case pl of
          UnitConvert.ConvLinear {scale} =>
            (case Unit.factorToRationalOpt scale of
              SOME qScale =>
                if Rational.num qScale = 1
                   andalso Rational.den qScale > 1
                   andalso Rational.den qScale <= IntInf.fromLarge 9007199254740992 then
                  (case S.fromRationalOpt (Rational.fromIntInf (Rational.den qScale)) of
                    SOME sDen => ensureFiniteScalar ("Quantity.to", S.divOp (v, sDen))
                  | NONE =>
                      ensureFiniteScalar ("Quantity.to",
                        S.fromReal (UnitConvert.convertRealWith policy {
                          src = src, dst = dst, value = S.toReal v
                        })))
                else
                  (case S.fromRationalOpt qScale of
                    SOME sScale => ensureFiniteScalar ("Quantity.to", S.mul (v, sScale))
                  | NONE =>
                      ensureFiniteScalar ("Quantity.to",
                        S.fromReal (UnitConvert.convertRealWith policy {
                          src = src, dst = dst, value = S.toReal v
                        })))
            | NONE =>
                ensureFiniteScalar ("Quantity.to",
                  S.fromReal (UnitConvert.convertRealWith policy {
                    src = src, dst = dst, value = S.toReal v
                  })))
        | UnitConvert.ConvAffine {scale, offset} =>
            (case (Unit.factorToRationalOpt scale, Unit.factorToRationalOpt offset) of
              (SOME qScale, SOME qOff) =>
                (case (S.fromRationalOpt qScale, S.fromRationalOpt qOff) of
                  (SOME sScale, SOME sOff) =>
                    ensureFiniteScalar ("Quantity.pointTo", S.add (S.mul (v, sScale), sOff))
                | _ =>
                    ensureFiniteScalar ("Quantity.pointTo",
                      S.fromReal (UnitConvert.convertRealWith policy {
                        src = src, dst = dst, value = S.toReal v
                      })))
            | _ =>
                ensureFiniteScalar ("Quantity.pointTo",
                  S.fromReal (UnitConvert.convertRealWith policy {
                    src = src, dst = dst, value = S.toReal v
                  })))
        | UnitConvert.ConvNonLinear {forward, ...} =>
            let
              val r = forward (S.toReal v)
            in
              if Real.isFinite r then ensureFiniteScalar ("Quantity.to", S.fromReal r)
              else UnitError.fail (UnitError.Overflow, "Non-linear conversion overflowed")
            end
      end

  (* ---- Linear Quantity Construction & Inspection ---- *)

  fun make (v : S.t, u : Unit.t) : t =
    let
      val _ = ensureFiniteScalar ("Quantity.make", v)
    in
      if isAffineLike u then
        UnitError.fail (UnitError.AffineScaleError,
          "Quantity.make does not accept affine unit " ^ Unit.symbol u
          ^ "; use Quantity.point or Unit.deltaOf")
      else
        {value = v, unit = u}
    end

  fun scalar (v : S.t) : t = make (v, Unit.dimensionless)

  fun value (q : t) : S.t = #value q

  fun unit (q : t) : Unit.t = #unit q

  fun dimension (q : t) : Dimension.t = Unit.dimension (#unit q)

  fun stripKind (q : t) : t =
    {value = #value q, unit = Unit.stripKind (#unit q)}

  fun castKind (k : Dimension.quantity_kind, q : t) : t =
    {value = #value q, unit = Unit.withKind (k, #unit q)}

  (* ---- Conversions & Simplification ---- *)

  fun toWith (policy : UnitConvert.policy) (q : t, dst : Unit.t) : t =
    if isAffineLike dst then
      UnitError.fail (UnitError.AffineScaleError,
        "Cannot convert linear quantity to affine unit " ^ Unit.symbol dst
        ^ "; use Quantity.pointTo or Unit.deltaOf")
    else
      {value = convertScalarWith (policy, #unit q, dst, #value q), unit = dst}

  fun to (q : t, dst : Unit.t) : t =
    toWith UnitConvert.defaultPolicy (q, dst)

  fun valueIn (q : t, dst : Unit.t) : S.t =
    #value (to (q, dst))

  fun toBase (reg : UnitRegistry.t, q : t) : t =
    to (q, UnitConvert.toBaseUnit (reg, #unit q))

  fun toReduced (q : t) : t =
    let
      val {scale, unit = u'} = UnitConvert.toReducedUnit (#unit q)
      val v' =
        case Unit.factorToRationalOpt scale of
          SOME qScale =>
            (case S.fromRationalOpt qScale of
              SOME sScale => S.mul (#value q, sScale)
            | NONE => S.mul (#value q, S.fromReal (Unit.factorToReal scale)))
        | NONE => S.mul (#value q, S.fromReal (Unit.factorToReal scale))
    in
      make (v', u')
    end

  fun toPreferred (reg : UnitRegistry.t, q : t) : t =
    case UnitConvert.toPreferredUnit (reg, #unit q) of
      SOME dst =>
        if isAffineLike dst then q else to (q, dst)
    | NONE => q

  fun toCompact {binary : bool} (q : t) : t =
    let
      val {value = _, unit = compactU} =
        UnitConvert.toCompactPrefix {
          value = S.toReal (#value q),
          unit = #unit q,
          binary = binary
        }
    in
      if Unit.sameUnit (#unit q, compactU) then q
      else to (q, compactU)
    end

  fun inSystem (reg : UnitRegistry.t, sys : UnitRegistry.system, q : t) : t =
    to (q, UnitConvert.inSystem (reg, sys, #unit q))

  (* ---- Arithmetic & Comparison ---- *)

  fun add (a : t, b : t) : t =
    let
      val () = ensureLinearUnit ("Quantity.add", #unit a)
      val () = ensureLinearUnit ("Quantity.add", #unit b)
      val bInA = to (b, #unit a)
    in
      {value = ensureFiniteScalar ("Quantity.add", S.add (#value a, #value bInA)), unit = #unit a}
    end

  fun sub (a : t, b : t) : t =
    let
      val () = ensureLinearUnit ("Quantity.sub", #unit a)
      val () = ensureLinearUnit ("Quantity.sub", #unit b)
      val bInA = to (b, #unit a)
    in
      {value = ensureFiniteScalar ("Quantity.sub", S.sub (#value a, #value bInA)), unit = #unit a}
    end

  fun mul (a : t, b : t) : t =
    {
      value = ensureFiniteScalar ("Quantity.mul", S.mul (#value a, #value b)),
      unit = Unit.mul (#unit a, #unit b)
    }

  fun divOp (a : t, b : t) : t =
    if S.compare (#value b, S.zero) = EQUAL then
      UnitError.fail (UnitError.Overflow, "Division by zero in Quantity.divOp")
    else
      {
        value = ensureFiniteScalar ("Quantity.divOp", S.divOp (#value a, #value b)),
        unit = Unit.divOp (#unit a, #unit b)
      }

  fun scale (k : S.t, q : t) : t =
    let
      val () = ensureLinearUnit ("Quantity.scale", #unit q)
      val _ = ensureFiniteScalar ("Quantity.scale", k)
    in
      {value = ensureFiniteScalar ("Quantity.scale", S.mul (k, #value q)), unit = #unit q}
    end

  fun neg (q : t) : t =
    let
      val () = ensureLinearUnit ("Quantity.neg", #unit q)
    in
      {value = ensureFiniteScalar ("Quantity.neg", S.neg (#value q)), unit = #unit q}
    end

  fun abs (q : t) : t =
    let
      val () = ensureLinearUnit ("Quantity.abs", #unit q)
    in
      {value = ensureFiniteScalar ("Quantity.abs", S.abs (#value q)), unit = #unit q}
    end

  fun inv (q : t) : t =
    if S.compare (#value q, S.zero) = EQUAL then
      UnitError.fail (UnitError.Overflow, "Division by zero in Quantity.inv")
    else
      {
        value = ensureFiniteScalar ("Quantity.inv", S.divOp (S.one, #value q)),
        unit = Unit.inv (#unit q)
      }

  fun pow (q : t, n : int) : t =
    if n < 0 andalso S.compare (#value q, S.zero) = EQUAL then
      UnitError.fail (UnitError.Overflow, "Division by zero in Quantity.pow")
    else
      let
        val u' = Unit.pow (#unit q, n)
        val v' = ensureFiniteScalar ("Quantity.pow", S.powInt (#value q, n))
      in
        {value = v', unit = u'}
      end

  fun sqrt (q : t) : t =
    if S.compare (#value q, S.zero) = LESS then
      UnitError.fail (UnitError.InvalidArgument, "Square root of negative quantity")
    else
      let
        val u' = Unit.powRat (#unit q, Rational.make (1, 2))
      in
        case S.sqrtOpt (#value q) of
          SOME v' => make (v', u')
        | NONE =>
            UnitError.fail (UnitError.NonExactConversion,
              "Scalar domain cannot represent sqrt(" ^ S.toString (#value q) ^ ")")
      end

  fun cbrt (q : t) : t =
    let
      val u' = Unit.powRat (#unit q, Rational.make (1, 3))
    in
      case S.cbrtOpt (#value q) of
        SOME v' => make (v', u')
      | NONE =>
          UnitError.fail (UnitError.NonExactConversion,
            "Scalar domain cannot represent cbrt(" ^ S.toString (#value q) ^ ")")
    end

  fun powRat (q : t, r : Rational.t) : t =
    if Rational.isZero r then make (S.one, Unit.dimensionless)
    else if Rational.isInt r then
      let
        val u' = Unit.powRat (#unit q, r)
        val n = IntInf.toInt (Rational.num r)
      in
        if n < 0 andalso S.compare (#value q, S.zero) = EQUAL then
          UnitError.fail (UnitError.Overflow, "Division by zero in Quantity.powRat")
        else
          make (S.powInt (#value q, n), u')
      end
    else if r = Rational.make (1, 2) then sqrt q
    else if r = Rational.make (1, 3) then cbrt q
    else
      let
        val u' = Unit.powRat (#unit q, r)
      in
        if Rational.sign r < 0 andalso S.compare (#value q, S.zero) = EQUAL then
          UnitError.fail (UnitError.Overflow, "Division by zero in Quantity.powRat")
        else if S.compare (#value q, S.zero) = LESS then
          UnitError.fail (UnitError.InvalidArgument,
            "Fractional power of negative quantity")
        else
          case S.powRealOpt (#value q, Rational.toReal r) of
            SOME v' => make (v', u')
          | NONE =>
              UnitError.fail (UnitError.NonExactConversion,
                "Scalar domain does not support rational power " ^ Rational.toString r)
      end

  fun compare (a : t, b : t) : order =
    let
      val bInA = to (b, #unit a)
    in
      S.compare (#value a, #value bInA)
    end

  fun equal (a : t, b : t) : bool =
    Unit.isCompatible (#unit a, #unit b)
    andalso (compare (a, b) = EQUAL
             handle UnitError.Error {code = UnitError.LogScaleError, ...} => false)

  fun close {relTol : real, absTol : real} (a : t, b : t) : bool =
    if not (Real.isFinite relTol) orelse relTol < 0.0
       orelse not (Real.isFinite absTol) orelse absTol < 0.0 then
      UnitError.fail (UnitError.InvalidArgument, "Tolerances must be finite and non-negative")
    else
      let
        val bInA = to (b, #unit a)
        val va = S.toReal (#value a)
        val vb = S.toReal (#value bInA)
        val diff = Real.abs (va - vb)
        val bound = Real.max (absTol, relTol * Real.max (Real.abs va, Real.abs vb))
      in
        Real.isFinite diff andalso diff <= bound
      end

  fun min (a : t, b : t) : t =
    case compare (a, b) of
      GREATER => to (b, #unit a)
    | _ => a

  fun max (a : t, b : t) : t =
    case compare (a, b) of
      LESS => to (b, #unit a)
    | _ => a

  (* ---- Dimension-Checked Elementary Functions ---- *)

  fun sin (q : t) : t =
    let
      val () = ensureAngleOrPlain ("Quantity.sin", dimension q)
      val qRad = to (q, radUnit)
    in
      case S.sinOpt (#value qRad) of
        SOME v => make (v, Unit.dimensionless)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support sin")
    end

  fun cos (q : t) : t =
    let
      val () = ensureAngleOrPlain ("Quantity.cos", dimension q)
      val qRad = to (q, radUnit)
    in
      case S.cosOpt (#value qRad) of
        SOME v => make (v, Unit.dimensionless)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support cos")
    end

  fun tan (q : t) : t =
    let
      val () = ensureAngleOrPlain ("Quantity.tan", dimension q)
      val qRad = to (q, radUnit)
    in
      case S.tanOpt (#value qRad) of
        SOME v => make (v, Unit.dimensionless)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support tan")
    end

  fun asin (q : t) : t =
    let
      val () = ensurePlainDimensionless ("Quantity.asin", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val r = S.toReal (#value q1)
      val () =
        if r < ~1.0 orelse r > 1.0 then
          UnitError.fail (UnitError.InvalidArgument, "Quantity.asin argument out of [-1, 1]")
        else ()
    in
      case S.asinOpt (#value q1) of
        SOME v => make (v, radUnit)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support asin")
    end

  fun acos (q : t) : t =
    let
      val () = ensurePlainDimensionless ("Quantity.acos", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val r = S.toReal (#value q1)
      val () =
        if r < ~1.0 orelse r > 1.0 then
          UnitError.fail (UnitError.InvalidArgument, "Quantity.acos argument out of [-1, 1]")
        else ()
    in
      case S.acosOpt (#value q1) of
        SOME v => make (v, radUnit)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support acos")
    end

  fun atan (q : t) : t =
    let
      val () = ensurePlainDimensionless ("Quantity.atan", dimension q)
      val q1 = to (q, Unit.dimensionless)
    in
      case S.atanOpt (#value q1) of
        SOME v => make (v, radUnit)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support atan")
    end

  fun atan2 (y : t, x : t) : t =
    let
      val () = ensureLinearUnit ("Quantity.atan2", #unit y)
      val () = ensureLinearUnit ("Quantity.atan2", #unit x)
      val yInX = to (y, #unit x)
    in
      case S.atan2Opt (#value yInX, #value x) of
        SOME v => make (v, radUnit)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support atan2")
    end

  fun exp (q : t) : t =
    let
      val () = ensurePlainDimensionless ("Quantity.exp", dimension q)
      val q1 = to (q, Unit.dimensionless)
    in
      case S.expOpt (#value q1) of
        SOME v => make (v, Unit.dimensionless)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support exp")
    end

  fun ln (q : t) : t =
    let
      val () = ensurePlainDimensionless ("Quantity.ln", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val () =
        if S.compare (#value q1, S.zero) <> GREATER then
          UnitError.fail (UnitError.InvalidArgument, "Quantity.ln requires strictly positive operand")
        else ()
    in
      case S.lnOpt (#value q1) of
        SOME v => make (v, Unit.dimensionless)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support ln")
    end

  fun log10 (q : t) : t =
    let
      val () = ensurePlainDimensionless ("Quantity.log10", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val () =
        if S.compare (#value q1, S.zero) <> GREATER then
          UnitError.fail (UnitError.InvalidArgument, "Quantity.log10 requires strictly positive operand")
        else ()
    in
      case S.log10Opt (#value q1) of
        SOME v => make (v, Unit.dimensionless)
      | NONE => UnitError.fail (UnitError.NonExactConversion, "Scalar domain does not support log10")
    end

  (* ---- Affine Absolute Points vs Relative Deltas ---- *)

  fun point (v : S.t, u : Unit.t) : point =
    let
      val _ = ensureFiniteScalar ("Quantity.point", v)
      val () = ensureValidPointUnit ("Quantity.point", u)
    in
      {value = v, unit = u}
    end

  fun pointValue (p : point) : S.t = #value p

  fun pointUnit (p : point) : Unit.t = #unit p

  fun pointTo (p : point, dst : Unit.t) : point =
    let
      val () = ensureValidPointUnit ("Quantity.pointTo", dst)
    in
      {value = convertScalarWith (UnitConvert.defaultPolicy, #unit p, dst, #value p), unit = dst}
    end

  fun pointAdd (p : point, d : t) : point =
    let
      val deltaU = Unit.deltaOf (#unit p)
      val dInDelta = to (d, deltaU)
    in
      {
        value = ensureFiniteScalar ("Quantity.pointAdd", S.add (#value p, #value dInDelta)),
        unit = #unit p
      }
    end

  fun pointSub (p1 : point, p2 : point) : t =
    let
      val u1 = #unit p1
      val deltaU = Unit.deltaOf u1
      val p2InU1 = pointTo (p2, u1)
    in
      make (S.sub (#value p1, #value p2InU1), deltaU)
    end

  fun pointCompare (p1 : point, p2 : point) : order =
    let
      val p2InU1 = pointTo (p2, #unit p1)
    in
      S.compare (#value p1, #value p2InU1)
    end

  fun pointToLinear (p : point) : t =
    if isAffineLike (#unit p) then
      UnitError.fail (UnitError.AffineScaleError,
        "Cannot convert affine point in " ^ Unit.symbol (#unit p) ^ " to linear quantity")
    else
      make (#value p, #unit p)

  (* ---- Mixed-Unit Decomposition & Composition ---- *)

  fun decompose (q : t, targets : Unit.t list) : t list =
    if List.null targets then
      UnitError.fail (UnitError.InvalidArgument, "Quantity.decompose requires at least one target unit")
    else
      let
        val () = ensureLinearUnit ("Quantity.decompose", #unit q)
        val () =
          List.app (fn dst =>
            (ensureLinearUnit ("Quantity.decompose", dst);
             if not (Unit.isCompatible (#unit q, dst)) then
               raiseDimOrKind (Unit.dimension (#unit q), Unit.dimension dst)
             else ())) targets
        fun loop (_, []) = []
          | loop (rem, [last]) = [to (rem, last)]
          | loop (rem, dst :: rest) =
              let
                val inDst = to (rem, dst)
                val r = S.toReal (#value inDst)
                val wholeReal = Real.realTrunc r
                val wholeScalar =
                  case Rational.fromRealExact wholeReal of
                    SOME wq =>
                      (case S.fromRationalOpt wq of
                        SOME ws => ws
                      | NONE => S.fromReal wholeReal)
                  | NONE => S.fromReal wholeReal
                val wholeQty = make (wholeScalar, dst)
                val rem' = sub (rem, wholeQty)
              in
                wholeQty :: loop (rem', rest)
              end
      in
        loop (q, targets)
      end

  fun compose (parts : t list, dst : Unit.t) : t =
    let
      val () = ensureLinearUnit ("Quantity.compose", dst)
    in
      List.foldl (fn (part, acc) => add (acc, part)) (make (S.zero, dst)) parts
    end
end
