(* Unit-checked N-dimensional tensors pairing a single `Unit.t` with any
   `lib/tensor` unboxed or exact `'a Tensor.t`, enforcing dimensional safety
   across broadcasting, contractions (`matmul`, `dot`, `einsum`), reductions,
   and BLAS/LAPACK solvers.

   Implements: UNIT_TENSOR *)
structure UnitTensor :> UNIT_TENSOR =
struct
  type 'a t = {
    tensor : 'a Tensor.t,
    unit : Unit.t
  }

  type f64 = real t
  type f32 = Real32.real t
  type c128 = TensorDtype.complex128 t
  type q_t = Rational.t t

  (* ---- Internal Helpers ---- *)

  val radUnit = Unit.baseUnit {name = "radian", symbol = "rad", dim = Dimension.angle}

  val maxExactIntRealInf : IntInf.int = IntInf.fromLarge 9007199254740992

  fun compileLinearScale (scale : Unit.factor) : real -> real =
    case scale of
      Unit.ExactFactor {rat, piExp} =>
        if Rational.isZero piExp
           andalso Rational.num rat = 1
           andalso Rational.den rat <= maxExactIntRealInf then
          let
            val denR = Real.fromLargeInt (Rational.den rat)
          in
            if Real.== (denR, 1.0) then (fn x => x)
            else (fn x => x / denR)
          end
        else
          let val s = Unit.factorToReal scale
          in fn x => s * x end
    | Unit.MeasuredFactor _ =>
        let val s = Unit.factorToReal scale
        in fn x => s * x end

  fun ensureLinearUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " does not accept affine unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " does not accept affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)

  fun ensurePlainDimensionless (opName : string, d : Dimension.t) : unit =
    if Dimension.isPlainDimensionless d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires plain dimensionless tensor, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires dimensionless tensor, got " ^ Dimension.toString d)

  fun ensureAngleOrPlain (opName : string, d : Dimension.t) : unit =
    if Dimension.isAngle d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires angle or plain dimensionless tensor, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires angle tensor, got " ^ Dimension.toString d)

  fun isExactOne (f : Unit.factor) : bool =
    case Unit.factorToRationalOpt f of
      SOME q => q = Rational.one
    | NONE => false

  fun powPosReal (x : real, e : IntInf.int) : real =
    let
      fun loop (b, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if IntInf.mod (k, 2) = 1 then acc * b else acc
            val k' = IntInf.div (k, 2)
          in
            if k' = 0 then acc' else loop (b * b, k', acc')
          end
    in
      loop (x, e, 1.0)
    end

  fun powIntReal (x : real, n : int) : real =
    if n = 0 then 1.0
    else if n > 0 then powPosReal (x, IntInf.fromInt n)
    else 1.0 / powPosReal (x, IntInf.~ (IntInf.fromInt n))

  (* ---- Construction & Inspection ---- *)

  fun make (tensor : 'a Tensor.t, u : Unit.t) : 'a t =
    let
      val () = ensureLinearUnit ("UnitTensor.make", u)
    in
      {tensor = tensor, unit = u}
    end

  fun fromScalar (q : Quantity.t) : f64 =
    make (Tensor.scalar TensorDtype.f64 (Quantity.value q), Quantity.unit q)

  fun fromQuantityVec (v : QuantityVec.t) : f64 =
    let
      val rv = QuantityVec.toVector v
    in
      make (Tensor.fromRealVector ([RealVector.length rv], rv), QuantityVec.unit v)
    end

  fun toQuantityVec (t : f64) : QuantityVec.t =
    if Tensor.rank (#tensor t) <> 1 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitTensor.toQuantityVec requires a rank-1 tensor, got rank "
        ^ Int.toString (Tensor.rank (#tensor t)))
    else
      QuantityVec.fromVector (Tensor.toRealVector (#tensor t), #unit t)

  fun values (t : 'a t) : 'a Tensor.t = #tensor t

  fun unit (t : 'a t) : Unit.t = #unit t

  fun dimension (t : 'a t) : Dimension.t = Unit.dimension (#unit t)

  fun shape (t : 'a t) : int list = Tensor.shape (#tensor t)

  fun rank (t : 'a t) : int = Tensor.rank (#tensor t)

  fun size (t : 'a t) : int = Tensor.size (#tensor t)

  (* ---- Conversions & Shape Views ---- *)

  fun convertWith (policy : UnitConvert.policy) (t : f64, dst : Unit.t) : f64 =
    let
      val () = ensureLinearUnit ("UnitTensor.convert", dst)
    in
      if Unit.sameUnit (#unit t, dst) then t
      else
        let
          val pl = UnitConvert.plan {src = #unit t, dst = dst, policy = policy}
          val tensor' =
            case pl of
              UnitConvert.ConvLinear {scale} =>
                if isExactOne scale then #tensor t
                else
                  let
                    val applyScale = compileLinearScale scale
                  in
                    Tensor.map TensorDtype.f64 applyScale (#tensor t)
                  end
            | UnitConvert.ConvAffine {scale, offset} =>
                let
                  val applyScale = compileLinearScale scale
                  val oVal = Unit.factorToReal offset
                in
                  Tensor.map TensorDtype.f64 (fn x => applyScale x + oVal) (#tensor t)
                end
            | UnitConvert.ConvNonLinear {forward, ...} =>
                Tensor.map TensorDtype.f64 forward (#tensor t)
        in
          {tensor = tensor', unit = dst}
        end
    end

  fun convert (t : f64, dst : Unit.t) : f64 =
    convertWith UnitConvert.defaultPolicy (t, dst)

  fun convertF32 (t : f32, dst : Unit.t) : f32 =
    let
      val () = ensureLinearUnit ("UnitTensor.convertF32", dst)
    in
      if Unit.sameUnit (#unit t, dst) then t
      else
        let
          val pl = UnitConvert.plan {src = #unit t, dst = dst, policy = UnitConvert.defaultPolicy}
          val tensor' =
            case pl of
              UnitConvert.ConvLinear {scale} =>
                if isExactOne scale then #tensor t
                else
                  let
                    val applyScale = compileLinearScale scale
                  in
                    Tensor.map TensorDtype.f32
                      (fn x => Real32.fromLarge IEEEReal.TO_NEAREST (applyScale (Real32.toLarge x)))
                      (#tensor t)
                  end
            | UnitConvert.ConvAffine {scale, offset} =>
                let
                  val applyScale = compileLinearScale scale
                  val oVal = Unit.factorToReal offset
                in
                  Tensor.map TensorDtype.f32
                    (fn x => Real32.fromLarge IEEEReal.TO_NEAREST (applyScale (Real32.toLarge x) + oVal))
                    (#tensor t)
                end
            | UnitConvert.ConvNonLinear {forward, ...} =>
                Tensor.map TensorDtype.f32
                  (fn x => Real32.fromLarge IEEEReal.TO_NEAREST (forward (Real32.toLarge x)))
                  (#tensor t)
        in
          {tensor = tensor', unit = dst}
        end
    end

  fun convertExact (t : q_t, dst : Unit.t) : q_t =
    let
      val () = ensureLinearUnit ("UnitTensor.convertExact", dst)
    in
      if Unit.sameUnit (#unit t, dst) then t
      else
        let
          val pl = UnitConvert.plan {src = #unit t, dst = dst, policy = UnitConvert.defaultPolicy}
        in
          case pl of
            UnitConvert.ConvLinear {scale} =>
              (case Unit.factorToRationalOpt scale of
                SOME qScale =>
                  if qScale = Rational.one then {tensor = #tensor t, unit = dst}
                  else
                    {
                      tensor = Tensor.map TensorDtype.rational (fn x => Rational.* (x, qScale)) (#tensor t),
                      unit = dst
                    }
              | NONE =>
                  UnitError.fail (UnitError.NonExactConversion,
                    "UnitTensor.convertExact requires an exact rational conversion factor"))
          | _ =>
              UnitError.fail (UnitError.NonExactConversion,
                "UnitTensor.convertExact requires an exact linear conversion")
        end
    end

  fun toBase (reg : UnitRegistry.t, t : f64) : f64 =
    convert (t, UnitConvert.toBaseUnit (reg, #unit t))

  fun reshape (t : 'a t, shp : int list) : 'a t =
    {tensor = Tensor.reshape (#tensor t, shp), unit = #unit t}

  fun transpose (t : 'a t) : 'a t =
    {tensor = Tensor.transpose (#tensor t), unit = #unit t}

  fun slice (t : 'a t, items : Tensor.slice_item list) : 'a t =
    {tensor = Tensor.slice (#tensor t, items), unit = #unit t}

  (* ---- Broadcasted Elementwise Arithmetic & Elementary Functions ---- *)

  fun add (a : f64, b : f64) : f64 =
    let
      val bInA = convert (b, #unit a)
    in
      {tensor = Tensor.add (#tensor a, #tensor bInA), unit = #unit a}
    end

  fun sub (a : f64, b : f64) : f64 =
    let
      val bInA = convert (b, #unit a)
    in
      {tensor = Tensor.sub (#tensor a, #tensor bInA), unit = #unit a}
    end

  fun mul (a : f64, b : f64) : f64 =
    {
      tensor = Tensor.mul (#tensor a, #tensor b),
      unit = Unit.mul (#unit a, #unit b)
    }

  fun divOp (a : f64, b : f64) : f64 =
    {
      tensor = Tensor.div (#tensor a, #tensor b),
      unit = Unit.divOp (#unit a, #unit b)
    }

  fun scale (k : real, t : f64) : f64 =
    {tensor = Blas.scal (k, #tensor t), unit = #unit t}

  fun neg (t : f64) : f64 =
    {tensor = Tensor.neg (#tensor t), unit = #unit t}

  fun abs (t : f64) : f64 =
    {tensor = Tensor.abs (#tensor t), unit = #unit t}

  fun pow (t : f64, n : int) : f64 =
    let
      val u' = Unit.pow (#unit t, n)
      val tensor' =
        if n = 1 then #tensor t
        else Tensor.map TensorDtype.f64 (fn x => powIntReal (x, n)) (#tensor t)
    in
      {tensor = tensor', unit = u'}
    end

  fun sqrt (t : f64) : f64 =
    let
      val u' = Unit.powRat (#unit t, Rational.make (1, 2))
    in
      {tensor = Tensor.sqrt (#tensor t), unit = u'}
    end

  fun powRat (t : f64, q : Rational.t) : f64 =
    let
      val u' = Unit.powRat (#unit t, q)
    in
      if Rational.isInt q then
        pow (t, IntInf.toInt (Rational.num q))
      else if q = Rational.make (1, 2) then
        {tensor = Tensor.sqrt (#tensor t), unit = u'}
      else
        let
          val r = Rational.toReal q
          val oddDen = IntInf.mod (Rational.den q, 2) = 1
          val oddNum = IntInf.mod (IntInf.abs (Rational.num q), 2) = 1
          fun eval x =
            if x < 0.0 andalso oddDen then
              let val mag = Math.pow (~x, r)
              in if oddNum then ~mag else mag end
            else
              Math.pow (x, r)
        in
          {tensor = Tensor.map TensorDtype.f64 eval (#tensor t), unit = u'}
        end
    end

  fun sin (t : f64) : f64 =
    let
      val () = ensureAngleOrPlain ("UnitTensor.sin", dimension t)
      val tRad = convert (t, radUnit)
    in
      {tensor = Tensor.sin (#tensor tRad), unit = Unit.dimensionless}
    end

  fun cos (t : f64) : f64 =
    let
      val () = ensureAngleOrPlain ("UnitTensor.cos", dimension t)
      val tRad = convert (t, radUnit)
    in
      {tensor = Tensor.cos (#tensor tRad), unit = Unit.dimensionless}
    end

  fun exp (t : f64) : f64 =
    let
      val () = ensurePlainDimensionless ("UnitTensor.exp", dimension t)
      val t1 = convert (t, Unit.dimensionless)
    in
      {tensor = Tensor.exp (#tensor t1), unit = Unit.dimensionless}
    end

  fun ln (t : f64) : f64 =
    let
      val () = ensurePlainDimensionless ("UnitTensor.ln", dimension t)
      val t1 = convert (t, Unit.dimensionless)
    in
      {tensor = Tensor.ln (#tensor t1), unit = Unit.dimensionless}
    end

  (* ---- Linear Algebra, Contractions & Reductions ---- *)

  fun matmul (a : f64, b : f64) : f64 =
    {
      tensor = Blas.matmul (#tensor a, #tensor b),
      unit = Unit.mul (#unit a, #unit b)
    }

  fun dot (a : f64, b : f64) : Quantity.t =
    let
      val uOut = Unit.mul (#unit a, #unit b)
    in
      Quantity.make (Blas.dot (#tensor a, #tensor b), uOut)
    end

  fun einsum (spec : string, inputs : f64 list) : f64 =
    case inputs of
      [] =>
        UnitError.fail (UnitError.InvalidArgument,
          "UnitTensor.einsum requires at least one input tensor")
    | first :: rest =>
        let
          val uOut =
            List.foldl (fn (t, acc) => Unit.mul (acc, #unit t)) (#unit first) rest
          val rawOut = Einsum.einsum (spec, List.map #tensor inputs)
        in
          {tensor = rawOut, unit = uOut}
        end

  fun sum (t : f64) : Quantity.t =
    Quantity.make (Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (#tensor t)), #unit t)

  fun mean (t : f64) : Quantity.t =
    if Tensor.size (#tensor t) = 0 then
      UnitError.fail (UnitError.InvalidArgument, "UnitTensor.mean on empty tensor")
    else
      Quantity.make (Tensor.item (Tensor.mean {axes = NONE, keepdims = false} (#tensor t)), #unit t)

  fun norm (t : f64, kind : Tensor.norm_kind) : Quantity.t =
    Quantity.make (Tensor.item (Tensor.norm {kind = kind, axes = NONE, keepdims = false} (#tensor t)), #unit t)

  fun solve (a : f64, b : f64) : f64 =
    let
      val uOut = Unit.divOp (#unit b, #unit a)
    in
      {tensor = Lapack.solve (#tensor a, #tensor b), unit = uOut}
    end

  fun det (a : f64) : Quantity.t =
    case Tensor.shape (#tensor a) of
      [n, m] =>
        if n <> m then
          UnitError.fail (UnitError.InvalidArgument,
            "UnitTensor.det requires a square [n, n] matrix, got ["
            ^ Int.toString n ^ ", " ^ Int.toString m ^ "]")
        else
          let
            val uOut = Unit.pow (#unit a, n)
          in
            if n = 0 then Quantity.make (1.0, uOut)
            else if n = 3 then
              let
                val t = #tensor a
                val a00 = Tensor.get (t, [0, 0])
                val a01 = Tensor.get (t, [0, 1])
                val a02 = Tensor.get (t, [0, 2])
                val a10 = Tensor.get (t, [1, 0])
                val a11 = Tensor.get (t, [1, 1])
                val a12 = Tensor.get (t, [1, 2])
                val a20 = Tensor.get (t, [2, 0])
                val a21 = Tensor.get (t, [2, 1])
                val a22 = Tensor.get (t, [2, 2])
                val d = a00 * (a11 * a22 - a12 * a21)
                      - a01 * (a10 * a22 - a12 * a20)
                      + a02 * (a10 * a21 - a11 * a20)
              in
                if Real.isFinite d then Quantity.make (d, uOut)
                else Quantity.make (Tensor.item (Lapack.det t), uOut)
              end
            else Quantity.make (Tensor.item (Lapack.det (#tensor a)), uOut)
          end
    | _ =>
        UnitError.fail (UnitError.InvalidArgument,
          "UnitTensor.det requires a 2D square matrix, got rank "
          ^ Int.toString (Tensor.rank (#tensor a)))

  fun symEigen (a : f64) : {values : f64, vectors : Tensor.f64} =
    let
      val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} (#tensor a)
    in
      {values = {tensor = values, unit = #unit a}, vectors = vectors}
    end
end
