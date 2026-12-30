(* Lightweight unboxed `RealVector`-backed bulk physical quantity arrays.

   Stores one shared `Unit.t` per vector with O(1) dimensional checks,
   Neumaier-compensated reductions, and zero `lib/tensor` dependency.

   Implements: QUANTITY_VEC *)
structure QuantityVec :> QUANTITY_VEC =
struct
  type t = {
    vec : RealVector.vector,
    unit : Unit.t
  }

  (* ---- Internal Validation & Compensation Helpers ---- *)

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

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
    else UnitError.fail (UnitError.Overflow, opName ^ " produced or received non-finite value")

  fun neumaierSum (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, s, c) =
        if i >= n then ensureFiniteReal ("QuantityVec.sum", s + c)
        else
          let
            val x = RealVector.sub (v, i)
            val t = s + x
            val c' =
              if Real.abs s >= Real.abs x then c + ((s - t) + x)
              else c + ((x - t) + s)
          in
            loop (i + 1, t, c')
          end
    in
      loop (0, 0.0, 0.0)
    end

  fun neumaierNorm2 (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun findMax (i, m) =
        if i >= n then m
        else findMax (i + 1, Real.max (m, Real.abs (RealVector.sub (v, i))))
      val maxAbs = findMax (0, 0.0)
    in
      if Real.== (maxAbs, 0.0) then 0.0
      else
        let
          fun loop (i, s, c) =
            if i >= n then
              ensureFiniteReal ("QuantityVec.norm2", maxAbs * Math.sqrt (Real.max (0.0, s + c)))
            else
              let
                val r = RealVector.sub (v, i) / maxAbs
                val x = r * r
                val t = s + x
                val c' =
                  if Real.abs s >= Real.abs x then c + ((s - t) + x)
                  else c + ((x - t) + s)
              in
                loop (i + 1, t, c')
              end
        in
          loop (0, 0.0, 0.0)
        end
    end

  fun neumaierRms (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun findMax (i, m) =
        if i >= n then m
        else findMax (i + 1, Real.max (m, Real.abs (RealVector.sub (v, i))))
      val maxAbs = findMax (0, 0.0)
    in
      if n = 0 orelse Real.== (maxAbs, 0.0) then 0.0
      else
        let
          fun loop (i, s, c) =
            if i >= n then
              ensureFiniteReal ("QuantityVec.toCompact",
                maxAbs * Math.sqrt (Real.max (0.0, (s + c) / Real.fromInt n)))
            else
              let
                val r = RealVector.sub (v, i) / maxAbs
                val x = r * r
                val t = s + x
                val c' =
                  if Real.abs s >= Real.abs x then c + ((s - t) + x)
                  else c + ((x - t) + s)
              in
                loop (i + 1, t, c')
              end
        in
          loop (0, 0.0, 0.0)
        end
    end

  fun neumaierMean (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      val nf = Real.fromInt n
    in
      let
        val total = neumaierSum v
      in
        ensureFiniteReal ("QuantityVec.mean", total / nf)
      end
      handle UnitError.Error {code = UnitError.Overflow, ...} =>
        let
          fun findMax (i, m) =
            if i >= n then m
            else findMax (i + 1, Real.max (m, Real.abs (RealVector.sub (v, i))))
          val maxAbs = findMax (0, 0.0)
          fun loop (i, s, c) =
            if i >= n then ensureFiniteReal ("QuantityVec.mean", maxAbs * ((s + c) / nf))
            else
              let
                val x = RealVector.sub (v, i) / maxAbs
                val t = s + x
                val c' =
                  if Real.abs s >= Real.abs x then c + ((s - t) + x)
                  else c + ((x - t) + s)
              in
                loop (i + 1, t, c')
              end
        in
          if Real.== (maxAbs, 0.0) then 0.0 else loop (0, 0.0, 0.0)
        end
    end

  (* ---- Construction & Extraction ---- *)

  fun fromVectorWith (lim : UnitLimits.t) (v : RealVector.vector, u : Unit.t) : t =
    let
      val () = UnitLimits.validate lim
      val () = ensureLinearUnit ("QuantityVec.fromVector", u)
      val n = RealVector.length v
      val () =
        if n > #maxVecLen lim then
          UnitError.fail (UnitError.LimitExceeded,
            "Vector length " ^ Int.toString n
            ^ " exceeds maxVecLen (" ^ Int.toString (#maxVecLen lim) ^ ")")
        else ()
      val () =
        RealVector.app (fn x => ignore (ensureFiniteReal ("QuantityVec.fromVector", x))) v
    in
      {vec = v, unit = u}
    end

  fun fromVector (v : RealVector.vector, u : Unit.t) : t =
    fromVectorWith UnitLimits.default (v, u)

  fun fromList (xs : real list, u : Unit.t) : t =
    let
      val lim = UnitLimits.default
      val () = ensureLinearUnit ("QuantityVec.fromList", u)
      fun checkLen ([], cnt) = cnt
        | checkLen (_ :: rest, cnt) =
            if cnt >= #maxVecLen lim then
              UnitError.fail (UnitError.LimitExceeded,
                "List length exceeds maxVecLen (" ^ Int.toString (#maxVecLen lim) ^ ")")
            else checkLen (rest, cnt + 1)
      val _ = checkLen (xs, 0)
    in
      fromVectorWith lim (RealVector.fromList xs, u)
    end

  fun fromQuantities ([] : Quantity.t list) : t =
        UnitError.fail (UnitError.InvalidArgument,
          "QuantityVec.fromQuantities requires a non-empty list")
    | fromQuantities (q0 :: qs) : t =
        let
          val u0 = Quantity.unit q0
          val () = ensureLinearUnit ("QuantityVec.fromQuantities", u0)
          val vals =
            Quantity.value q0 ::
            List.map (fn q => Quantity.value (Quantity.to (q, u0))) qs
        in
          fromList (vals, u0)
        end

  fun tabulate (n : int, f : int -> real, u : Unit.t) : t =
    let
      val lim = UnitLimits.default
      val () = ensureLinearUnit ("QuantityVec.tabulate", u)
      val () =
        if n < 0 then
          UnitError.fail (UnitError.InvalidArgument, "QuantityVec.tabulate negative length")
        else if n > #maxVecLen lim then
          UnitError.fail (UnitError.LimitExceeded,
            "Vector length " ^ Int.toString n
            ^ " exceeds maxVecLen (" ^ Int.toString (#maxVecLen lim) ^ ")")
        else ()
      val v =
        RealVector.tabulate (n, fn i =>
          ensureFiniteReal ("QuantityVec.tabulate", f i))
    in
      {vec = v, unit = u}
    end

  fun fill (n : int, x : real, u : Unit.t) : t =
    let
      val _ = ensureFiniteReal ("QuantityVec.fill", x)
    in
      tabulate (n, fn _ => x, u)
    end

  fun length (v : t) : int = RealVector.length (#vec v)

  fun unit (v : t) : Unit.t = #unit v

  fun dimension (v : t) : Dimension.t = Unit.dimension (#unit v)

  fun toVector (v : t) : RealVector.vector = #vec v

  fun toList (v : t) : real list =
    RealVector.foldr (op ::) [] (#vec v)

  fun toQuantities (v : t) : Quantity.t vector =
    let
      val u = #unit v
    in
      Vector.tabulate (RealVector.length (#vec v), fn i =>
        Quantity.make (RealVector.sub (#vec v, i), u))
    end

  fun sub (v : t, i : int) : Quantity.t =
    if i < 0 orelse i >= RealVector.length (#vec v) then
      UnitError.fail (UnitError.InvalidArgument,
        "QuantityVec.sub index " ^ Int.toString i ^ " out of bounds")
    else
      Quantity.make (RealVector.sub (#vec v, i), #unit v)

  fun slice (v : t, start : int, len : int) : t =
    let
      val n = RealVector.length (#vec v)
    in
      if start < 0 orelse len < 0 orelse start > n orelse len > n - start then
        UnitError.fail (UnitError.InvalidArgument,
          "QuantityVec.slice bounds (" ^ Int.toString start ^ ", "
          ^ Int.toString len ^ ") invalid for length " ^ Int.toString n)
      else
        {
          vec = RealVectorSlice.vector (RealVectorSlice.slice (#vec v, start, SOME len)),
          unit = #unit v
        }
    end

  (* ---- Conversions ---- *)

  fun convertWith (policy : UnitConvert.policy) (v : t, dst : Unit.t) : t =
    let
      val () = ensureLinearUnit ("QuantityVec.convert", dst)
    in
      if Unit.sameUnit (#unit v, dst) then v
      else
        let
          val pl = UnitConvert.plan {src = #unit v, dst = dst, policy = policy}
          val vec' =
            case pl of
              UnitConvert.ConvLinear {scale} =>
                let
                  val s = Unit.factorToReal scale
                in
                  RealVector.map (fn x => ensureFiniteReal ("QuantityVec.convert", s * x)) (#vec v)
                end
            | UnitConvert.ConvAffine {scale, offset} =>
                let
                  val s = Unit.factorToReal scale
                  val oVal = Unit.factorToReal offset
                in
                  RealVector.map (fn x => ensureFiniteReal ("QuantityVec.convert", s * x + oVal)) (#vec v)
                end
            | UnitConvert.ConvNonLinear {forward, ...} =>
                RealVector.map (fn x => ensureFiniteReal ("QuantityVec.convert", forward x)) (#vec v)
        in
          {vec = vec', unit = dst}
        end
    end

  fun convert (v : t, dst : Unit.t) : t =
    convertWith UnitConvert.defaultPolicy (v, dst)

  fun toBase (reg : UnitRegistry.t, v : t) : t =
    convert (v, UnitConvert.toBaseUnit (reg, #unit v))

  fun toCompact {binary : bool} (v : t) : t =
    let
      val n = RealVector.length (#vec v)
    in
      if n = 0 then v
      else
        let
          val rms = neumaierRms (#vec v)
          val {value = _, unit = compactU} =
            UnitConvert.toCompactPrefix {value = rms, unit = #unit v, binary = binary}
        in
          if Unit.sameUnit (#unit v, compactU) then v
          else convert (v, compactU)
        end
    end

  (* ---- Elementwise Arithmetic & Reductions ---- *)

  fun ensureSameLen (opName : string, a : t, b : t) : int =
    let
      val na = RealVector.length (#vec a)
      val nb = RealVector.length (#vec b)
    in
      if na <> nb then
        UnitError.fail (UnitError.InvalidArgument,
          opName ^ " length mismatch: " ^ Int.toString na ^ " vs " ^ Int.toString nb)
      else na
    end

  fun add (a : t, b : t) : t =
    let
      val n = ensureSameLen ("QuantityVec.add", a, b)
      val bInA = convert (b, #unit a)
      val va = #vec a
      val vb = #vec bInA
      val vec' =
        RealVector.tabulate (n, fn i =>
          ensureFiniteReal ("QuantityVec.add", RealVector.sub (va, i) + RealVector.sub (vb, i)))
    in
      {vec = vec', unit = #unit a}
    end

  fun subVec (a : t, b : t) : t =
    let
      val n = ensureSameLen ("QuantityVec.subVec", a, b)
      val bInA = convert (b, #unit a)
      val va = #vec a
      val vb = #vec bInA
      val vec' =
        RealVector.tabulate (n, fn i =>
          ensureFiniteReal ("QuantityVec.subVec", RealVector.sub (va, i) - RealVector.sub (vb, i)))
    in
      {vec = vec', unit = #unit a}
    end

  fun mulElem (a : t, b : t) : t =
    let
      val n = ensureSameLen ("QuantityVec.mulElem", a, b)
      val u' = Unit.mul (#unit a, #unit b)
      val va = #vec a
      val vb = #vec b
      val vec' =
        RealVector.tabulate (n, fn i =>
          ensureFiniteReal ("QuantityVec.mulElem", RealVector.sub (va, i) * RealVector.sub (vb, i)))
    in
      {vec = vec', unit = u'}
    end

  fun divElem (a : t, b : t) : t =
    let
      val n = ensureSameLen ("QuantityVec.divElem", a, b)
      val u' = Unit.divOp (#unit a, #unit b)
      val va = #vec a
      val vb = #vec b
      val vec' =
        RealVector.tabulate (n, fn i =>
          let
            val d = RealVector.sub (vb, i)
          in
            if Real.== (d, 0.0) then
              UnitError.fail (UnitError.Overflow, "Division by zero in QuantityVec.divElem")
            else
              ensureFiniteReal ("QuantityVec.divElem", RealVector.sub (va, i) / d)
          end)
    in
      {vec = vec', unit = u'}
    end

  fun scale (k : real, v : t) : t =
    let
      val _ = ensureFiniteReal ("QuantityVec.scale", k)
    in
      {
        vec = RealVector.map (fn x => ensureFiniteReal ("QuantityVec.scale", k * x)) (#vec v),
        unit = #unit v
      }
    end

  fun scaleQty (q : Quantity.t, v : t) : t =
    let
      val k = Quantity.value q
      val u' = Unit.mul (Quantity.unit q, #unit v)
    in
      {
        vec = RealVector.map (fn x => ensureFiniteReal ("QuantityVec.scaleQty", k * x)) (#vec v),
        unit = u'
      }
    end

  fun neg (v : t) : t =
    {vec = RealVector.map (fn x => ~x) (#vec v), unit = #unit v}

  fun abs (v : t) : t =
    {vec = RealVector.map Real.abs (#vec v), unit = #unit v}

  fun sqrt (v : t) : t =
    let
      val u' = Unit.powRat (#unit v, Rational.make (1, 2))
      val vec' =
        RealVector.map (fn x =>
          if x < 0.0 then
            UnitError.fail (UnitError.InvalidArgument, "Square root of negative element in QuantityVec.sqrt")
          else ensureFiniteReal ("QuantityVec.sqrt", Math.sqrt x)) (#vec v)
    in
      {vec = vec', unit = u'}
    end

  fun dot (a : t, b : t) : Quantity.t =
    let
      val n = ensureSameLen ("QuantityVec.dot", a, b)
      val u' = Unit.mul (#unit a, #unit b)
      val va = #vec a
      val vb = #vec b
      fun loop (i, s, c) =
        if i >= n then ensureFiniteReal ("QuantityVec.dot", s + c)
        else
          let
            val x = ensureFiniteReal ("QuantityVec.dot", RealVector.sub (va, i) * RealVector.sub (vb, i))
            val t = s + x
            val c' =
              if Real.abs s >= Real.abs x then c + ((s - t) + x)
              else c + ((x - t) + s)
          in
            loop (i + 1, t, c')
          end
    in
      Quantity.make (loop (0, 0.0, 0.0), u')
    end

  fun sum (v : t) : Quantity.t =
    Quantity.make (neumaierSum (#vec v), #unit v)

  fun mean (v : t) : Quantity.t =
    let
      val n = RealVector.length (#vec v)
    in
      if n = 0 then
        UnitError.fail (UnitError.InvalidArgument, "QuantityVec.mean on empty vector")
      else
        Quantity.make (neumaierMean (#vec v), #unit v)
    end

  fun norm2 (v : t) : Quantity.t =
    Quantity.make (neumaierNorm2 (#vec v), #unit v)

  fun min (v : t) : Quantity.t =
    let
      val vec = #vec v
      val n = RealVector.length vec
    in
      if n = 0 then
        UnitError.fail (UnitError.InvalidArgument, "QuantityVec.min on empty vector")
      else
        let
          fun loop (i, m) =
            if i >= n then m
            else loop (i + 1, Real.min (m, RealVector.sub (vec, i)))
        in
          Quantity.make (loop (1, RealVector.sub (vec, 0)), #unit v)
        end
    end

  fun max (v : t) : Quantity.t =
    let
      val vec = #vec v
      val n = RealVector.length vec
    in
      if n = 0 then
        UnitError.fail (UnitError.InvalidArgument, "QuantityVec.max on empty vector")
      else
        let
          fun loop (i, m) =
            if i >= n then m
            else loop (i + 1, Real.max (m, RealVector.sub (vec, i)))
        in
          Quantity.make (loop (1, RealVector.sub (vec, 0)), #unit v)
        end
    end

  fun mapValues (f : real -> real) (v : t) : t =
    {
      vec = RealVector.map (fn x => ensureFiniteReal ("QuantityVec.mapValues", f x)) (#vec v),
      unit = #unit v
    }
end
