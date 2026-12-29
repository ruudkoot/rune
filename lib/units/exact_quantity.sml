(* Arbitrary-precision exact rational physical quantities (`QuantityFn`
   instantiated over `Rational.t` with exact conversion enforcement).

   Implements: QUANTITY_POLY *)
structure ExactQuantity :> QUANTITY_POLY where type scalar = Rational.t =
let
  fun intInfBitLen (x : IntInf.int) : int =
    let
      val ax = IntInf.abs x
    in
      if ax = 0 then 0 else IntInf.log2 ax + 1
    end

  fun cmpPow (x : IntInf.int, b : IntInf.int, target : IntInf.int) : order =
    let
      fun loop (base, e, acc) =
        if e = 0 then IntInf.compare (acc, target)
        else
          let
            val acc' = if IntInf.mod (e, 2) = 1 then IntInf.* (acc, base) else acc
          in
            if acc' > target then GREATER
            else
              let
                val e' = IntInf.div (e, 2)
              in
                if e' = 0 then IntInf.compare (acc', target)
                else
                  let
                    val b2 = IntInf.* (base, base)
                  in
                    if b2 > target then GREATER
                    else loop (b2, e', acc')
                  end
              end
          end
    in
      loop (x, b, 1)
    end

  fun exactIntRoot (x : IntInf.int, b : IntInf.int) : IntInf.int option =
    if x < 0 orelse b <= 0 then NONE
    else if x = 0 then SOME 0
    else if x = 1 orelse b = 1 then SOME x
    else
      let
        val bl = intInfBitLen x
      in
        if b >= IntInf.fromInt bl then NONE
        else
          let
            val bInt = IntInf.toInt b
            val hiShift = Word.fromInt ((bl + bInt - 1) div bInt)
            val lo0 : IntInf.int = 2
            val hi0 : IntInf.int = IntInf.<< (1, hiShift)
            fun search (lo, hi) =
              if lo > hi then NONE
              else
                let
                  val mid = IntInf.div (IntInf.+ (lo, hi), 2)
                in
                  case cmpPow (mid, b, x) of
                    EQUAL => SOME mid
                  | LESS => search (IntInf.+ (mid, 1), hi)
                  | GREATER => search (lo, IntInf.- (mid, 1))
                end
          in
            search (lo0, hi0)
          end
      end

  fun rationalRootOpt (q : Rational.t, b : IntInf.int) : Rational.t option =
    if b <= 0 then NONE
    else if b = 1 then SOME q
    else if Rational.isZero q then SOME Rational.zero
    else if Rational.sign q < 0 then
      if IntInf.mod (b, 2) = 0 then NONE
      else
        Option.map Rational.~ (rationalRootOpt (Rational.~ q, b))
    else
      case (exactIntRoot (Rational.num q, b), exactIntRoot (Rational.den q, b)) of
        (SOME rn, SOME rd) => SOME (Rational.make (rn, rd))
      | _ => NONE

  structure RationalScalar : UNIT_SCALAR where type t = Rational.t =
  struct
    type t = Rational.t

    val zero = Rational.zero
    val one = Rational.one
    val fromInt = Rational.fromInt
    fun fromReal x =
      case Rational.fromRealExact x of
        SOME q => q
      | NONE => UnitError.fail (UnitError.Overflow, "Non-finite real cannot convert to Rational.t")
    fun fromRationalOpt q = SOME q
    val toReal = Rational.toReal

    val add = Rational.+
    val sub = Rational.-
    val mul = Rational.*
    fun divOp (a, b) =
      if Rational.isZero b then
        UnitError.fail (UnitError.Overflow, "Division by zero in ExactQuantity")
      else Rational./ (a, b)
    val neg = Rational.~
    val abs = Rational.abs
    fun powInt (x, n) =
      if n < 0 andalso Rational.isZero x then
        UnitError.fail (UnitError.Overflow, "Division by zero in ExactQuantity.pow")
      else Rational.pow (x, n)
    fun powRealOpt _ = NONE
    fun sqrtOpt x = rationalRootOpt (x, 2)
    fun cbrtOpt x = rationalRootOpt (x, 3)
    fun sinOpt _ = NONE
    fun cosOpt _ = NONE
    fun tanOpt _ = NONE
    fun asinOpt _ = NONE
    fun acosOpt _ = NONE
    fun atanOpt _ = NONE
    fun atan2Opt _ = NONE
    fun expOpt _ = NONE
    fun lnOpt _ = NONE
    fun log10Opt _ = NONE
    val compare = Rational.compare
    fun isFinite _ = true
    val toString = Rational.toString
  end

  structure Q = QuantityFn (RationalScalar)
in
struct

  open Q

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun isAffineLike (u : Unit.t) : bool =
    Unit.isAffine u orelse isAffineNegScale (Unit.scale u)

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

  fun to (q : t, dst : Unit.t) : t =
    if Unit.sameUnit (unit q, dst) then q
    else if isAffineLike dst then
      UnitError.fail (UnitError.AffineScaleError,
        "Cannot convert linear ExactQuantity to affine unit " ^ Unit.symbol dst)
    else
      case UnitConvert.convertRationalOpt {src = unit q, dst = dst, value = value q} of
        SOME v' => make (v', dst)
      | NONE =>
          UnitError.fail (UnitError.NonExactConversion,
            "ExactQuantity.to requires exact rational conversion from "
            ^ Unit.symbol (unit q) ^ " to " ^ Unit.symbol dst)

  fun toWith (policy : UnitConvert.policy) (q : t, dst : Unit.t) : t =
    if Unit.sameUnit (unit q, dst) then q
    else if isAffineLike dst then
      UnitError.fail (UnitError.AffineScaleError,
        "Cannot convert linear ExactQuantity to affine unit " ^ Unit.symbol dst)
    else
      case UnitConvert.plan {src = unit q, dst = dst, policy = policy} of
        UnitConvert.ConvLinear {scale} =>
          (case Unit.factorToRationalOpt scale of
            SOME qScale => make (Rational.* (value q, qScale), dst)
          | NONE =>
              UnitError.fail (UnitError.NonExactConversion,
                "ExactQuantity.toWith requires exact rational conversion from "
                ^ Unit.symbol (unit q) ^ " to " ^ Unit.symbol dst))
      | _ =>
          if #kindPolicy policy = Dimension.StrictKinds andalso not (Option.isSome (#context policy)) then
            to (q, dst)
          else
            UnitError.fail (UnitError.NonExactConversion,
              "ExactQuantity.toWith cannot perform non-linear or context real conversion exactly")

  fun valueIn (q : t, dst : Unit.t) : Rational.t =
    value (to (q, dst))

  fun toBase (reg : UnitRegistry.t, q : t) : t =
    to (q, UnitConvert.toBaseUnit (reg, unit q))

  fun toReduced (q : t) : t =
    let
      val {scale, unit = u'} = UnitConvert.toReducedUnit (unit q)
    in
      case Unit.factorToRationalOpt scale of
        SOME qScale => make (Rational.* (value q, qScale), u')
      | NONE =>
          UnitError.fail (UnitError.NonExactConversion,
            "ExactQuantity.toReduced requires exact rational factor")
    end

  fun toPreferred (reg : UnitRegistry.t, q : t) : t =
    case UnitConvert.toPreferredUnit (reg, unit q) of
      SOME dst =>
        if isAffineLike dst then q else to (q, dst)
    | NONE => q

  fun toCompact {binary : bool} (q : t) : t =
    let
      val {value = _, unit = compactU} =
        UnitConvert.toCompactPrefix {
          value = Rational.toReal (value q),
          unit = unit q,
          binary = binary
        }
    in
      if Unit.sameUnit (unit q, compactU) then q
      else to (q, compactU)
    end

  fun inSystem (reg : UnitRegistry.t, sys : UnitRegistry.system, q : t) : t =
    to (q, UnitConvert.inSystem (reg, sys, unit q))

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

  fun add (a : t, b : t) : t =
    let
      val () = ensureLinearUnit ("ExactQuantity.add", unit a)
      val () = ensureLinearUnit ("ExactQuantity.add", unit b)
    in
      make (Rational.+ (value a, value (to (b, unit a))), unit a)
    end

  fun sub (a : t, b : t) : t =
    let
      val () = ensureLinearUnit ("ExactQuantity.sub", unit a)
      val () = ensureLinearUnit ("ExactQuantity.sub", unit b)
    in
      make (Rational.- (value a, value (to (b, unit a))), unit a)
    end

  fun powRat (q : t, r : Rational.t) : t =
    if Rational.isZero r then make (Rational.one, Unit.dimensionless)
    else if Rational.isInt r then
      let
        val u' = Unit.powRat (unit q, r)
        val n = IntInf.toInt (Rational.num r)
      in
        if n < 0 andalso Rational.isZero (value q) then
          UnitError.fail (UnitError.Overflow, "Division by zero in ExactQuantity.powRat")
        else
          make (Rational.pow (value q, n), u')
      end
    else
      let
        val u' = Unit.powRat (unit q, r)
        val a = Rational.num r
        val b = Rational.den r
        val v = value q
      in
        if a < 0 andalso Rational.isZero v then
          UnitError.fail (UnitError.Overflow, "Division by zero in ExactQuantity.powRat")
        else
          case rationalRootOpt (v, b) of
            SOME root => make (Rational.pow (root, IntInf.toInt a), u')
          | NONE =>
              UnitError.fail (UnitError.NonExactConversion,
                "ExactQuantity.powRat: no exact rational " ^ IntInf.toString b
                ^ "-th root of " ^ Rational.toString v)
      end

  fun compare (a : t, b : t) : order =
    Rational.compare (value a, value (to (b, unit a)))

  fun equal (a : t, b : t) : bool =
    Unit.isCompatible (unit a, unit b) andalso compare (a, b) = EQUAL

  fun close {relTol : real, absTol : real} (a : t, b : t) : bool =
    if not (Real.isFinite relTol) orelse relTol < 0.0
       orelse not (Real.isFinite absTol) orelse absTol < 0.0 then
      UnitError.fail (UnitError.InvalidArgument, "Tolerances must be finite and non-negative")
    else
      let
        val bInA = to (b, unit a)
        val va = Rational.toReal (value a)
        val vb = Rational.toReal (value bInA)
        val diff = Real.abs (va - vb)
        val bound = Real.max (absTol, relTol * Real.max (Real.abs va, Real.abs vb))
      in
        Real.isFinite diff andalso diff <= bound
      end

  fun min (a : t, b : t) : t =
    case compare (a, b) of GREATER => to (b, unit a) | _ => a

  fun max (a : t, b : t) : t =
    case compare (a, b) of LESS => to (b, unit a) | _ => a

  fun pointTo (p : point, dst : Unit.t) : point =
    if Unit.sameUnit (pointUnit p, dst) then p
    else
      let
        val () = ensureValidPointUnit ("ExactQuantity.pointTo", dst)
      in
        case UnitConvert.convertRationalOpt {src = pointUnit p, dst = dst, value = pointValue p} of
          SOME v' => point (v', dst)
        | NONE =>
            UnitError.fail (UnitError.NonExactConversion,
              "ExactQuantity.pointTo requires exact rational conversion from "
              ^ Unit.symbol (pointUnit p) ^ " to " ^ Unit.symbol dst)
      end

  fun pointAdd (p : point, d : t) : point =
    let
      val deltaU = Unit.deltaOf (pointUnit p)
      val dInDelta = to (d, deltaU)
    in
      point (Rational.+ (pointValue p, value dInDelta), pointUnit p)
    end

  fun pointSub (p1 : point, p2 : point) : t =
    let
      val u1 = pointUnit p1
      val deltaU = Unit.deltaOf u1
      val p2InU1 = pointTo (p2, u1)
    in
      make (Rational.- (pointValue p1, pointValue p2InU1), deltaU)
    end

  fun pointCompare (p1 : point, p2 : point) : order =
    let
      val p2InU1 = pointTo (p2, pointUnit p1)
    in
      Rational.compare (pointValue p1, pointValue p2InU1)
    end

  fun decompose (q : t, targets : Unit.t list) : t list =
    let
      val parts = UnitConvert.decomposeRational {value = value q, src = unit q, targets = targets}
    in
      List.map (fn (v, u) => make (v, u)) parts
    end

  fun compose (parts : t list, dst : Unit.t) : t =
    let
      val raw = List.map (fn q => (value q, unit q)) parts
    in
      make (UnitConvert.composeRational {parts = raw, dst = dst}, dst)
    end
end
end
