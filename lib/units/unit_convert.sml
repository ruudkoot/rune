(* Unit conversion planning and execution across linear, affine, and non-linear
   scales, plus simplification, auto-prefixing, and mixed-unit decomposition.

   Implements: UNIT_CONVERT *)
structure UnitConvert :> UNIT_CONVERT =
struct
  datatype conversion_plan =
      ConvLinear of {scale : Unit.factor}
    | ConvAffine of {scale : Unit.factor, offset : Unit.factor}
    | ConvNonLinear of {forward : real -> real, inverse : real -> real}

  type policy = {
    kindPolicy : Dimension.kind_policy,
    context : UnitRegistry.context option
  }

  val defaultPolicy : policy = {
    kindPolicy = Dimension.StrictKinds,
    context = NONE
  }

  val ignoreKindsPolicy : policy = {
    kindPolicy = Dimension.IgnoreKinds,
    context = NONE
  }

  fun withContext ctx : policy = {
    kindPolicy = Dimension.StrictKinds,
    context = SOME ctx
  }

  (* ---- Scale & Domain Helpers ---- *)

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun toBaseRealFn (u : Unit.t) : real -> real =
    let
      val f = Unit.factorToReal (Unit.factor u)
    in
      case Unit.scale u of
        Unit.ScaleLinear => (fn x => f * x)
      | Unit.ScaleAffine {offset} =>
          let
            val oVal = Unit.factorToReal offset
          in
            fn x => f * x + oVal
          end
      | Unit.ScaleLog {base, refFactor, multiplier} =>
          let
            val r = Unit.factorToReal refFactor
          in
            fn x =>
              let
                val y = r * Math.pow (base, x / multiplier)
              in
                if Real.isFinite y then y
                else UnitError.fail (UnitError.Overflow,
                  "Logarithmic conversion overflowed for unit " ^ Unit.symbol u)
              end
          end
      | Unit.ScaleSpecial {toLinear, ...} => toLinear
    end

  fun fromBaseRealFn (u : Unit.t) : real -> real =
    let
      val f = Unit.factorToReal (Unit.factor u)
    in
      case Unit.scale u of
        Unit.ScaleLinear => (fn y => y / f)
      | Unit.ScaleAffine {offset} =>
          let
            val oVal = Unit.factorToReal offset
          in
            fn y => (y - oVal) / f
          end
      | Unit.ScaleLog {base, refFactor, multiplier} =>
          let
            val r = Unit.factorToReal refFactor
            val lnBase = Math.ln base
          in
            fn y =>
              if not (Real.isFinite y) orelse y <= 0.0 then
                UnitError.fail (UnitError.LogScaleError,
                  "Logarithmic unit " ^ Unit.symbol u ^ " requires strictly positive linear input")
              else
                multiplier * (Math.ln (y / r) / lnBase)
          end
      | Unit.ScaleSpecial {fromLinear, ...} => fromLinear
    end

  fun raiseIncompatible (d1, d2) =
    if Dimension.sameExponents (d1, d2) then
      UnitError.fail (UnitError.KindMismatch,
        "Incompatible quantity kinds: " ^ Dimension.toString d1 ^ " vs " ^ Dimension.toString d2)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        "Incompatible dimensions: " ^ Dimension.toString d1 ^ " vs " ^ Dimension.toString d2)

  val maxExactIntRealInf : IntInf.int = IntInf.fromLarge 9007199254740992

  fun applyLinearScale (scale : Unit.factor, value : real) : real =
    case scale of
      Unit.ExactFactor {rat, piExp} =>
        if Rational.isZero piExp
           andalso Rational.num rat = 1
           andalso Rational.den rat <= maxExactIntRealInf then
          value / Real.fromLargeInt (Rational.den rat)
        else
          Unit.factorToReal scale * value
    | Unit.MeasuredFactor _ =>
        Unit.factorToReal scale * value

  fun ensureLinearScale (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " requires linear units, got affine unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " requires linear units, got logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " requires linear units, got affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " requires linear units, got special unit " ^ Unit.symbol u)

  (* BFS across context equivalency rules (max 4 hops) *)
  fun findContextPath (kindPol, ctx : UnitRegistry.context, srcDim, dstDim)
      : ((real -> real) * (real -> real)) option =
    let
      val rules = UnitRegistry.contextRules ctx
      val maxHops = 4
      fun composeFwd (f1, f2) x = f2 (f1 x)
      fun composeBwd (b1, b2) y = b1 (b2 y)
      fun sameVisited (d1, d2) =
        case kindPol of
          Dimension.StrictKinds => Dimension.equal (d1, d2)
        | Dimension.IgnoreKinds => Dimension.sameExponents (d1, d2)
      fun bfs (front, back, visited) =
        case front of
          [] =>
            (case back of
              [] => NONE
            | _ => bfs (List.rev back, [], visited))
        | (dim, depth, fwd, bwd) :: rest =>
            if Dimension.compatibleWith kindPol (dim, dstDim) then
              SOME (fwd, bwd)
            else if depth >= maxHops then
              bfs (rest, back, visited)
            else
              let
                fun tryRules ([], bAcc, vAcc) = bfs (rest, bAcc, vAcc)
                  | tryRules ((r : UnitRegistry.equivalency_rule) :: rs, bAcc, vAcc) =
                      let
                        fun maybeEnqueue (nextDim, stepFwd, stepBwd, bA, vA) =
                          if List.exists (fn vd => sameVisited (vd, nextDim)) vA then
                            (bA, vA)
                          else
                            ((nextDim, depth + 1,
                              composeFwd (fwd, stepFwd),
                              composeBwd (bwd, stepBwd)) :: bA,
                             nextDim :: vA)
                        val (b1, v1) =
                          if Dimension.compatibleWith kindPol (dim, #srcDim r) then
                            maybeEnqueue (#dstDim r, #forward r, #backward r, bAcc, vAcc)
                          else (bAcc, vAcc)
                        val (b2, v2) =
                          if Dimension.compatibleWith kindPol (dim, #dstDim r) then
                            maybeEnqueue (#srcDim r, #backward r, #forward r, b1, v1)
                          else (b1, v1)
                      in
                        tryRules (rs, b2, v2)
                      end
              in
                tryRules (rules, back, visited)
              end
    in
      bfs ([(srcDim, 0, fn x => x, fn y => y)], [], [srcDim])
    end

  fun directAffinePlan (src : Unit.t, dst : Unit.t) : conversion_plan =
    let
      val fs = Unit.factor src
      val fd = Unit.factor dst
      val scaleFac = Unit.factorDiv (fs, fd)
      val offSrcOpt =
        case Unit.scale src of
          Unit.ScaleAffine {offset} => SOME offset
        | _ => NONE
      val offDstOpt =
        case Unit.scale dst of
          Unit.ScaleAffine {offset} => SOME offset
        | _ => NONE
      fun realAffineFallback () =
        let
          val fsR = Unit.factorToReal fs
          val fdR = Unit.factorToReal fd
          val osR = case offSrcOpt of NONE => 0.0 | SOME f => Unit.factorToReal f
          val odR = case offDstOpt of NONE => 0.0 | SOME f => Unit.factorToReal f
          val slope = fsR / fdR
          val netOff = (osR - odR) / fdR
        in
          if Real.== (netOff, 0.0) then ConvLinear {scale = scaleFac}
          else if netOff > 0.0 then
            ConvAffine {scale = scaleFac, offset = Unit.factorMeasured (netOff, 0.0)}
          else
            ConvNonLinear {
              forward = fn x => slope * x + netOff,
              inverse = fn y => (y - netOff) / slope
            }
        end
    in
      case (offSrcOpt, offDstOpt) of
        (NONE, NONE) => ConvLinear {scale = scaleFac}
      | _ =>
          let
            val fdRatOpt = Unit.factorToRationalOpt fd
            val osRatOpt =
              case offSrcOpt of
                NONE => SOME Rational.zero
              | SOME f => Unit.factorToRationalOpt f
            val odRatOpt =
              case offDstOpt of
                NONE => SOME Rational.zero
              | SOME f => Unit.factorToRationalOpt f
          in
            case (fdRatOpt, osRatOpt, odRatOpt, Unit.factorToRationalOpt scaleFac) of
              (SOME qFd, SOME qOs, SOME qOd, SOME qScale) =>
                let
                  val netOffQ = Rational./ (Rational.- (qOs, qOd), qFd)
                in
                  case Rational.sign netOffQ of
                    0 => ConvLinear {scale = scaleFac}
                  | 1 => ConvAffine {scale = scaleFac, offset = Unit.factorFromRational netOffQ}
                  | _ =>
                      let
                        val slope = Rational.toReal qScale
                        val offR = Rational.toReal netOffQ
                      in
                        ConvNonLinear {
                          forward = fn x => slope * x + offR,
                          inverse = fn y => (y - offR) / slope
                        }
                      end
                end
            | _ => realAffineFallback ()
          end
    end

  fun plan {src : Unit.t, dst : Unit.t, policy : policy} : conversion_plan =
    let
      val dSrc = Unit.dimension src
      val dDst = Unit.dimension dst
      val kp = #kindPolicy policy
    in
      if Dimension.compatibleWith kp (dSrc, dDst) then
        let
          val sSrc = Unit.scale src
          val sDst = Unit.scale dst
          val linOrAffSrc =
            case sSrc of Unit.ScaleLinear => true | Unit.ScaleAffine _ => true | _ => false
          val linOrAffDst =
            case sDst of Unit.ScaleLinear => true | Unit.ScaleAffine _ => true | _ => false
        in
          if linOrAffSrc andalso linOrAffDst then directAffinePlan (src, dst)
          else
            let
              val toB = toBaseRealFn src
              val fromB = fromBaseRealFn dst
              val fromBInv = fromBaseRealFn src
              val toBInv = toBaseRealFn dst
            in
              ConvNonLinear {
                forward = fn x => fromB (toB x),
                inverse = fn y => fromBInv (toBInv y)
              }
            end
        end
      else
        case #context policy of
          NONE => raiseIncompatible (dSrc, dDst)
        | SOME ctx =>
            (case findContextPath (kp, ctx, dSrc, dDst) of
              NONE => raiseIncompatible (dSrc, dDst)
            | SOME (ctxFwd, ctxBwd) =>
                let
                  val toB = toBaseRealFn src
                  val fromB = fromBaseRealFn dst
                  val fromBInv = fromBaseRealFn src
                  val toBInv = toBaseRealFn dst
                in
                  ConvNonLinear {
                    forward = fn x => fromB (ctxFwd (toB x)),
                    inverse = fn y => fromBInv (ctxBwd (toBInv y))
                  }
                end)
    end

  fun canConvert {src, dst, policy} : bool =
    let
      val dSrc = Unit.dimension src
      val dDst = Unit.dimension dst
      val kp = #kindPolicy policy
    in
      if Dimension.compatibleWith kp (dSrc, dDst) then true
      else
        case #context policy of
          NONE => false
        | SOME ctx => Option.isSome (findContextPath (kp, ctx, dSrc, dDst))
    end

  fun evalPlan (p : conversion_plan, value : real) : real =
    if not (Real.isFinite value) then
      UnitError.fail (UnitError.Overflow, "Input value is non-finite")
    else
      let
        val res =
          case p of
            ConvLinear {scale} => applyLinearScale (scale, value)
          | ConvAffine {scale, offset} =>
              applyLinearScale (scale, value) + Unit.factorToReal offset
          | ConvNonLinear {forward, ...} => forward value
      in
        if Real.isFinite res then res
        else UnitError.fail (UnitError.Overflow, "Converted value is non-finite")
      end

  fun convertRealWith policy {src, dst, value} : real =
    evalPlan (plan {src = src, dst = dst, policy = policy}, value)

  fun convertReal {src, dst, value} : real =
    convertRealWith defaultPolicy {src = src, dst = dst, value = value}

  fun convertRealDelta {src, dst, delta} : real =
    convertReal {src = Unit.deltaOf src, dst = Unit.deltaOf dst, value = delta}

  fun convertRationalOpt {src : Unit.t, dst : Unit.t, value : Rational.t} : Rational.t option =
    let
      val dSrc = Unit.dimension src
      val dDst = Unit.dimension dst
      val () =
        if not (Dimension.compatibleWith Dimension.StrictKinds (dSrc, dDst)) then
          raiseIncompatible (dSrc, dDst)
        else ()
      val () =
        if Unit.isLog src orelse Unit.isLog dst
           orelse (Unit.isSpecial src andalso not (isAffineNegScale (Unit.scale src)))
           orelse (Unit.isSpecial dst andalso not (isAffineNegScale (Unit.scale dst))) then
          UnitError.fail (UnitError.LogScaleError,
            "Exact rational conversion is not supported for logarithmic or special scales")
        else ()
      val scaleOpt = Unit.factorToRationalOpt (Unit.factorDiv (Unit.factor src, Unit.factor dst))
    in
      case (Unit.scale src, Unit.scale dst) of
        (Unit.ScaleLinear, Unit.ScaleLinear) =>
          Option.map (fn s => Rational.* (value, s)) scaleOpt
      | _ =>
          if isAffineNegScale (Unit.scale src) orelse isAffineNegScale (Unit.scale dst) then
            NONE
          else
            let
              val fd = Unit.factor dst
              val osOverFdOpt =
                case Unit.scale src of
                  Unit.ScaleAffine {offset} => Unit.factorToRationalOpt (Unit.factorDiv (offset, fd))
                | _ => SOME Rational.zero
              val odOverFdOpt =
                case Unit.scale dst of
                  Unit.ScaleAffine {offset} => Unit.factorToRationalOpt (Unit.factorDiv (offset, fd))
                | _ => SOME Rational.zero
            in
              case (scaleOpt, osOverFdOpt, odOverFdOpt) of
                (SOME s, SOME os, SOME od) =>
                  SOME (Rational.+ (Rational.* (value, s), Rational.- (os, od)))
              | _ => NONE
            end
    end

  fun convertRationalDeltaOpt {src, dst, delta} =
    convertRationalOpt {src = Unit.deltaOf src, dst = Unit.deltaOf dst, value = delta}

  (* ---- Simplification, Auto-Prefixing & Unit Systems ---- *)

  fun siBaseUnitFor (reg : UnitRegistry.t, bd : Dimension.base_dim) : Unit.t =
    let
      val symOpt =
        case bd of
          Dimension.Length => SOME "m"
        | Dimension.Mass => SOME "kg"
        | Dimension.Time => SOME "s"
        | Dimension.Current => SOME "A"
        | Dimension.Temperature => SOME "K"
        | Dimension.Amount => SOME "mol"
        | Dimension.LuminousIntensity => SOME "cd"
        | Dimension.Information => SOME "bit"
        | Dimension.Custom s => SOME s
    in
      case symOpt of
        SOME s =>
          (case UnitRegistry.lookup (reg, s) of
            SOME u => u
          | NONE => Unit.baseUnit {name = s, symbol = s, dim = Dimension.base bd})
      | NONE => Unit.dimensionless
    end

  fun buildDimInUnits (reg : UnitRegistry.t, pool : Unit.t list, dim : Dimension.t) : Unit.t =
    let
      val (singles, composites) =
        List.foldr (fn (u, (ss, cs)) =>
          case Dimension.exponents (Unit.dimension u) of
            [(b, e)] => ((b, e, u) :: ss, cs)
          | _ :: _ :: _ => (ss, u :: cs)
          | [] => (ss, cs)) ([], []) pool
      fun findSingle bd = List.find (fn (b, _, _) => b = bd) singles
      (* First match composite system base units (e.g. Atomic e_charge = I*T)
         via any base dimension they introduce that is absent from `singles`. *)
      val (uComp, remDim) =
        List.foldl (fn (cu, (uAcc, rDim)) =>
          let
            val cExps = Dimension.exponents (Unit.dimension cu)
            val pivotOpt =
              List.find (fn (b, _) => not (Option.isSome (findSingle b))) cExps
          in
            case pivotOpt of
              NONE => (uAcc, rDim)
            | SOME (pivB, pivE) =>
                let
                  val needE = Dimension.exponentOf (rDim, pivB)
                in
                  if Rational.isZero needE then (uAcc, rDim)
                  else
                    let
                      val k = Rational./ (needE, pivE)
                      val termU = Unit.powRat (cu, k)
                      val rDim' = Dimension.divOp (rDim, Dimension.powRat (Unit.dimension cu, k))
                    in
                      (Unit.mul (uAcc, termU), rDim')
                    end
                end
          end) (Unit.dimensionless, Dimension.stripKind dim) composites
      val acc =
        List.foldl (fn ((bd, e), uAcc) =>
          case findSingle bd of
            SOME (_, buExp, bu) =>
              Unit.mul (uAcc, Unit.powRat (bu, Rational./ (e, buExp)))
          | NONE =>
              Unit.mul (uAcc, Unit.powRat (siBaseUnitFor (reg, bd), e)))
          uComp (Dimension.exponents remDim)
    in
      Unit.withKind (Dimension.kind dim, acc)
    end

  fun toBaseUnit (reg : UnitRegistry.t, u : Unit.t) : Unit.t =
    let
      val siPool = UnitRegistry.systemBaseUnits (reg, UnitRegistry.Si)
    in
      buildDimInUnits (reg, siPool, Unit.dimension u)
    end

  fun toReducedUnit (u : Unit.t) : {scale : Unit.factor, unit : Unit.t} =
    if not (Unit.isLinear u) then
      {scale = Unit.factorOne, unit = u}
    else
      let
        val ts = Unit.terms u
        fun prefRatio NONE = Unit.factorOne
          | prefRatio (SOME p) = Unit.factorFromRational (Unit.prefixFactor p)
        (* Group terms by base symbol *)
        fun insertGroup (t : Unit.term, groups) =
          case groups of
            [] => [(#symbol t, [t])]
          | (sym, lst) :: rest =>
              if #symbol t = sym then (sym, t :: lst) :: rest
              else (sym, lst) :: insertGroup (t, rest)
        val groups = List.foldl insertGroup [] ts
        fun reduceGroup (sym, lst : Unit.term list) =
          let
            val totalExp = List.foldl (fn (t, acc) => Rational.+ (#exp t, acc)) Rational.zero lst
            (* Prefer unprefixed term as representative, otherwise first in list *)
            val repPref =
              case List.find (fn t => not (Option.isSome (#prefix t))) lst of
                SOME _ => NONE
              | NONE => #prefix (hd lst)
            val origPrefFac =
              List.foldl (fn (t, acc) =>
                Unit.factorMul (acc, Unit.factorPowRat (prefRatio (#prefix t), #exp t)))
                Unit.factorOne lst
            val keptPrefFac =
              if Rational.isZero totalExp then Unit.factorOne
              else Unit.factorPowRat (prefRatio repPref, totalExp)
            val groupScale = Unit.factorDiv (origPrefFac, keptPrefFac)
            val keptTermOpt =
              if Rational.isZero totalExp then NONE
              else SOME {symbol = sym, prefix = repPref, exp = totalExp}
          in
            (groupScale, keptTermOpt)
          end
        val reduced = List.map reduceGroup groups
        val totalScale =
          List.foldl (fn ((sc, _), acc) => Unit.factorMul (acc, sc)) Unit.factorOne reduced
        val keptTerms = List.mapPartial #2 reduced
        (* Reconstruct reduced Unit.t from keptTerms and base unprefixed factor *)
        val origAllPref =
          List.foldl (fn (t, acc) =>
            Unit.factorMul (acc, Unit.factorPowRat (prefRatio (#prefix t), #exp t)))
            Unit.factorOne ts
        val baseUnpref = Unit.factorDiv (Unit.factor u, origAllPref)
        val keptAllPref =
          List.foldl (fn (t : Unit.term, acc) =>
            Unit.factorMul (acc, Unit.factorPowRat (prefRatio (#prefix t), #exp t)))
            Unit.factorOne keptTerms
        val reducedFactor = Unit.factorMul (baseUnpref, keptAllPref)
        (* Rebuild via Unit.derived/baseUnit + withPrefix/powRat/mul so terms stay exact *)
        val nTerms = List.length keptTerms
        val rebuilt =
          if nTerms = 0 then
            Unit.withKind (Unit.kind u, Unit.dimensionless)
          else if List.length ts = nTerms
                  andalso Unit.factorToRationalOpt totalScale = SOME Rational.one
                  andalso List.all (fn (t1, t2) =>
                            #symbol t1 = #symbol t2
                            andalso #prefix t1 = #prefix t2
                            andalso #exp t1 = #exp t2)
                            (ListPair.zip (ts, keptTerms)) then
            u
          else
            (* Compute a clean synthetic unit if terms changed; note we only know
               individual symbol factors when single term or all base symbols. *)
            let
              fun buildSym [] = Unit.dimensionless
                | buildSym [t] =
                    let
                      val baseSym = #symbol t
                      val e = #exp t
                      val invE = Rational.inv e
                      val baseU = Unit.derived {
                        name = baseSym,
                        symbol = baseSym,
                        factor = Unit.factorPowRat (baseUnpref, invE),
                        dim = Dimension.powRat (Dimension.stripKind (Unit.dimension u), invE)
                      }
                      val prefU =
                        case #prefix t of
                          NONE => baseU
                        | SOME p => Unit.withPrefix (p, baseU)
                    in
                      Unit.powRat (prefU, e)
                    end
                | buildSym _ =
                    (* Multi-symbol compound where symbols cancelled or merged:
                       preserve exact dimension, factor, and canonical symbol *)
                    let
                      fun fmt (isDen) (t : Unit.term) =
                        let
                          val ps = case #prefix t of NONE => "" | SOME p => #symbol p
                          val e = if isDen then Rational.~ (#exp t) else #exp t
                        in
                          if e = Rational.one then ps ^ #symbol t
                          else if Rational.isInt e then ps ^ #symbol t ^ "^" ^ Rational.toString e
                          else ps ^ #symbol t ^ "^(" ^ Rational.toString e ^ ")"
                        end
                      val pos = List.filter (fn t => Rational.sign (#exp t) > 0) keptTerms
                      val neg = List.filter (fn t => Rational.sign (#exp t) < 0) keptTerms
                      val posStr =
                        case pos of [] => "1" | _ => String.concatWith "*" (List.map (fmt false) pos)
                      val sym =
                        case neg of
                          [] => posStr
                        | [s] => posStr ^ "/" ^ fmt true s
                        | _ => posStr ^ "/(" ^ String.concatWith "*" (List.map (fmt true) neg) ^ ")"
                    in
                      Unit.derived {
                        name = sym,
                        symbol = sym,
                        factor = reducedFactor,
                        dim = Unit.dimension u
                      }
                    end
            in
              Unit.withKind (Unit.kind u, buildSym keptTerms)
            end
      in
        {scale = totalScale, unit = rebuilt}
      end

  fun toPreferredUnit (reg : UnitRegistry.t, u : Unit.t) : Unit.t option =
    UnitRegistry.preferredFor (reg, Unit.dimension u)

  fun toCompactPrefix {value : real, unit : Unit.t, binary : bool} : {value : real, unit : Unit.t} =
    if not (Real.isFinite value) then
      UnitError.fail (UnitError.Overflow, "toCompactPrefix received non-finite value")
    else if not (Unit.isLinear unit) orelse Real.== (value, 0.0) then
      {value = value, unit = unit}
    else
      case Unit.terms unit of
        [t] =>
          if #exp t <> Rational.one then {value = value, unit = unit}
          else
            let
              val (baseU, curBase, curExp) =
                if #symbol t = "kg" andalso not (Option.isSome (#prefix t)) andalso not binary then
                  let
                    val gramU = Unit.derived {
                      name = "gram", symbol = "g",
                      factor = Unit.factorFromRational (Rational.make (1, 1000)),
                      dim = Unit.dimension unit
                    }
                  in
                    (gramU, 10, 3)
                  end
                else
                  case #prefix t of
                    NONE => (unit, if binary then 2 else 10, 0)
                  | SOME p =>
                      let
                        val pf = Unit.factorFromRational (Unit.prefixFactor p)
                        val baseFac = Unit.factorDiv (Unit.factor unit, pf)
                        val baseSym = #symbol t
                        val u0 = Unit.derived {
                          name = baseSym,
                          symbol = baseSym,
                          factor = baseFac,
                          dim = Unit.dimension unit
                        }
                      in
                        (u0, #base p, #exponent p)
                      end
              val targetBase = if binary then 2 else 10
              val targetBaseReal = Real.fromInt targetBase
              val candidates : (Unit.prefix option * int) list =
                if binary then
                  (NONE, 0) :: List.map (fn p => (SOME p, #exponent p)) Unit.iecPrefixes
                else
                  let
                    val engPrefixes =
                      List.filter (fn p => (#exponent p) mod 3 = 0) Unit.siPrefixes
                  in
                    (NONE, 0) :: List.map (fn p => (SOME p, #exponent p)) engPrefixes
                  end
              val sorted =
                Vector.fromList
                  (ListSort.sort (fn ((_, e1), (_, e2)) => Int.compare (e1, e2)) candidates)
              val nCand = Vector.length sorted
              val limit = if binary then 1024.0 else 1000.0
              val absVal = Real.abs value
              val logAbsBase =
                let
                  val logV = Math.ln absVal / Math.ln targetBaseReal
                  val logPref =
                    if curBase = targetBase then Real.fromInt curExp
                    else Real.fromInt curExp * (Math.ln (Real.fromInt curBase) / Math.ln targetBaseReal)
                in
                  logV + logPref
                end
              fun scaleToExp (targetExp : int) : real =
                if curBase = targetBase then
                  value * Math.pow (targetBaseReal, Real.fromInt (curExp - targetExp))
                else
                  let
                    val curMult = Math.pow (Real.fromInt curBase, Real.fromInt curExp)
                    val tgtDiv = Math.pow (targetBaseReal, Real.fromInt targetExp)
                    val direct = (value * curMult) / tgtDiv
                  in
                    if Real.isFinite direct then direct
                    else
                      let
                        val sign = if value < 0.0 then ~1.0 else 1.0
                        val lnOut =
                          Math.ln absVal
                          + Real.fromInt curExp * Math.ln (Real.fromInt curBase)
                          - Real.fromInt targetExp * Math.ln targetBaseReal
                      in
                        sign * Math.exp lnOut
                      end
                  end
              fun findIdx i =
                if i + 1 >= nCand then nCand - 1
                else
                  let
                    val (_, eNext) = Vector.sub (sorted, i + 1)
                  in
                    if logAbsBase < Real.fromInt eNext then i
                    else findIdx (i + 1)
                  end
              val idx0 = findIdx 0
              fun stepUp idx =
                if idx + 1 >= nCand then idx
                else
                  let val (_, e) = Vector.sub (sorted, idx)
                  in if Real.abs (scaleToExp e) >= limit then stepUp (idx + 1) else idx end
              fun stepDown idx =
                if idx <= 0 then idx
                else
                  let val (_, e) = Vector.sub (sorted, idx)
                  in if Real.abs (scaleToExp e) < 1.0 then stepDown (idx - 1) else idx end
              val bestIdx = stepDown (stepUp idx0)
              val (bestP, bestExp) = Vector.sub (sorted, bestIdx)
              val outVal = scaleToExp bestExp
              val outUnit =
                case bestP of
                  NONE => baseU
                | SOME p => Unit.withPrefix (p, baseU)
            in
              if Real.isFinite outVal then {value = outVal, unit = outUnit}
              else UnitError.fail (UnitError.Overflow, "toCompactPrefix overflowed IEEE-754 real")
            end
      | _ => {value = value, unit = unit}

  fun inSystem (reg : UnitRegistry.t, sys : UnitRegistry.system, u : Unit.t) : Unit.t =
    let
      val pool = UnitRegistry.systemBaseUnits (reg, sys)
      val () =
        if List.null pool then
          UnitError.fail (UnitError.UnknownUnit,
            "Unit system '" ^ UnitRegistry.systemToString sys ^ "' has no registered base units")
        else ()
    in
      buildDimInUnits (reg, pool, Unit.dimension u)
    end

  (* ---- Compound Mixed-Unit Decomposition & Composition ---- *)

  fun decomposeReal {value : real, src : Unit.t, targets : Unit.t list} : (real * Unit.t) list =
    if List.null targets then
      UnitError.fail (UnitError.InvalidArgument, "decomposeReal requires at least one target unit")
    else if not (Real.isFinite value) then
      UnitError.fail (UnitError.Overflow, "decomposeReal received non-finite value")
    else
      let
        val () = ensureLinearScale ("decomposeReal", src)
        val () =
          List.app (fn dst =>
            (ensureLinearScale ("decomposeReal", dst);
             if not (Unit.isCompatible (src, dst)) then
               raiseIncompatible (Unit.dimension src, Unit.dimension dst)
             else ())) targets
        fun loop (curVal, curU, [last]) =
              let
                val v = applyLinearScale (Unit.factorDiv (Unit.factor curU, Unit.factor last), curVal)
              in
                if Real.isFinite v then [(v, last)]
                else UnitError.fail (UnitError.Overflow, "decomposeReal overflowed")
              end
          | loop (curVal, curU, t :: rest) =
              let
                val v = applyLinearScale (Unit.factorDiv (Unit.factor curU, Unit.factor t), curVal)
                val () =
                  if Real.isFinite v then ()
                  else UnitError.fail (UnitError.Overflow, "decomposeReal overflowed")
                val whole = Real.realTrunc v
                val remInT = v - whole
              in
                (whole, t) :: loop (remInT, t, rest)
              end
          | loop (_, _, []) = []
      in
        loop (value, src, targets)
      end

  fun composeReal {parts : (real * Unit.t) list, dst : Unit.t} : real =
    let
      val () = ensureLinearScale ("composeReal", dst)
      val total =
        List.foldl (fn ((v, u), acc) =>
          let
            val () = ensureLinearScale ("composeReal", u)
            val s = acc + convertReal {src = u, dst = dst, value = v}
          in
            if Real.isFinite s then s
            else UnitError.fail (UnitError.Overflow, "composeReal sum overflowed")
          end) 0.0 parts
    in
      total
    end

  fun requireExactLinearFactor (ctx, u : Unit.t) : Rational.t =
    let
      val () = ensureLinearScale (ctx, u)
    in
      case Unit.factorToRationalOpt (Unit.factor u) of
        SOME q => q
      | NONE =>
          UnitError.fail (UnitError.NonExactConversion,
            ctx ^ " requires exact rational conversion factors (not " ^ Unit.symbol u ^ ")")
    end

  fun decomposeRational {value : Rational.t, src : Unit.t, targets : Unit.t list}
      : (Rational.t * Unit.t) list =
    if List.null targets then
      UnitError.fail (UnitError.InvalidArgument, "decomposeRational requires at least one target unit")
    else
      let
        val fSrc = requireExactLinearFactor ("decomposeRational", src)
        val () =
          List.app (fn dst =>
            if not (Unit.isCompatible (src, dst)) then
              raiseIncompatible (Unit.dimension src, Unit.dimension dst)
            else ()) targets
        val startBase = Rational.* (value, fSrc)
        fun loop (remBase, [last]) =
              let
                val fLast = requireExactLinearFactor ("decomposeRational", last)
              in
                [(Rational./ (remBase, fLast), last)]
              end
          | loop (remBase, t :: rest) =
              let
                val ft = requireExactLinearFactor ("decomposeRational", t)
                val q = Rational./ (remBase, ft)
                val whole = Rational.fromIntInf (Rational.trunc q)
                val remBase' = Rational.- (remBase, Rational.* (whole, ft))
              in
                (whole, t) :: loop (remBase', rest)
              end
          | loop (_, []) = []
      in
        loop (startBase, targets)
      end

  fun composeRational {parts : (Rational.t * Unit.t) list, dst : Unit.t} : Rational.t =
    let
      val () = ensureLinearScale ("composeRational", dst)
    in
      List.foldl (fn ((v, u), acc) =>
        let
          val () = ensureLinearScale ("composeRational", u)
        in
          case convertRationalOpt {src = u, dst = dst, value = v} of
            SOME q => Rational.+ (acc, q)
          | NONE =>
              UnitError.fail (UnitError.NonExactConversion,
                "Non-exact conversion from " ^ Unit.symbol u ^ " to " ^ Unit.symbol dst)
        end)
        Rational.zero parts
    end
end
