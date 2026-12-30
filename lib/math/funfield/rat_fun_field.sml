(* Univariate `K(t)` and multivariate `K(t_1, ..., t_n)` rational function
   fields over any `RingCtx.field_ctx`, partial fraction decomposition, and
   `PGL_2(K)` rational automorphisms.

   Implements: RAT_FUN_FIELD *)

structure RatFunField :> RAT_FUN_FIELD =
struct
  datatype 'a uni_factor_mode =
      UniSqfOnly
    | UniFiniteField of 'a RingCtx.finite_field_ctx
    | UniFactorFn of ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)

  type 'a uni_field = {
    baseCtx : 'a RingCtx.field_ctx,
    varName : string,
    factorMode : 'a uni_factor_mode
  }

  type 'a uni_elt = 'a RatFunc.rfrac

  type 'a partial_fraction = {
    polyPart : 'a PolyCtx.poly,
    terms : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list
  }

  type 'a pgl2_auto = {a : 'a, b : 'a, c : 'a, d : 'a}

  type 'a multi_field = {
    baseCtx : 'a RingCtx.field_ctx,
    spec : MPoly.ring_spec,
    gcdFn : 'a MPoly.mpoly * 'a MPoly.mpoly -> 'a MPoly.mpoly
  }

  type 'a multi_elt = {
    num : 'a MPoly.mpoly,
    den : 'a MPoly.mpoly
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Univariate helpers ---- *)

  fun emptyPoly () : 'a PolyCtx.poly = Vector.fromList []

  fun onePoly (fctx : 'a RingCtx.field_ctx) : 'a PolyCtx.poly =
    Vector.fromList [#one (#ring fctx)]

  fun xPoly (fctx : 'a RingCtx.field_ctx) : 'a PolyCtx.poly =
    Vector.fromList [#zero (#ring fctx), #one (#ring fctx)]

  fun constPoly (fctx : 'a RingCtx.field_ctx) (c : 'a) : 'a PolyCtx.poly =
    if #isZero (#ring fctx) c then emptyPoly () else Vector.fromList [c]

  fun polyIsZero (p : 'a PolyCtx.poly) : bool = Vector.length p = 0

  fun polyPow (r : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, e : int) : 'a PolyCtx.poly =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then PolyCtx.mul r (acc, base) else acc in
            if k = 1 then acc' else go (PolyCtx.mul r (base, base), k div 2, acc')
          end
    in
      go (p, e, Vector.fromList [#one r])
    end

  fun polyToStringVar (r : 'a RingCtx.ring_ctx, varName : string, p : 'a PolyCtx.poly) : string =
    let
      val d = PolyCtx.degree p
    in
      if d < 0 then #toString r (#zero r)
      else
        let
          fun fmtTerm (k, c) =
            let val cs = #toString r c in
              if k = 0 then cs
              else if k = 1 then
                if #equal r (c, #one r) then varName else cs ^ "*" ^ varName
              else
                let val vp = varName ^ "^" ^ Int.toString k in
                  if #equal r (c, #one r) then vp else cs ^ "*" ^ vp
                end
            end
          fun go (k, acc) =
            if k < 0 then String.concatWith " + " (List.rev acc)
            else
              let val ck = Vector.sub (p, k) in
                if #isZero r ck then go (k - 1, acc)
                else go (k - 1, fmtTerm (k, ck) :: acc)
              end
        in
          go (d, [])
        end
    end

  (* ---- Univariate rational function fields ---- *)

  fun createUni (baseCtx : 'a RingCtx.field_ctx, varName : string) : 'a uni_field =
    {baseCtx = baseCtx, varName = varName, factorMode = UniSqfOnly}

  fun createUniFiniteField (ffCtx : 'a RingCtx.finite_field_ctx, varName : string) : 'a uni_field =
    {baseCtx = #field ffCtx, varName = varName, factorMode = UniFiniteField ffCtx}

  fun factorRatPolyCtx (p : Rational.t PolyCtx.poly) : Rational.t * (Rational.t PolyCtx.poly * int) list =
    let
      val rp = RatPoly.fromCoeffs p
      val (lc, facs) = PolyFactor.factorRatPoly rp
    in
      (lc, List.map (fn (g, e) => (RatPoly.toCoeffs g, e)) facs)
    end

  fun createUniRat (varName : string) : Rational.t uni_field =
    {baseCtx = RingCtx.ratFieldCtx, varName = varName, factorMode = UniFactorFn factorRatPolyCtx}

  fun createUniWithFactor
        (baseCtx : 'a RingCtx.field_ctx,
         varName : string,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) : 'a uni_field =
    {baseCtx = baseCtx, varName = varName, factorMode = UniFactorFn factorUni}

  fun uniBaseCtx (f : 'a uni_field) : 'a RingCtx.field_ctx = #baseCtx f

  fun uniVarName (f : 'a uni_field) : string = #varName f

  fun uniZero (f : 'a uni_field) : 'a uni_elt =
    RatFunc.make (#baseCtx f) (emptyPoly (), onePoly (#baseCtx f))

  fun uniOne (f : 'a uni_field) : 'a uni_elt =
    RatFunc.make (#baseCtx f) (onePoly (#baseCtx f), onePoly (#baseCtx f))

  fun uniGen (f : 'a uni_field) : 'a uni_elt =
    RatFunc.make (#baseCtx f) (xPoly (#baseCtx f), onePoly (#baseCtx f))

  fun uniFromBase (f : 'a uni_field, c : 'a) : 'a uni_elt =
    RatFunc.make (#baseCtx f) (constPoly (#baseCtx f) c, onePoly (#baseCtx f))

  fun uniFromPoly (f : 'a uni_field, p : 'a PolyCtx.poly) : 'a uni_elt =
    RatFunc.make (#baseCtx f) (p, onePoly (#baseCtx f))

  fun uniMake (f : 'a uni_field, num : 'a PolyCtx.poly, den : 'a PolyCtx.poly) : 'a uni_elt =
    RatFunc.make (#baseCtx f) (num, den)

  fun uniFromRatFunc (_ : 'a uni_field, r : 'a RatFunc.rfrac) : 'a uni_elt = r

  fun uniToRatFunc (x : 'a uni_elt) : 'a RatFunc.rfrac = x

  fun uniNumerator (x : 'a uni_elt) : 'a PolyCtx.poly = RatFunc.numerator x

  fun uniDenominator (x : 'a uni_elt) : 'a PolyCtx.poly = RatFunc.denominator x

  fun uniIsZero (_ : 'a uni_field, x : 'a uni_elt) : bool =
    Vector.length (RatFunc.numerator x) = 0

  fun uniEqual (f : 'a uni_field, a : 'a uni_elt, b : 'a uni_elt) : bool =
    #equal (#ring (RatFunc.fieldCtx (#baseCtx f))) (a, b)

  fun uniCompare (f : 'a uni_field, a : 'a uni_elt, b : 'a uni_elt) : order =
    #compare (#ring (RatFunc.fieldCtx (#baseCtx f))) (a, b)

  fun uniAdd (f : 'a uni_field, a : 'a uni_elt, b : 'a uni_elt) : 'a uni_elt =
    RatFunc.add (#baseCtx f) (a, b)

  fun uniSub (f : 'a uni_field, a : 'a uni_elt, b : 'a uni_elt) : 'a uni_elt =
    RatFunc.sub (#baseCtx f) (a, b)

  fun uniNeg (f : 'a uni_field, a : 'a uni_elt) : 'a uni_elt =
    RatFunc.neg (#baseCtx f) a

  fun uniMul (f : 'a uni_field, a : 'a uni_elt, b : 'a uni_elt) : 'a uni_elt =
    RatFunc.mul (#baseCtx f) (a, b)

  fun uniInv (f : 'a uni_field, a : 'a uni_elt) : 'a uni_elt =
    RatFunc.inv (#baseCtx f) a

  fun uniDivF (f : 'a uni_field, a : 'a uni_elt, b : 'a uni_elt) : 'a uni_elt =
    RatFunc.divF (#baseCtx f) (a, b)

  fun uniPow (f : 'a uni_field, a : 'a uni_elt, e : IntInf.int) : 'a uni_elt =
    RingCtx.pow (#ring (RatFunc.fieldCtx (#baseCtx f))) (a, e)

  fun uniDeriv (f : 'a uni_field, a : 'a uni_elt) : 'a uni_elt =
    RatFunc.deriv (#baseCtx f) a

  fun uniEvaluate (f : 'a uni_field, a : 'a uni_elt, pt : 'a) : 'a =
    RatFunc.eval (#baseCtx f) (a, pt)

  fun evalPolyAtRatFunc (fctx : 'a RingCtx.field_ctx) (p : 'a PolyCtx.poly, g : 'a RatFunc.rfrac) : 'a RatFunc.rfrac =
    let
      val n = Vector.length p
      val oneP = onePoly fctx
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = RatFunc.make fctx (constPoly fctx (Vector.sub (p, i)), oneP)
          in
            go (i - 1, RatFunc.add fctx (ci, RatFunc.mul fctx (acc, g)))
          end
    in
      go (n - 1, RatFunc.make fctx (emptyPoly (), oneP))
    end

  fun uniSubstitute (f : 'a uni_field, a : 'a uni_elt, g : 'a uni_elt) : 'a uni_elt =
    let
      val fctx = #baseCtx f
      val numVal = evalPolyAtRatFunc fctx (RatFunc.numerator a, g)
      val denVal = evalPolyAtRatFunc fctx (RatFunc.denominator a, g)
    in
      if Vector.length (RatFunc.numerator denVal) = 0 then
        MathError.raiseError (MathError.DivByZero, "RatFunField.uniSubstitute",
          "denominator vanishes under substitution")
      else
        RatFunc.divF fctx (numVal, denVal)
    end

  fun polyValAt (fctx : 'a RingCtx.field_ctx) (poly : 'a PolyCtx.poly, p : 'a PolyCtx.poly) : int =
    let
      fun loop (cur, acc) =
        let
          val (q, rem) = PolyCtx.divRem fctx (cur, p)
        in
          if polyIsZero rem then loop (q, acc + 1) else acc
        end
    in
      loop (poly, 0)
    end

  fun uniValuationAtPoly (f : 'a uni_field, a : 'a uni_elt, p0 : 'a PolyCtx.poly) : int =
    let
      val fctx = #baseCtx f
      val p = PolyCtx.normalize (#ring fctx) p0
    in
      if PolyCtx.degree p < 1 then
        MathError.raiseError (MathError.Domain, "RatFunField.uniValuationAtPoly",
          "valuation polynomial must have degree >= 1")
      else if uniIsZero (f, a) then
        MathError.raiseError (MathError.DivByZero, "RatFunField.uniValuationAtPoly",
          "valuation of zero is undefined")
      else
        polyValAt fctx (RatFunc.numerator a, p) - polyValAt fctx (RatFunc.denominator a, p)
    end

  fun uniValuationAtInf (f : 'a uni_field, a : 'a uni_elt) : int =
    if uniIsZero (f, a) then
      MathError.raiseError (MathError.DivByZero, "RatFunField.uniValuationAtInf",
        "valuation of zero is undefined")
    else
      PolyCtx.degree (RatFunc.denominator a) - PolyCtx.degree (RatFunc.numerator a)

  fun uniToString (f : 'a uni_field, a : 'a uni_elt) : string =
    let
      val r = #ring (#baseCtx f)
      val vn = #varName f
      val n = RatFunc.numerator a
      val d = RatFunc.denominator a
    in
      if polyIsZero n then #toString r (#zero r)
      else if PolyCtx.degree d = 0 andalso #equal r (Vector.sub (d, 0), #one r) then
        polyToStringVar (r, vn, n)
      else
        let
          val ns =
            if PolyCtx.degree n <= 0 then polyToStringVar (r, vn, n)
            else "(" ^ polyToStringVar (r, vn, n) ^ ")"
          val ds =
            if PolyCtx.degree d <= 0 then polyToStringVar (r, vn, d)
            else "(" ^ polyToStringVar (r, vn, d) ^ ")"
        in
          ns ^ "/" ^ ds
        end
    end

  fun uniFieldCtx (f : 'a uni_field) : 'a uni_elt RingCtx.field_ctx =
    let
      val baseRf = RatFunc.fieldCtx (#baseCtx f)
      val r = #ring baseRf
      val ring' : 'a uni_elt RingCtx.ring_ctx = {
        name = "(" ^ #name (#ring (#baseCtx f)) ^ ")(" ^ #varName f ^ ")",
        isCommutative = #isCommutative r,
        characteristic = #characteristic r,
        zero = #zero r,
        one = #one r,
        isZero = #isZero r,
        equal = #equal r,
        compare = #compare r,
        toString = fn x => uniToString (f, x),
        add = #add r,
        sub = #sub r,
        neg = #neg r,
        mul = #mul r,
        fromInt = #fromInt r,
        invOpt = #invOpt r
      }
    in
      {ring = ring', inv = #inv baseRf, divF = #divF baseRf, fromRational = #fromRational baseRf}
    end

  (* ---- Partial fraction decomposition ---- *)

  fun decomposeOverCoprime
        (fctx : 'a RingCtx.field_ctx,
         rem0 : 'a PolyCtx.poly,
         factors : ('a PolyCtx.poly * int) list) : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list =
    let
      val r = #ring fctx
      fun expandPower (num : 'a PolyCtx.poly, base : 'a PolyCtx.poly, exp : int)
            : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list =
        let
          fun loop (cur, k, acc) =
            if k <= 0 orelse polyIsZero cur then acc
            else
              let
                val (q, rem) = PolyCtx.divRem fctx (cur, base)
                val acc' = if polyIsZero rem then acc else (base, k, rem) :: acc
              in
                loop (q, k - 1, acc')
              end
        in
          loop (num, exp, [])
        end
      fun splitList (num : 'a PolyCtx.poly, facs : ('a PolyCtx.poly * int) list)
            : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list =
        if polyIsZero num then []
        else
          case facs of
            [] => []
          | [(p, e)] => expandPower (num, p, e)
          | (p, e) :: rest =>
              let
                val pe = polyPow r (p, e)
                val restProd =
                  List.foldl (fn ((q, fExp), acc) => PolyCtx.mul r (acc, polyPow r (q, fExp)))
                    (onePoly fctx) rest
                val {g, u, v} = PolyCtx.gcdExt fctx (pe, restProd)
                val invG =
                  if PolyCtx.degree g = 0 then #inv fctx (Vector.sub (g, 0))
                  else MathError.raiseError (MathError.Domain, "RatFunField.partialFractions",
                    "denominator factors are not pairwise coprime")
                fun scaleP c poly =
                  PolyCtx.normalize r (Vector.map (fn ci => #mul r (c, ci)) poly)
                val uNorm = scaleP invG u
                val vNorm = scaleP invG v
                val (_, numForPe) = PolyCtx.divRem fctx (PolyCtx.mul r (num, vNorm), pe)
                val (_, numForRest) = PolyCtx.divRem fctx (PolyCtx.mul r (num, uNorm), restProd)
              in
                expandPower (numForPe, p, e) @ splitList (numForRest, rest)
              end
    in
      splitList (rem0, factors)
    end

  fun partialFractionsSqf (f : 'a uni_field, a : 'a uni_elt) : 'a partial_fraction =
    let
      val fctx = #baseCtx f
      val num = RatFunc.numerator a
      val den = RatFunc.denominator a
    in
      if polyIsZero num then {polyPart = emptyPoly (), terms = []}
      else if PolyCtx.degree den = 0 then {polyPart = num, terms = []}
      else
        let
          val (qPart, remPart) = PolyCtx.divRem fctx (num, den)
        in
          if polyIsZero remPart then {polyPart = qPart, terms = []}
          else
            let
              val sqf =
                case #factorMode f of
                  UniFiniteField ffCtx => PolyCtx.factorSqf ffCtx den
                | _ => PolyCtx.factorSqfField fctx den
              val sqfMonic = List.map (fn (p, e) => (PolyCtx.makeMonic fctx p, e)) sqf
            in
              {polyPart = qPart, terms = decomposeOverCoprime (fctx, remPart, sqfMonic)}
            end
        end
    end

  fun partialFractions (f : 'a uni_field, a : 'a uni_elt) : 'a partial_fraction =
    let
      val fctx = #baseCtx f
      val num = RatFunc.numerator a
      val den = RatFunc.denominator a
    in
      if polyIsZero num then {polyPart = emptyPoly (), terms = []}
      else if PolyCtx.degree den = 0 then {polyPart = num, terms = []}
      else
        let
          val (qPart, remPart) = PolyCtx.divRem fctx (num, den)
        in
          if polyIsZero remPart then {polyPart = qPart, terms = []}
          else
            let
              val facs =
                case #factorMode f of
                  UniSqfOnly => PolyCtx.factorSqfField fctx den
                | UniFiniteField ffCtx => #2 (PolyCtx.factorFiniteField ffCtx den)
                | UniFactorFn factorFn => #2 (factorFn den)
              val facsMonic = List.map (fn (p, e) => (PolyCtx.makeMonic fctx p, e)) facs
            in
              {polyPart = qPart, terms = decomposeOverCoprime (fctx, remPart, facsMonic)}
            end
        end
    end

  fun recombinePartialFractions (f : 'a uni_field, {polyPart, terms} : 'a partial_fraction) : 'a uni_elt =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
      val init = uniFromPoly (f, polyPart)
    in
      List.foldl (fn ((base, exp, num), acc) =>
        let
          val term = uniMake (f, num, polyPow r (base, exp))
        in
          uniAdd (f, acc, term)
        end) init terms
    end

  (* ---- Rational automorphisms PGL_2(K) ---- *)

  fun normalizeAuto (fctx : 'a RingCtx.field_ctx, {a, b, c, d} : 'a pgl2_auto) : 'a pgl2_auto =
    let
      val r = #ring fctx
      val det = #sub r (#mul r (a, d), #mul r (b, c))
    in
      if #isZero r det then
        MathError.raiseError (MathError.Singular, "RatFunField.makeAuto",
          "Mobius matrix has zero determinant")
      else
        let
          val lead =
            if not (#isZero r a) then a
            else if not (#isZero r b) then b
            else if not (#isZero r c) then c
            else d
          val invLead = #inv fctx lead
        in
          {a = #mul r (a, invLead),
           b = #mul r (b, invLead),
           c = #mul r (c, invLead),
           d = #mul r (d, invLead)}
        end
    end

  fun makeAuto (f : 'a uni_field, coeffs : {a : 'a, b : 'a, c : 'a, d : 'a}) : 'a pgl2_auto =
    normalizeAuto (#baseCtx f, coeffs)

  fun identityAuto (f : 'a uni_field) : 'a pgl2_auto =
    let val r = #ring (#baseCtx f) in
      {a = #one r, b = #zero r, c = #zero r, d = #one r}
    end

  fun autoCoeffs (s : 'a pgl2_auto) : {a : 'a, b : 'a, c : 'a, d : 'a} = s

  fun autoEqual (f : 'a uni_field, s1 : 'a pgl2_auto, s2 : 'a pgl2_auto) : bool =
    let val r = #ring (#baseCtx f) in
      #equal r (#a s1, #a s2) andalso #equal r (#b s1, #b s2)
      andalso #equal r (#c s1, #c s2) andalso #equal r (#d s1, #d s2)
    end

  fun applyAuto (f : 'a uni_field, {a, b, c, d} : 'a pgl2_auto, x : 'a uni_elt) : 'a uni_elt =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
      val numPoly = PolyCtx.normalize r (Vector.fromList [b, a])
      val denPoly = PolyCtx.normalize r (Vector.fromList [d, c])
      val img = RatFunc.make fctx (numPoly, denPoly)
    in
      uniSubstitute (f, x, img)
    end

  fun composeAuto (f : 'a uni_field, s1 : 'a pgl2_auto, s2 : 'a pgl2_auto) : 'a pgl2_auto =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
      val a' = #add r (#mul r (#a s1, #a s2), #mul r (#b s1, #c s2))
      val b' = #add r (#mul r (#a s1, #b s2), #mul r (#b s1, #d s2))
      val c' = #add r (#mul r (#c s1, #a s2), #mul r (#d s1, #c s2))
      val d' = #add r (#mul r (#c s1, #b s2), #mul r (#d s1, #d s2))
    in
      normalizeAuto (fctx, {a = a', b = b', c = c', d = d'})
    end

  fun invertAuto (f : 'a uni_field, {a, b, c, d} : 'a pgl2_auto) : 'a pgl2_auto =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
    in
      normalizeAuto (fctx, {a = d, b = #neg r b, c = #neg r c, d = a})
    end

  fun autoToHom (f : 'a uni_field, s : 'a pgl2_auto) : ('a uni_elt, 'a uni_elt) MathMap.hom =
    let
      val invS = invertAuto (f, s)
      val name = "(" ^ #name (#ring (#baseCtx f)) ^ ")(" ^ #varName f ^ ")"
      val m = MathMap.totalMap {
        domainName = name,
        codomainName = name,
        apply = fn x => applyAuto (f, s, x),
        preimageOpt = SOME (fn y => SOME (applyAuto (f, invS, y)))
      }
    in
      MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = m,
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [],
        imageGensOpt = NONE
      }
    end

  fun autoToIso (f : 'a uni_field, s : 'a pgl2_auto) : ('a uni_elt, 'a uni_elt) MathMap.iso =
    MathMap.makeIso (autoToHom (f, s), autoToHom (f, invertAuto (f, s)))

  (* ---- Multivariate rational function fields K(t_1, ..., t_n) ---- *)

  fun checkNonEmptyVars (oper : string, vars : string vector) : MPoly.ring_spec =
    if Vector.length vars = 0 then
      MathError.raiseError (MathError.Domain, oper, "variable list must be non-empty")
    else
      {vars = vars}

  fun createMulti (baseCtx : 'a RingCtx.field_ctx, vars : string vector) : 'a multi_field =
    {baseCtx = baseCtx,
     spec = checkNonEmptyVars ("RatFunField.createMulti", vars),
     gcdFn = MPoly.gcdField baseCtx}

  fun createMultiFiniteField (ffCtx : 'a RingCtx.finite_field_ctx, vars : string vector) : 'a multi_field =
    {baseCtx = #field ffCtx,
     spec = checkNonEmptyVars ("RatFunField.createMultiFiniteField", vars),
     gcdFn = MPoly.gcdFiniteField ffCtx}

  fun createMultiRat (vars : string vector) : Rational.t multi_field =
    {baseCtx = RingCtx.ratFieldCtx,
     spec = checkNonEmptyVars ("RatFunField.createMultiRat", vars),
     gcdFn = MPoly.gcdRat}

  fun multiBaseCtx (f : 'a multi_field) : 'a RingCtx.field_ctx = #baseCtx f

  fun multiSpec (f : 'a multi_field) : MPoly.ring_spec = #spec f

  fun multiNumVars (f : 'a multi_field) : int = Vector.length (#vars (#spec f))

  fun multiOnePoly (f : 'a multi_field) : 'a MPoly.mpoly =
    MPoly.const (#ring (#baseCtx f)) (#spec f, #one (#ring (#baseCtx f)))

  fun multiZero (f : 'a multi_field) : 'a multi_elt =
    {num = MPoly.zero (#spec f), den = multiOnePoly f}

  fun multiOne (f : 'a multi_field) : 'a multi_elt =
    let val o1 = multiOnePoly f in {num = o1, den = o1} end

  fun multiGen (f : 'a multi_field, idx : int) : 'a multi_elt =
    {num = MPoly.var (#ring (#baseCtx f)) (#spec f, idx), den = multiOnePoly f}

  fun multiFromBase (f : 'a multi_field, c : 'a) : 'a multi_elt =
    let val r = #ring (#baseCtx f) in
      if #isZero r c then multiZero f
      else {num = MPoly.const r (#spec f, c), den = multiOnePoly f}
    end

  fun sameSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    let
      val v1 = #vars s1
      val v2 = #vars s2
      val n = Vector.length v1
    in
      n = Vector.length v2 andalso
      let
        fun loop i =
          if i >= n then true
          else Vector.sub (v1, i) = Vector.sub (v2, i) andalso loop (i + 1)
      in
        loop 0
      end
    end

  fun leadCoeffMPoly (r : 'a RingCtx.ring_ctx, p : 'a MPoly.mpoly) : 'a =
    case MPoly.toTerms p of
      [] => #zero r
    | (c, _) :: _ => c

  fun normalizeMultiMonic (f : 'a multi_field, num : 'a MPoly.mpoly, den : 'a MPoly.mpoly) : 'a multi_elt =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
    in
      if MPoly.isZero num then multiZero f
      else
        let
          val lc = leadCoeffMPoly (r, den)
        in
          if #equal r (lc, #one r) then {num = num, den = den}
          else
            let val invLc = #inv fctx lc in
              {num = MPoly.scale r (invLc, num),
               den = MPoly.scale r (invLc, den)}
            end
        end
    end

  fun multiExactDiv (fctx : 'a RingCtx.field_ctx, oper : string, a : 'a MPoly.mpoly, b : 'a MPoly.mpoly)
        : 'a MPoly.mpoly =
    case MPoly.exactDivField fctx (a, b) of
      SOME q => q
    | NONE => MathError.raiseError (MathError.Domain, oper, "exact multivariate division by gcd failed")

  fun multiMake (f : 'a multi_field, num : 'a MPoly.mpoly, den : 'a MPoly.mpoly) : 'a multi_elt =
    let
      val fctx = #baseCtx f
      val sp = #spec f
    in
      if not (sameSpec (MPoly.spec num, sp)) orelse not (sameSpec (MPoly.spec den, sp)) then
        MathError.raiseError (MathError.RingMismatch, "RatFunField.multiMake",
          "multivariate polynomial variable spec mismatch")
      else if MPoly.isZero den then
        MathError.raiseError (MathError.DivByZero, "RatFunField.multiMake",
          "multivariate rational function denominator is zero")
      else if MPoly.isZero num then
        multiZero f
      else
        let
          val g = (#gcdFn f) (num, den)
          val (n', d') =
            if MPoly.totalDegree g <= 0 then (num, den)
            else (multiExactDiv (fctx, "RatFunField.multiMake", num, g),
                  multiExactDiv (fctx, "RatFunField.multiMake", den, g))
        in
          normalizeMultiMonic (f, n', d')
        end
    end

  fun multiFromMPoly (f : 'a multi_field, p : 'a MPoly.mpoly) : 'a multi_elt =
    if not (sameSpec (MPoly.spec p, #spec f)) then
      MathError.raiseError (MathError.RingMismatch, "RatFunField.multiFromMPoly",
        "multivariate polynomial variable spec mismatch")
    else
      {num = p, den = multiOnePoly f}

  fun multiNumerator (x : 'a multi_elt) : 'a MPoly.mpoly = #num x

  fun multiDenominator (x : 'a multi_elt) : 'a MPoly.mpoly = #den x

  fun multiIsZero (_ : 'a multi_field, x : 'a multi_elt) : bool = MPoly.isZero (#num x)

  fun multiEqual (f : 'a multi_field, a : 'a multi_elt, b : 'a multi_elt) : bool =
    let val r = #ring (#baseCtx f) in
      MPoly.equal r (#num a, #num b) andalso MPoly.equal r (#den a, #den b)
    end

  fun multiCompare (f : 'a multi_field, a : 'a multi_elt, b : 'a multi_elt) : order =
    let val r = #ring (#baseCtx f) in
      case MPoly.compare r (#num a, #num b) of
        EQUAL => MPoly.compare r (#den a, #den b)
      | ord => ord
    end

  fun multiAdd (f : 'a multi_field, a : 'a multi_elt, b : 'a multi_elt) : 'a multi_elt =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
    in
      if MPoly.isZero (#num a) then b
      else if MPoly.isZero (#num b) then a
      else if MPoly.equal r (#den a, #den b) then
        multiMake (f, MPoly.add r (#num a, #num b), #den a)
      else
        let
          val g = (#gcdFn f) (#den a, #den b)
        in
          if MPoly.totalDegree g <= 0 then
            let
              val num = MPoly.add r (MPoly.mul r (#num a, #den b), MPoly.mul r (#num b, #den a))
            in
              if MPoly.isZero num then multiZero f
              else normalizeMultiMonic (f, num, MPoly.mul r (#den a, #den b))
            end
          else
            let
              val da1 = multiExactDiv (fctx, "RatFunField.multiAdd", #den a, g)
              val db1 = multiExactDiv (fctx, "RatFunField.multiAdd", #den b, g)
              val t = MPoly.add r (MPoly.mul r (#num a, db1), MPoly.mul r (#num b, da1))
            in
              if MPoly.isZero t then multiZero f
              else
                let
                  val h = (#gcdFn f) (t, g)
                  val (num', db') =
                    if MPoly.totalDegree h <= 0 then (t, #den b)
                    else (multiExactDiv (fctx, "RatFunField.multiAdd", t, h),
                          multiExactDiv (fctx, "RatFunField.multiAdd", #den b, h))
                in
                  normalizeMultiMonic (f, num', MPoly.mul r (da1, db'))
                end
            end
        end
    end

  fun multiNeg (f : 'a multi_field, a : 'a multi_elt) : 'a multi_elt =
    {num = MPoly.neg (#ring (#baseCtx f)) (#num a), den = #den a}

  fun multiSub (f : 'a multi_field, a : 'a multi_elt, b : 'a multi_elt) : 'a multi_elt =
    multiAdd (f, a, multiNeg (f, b))

  fun multiMul (f : 'a multi_field, a : 'a multi_elt, b : 'a multi_elt) : 'a multi_elt =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
    in
      if MPoly.isZero (#num a) orelse MPoly.isZero (#num b) then multiZero f
      else
        let
          val g1 = (#gcdFn f) (#num a, #den b)
          val g2 = (#gcdFn f) (#num b, #den a)
          val (na1, db1) =
            if MPoly.totalDegree g1 <= 0 then (#num a, #den b)
            else (multiExactDiv (fctx, "RatFunField.multiMul", #num a, g1),
                  multiExactDiv (fctx, "RatFunField.multiMul", #den b, g1))
          val (nb1, da1) =
            if MPoly.totalDegree g2 <= 0 then (#num b, #den a)
            else (multiExactDiv (fctx, "RatFunField.multiMul", #num b, g2),
                  multiExactDiv (fctx, "RatFunField.multiMul", #den a, g2))
        in
          normalizeMultiMonic (f, MPoly.mul r (na1, nb1), MPoly.mul r (da1, db1))
        end
    end

  fun multiInv (f : 'a multi_field, a : 'a multi_elt) : 'a multi_elt =
    if MPoly.isZero (#num a) then
      MathError.raiseError (MathError.DivByZero, "RatFunField.multiInv",
        "inversion of zero multivariate rational function")
    else
      normalizeMultiMonic (f, #den a, #num a)

  fun multiDivF (f : 'a multi_field, a : 'a multi_elt, b : 'a multi_elt) : 'a multi_elt =
    if MPoly.isZero (#num b) then
      MathError.raiseError (MathError.DivByZero, "RatFunField.multiDivF",
        "division by zero multivariate rational function")
    else
      multiMul (f, a, multiInv (f, b))

  fun multiPow (f : 'a multi_field, a : 'a multi_elt, e : IntInf.int) : 'a multi_elt =
    let
      fun powPos (base, k, acc) =
        if k = zeroI then acc
        else
          let val acc' = if IntInf.rem (k, IntInf.fromInt 2) = oneI then multiMul (f, acc, base) else acc in
            if k = oneI then acc'
            else powPos (multiMul (f, base, base), IntInf.quot (k, IntInf.fromInt 2), acc')
          end
    in
      if e = zeroI then multiOne f
      else if IntInf.< (e, zeroI) then powPos (multiInv (f, a), IntInf.~ e, multiOne f)
      else powPos (a, e, multiOne f)
    end

  fun multiDeriv (f : 'a multi_field, a : 'a multi_elt, varIdx : int) : 'a multi_elt =
    let
      val r = #ring (#baseCtx f)
      val n = #num a
      val d = #den a
    in
      if MPoly.isZero n then multiZero f
      else
        let
          val dn = MPoly.deriv r (n, varIdx)
          val dd = MPoly.deriv r (d, varIdx)
        in
          if MPoly.isZero dd then multiMake (f, dn, d)
          else
            let
              val num' = MPoly.sub r (MPoly.mul r (dn, d), MPoly.mul r (n, dd))
              val den' = MPoly.mul r (d, d)
            in
              multiMake (f, num', den')
            end
        end
    end

  fun multiEvaluate (f : 'a multi_field, a : 'a multi_elt, pt : 'a vector) : 'a =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
      val dv = MPoly.eval r (#den a, pt)
    in
      if #isZero r dv then
        MathError.raiseError (MathError.DivByZero, "RatFunField.multiEvaluate",
          "denominator vanishes at evaluation point")
      else
        #divF fctx (MPoly.eval r (#num a, pt), dv)
    end

  fun evalMPolyAtMulti (f : 'a multi_field, p : 'a MPoly.mpoly, imgs : 'a multi_elt vector) : 'a multi_elt =
    let
      val terms = MPoly.toTerms p
      fun evalTerm (c, mono) =
        let
          val n = Vector.length mono
          fun loop (i, acc) =
            if i >= n then acc
            else
              let val e = Vector.sub (mono, i) in
                if e = 0 then loop (i + 1, acc)
                else loop (i + 1, multiMul (f, acc, multiPow (f, Vector.sub (imgs, i), IntInf.fromInt e)))
              end
        in
          loop (0, multiFromBase (f, c))
        end
    in
      List.foldl (fn (t, acc) => multiAdd (f, acc, evalTerm t)) (multiZero f) terms
    end

  fun multiSubstitute (f : 'a multi_field, a : 'a multi_elt, imgs : 'a multi_elt vector) : 'a multi_elt =
    if Vector.length imgs <> multiNumVars f then
      MathError.raiseError (MathError.DimensionMismatch, "RatFunField.multiSubstitute",
        "substitution image count differs from variable count")
    else
      let
        val numV = evalMPolyAtMulti (f, #num a, imgs)
        val denV = evalMPolyAtMulti (f, #den a, imgs)
      in
        if multiIsZero (f, denV) then
          MathError.raiseError (MathError.DivByZero, "RatFunField.multiSubstitute",
            "denominator vanishes under substitution")
        else
          multiDivF (f, numV, denV)
      end

  fun multiToString (f : 'a multi_field, a : 'a multi_elt) : string =
    let
      val r = #ring (#baseCtx f)
    in
      if MPoly.isZero (#num a) then #toString r (#zero r)
      else if MPoly.totalDegree (#den a) = 0 andalso #equal r (leadCoeffMPoly (r, #den a), #one r) then
        MPoly.toString r (#num a)
      else
        let
          val ns =
            if MPoly.totalDegree (#num a) <= 0 then MPoly.toString r (#num a)
            else "(" ^ MPoly.toString r (#num a) ^ ")"
          val ds =
            if MPoly.totalDegree (#den a) <= 0 then MPoly.toString r (#den a)
            else "(" ^ MPoly.toString r (#den a) ^ ")"
        in
          ns ^ "/" ^ ds
        end
    end

  fun multiFieldCtx (f : 'a multi_field) : 'a multi_elt RingCtx.field_ctx =
    let
      val fctx = #baseCtx f
      val r = #ring fctx
      val varStr = String.concatWith "," (Vector.foldr (op ::) [] (#vars (#spec f)))
      val ring : 'a multi_elt RingCtx.ring_ctx = {
        name = "(" ^ #name r ^ ")(" ^ varStr ^ ")",
        isCommutative = true,
        characteristic = #characteristic r,
        zero = multiZero f,
        one = multiOne f,
        isZero = fn x => multiIsZero (f, x),
        equal = fn (a, b) => multiEqual (f, a, b),
        compare = fn (a, b) => multiCompare (f, a, b),
        toString = fn x => multiToString (f, x),
        add = fn (a, b) => multiAdd (f, a, b),
        sub = fn (a, b) => multiSub (f, a, b),
        neg = fn a => multiNeg (f, a),
        mul = fn (a, b) => multiMul (f, a, b),
        fromInt = fn k => multiFromBase (f, #fromInt r k),
        invOpt = fn a => if multiIsZero (f, a) then NONE else SOME (multiInv (f, a))
      }
    in
      {ring = ring,
       inv = fn a => multiInv (f, a),
       divF = fn (a, b) => multiDivF (f, a, b),
       fromRational = fn q => multiFromBase (f, #fromRational fctx q)}
    end
end
