(* Unit-aware forward-mode (`Dual`) and reverse-mode (`Autograd` tape)
   automatic differentiation automatically computing exact derivative units
   `d(y)/d(x) : unit(y) / unit(x)` and second-derivative units
   `d^2(y)/(d(x1) d(x2)) : unit(y) / (unit(x1) * unit(x2))`.

   Implements: UNIT_AUTOGRAD *)
structure UnitAutograd :> UNIT_AUTOGRAD =
struct
  type dual_qty = {
    dual : Dual.t,
    primalUnit : Unit.t,
    seedUnit : Unit.t option
  }

  type hyper_qty = {
    hyper : Dual.hyper,
    primalUnit : Unit.t,
    seed1Unit : Unit.t option,
    seed2Unit : Unit.t option
  }

  type var_qty = {
    var : Autograd.f64,
    unit : Unit.t
  }

  (* ---- Internal Helpers ---- *)

  val radUnit = Unit.baseUnit {name = "radian", symbol = "rad", dim = Dimension.angle}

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

  fun ensureFiniteReal (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " received non-finite value")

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

  fun linearScaleFactor (opName : string, src : Unit.t, dst : Unit.t) : real =
    if Unit.sameUnit (src, dst) then 1.0
    else
      case UnitConvert.plan {src = src, dst = dst, policy = UnitConvert.defaultPolicy} of
        UnitConvert.ConvLinear {scale} => Unit.factorToReal scale
      | _ =>
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " requires linear unit conversion between "
            ^ Unit.symbol src ^ " and " ^ Unit.symbol dst)

  fun combineSeed (opName : string, s1 : Unit.t option, s2 : Unit.t option)
      : Unit.t option * real =
    case (s1, s2) of
      (NONE, NONE) => (NONE, 1.0)
    | (SOME u, NONE) => (SOME u, 1.0)
    | (NONE, SOME u) => (SOME u, 1.0)
    | (SOME u1, SOME u2) =>
        if Unit.sameUnit (u1, u2) then (SOME u1, 1.0)
        else (SOME u1, linearScaleFactor (opName, u1, u2))

  fun powPosDual (d : Dual.t, e : IntInf.int) : Dual.t =
    let
      fun loop (b, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if IntInf.mod (k, 2) = 1 then Dual.mul (acc, b) else acc
            val k' = IntInf.div (k, 2)
          in
            if k' = 0 then acc' else loop (Dual.mul (b, b), k', acc')
          end
    in
      loop (d, e, Dual.const 1.0)
    end

  fun powDualInt (d : Dual.t, n : int) : Dual.t =
    if n = 0 then Dual.const 1.0
    else if n = 1 then d
    else if n > 1 then powPosDual (d, IntInf.fromInt n)
    else if Real.== (Dual.primal d, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in UnitAutograd.dualPow")
    else
      Dual.divOp (Dual.const 1.0, powPosDual (d, IntInf.~ (IntInf.fromInt n)))

  fun powPosHyper (h : Dual.hyper, e : IntInf.int) : Dual.hyper =
    let
      fun loop (b, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if IntInf.mod (k, 2) = 1 then Dual.hyperMul (acc, b) else acc
            val k' = IntInf.div (k, 2)
          in
            if k' = 0 then acc' else loop (Dual.hyperMul (b, b), k', acc')
          end
    in
      loop (h, e, Dual.hyperConst 1.0)
    end

  fun powHyperInt (h : Dual.hyper, n : int) : Dual.hyper =
    if n = 0 then Dual.hyperConst 1.0
    else if n = 1 then h
    else if n > 1 then powPosHyper (h, IntInf.fromInt n)
    else if Real.== (Dual.hyperPrimal h, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in UnitAutograd.hyperPow")
    else
      Dual.hyperDiv (Dual.hyperConst 1.0, powPosHyper (h, IntInf.~ (IntInf.fromInt n)))

  (* ---- Forward-Mode Scalar Dual Quantities ---- *)

  fun dualVar (q : Quantity.t) : dual_qty =
    let
      val u = Quantity.unit q
      val () = ensureLinearUnit ("UnitAutograd.dualVar", u)
    in
      {dual = Dual.var (Quantity.value q), primalUnit = u, seedUnit = SOME u}
    end

  fun dualConst (q : Quantity.t) : dual_qty =
    let
      val u = Quantity.unit q
      val () = ensureLinearUnit ("UnitAutograd.dualConst", u)
    in
      {dual = Dual.const (Quantity.value q), primalUnit = u, seedUnit = NONE}
    end

  fun dualPrimal (d : dual_qty) : Quantity.t =
    Quantity.make (Dual.primal (#dual d), #primalUnit d)

  fun dualDeriv (d : dual_qty) : Quantity.t =
    case #seedUnit d of
      SOME su => Quantity.make (Dual.tangent (#dual d), Unit.divOp (#primalUnit d, su))
    | NONE => Quantity.make (Dual.tangent (#dual d), #primalUnit d)

  fun dualRaw (d : dual_qty) : Dual.t = #dual d

  fun alignDualForArith (opName : string, a : dual_qty, b : dual_qty)
      : Unit.t option * Dual.t =
    let
      val (seedU, sSeed) = combineSeed (opName, #seedUnit a, #seedUnit b)
      val sPrimal = linearScaleFactor (opName, #primalUnit b, #primalUnit a)
      val db = #dual b
      val bAligned =
        if Real.== (sPrimal, 1.0) andalso Real.== (sSeed, 1.0) then db
        else Dual.make (sPrimal * Dual.primal db, sPrimal * sSeed * Dual.tangent db)
    in
      (seedU, bAligned)
    end

  fun dualAdd (a : dual_qty, b : dual_qty) : dual_qty =
    let
      val (seedU, bAligned) = alignDualForArith ("UnitAutograd.dualAdd", a, b)
    in
      {dual = Dual.add (#dual a, bAligned), primalUnit = #primalUnit a, seedUnit = seedU}
    end

  fun dualSub (a : dual_qty, b : dual_qty) : dual_qty =
    let
      val (seedU, bAligned) = alignDualForArith ("UnitAutograd.dualSub", a, b)
    in
      {dual = Dual.sub (#dual a, bAligned), primalUnit = #primalUnit a, seedUnit = seedU}
    end

  fun dualMul (a : dual_qty, b : dual_qty) : dual_qty =
    let
      val (seedU, sSeed) = combineSeed ("UnitAutograd.dualMul", #seedUnit a, #seedUnit b)
      val db = #dual b
      val bAligned =
        if Real.== (sSeed, 1.0) then db
        else Dual.make (Dual.primal db, sSeed * Dual.tangent db)
    in
      {
        dual = Dual.mul (#dual a, bAligned),
        primalUnit = Unit.mul (#primalUnit a, #primalUnit b),
        seedUnit = seedU
      }
    end

  fun dualDiv (a : dual_qty, b : dual_qty) : dual_qty =
    let
      val bp = Dual.primal (#dual b)
    in
      if not (Real.isFinite bp) then
        UnitError.fail (UnitError.Overflow, "Non-finite denominator in UnitAutograd.dualDiv")
      else if Real.== (bp, 0.0) then
        UnitError.fail (UnitError.Overflow, "Division by zero in UnitAutograd.dualDiv")
      else
        let
          val (seedU, sSeed) = combineSeed ("UnitAutograd.dualDiv", #seedUnit a, #seedUnit b)
          val db = #dual b
          val bAligned =
            if Real.== (sSeed, 1.0) then db
            else Dual.make (Dual.primal db, sSeed * Dual.tangent db)
        in
          {
            dual = Dual.divOp (#dual a, bAligned),
            primalUnit = Unit.divOp (#primalUnit a, #primalUnit b),
            seedUnit = seedU
          }
        end
    end

  fun dualScale (k : real, d : dual_qty) : dual_qty =
    let
      val fk = ensureFiniteReal ("UnitAutograd.dualScale", k)
    in
      {dual = Dual.scale (fk, #dual d), primalUnit = #primalUnit d, seedUnit = #seedUnit d}
    end

  fun dualNeg (d : dual_qty) : dual_qty =
    {dual = Dual.neg (#dual d), primalUnit = #primalUnit d, seedUnit = #seedUnit d}

  fun dualPow (d : dual_qty, n : int) : dual_qty =
    let
      val u' = Unit.pow (#primalUnit d, n)
    in
      {dual = powDualInt (#dual d, n), primalUnit = u', seedUnit = #seedUnit d}
    end

  fun dualSqrt (d : dual_qty) : dual_qty =
    let
      val x = Dual.primal (#dual d)
    in
      if not (Real.isFinite x) then
        UnitError.fail (UnitError.Overflow,
          "Non-finite quantity in UnitAutograd.dualSqrt")
      else if x < 0.0 then
        UnitError.fail (UnitError.InvalidArgument,
          "Square root of negative quantity in UnitAutograd.dualSqrt")
      else
        let
          val u' = Unit.powRat (#primalUnit d, Rational.make (1, 2))
          val d' =
            if Real.== (x, 0.0) andalso Real.== (Dual.tangent (#dual d), 0.0) then
              Dual.const 0.0
            else
              Dual.sqrt (#dual d)
        in
          {dual = d', primalUnit = u', seedUnit = #seedUnit d}
        end
    end

  fun dualSin (d : dual_qty) : dual_qty =
    let
      val () = ensureAngleOrPlain ("UnitAutograd.dualSin", Unit.dimension (#primalUnit d))
      val s = linearScaleFactor ("UnitAutograd.dualSin", #primalUnit d, radUnit)
      val dRad = if Real.== (s, 1.0) then #dual d else Dual.scale (s, #dual d)
    in
      {dual = Dual.sin dRad, primalUnit = Unit.dimensionless, seedUnit = #seedUnit d}
    end

  fun dualCos (d : dual_qty) : dual_qty =
    let
      val () = ensureAngleOrPlain ("UnitAutograd.dualCos", Unit.dimension (#primalUnit d))
      val s = linearScaleFactor ("UnitAutograd.dualCos", #primalUnit d, radUnit)
      val dRad = if Real.== (s, 1.0) then #dual d else Dual.scale (s, #dual d)
    in
      {dual = Dual.cos dRad, primalUnit = Unit.dimensionless, seedUnit = #seedUnit d}
    end

  fun dualExp (d : dual_qty) : dual_qty =
    let
      val () = ensurePlainDimensionless ("UnitAutograd.dualExp", Unit.dimension (#primalUnit d))
      val s = linearScaleFactor ("UnitAutograd.dualExp", #primalUnit d, Unit.dimensionless)
      val d1 = if Real.== (s, 1.0) then #dual d else Dual.scale (s, #dual d)
    in
      {dual = Dual.exp d1, primalUnit = Unit.dimensionless, seedUnit = #seedUnit d}
    end

  fun dualLn (d : dual_qty) : dual_qty =
    let
      val () = ensurePlainDimensionless ("UnitAutograd.dualLn", Unit.dimension (#primalUnit d))
      val s = linearScaleFactor ("UnitAutograd.dualLn", #primalUnit d, Unit.dimensionless)
      val d1 = if Real.== (s, 1.0) then #dual d else Dual.scale (s, #dual d)
      val p = Dual.primal d1
    in
      if not (Real.isFinite p) then
        UnitError.fail (UnitError.Overflow,
          "UnitAutograd.dualLn received non-finite operand")
      else if p <= 0.0 then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitAutograd.dualLn requires strictly positive operand")
      else
        {dual = Dual.ln d1, primalUnit = Unit.dimensionless, seedUnit = #seedUnit d}
    end

  fun diffScalar (f : dual_qty -> dual_qty) (x : Quantity.t)
      : {value : Quantity.t, deriv : Quantity.t} =
    let
      val ux = Quantity.unit x
      val res = f (dualVar x)
      val v = dualPrimal res
      val sSeed =
        case #seedUnit res of
          NONE => 1.0
        | SOME su => linearScaleFactor ("UnitAutograd.diffScalar", ux, su)
      val deriv =
        Quantity.make (sSeed * Dual.tangent (#dual res), Unit.divOp (Quantity.unit v, ux))
    in
      {value = v, deriv = deriv}
    end

  (* ---- Second-Order Hyper-Dual Quantities ---- *)

  fun hyperConst (q : Quantity.t) : hyper_qty =
    let
      val u = Quantity.unit q
      val () = ensureLinearUnit ("UnitAutograd.hyperConst", u)
    in
      {hyper = Dual.hyperConst (Quantity.value q), primalUnit = u, seed1Unit = NONE, seed2Unit = NONE}
    end

  fun hyperScale (k : real, h : hyper_qty) : hyper_qty =
    let
      val fk = ensureFiniteReal ("UnitAutograd.hyperScale", k)
    in
      {
        hyper = Dual.hyperScale (fk, #hyper h),
        primalUnit = #primalUnit h,
        seed1Unit = #seed1Unit h,
        seed2Unit = #seed2Unit h
      }
    end

  fun hyperNeg (h : hyper_qty) : hyper_qty =
    {
      hyper = Dual.hyperNeg (#hyper h),
      primalUnit = #primalUnit h,
      seed1Unit = #seed1Unit h,
      seed2Unit = #seed2Unit h
    }

  fun alignHyperSeeds (opName : string, a : hyper_qty, b : hyper_qty)
      : Unit.t option * Unit.t option * Dual.hyper =
    let
      val (s1, c1) = combineSeed (opName, #seed1Unit a, #seed1Unit b)
      val (s2, c2) = combineSeed (opName, #seed2Unit a, #seed2Unit b)
      val hb = #hyper b
      val bAligned =
        if Real.== (c1, 1.0) andalso Real.== (c2, 1.0) then hb
        else
          Dual.hyperMake {
            primal = Dual.hyperPrimal hb,
            d1 = c1 * Dual.hyperD1 hb,
            d2 = c2 * Dual.hyperD2 hb,
            d12 = c1 * c2 * Dual.hyperD12 hb
          }
    in
      (s1, s2, bAligned)
    end

  fun hyperAdd (a : hyper_qty, b : hyper_qty) : hyper_qty =
    let
      val (s1, s2, bAligned) = alignHyperSeeds ("UnitAutograd.hyperAdd", a, b)
      val sPrimal = linearScaleFactor ("UnitAutograd.hyperAdd", #primalUnit b, #primalUnit a)
      val bScaled =
        if Real.== (sPrimal, 1.0) then bAligned else Dual.hyperScale (sPrimal, bAligned)
    in
      {
        hyper = Dual.hyperAdd (#hyper a, bScaled),
        primalUnit = #primalUnit a,
        seed1Unit = s1,
        seed2Unit = s2
      }
    end

  fun hyperSub (a : hyper_qty, b : hyper_qty) : hyper_qty =
    let
      val (s1, s2, bAligned) = alignHyperSeeds ("UnitAutograd.hyperSub", a, b)
      val sPrimal = linearScaleFactor ("UnitAutograd.hyperSub", #primalUnit b, #primalUnit a)
      val bScaled =
        if Real.== (sPrimal, 1.0) then bAligned else Dual.hyperScale (sPrimal, bAligned)
    in
      {
        hyper = Dual.hyperSub (#hyper a, bScaled),
        primalUnit = #primalUnit a,
        seed1Unit = s1,
        seed2Unit = s2
      }
    end

  fun hyperMul (a : hyper_qty, b : hyper_qty) : hyper_qty =
    let
      val (s1, s2, bAligned) = alignHyperSeeds ("UnitAutograd.hyperMul", a, b)
    in
      {
        hyper = Dual.hyperMul (#hyper a, bAligned),
        primalUnit = Unit.mul (#primalUnit a, #primalUnit b),
        seed1Unit = s1,
        seed2Unit = s2
      }
    end

  fun hyperDiv (a : hyper_qty, b : hyper_qty) : hyper_qty =
    let
      val bp = Dual.hyperPrimal (#hyper b)
    in
      if not (Real.isFinite bp) then
        UnitError.fail (UnitError.Overflow, "Non-finite denominator in UnitAutograd.hyperDiv")
      else if Real.== (bp, 0.0) then
        UnitError.fail (UnitError.Overflow, "Division by zero in UnitAutograd.hyperDiv")
      else
        let
          val (s1, s2, bAligned) = alignHyperSeeds ("UnitAutograd.hyperDiv", a, b)
        in
          {
            hyper = Dual.hyperDiv (#hyper a, bAligned),
            primalUnit = Unit.divOp (#primalUnit a, #primalUnit b),
            seed1Unit = s1,
            seed2Unit = s2
          }
        end
    end

  fun hyperPow (h : hyper_qty, n : int) : hyper_qty =
    let
      val u' = Unit.pow (#primalUnit h, n)
    in
      {
        hyper = powHyperInt (#hyper h, n),
        primalUnit = u',
        seed1Unit = #seed1Unit h,
        seed2Unit = #seed2Unit h
      }
    end

  fun hyperSqrt (h : hyper_qty) : hyper_qty =
    let
      val hr = #hyper h
      val x = Dual.hyperPrimal hr
    in
      if not (Real.isFinite x) then
        UnitError.fail (UnitError.Overflow,
          "Non-finite quantity in UnitAutograd.hyperSqrt")
      else if x < 0.0 then
        UnitError.fail (UnitError.InvalidArgument,
          "Square root of negative quantity in UnitAutograd.hyperSqrt")
      else
        let
          val u' = Unit.powRat (#primalUnit h, Rational.make (1, 2))
          val h' =
            if Real.== (x, 0.0)
               andalso Real.== (Dual.hyperD1 hr, 0.0)
               andalso Real.== (Dual.hyperD2 hr, 0.0)
               andalso Real.== (Dual.hyperD12 hr, 0.0)
            then Dual.hyperConst 0.0
            else Dual.hyperSqrt hr
        in
          {
            hyper = h',
            primalUnit = u',
            seed1Unit = #seed1Unit h,
            seed2Unit = #seed2Unit h
          }
        end
    end

  fun hyperSin (h : hyper_qty) : hyper_qty =
    let
      val () = ensureAngleOrPlain ("UnitAutograd.hyperSin", Unit.dimension (#primalUnit h))
      val s = linearScaleFactor ("UnitAutograd.hyperSin", #primalUnit h, radUnit)
      val hRad = if Real.== (s, 1.0) then #hyper h else Dual.hyperScale (s, #hyper h)
    in
      {
        hyper = Dual.hyperSin hRad,
        primalUnit = Unit.dimensionless,
        seed1Unit = #seed1Unit h,
        seed2Unit = #seed2Unit h
      }
    end

  fun hyperCos (h : hyper_qty) : hyper_qty =
    let
      val () = ensureAngleOrPlain ("UnitAutograd.hyperCos", Unit.dimension (#primalUnit h))
      val s = linearScaleFactor ("UnitAutograd.hyperCos", #primalUnit h, radUnit)
      val hRad = if Real.== (s, 1.0) then #hyper h else Dual.hyperScale (s, #hyper h)
    in
      {
        hyper = Dual.hyperCos hRad,
        primalUnit = Unit.dimensionless,
        seed1Unit = #seed1Unit h,
        seed2Unit = #seed2Unit h
      }
    end

  fun hyperExp (h : hyper_qty) : hyper_qty =
    let
      val () = ensurePlainDimensionless ("UnitAutograd.hyperExp", Unit.dimension (#primalUnit h))
      val s = linearScaleFactor ("UnitAutograd.hyperExp", #primalUnit h, Unit.dimensionless)
      val h1 = if Real.== (s, 1.0) then #hyper h else Dual.hyperScale (s, #hyper h)
    in
      {
        hyper = Dual.hyperExp h1,
        primalUnit = Unit.dimensionless,
        seed1Unit = #seed1Unit h,
        seed2Unit = #seed2Unit h
      }
    end

  fun hyperLn (h : hyper_qty) : hyper_qty =
    let
      val () = ensurePlainDimensionless ("UnitAutograd.hyperLn", Unit.dimension (#primalUnit h))
      val s = linearScaleFactor ("UnitAutograd.hyperLn", #primalUnit h, Unit.dimensionless)
      val h1 = if Real.== (s, 1.0) then #hyper h else Dual.hyperScale (s, #hyper h)
      val p = Dual.hyperPrimal h1
    in
      if not (Real.isFinite p) then
        UnitError.fail (UnitError.Overflow,
          "UnitAutograd.hyperLn received non-finite operand")
      else if p <= 0.0 then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitAutograd.hyperLn requires strictly positive operand")
      else
        {
          hyper = Dual.hyperLn h1,
          primalUnit = Unit.dimensionless,
          seed1Unit = #seed1Unit h,
          seed2Unit = #seed2Unit h
        }
    end

  fun hyperDiff2 (f : hyper_qty * hyper_qty -> hyper_qty) (x : Quantity.t, y : Quantity.t)
      : {value : Quantity.t, dfDx : Quantity.t, dfDy : Quantity.t, d2fDxDy : Quantity.t} =
    let
      val ux = Quantity.unit x
      val uy = Quantity.unit y
      val () = ensureLinearUnit ("UnitAutograd.hyperDiff2", ux)
      val () = ensureLinearUnit ("UnitAutograd.hyperDiff2", uy)
      val hx : hyper_qty = {
        hyper = Dual.hyperMake {primal = Quantity.value x, d1 = 1.0, d2 = 0.0, d12 = 0.0},
        primalUnit = ux,
        seed1Unit = SOME ux,
        seed2Unit = NONE
      }
      val hy : hyper_qty = {
        hyper = Dual.hyperMake {primal = Quantity.value y, d1 = 0.0, d2 = 1.0, d12 = 0.0},
        primalUnit = uy,
        seed1Unit = NONE,
        seed2Unit = SOME uy
      }
      val res = f (hx, hy)
      val uRes = #primalUnit res
      val hr = #hyper res
      val c1 =
        case #seed1Unit res of
          NONE => 1.0
        | SOME su1 => linearScaleFactor ("UnitAutograd.hyperDiff2", ux, su1)
      val c2 =
        case #seed2Unit res of
          NONE => 1.0
        | SOME su2 => linearScaleFactor ("UnitAutograd.hyperDiff2", uy, su2)
    in
      {
        value = Quantity.make (Dual.hyperPrimal hr, uRes),
        dfDx = Quantity.make (c1 * Dual.hyperD1 hr, Unit.divOp (uRes, ux)),
        dfDy = Quantity.make (c2 * Dual.hyperD2 hr, Unit.divOp (uRes, uy)),
        d2fDxDy = Quantity.make (c1 * c2 * Dual.hyperD12 hr, Unit.divOp (uRes, Unit.mul (ux, uy)))
      }
    end

  (* ---- Reverse-Mode Traced Unit Tensors ---- *)

  fun varFromTensor (tape : Autograd.tape) (ut : UnitTensor.f64) : var_qty =
    {var = Autograd.variable tape (UnitTensor.values ut), unit = UnitTensor.unit ut}

  fun varConst (ut : UnitTensor.f64) : var_qty =
    {var = Autograd.const (UnitTensor.values ut), unit = UnitTensor.unit ut}

  fun varPrimal (v : var_qty) : UnitTensor.f64 =
    UnitTensor.make (Autograd.primal (#var v), #unit v)

  fun varUnit (v : var_qty) : Unit.t = #unit v

  fun alignVarB (opName : string, targetUnit : Unit.t, b : var_qty) : Autograd.f64 =
    let
      val s = linearScaleFactor (opName, #unit b, targetUnit)
    in
      if Real.== (s, 1.0) then #var b
      else Autograd.scale (s, #var b)
    end

  fun varAdd (a : var_qty, b : var_qty) : var_qty =
    {var = Autograd.add (#var a, alignVarB ("UnitAutograd.varAdd", #unit a, b)), unit = #unit a}

  fun varSub (a : var_qty, b : var_qty) : var_qty =
    {var = Autograd.sub (#var a, alignVarB ("UnitAutograd.varSub", #unit a, b)), unit = #unit a}

  fun varMul (a : var_qty, b : var_qty) : var_qty =
    {var = Autograd.mul (#var a, #var b), unit = Unit.mul (#unit a, #unit b)}

  fun varDiv (a : var_qty, b : var_qty) : var_qty =
    {var = Autograd.divOp (#var a, #var b), unit = Unit.divOp (#unit a, #unit b)}

  fun varMatmul (a : var_qty, b : var_qty) : var_qty =
    {var = Autograd.matmul (#var a, #var b), unit = Unit.mul (#unit a, #unit b)}

  fun varSum (v : var_qty) : var_qty =
    {var = Autograd.sum {axes = NONE, keepdims = false} (#var v), unit = #unit v}

  fun gradTensor (f : var_qty -> var_qty) (x : UnitTensor.f64)
      : {loss : Quantity.t, grad : UnitTensor.f64} =
    Autograd.withTape (fn tape =>
      let
        val xVar = varFromTensor tape x
        val lossVar = f xVar
        val lossTensor = Autograd.primal (#var lossVar)
        val () =
          if Tensor.size lossTensor <> 1 then
            UnitError.fail (UnitError.InvalidArgument,
              "UnitAutograd.gradTensor requires a scalar (size-1) loss, got size "
              ^ Int.toString (Tensor.size lossTensor))
          else ()
        val () = Autograd.backward tape (#var lossVar)
        val gradT = Autograd.gradOf tape (#var xVar)
        val lossQ = Quantity.make (Tensor.item lossTensor, #unit lossVar)
        val gradU = Unit.divOp (#unit lossVar, UnitTensor.unit x)
      in
        {loss = lossQ, grad = UnitTensor.make (gradT, gradU)}
      end)
end
