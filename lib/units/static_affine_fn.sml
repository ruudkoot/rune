(* Generative functor minting an opaque compile-time affine point/delta pair
   that prevents meaningless point+point addition at compile time while
   allowing point+delta and point-point operations.

   Implements: STATIC_AFFINE_QTY *)
functor StaticAffineFn (
  val pointUnit : Unit.t
  val deltaUnit : Unit.t
) :> STATIC_AFFINE_QTY =
struct
  type dim = unit
  type point = real
  type delta = real

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun ensureValidDeltaUnit (u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          "StaticAffineFn deltaUnit must be linear, got affine unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          "StaticAffineFn deltaUnit must be linear, got logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            "StaticAffineFn deltaUnit must be linear, got affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            "StaticAffineFn deltaUnit must be linear, got special unit " ^ Unit.symbol u)

  fun ensureValidPointUnit (u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ => ()
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then ()
        else
          UnitError.fail (UnitError.LogScaleError,
            "StaticAffineFn pointUnit does not accept special unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          "StaticAffineFn pointUnit does not accept logarithmic unit " ^ Unit.symbol u)

  fun ensureFinite (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

  val () = ensureValidDeltaUnit deltaUnit
  val () = ensureValidPointUnit pointUnit
  val pointDeltaUnit = Unit.deltaOf pointUnit
  val () =
    if Unit.isCompatible (pointDeltaUnit, deltaUnit) then ()
    else if Dimension.sameExponents (Unit.dimension pointDeltaUnit, Unit.dimension deltaUnit) then
      UnitError.fail (UnitError.KindMismatch,
        "StaticAffineFn incompatible quantity kinds: "
        ^ Dimension.toString (Unit.dimension pointDeltaUnit)
        ^ " vs " ^ Dimension.toString (Unit.dimension deltaUnit))
    else
      UnitError.fail (UnitError.DimensionMismatch,
        "StaticAffineFn incompatible dimensions: "
        ^ Dimension.toString (Unit.dimension pointDeltaUnit)
        ^ " vs " ^ Dimension.toString (Unit.dimension deltaUnit))

  val deltaToPointScale =
    UnitConvert.convertRealDelta {src = deltaUnit, dst = pointDeltaUnit, delta = 1.0}
  val pointToDeltaScale =
    UnitConvert.convertRealDelta {src = pointDeltaUnit, dst = deltaUnit, delta = 1.0}
  val unitScale = Unit.sameMagnitude (pointDeltaUnit, deltaUnit)

  val pointUnit = pointUnit
  val deltaUnit = deltaUnit

  fun pointFromCanonical x = ensureFinite ("StaticAffineFn.pointFromCanonical", x)
  fun pointToCanonical p = p

  fun deltaFromCanonical x = ensureFinite ("StaticAffineFn.deltaFromCanonical", x)
  fun deltaToCanonical d = d

  fun pointAdd (p, d) =
    let
      val shift = if unitScale then d else d * deltaToPointScale
    in
      ensureFinite ("StaticAffineFn.pointAdd", p + shift)
    end

  fun pointSub (p1, p2) =
    let
      val diff = p1 - p2
      val scaled = if unitScale then diff else diff * pointToDeltaScale
    in
      ensureFinite ("StaticAffineFn.pointSub", scaled)
    end

  fun deltaAdd (a, b) = ensureFinite ("StaticAffineFn.deltaAdd", a + b)
  fun deltaSub (a, b) = ensureFinite ("StaticAffineFn.deltaSub", a - b)
  fun deltaScale (k, d) =
    let
      val _ = ensureFinite ("StaticAffineFn.deltaScale", k)
    in
      ensureFinite ("StaticAffineFn.deltaScale", k * d)
    end

  fun comparePoint (a, b) = Real.compare (a, b)

  fun pointToDyn p = Quantity.point (p, pointUnit)
  fun pointFromDyn p = Quantity.pointValue (Quantity.pointTo (p, pointUnit))

  fun deltaToDyn d = Quantity.make (d, deltaUnit)
  fun deltaFromDyn q = Quantity.valueIn (q, deltaUnit)
end
