(* Generative functor minting an opaque compile-time linear dimension
   with zero runtime overhead and lossless bridging to dynamic `Quantity.t`.

   Implements: STATIC_DIM_QTY *)
functor StaticDimFn (val unit : Unit.t) :> STATIC_DIM_QTY =
struct
  type dim = unit
  type t = real

  fun ensureLinear (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " requires a linear unit, got affine unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " requires a linear unit, got logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " requires a linear unit, got affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " requires a linear unit, got special unit " ^ Unit.symbol u)

  fun ensureFinite (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

  val () = ensureLinear ("StaticDimFn", unit)

  val canonicalUnit = unit
  val zero = 0.0

  fun fromCanonical x = ensureFinite ("StaticDimFn.fromCanonical", x)
  fun toCanonical q = q

  fun add (a, b) = ensureFinite ("StaticDimFn.add", a + b)
  fun sub (a, b) = ensureFinite ("StaticDimFn.sub", a - b)
  fun neg a = ensureFinite ("StaticDimFn.neg", ~a)
  fun abs a = Real.abs a
  fun scale (k, a) =
    let
      val _ = ensureFinite ("StaticDimFn.scale", k)
    in
      ensureFinite ("StaticDimFn.scale", k * a)
    end

  fun ratio (a, b) =
    if Real.== (b, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in StaticDimFn.ratio")
    else
      ensureFinite ("StaticDimFn.ratio", a / b)

  fun compare (a, b) = Real.compare (a, b)

  fun toDyn q = Quantity.make (q, canonicalUnit)
  fun fromDyn q = Quantity.valueIn (q, canonicalUnit)
end
