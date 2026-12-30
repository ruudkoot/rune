(* Algebraic function fields `F = K(x)[y]/(f(x, y))` and relative towers
   `F / E / K(x)` over finite fields, rationals, and general exact fields.

   Implements: ALG_FUN_FIELD *)

structure AlgFunField :> ALG_FUN_FIELD =
struct
  structure C = FunFieldCoreInternal

  datatype 'a factor_cap =
      CapNone
    | CapFiniteField of 'a RingCtx.finite_field_ctx
    | CapRat of ('a -> Rational.t) * (Rational.t -> 'a)
    | CapCustom of ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)

  type 'a field = {
    budget : FunFieldBudget.t,
    baseCtx : 'a RingCtx.field_ctx,
    ktCtx : 'a RatFunc.rfrac RingCtx.field_ctx,
    cap : 'a factor_cap,
    xName : string,
    yName : string,
    degree : int,
    defPoly : 'a RatFunc.rfrac PolyCtx.poly,
    intDefPoly : 'a PolyCtx.poly PolyCtx.poly,
    intScale : 'a PolyCtx.poly,
    infDefPoly : 'a PolyCtx.poly PolyCtx.poly,
    infScaleExp : int,
    disc : 'a RatFunc.rfrac,
    separable : bool
  }

  (* Canonical length-n vector of K(x) coefficients in 1, y, ..., y^(n-1). *)
  type 'a elt = 'a RatFunc.rfrac vector

  type 'a constant_field_info = {
    degree : int,
    basis : 'a elt vector,
    generator : 'a elt,
    minPoly : 'a PolyCtx.poly
  }

  type 'a tower_ext = {
    baseField : 'a field,
    extField : 'a field,
    embed : ('a elt, 'a elt) MathMap.hom,
    relGen : 'a elt,
    relDegree : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Internal model builders ---- *)

  fun buildIntegralModels
        (bdg : FunFieldBudget.t,
         baseCtx : 'a RingCtx.field_ctx,
         defPoly0 : 'a RatFunc.rfrac PolyCtx.poly)
        : {degree : int,
           defPoly : 'a RatFunc.rfrac PolyCtx.poly,
           intDefPoly : 'a PolyCtx.poly PolyCtx.poly,
           intScale : 'a PolyCtx.poly,
           infDefPoly : 'a PolyCtx.poly PolyCtx.poly,
           infScaleExp : int,
           disc : 'a RatFunc.rfrac,
           separable : bool} =
    let
      val r = #ring baseCtx
      val ktCtx = RatFunc.fieldCtx baseCtx
      val ktR = #ring ktCtx
      val pNorm = PolyCtx.normalize ktR defPoly0
      val n = PolyCtx.degree pNorm
    in
      if n < 1 then
        MathError.raiseError (MathError.Domain, "AlgFunField",
          "defining polynomial must have degree >= 1 in y")
      else
        let
          val () = FunFieldBudget.checkExtensionDegree (bdg, "AlgFunField", n)
          val defPoly = PolyCtx.makeMonic ktCtx pNorm
          (* Compute monic intScale D(x) = lcm of denominators of coefficients of defPoly *)
          val intScale =
            let
              fun collectDen (i, acc) =
                if i >= n then acc
                else
                  let
                    val rf = Vector.sub (defPoly, i)
                    val d = RatFunc.denominator rf
                  in
                    if PolyCtx.degree d <= 0 then collectDen (i + 1, acc)
                    else collectDen (i + 1, PolyCtx.lcm baseCtx (acc, d))
                  end
            in
              collectDen (0, C.onePoly baseCtx)
            end
          val () = FunFieldBudget.checkPolyDegree (bdg, "AlgFunField", Int.max (0, PolyCtx.degree intScale))
          (* Integral monic polynomial f_int(x, y_int) = sum_{i=0}^n (D(x)^(n-i) * c_i(x)) * y_int^i *)
          val intDefPoly =
            Vector.tabulate (n + 1, fn i =>
              if i = n then C.onePoly baseCtx
              else
                let
                  val rf = Vector.sub (defPoly, i)
                in
                  if C.rfracIsZero rf then C.emptyPoly ()
                  else
                    let
                      val dPow = C.polyPow r (intScale, n - i)
                      val q = C.polyExactDiv baseCtx ("AlgFunField.intDefPoly", dPow, RatFunc.denominator rf)
                      val ci = PolyCtx.mul r (RatFunc.numerator rf, q)
                      val () = FunFieldBudget.checkPolyDegree (bdg, "AlgFunField", Int.max (0, PolyCtx.degree ci))
                    in
                      ci
                    end
                end)
          (* Infinite scale exponent k = max_{0 <= i < n, a_i <> 0} ceil(deg(a_i) / (n - i)) *)
          val infScaleExp =
            let
              fun loop (i, kMax) =
                if i >= n then kMax
                else
                  let val ai = Vector.sub (intDefPoly, i) in
                    if C.polyIsZero ai then loop (i + 1, kMax)
                    else
                      let
                        val d = PolyCtx.degree ai
                        val span = n - i
                        val needed = if d <= 0 then 0 else (d + span - 1) div span
                      in
                        loop (i + 1, Int.max (kMax, needed))
                      end
                  end
            in
              loop (0, 0)
            end
          (* Infinite monic polynomial f_oo(u, y_oo) = y_oo^n + sum_{i=0}^{n-1} (u^(k*(n-i)) * a_i(1/u)) * y_oo^i *)
          val infDefPoly =
            Vector.tabulate (n + 1, fn i =>
              if i = n then C.onePoly baseCtx
              else
                let val ai = Vector.sub (intDefPoly, i) in
                  if C.polyIsZero ai then C.emptyPoly ()
                  else C.polyReverse r (ai, infScaleExp * (n - i))
                end)
          val derivY = PolyCtx.deriv ktR defPoly
          val separable = Vector.length derivY > 0
          val disc = if separable then PolyCtx.disc ktCtx defPoly else C.rfracZero baseCtx
        in
          {degree = n,
           defPoly = defPoly,
           intDefPoly = intDefPoly,
           intScale = intScale,
           infDefPoly = infDefPoly,
           infScaleExp = infScaleExp,
           disc = disc,
           separable = separable}
        end
    end

  fun isConstantDefPoly (defPoly : 'a RatFunc.rfrac PolyCtx.poly) : bool =
    Vector.all (fn rf =>
      C.rfracIsZero rf orelse
      (PolyCtx.degree (RatFunc.numerator rf) <= 0 andalso PolyCtx.degree (RatFunc.denominator rf) <= 0)) defPoly

  fun extractConstDefPoly (baseCtx : 'a RingCtx.field_ctx, defPoly : 'a RatFunc.rfrac PolyCtx.poly)
        : 'a PolyCtx.poly =
    let val r = #ring baseCtx in
      PolyCtx.normalize r (Vector.map (fn rf =>
        if C.rfracIsZero rf then #zero r else Vector.sub (RatFunc.numerator rf, 0)) defPoly)
    end

  fun checkIrredFiniteField (ffCtx : 'a RingCtx.finite_field_ctx, defPoly : 'a RatFunc.rfrac PolyCtx.poly) : unit =
    if PolyCtx.degree defPoly <= 1 then ()
    else if isConstantDefPoly defPoly then
      let val cp = extractConstDefPoly (#field ffCtx, defPoly) in
        if PolyCtx.isIrreducibleFiniteField ffCtx cp then ()
        else MathError.raiseError (MathError.NotIrreducible, "AlgFunField.createFiniteField",
          "defining polynomial is reducible over base finite field")
      end
    else
      let
        val (_, facs) = PolyFactor.factorRatFuncFiniteField ffCtx defPoly
      in
        case facs of
          [(_, 1)] => ()
        | _ => MathError.raiseError (MathError.NotIrreducible, "AlgFunField.createFiniteField",
            "defining polynomial is reducible over F_q(x)")
      end

  fun checkIrredRat (defPoly : Rational.t RatFunc.rfrac PolyCtx.poly) : unit =
    if PolyCtx.degree defPoly <= 1 then ()
    else if isConstantDefPoly defPoly then
      let val cp = RatPoly.fromCoeffs (extractConstDefPoly (RingCtx.ratFieldCtx, defPoly)) in
        if PolyFactor.isIrreducibleRat cp then ()
        else MathError.raiseError (MathError.NotIrreducible, "AlgFunField.createRat",
          "defining polynomial is reducible over Q")
      end
    else
      let
        val (_, facs) = PolyFactor.factorRatFuncQ defPoly
      in
        case facs of
          [(_, 1)] => ()
        | _ => MathError.raiseError (MathError.NotIrreducible, "AlgFunField.createRat",
            "defining polynomial is reducible over Q(x)")
      end

  fun makeField (bdg, baseCtx, cap, defPoly0, {xName, yName}, checkIrred) : 'a field =
    let
      val m = buildIntegralModels (bdg, baseCtx, defPoly0)
      val () = checkIrred (#defPoly m)
    in
      {budget = bdg,
       baseCtx = baseCtx,
       ktCtx = RatFunc.fieldCtx baseCtx,
       cap = cap,
       xName = xName,
       yName = yName,
       degree = #degree m,
       defPoly = #defPoly m,
       intDefPoly = #intDefPoly m,
       intScale = #intScale m,
       infDefPoly = #infDefPoly m,
       infScaleExp = #infScaleExp m,
       disc = #disc m,
       separable = #separable m}
    end

  fun liftPolyPoly (baseCtx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly PolyCtx.poly)
        : 'a RatFunc.rfrac PolyCtx.poly =
    Vector.map (C.rfracFromPoly baseCtx) p

  fun createFiniteField (bdg, ffCtx, defPoly, names) =
    makeField (bdg, #field ffCtx, CapFiniteField ffCtx, defPoly, names,
      fn dp => checkIrredFiniteField (ffCtx, dp))

  fun createFiniteFieldPoly (bdg, ffCtx, defPoly, names) =
    createFiniteField (bdg, ffCtx, liftPolyPoly (#field ffCtx, defPoly), names)

  fun createRat (bdg, defPoly, names) =
    makeField (bdg, RingCtx.ratFieldCtx, CapRat (fn x => x, fn x => x), defPoly, names, checkIrredRat)

  fun createRatPoly (bdg, defPoly, names) =
    createRat (bdg, liftPolyPoly (RingCtx.ratFieldCtx, defPoly), names)

  fun create (bdg, baseCtx, defPoly, names) =
    makeField (bdg, baseCtx, CapNone, defPoly, names, fn _ => ())

  fun createWithFactor (bdg, baseCtx, factorUni, defPoly, names) =
    makeField (bdg, baseCtx, CapCustom factorUni, defPoly, names, fn _ => ())

  fun mpolyToPolyPoly (baseCtx : 'a RingCtx.field_ctx, p : 'a MPoly.mpoly, {xVar, yVar})
        : 'a PolyCtx.poly PolyCtx.poly * {xName : string, yName : string} =
    let
      val r = #ring baseCtx
      val vars = #vars (MPoly.spec p)
      val nv = Vector.length vars
    in
      if xVar < 0 orelse xVar >= nv orelse yVar < 0 orelse yVar >= nv orelse xVar = yVar then
        MathError.raiseError (MathError.Domain, "AlgFunField.fromBivariate",
          "invalid or equal xVar/yVar indices")
      else if MPoly.isZero p then
        MathError.raiseError (MathError.Domain, "AlgFunField.fromBivariate",
          "bivariate defining polynomial is zero")
      else
        let
          val degY = MPoly.degreeIn (p, yVar)
          val degX = Int.max (0, MPoly.degreeIn (p, xVar))
          val arr = Array.tabulate (degY + 1, fn _ => Array.array (degX + 1, #zero r))
          val () = List.app (fn (c, mono) =>
            let
              fun checkOthers i =
                if i >= nv then ()
                else if i <> xVar andalso i <> yVar andalso Vector.sub (mono, i) <> 0 then
                  MathError.raiseError (MathError.Domain, "AlgFunField.fromBivariate",
                    "polynomial depends on variables other than xVar and yVar")
                else checkOthers (i + 1)
              val () = checkOthers 0
              val ex = Vector.sub (mono, xVar)
              val ey = Vector.sub (mono, yVar)
              val row = Array.sub (arr, ey)
            in
              Array.update (row, ex, #add r (Array.sub (row, ex), c))
            end) (MPoly.toTerms p)
          val pp = Vector.tabulate (degY + 1, fn j =>
            PolyCtx.normalize r (Array.vector (Array.sub (arr, j))))
        in
          (pp, {xName = Vector.sub (vars, xVar), yName = Vector.sub (vars, yVar)})
        end
    end

  fun fromBivariateFiniteField (bdg, ffCtx, p, vars) =
    let val (pp, names) = mpolyToPolyPoly (#field ffCtx, p, vars) in
      createFiniteFieldPoly (bdg, ffCtx, pp, names)
    end

  fun fromBivariateRat (bdg, p, vars) =
    let val (pp, names) = mpolyToPolyPoly (RingCtx.ratFieldCtx, p, vars) in
      createRatPoly (bdg, pp, names)
    end

  (* ---- Inspection ---- *)

  fun budget (f : 'a field) = #budget f
  fun baseCtx (f : 'a field) = #baseCtx f
  fun baseRatFuncCtx (f : 'a field) = #ktCtx f
  fun finiteFieldOpt (f : 'a field) =
    case #cap f of
      CapFiniteField ff => SOME ff
    | _ => NONE
  fun varNames (f : 'a field) = {xName = #xName f, yName = #yName f}
  fun degree (f : 'a field) = #degree f
  fun definingPoly (f : 'a field) = #defPoly f
  fun integralDefiningPoly (f : 'a field) = #intDefPoly f
  fun integralScale (f : 'a field) = #intScale f
  fun infiniteDefiningPoly (f : 'a field) = #infDefPoly f
  fun infiniteScaleExp (f : 'a field) = #infScaleExp f
  fun discriminant (f : 'a field) = #disc f
  fun isSeparable (f : 'a field) = #separable f
  fun isGlobal (f : 'a field) = Option.isSome (finiteFieldOpt f)

  (* ---- Factorization callbacks attached to field ---- *)

  fun factorBasePoly (f : 'a field, p : 'a PolyCtx.poly) : 'a * ('a PolyCtx.poly * int) list =
    case #cap f of
      CapFiniteField ffCtx => PolyCtx.factorFiniteField ffCtx p
    | CapRat (toQ, fromQ) =>
        let
          val rp = RatPoly.fromCoeffs (Vector.map toQ p)
          val (lc, facs) = PolyFactor.factorRatPoly rp
        in
          (fromQ lc, List.map (fn (g, e) => (Vector.map fromQ (RatPoly.toCoeffs g), e)) facs)
        end
    | CapCustom fnUni => fnUni p
    | CapNone =>
        let
          val bCtx = #baseCtx f
          val pNorm = PolyCtx.normalize (#ring bCtx) p
        in
          if C.polyIsZero pNorm then
            MathError.raiseError (MathError.Domain, "AlgFunField.factorBasePoly",
              "cannot factor zero polynomial")
          else if PolyCtx.degree pNorm = 0 then (Vector.sub (pNorm, 0), [])
          else if PolyCtx.degree pNorm = 1 then
            (C.polyLead (#ring bCtx) pNorm, [(PolyCtx.makeMonic bCtx pNorm, 1)])
          else
            MathError.raiseError (MathError.Unsupported, "AlgFunField.factorBasePoly",
              "base field has no polynomial factorizer attached")
        end

  fun factorExtPoly (f : 'a field, modPoly : 'a PolyCtx.poly, g : 'a PolyCtx.poly PolyCtx.poly)
        : 'a PolyCtx.poly * ('a PolyCtx.poly PolyCtx.poly * int) list =
    case #cap f of
      CapFiniteField ffCtx =>
        let
          val extFf = C.finiteFieldExtCtx (ffCtx, modPoly)
        in
          PolyCtx.factorFiniteField extFf g
        end
    | CapRat (toQ, fromQ) =>
        let
          val modNorm = PolyCtx.makeMonic (#baseCtx f) (PolyCtx.normalize (#ring (#baseCtx f)) modPoly)
          val dMod = PolyCtx.degree modNorm
        in
          if dMod = 1 then
            let
              val r = #ring (#baseCtx f)
              val extCtx = PolyCtx.algExtFieldCtx (#baseCtx f) (modNorm, "a")
              val extR = #ring extCtx
              val gNorm = PolyCtx.normalize extR g
              val lc = C.polyLead extR gNorm
              val gBase = PolyCtx.normalize r (Vector.map (fn ci =>
                if C.polyIsZero ci then #zero r else Vector.sub (ci, 0)) gNorm)
              val (_, facs) = factorBasePoly (f, gBase)
              val lifted = List.map (fn (h, e) =>
                (PolyCtx.normalize extR (Vector.map (C.constPoly (#baseCtx f)) h), e)) facs
            in
              (lc, lifted)
            end
          else
            let
              val minQ = RatPoly.fromCoeffs (Vector.map toQ modNorm)
              val gQ = Vector.map (Vector.map toQ) g
              val (lcQ, facsQ) = PolyFactor.factorAlgExtQ (minQ, gQ)
            in
              (Vector.map fromQ lcQ,
               List.map (fn (h, e) => (Vector.map (Vector.map fromQ) h, e)) facsQ)
            end
        end
    | CapCustom fnUni =>
        C.tragerFactorExt (#baseCtx f, fnUni, modPoly, g)
    | CapNone =>
        let
          val extCtx = PolyCtx.algExtFieldCtx (#baseCtx f) (modPoly, "a")
          val extR = #ring extCtx
          val gNorm = PolyCtx.normalize extR g
        in
          if PolyCtx.degree gNorm = 0 then (C.polyLead extR gNorm, [])
          else if PolyCtx.degree gNorm = 1 then (C.polyLead extR gNorm, [(PolyCtx.makeMonic extCtx gNorm, 1)])
          else MathError.raiseError (MathError.Unsupported, "AlgFunField.factorExtPoly",
            "base field has no extension polynomial factorizer attached")
        end

  (* ---- Element arithmetic ---- *)

  fun zero (f : 'a field) : 'a elt =
    let val z = #zero (#ring (#ktCtx f)) in Vector.tabulate (#degree f, fn _ => z) end

  fun one (f : 'a field) : 'a elt =
    let
      val ktR = #ring (#ktCtx f)
    in
      Vector.tabulate (#degree f, fn i => if i = 0 then #one ktR else #zero ktR)
    end

  fun fromRatFunc (f : 'a field, rf : 'a RatFunc.rfrac) : 'a elt =
    let
      val z = #zero (#ring (#ktCtx f))
    in
      Vector.tabulate (#degree f, fn i => if i = 0 then rf else z)
    end

  fun fromBase (f : 'a field, c : 'a) : 'a elt =
    fromRatFunc (f, C.rfracFromPoly (#baseCtx f) (C.constPoly (#baseCtx f) c))

  fun fromBasePoly (f : 'a field, p : 'a PolyCtx.poly) : 'a elt =
    fromRatFunc (f, C.rfracFromPoly (#baseCtx f) p)

  fun baseGen (f : 'a field) : 'a elt =
    fromBasePoly (f, C.xPoly (#baseCtx f))

  fun gen (f : 'a field) : 'a elt =
    let
      val ktCtx = #ktCtx f
      val ktR = #ring ktCtx
      val n = #degree f
    in
      if n = 1 then
        (* y = -c_0 where defPoly = y + c_0 *)
        Vector.fromList [#neg ktR (Vector.sub (#defPoly f, 0))]
      else
        Vector.tabulate (n, fn i => if i = 1 then #one ktR else #zero ktR)
    end

  fun fromCoeffs (f : 'a field, cs : 'a RatFunc.rfrac vector) : 'a elt =
    let
      val ktCtx = #ktCtx f
      val n = #degree f
    in
      if Vector.length cs = n then cs
      else C.algToVec (ktCtx, n, C.algPolyRed ktCtx (#defPoly f, cs))
    end

  fun toCoeffs (_ : 'a field, a : 'a elt) : 'a RatFunc.rfrac vector = a

  fun isZero (_ : 'a field, a : 'a elt) : bool =
    Vector.all C.rfracIsZero a

  fun equal (f : 'a field, a : 'a elt, b : 'a elt) : bool =
    let
      val ktR = #ring (#ktCtx f)
      val n = #degree f
      fun go i =
        if i >= n then true
        else #equal ktR (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun compare (f : 'a field, a : 'a elt, b : 'a elt) : order =
    let
      val ktR = #ring (#ktCtx f)
      val n = #degree f
      fun go i =
        if i < 0 then EQUAL
        else
          case #compare ktR (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i - 1)
          | ord => ord
    in
      go (n - 1)
    end

  fun add (f : 'a field, a : 'a elt, b : 'a elt) : 'a elt =
    let val ktR = #ring (#ktCtx f) in
      Vector.tabulate (#degree f, fn i => #add ktR (Vector.sub (a, i), Vector.sub (b, i)))
    end

  fun sub (f : 'a field, a : 'a elt, b : 'a elt) : 'a elt =
    let val ktR = #ring (#ktCtx f) in
      Vector.tabulate (#degree f, fn i => #sub ktR (Vector.sub (a, i), Vector.sub (b, i)))
    end

  fun neg (f : 'a field, a : 'a elt) : 'a elt =
    let val ktR = #ring (#ktCtx f) in Vector.map (#neg ktR) a end

  fun mul (f : 'a field, a : 'a elt, b : 'a elt) : 'a elt =
    C.algMulVec (#ktCtx f, #defPoly f, #degree f, a, b)

  fun inv (f : 'a field, a : 'a elt) : 'a elt =
    if isZero (f, a) then
      MathError.raiseError (MathError.DivByZero, "AlgFunField.inv", "inversion of zero element")
    else
      let
        val ktCtx = #ktCtx f
        val pA = C.algFromVec (ktCtx, a)
        val {g, u, ...} = PolyCtx.gcdExt ktCtx (pA, #defPoly f)
      in
        if PolyCtx.degree g = 0 then
          let
            val invG = #inv ktCtx (Vector.sub (g, 0))
            val uNorm = Vector.map (fn c => #mul (#ring ktCtx) (invG, c)) u
          in
            C.algToVec (ktCtx, #degree f, C.algPolyRed ktCtx (#defPoly f, uNorm))
          end
        else
          MathError.raiseError (MathError.NotIrreducible, "AlgFunField.inv",
            "zero divisor encountered: defining polynomial is reducible")
      end

  fun divF (f : 'a field, a : 'a elt, b : 'a elt) : 'a elt =
    if isZero (f, b) then
      MathError.raiseError (MathError.DivByZero, "AlgFunField.divF", "division by zero element")
    else
      mul (f, a, inv (f, b))

  fun pow (f : 'a field, a : 'a elt, e : IntInf.int) : 'a elt =
    let
      fun powPos (base, k, acc) =
        if k = zeroI then acc
        else
          let val acc' = if IntInf.rem (k, IntInf.fromInt 2) = oneI then mul (f, acc, base) else acc in
            if k = oneI then acc'
            else powPos (mul (f, base, base), IntInf.quot (k, IntInf.fromInt 2), acc')
          end
    in
      if e = zeroI then one f
      else if IntInf.< (e, zeroI) then powPos (inv (f, a), IntInf.~ e, one f)
      else powPos (a, e, one f)
    end

  fun toString (f : 'a field, a : 'a elt) : string =
    let
      val ktR = #ring (#ktCtx f)
      val yn = #yName f
      val n = #degree f
      fun fmtTerm (k, c) =
        let
          val cs = #toString ktR c
        in
          if k = 0 then cs
          else if k = 1 then
            if #equal ktR (c, #one ktR) then yn else "(" ^ cs ^ ")*" ^ yn
          else
            let val yp = yn ^ "^" ^ Int.toString k in
              if #equal ktR (c, #one ktR) then yp else "(" ^ cs ^ ")*" ^ yp
            end
        end
      fun collect (k, acc) =
        if k < 0 then
          case acc of
            [] => #toString (#ring (#baseCtx f)) (#zero (#ring (#baseCtx f)))
          | _ => String.concatWith " + " (List.rev acc)
        else
          let val ck = Vector.sub (a, k) in
            if C.rfracIsZero ck then collect (k - 1, acc)
            else collect (k - 1, fmtTerm (k, ck) :: acc)
          end
    in
      collect (n - 1, [])
    end

  (* ---- Representation matrix, trace, norm, charPoly, minPoly, derivation ---- *)

  fun representationMatrix (f : 'a field, a : 'a elt) : 'a RatFunc.rfrac MatCtx.mat =
    let
      val n = #degree f
      val y = gen f
      fun build (i, yPow, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else build (i + 1, mul (f, yPow, y), mul (f, yPow, a) :: acc)
    in
      build (0, one f, [])
    end

  fun trace (f : 'a field, a : 'a elt) : 'a RatFunc.rfrac =
    let
      val m = representationMatrix (f, a)
      val n = #degree f
      val ktR = #ring (#ktCtx f)
      fun sumDiag (i, acc) =
        if i >= n then acc
        else sumDiag (i + 1, #add ktR (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      sumDiag (0, #zero ktR)
    end

  fun norm (f : 'a field, a : 'a elt) : 'a RatFunc.rfrac =
    MatCtx.det (#ktCtx f) (representationMatrix (f, a))

  fun charPoly (f : 'a field, a : 'a elt) : 'a RatFunc.rfrac PolyCtx.poly =
    MatCtx.charPoly (#ktCtx f) (representationMatrix (f, a))

  fun minPoly (f : 'a field, a : 'a elt) : 'a RatFunc.rfrac PolyCtx.poly =
    MatCtx.minPoly (#ktCtx f) (representationMatrix (f, a))

  fun derivBase (f : 'a field, a : 'a elt) : 'a elt =
    if not (#separable f) then
      MathError.raiseError (MathError.Unsupported, "AlgFunField.derivBase",
        "derivation with respect to x requires a separable extension")
    else
      let
        val bCtx = #baseCtx f
        val ktCtx = #ktCtx f
        val ktR = #ring ktCtx
        val n = #degree f
        val dp = #defPoly f
        (* f_x(x, y) = sum_{i=0}^{n-1} c_i'(x) y^i *)
        val fx = Vector.tabulate (n, fn i => RatFunc.deriv bCtx (Vector.sub (dp, i)))
        (* f_y(x, y) = sum_{i=1}^n i * c_i(x) y^(i-1) reduced mod defPoly *)
        val fyPoly = PolyCtx.deriv ktR dp
        val fy = C.algToVec (ktCtx, n, C.algPolyRed ktCtx (dp, fyPoly))
        val dydx = neg (f, divF (f, fx, fy))
        val daDx = Vector.tabulate (n, fn i => RatFunc.deriv bCtx (Vector.sub (a, i)))
        val daDyPoly = PolyCtx.deriv ktR (C.algFromVec (ktCtx, a))
        val daDy = C.algToVec (ktCtx, n, C.algPolyRed ktCtx (dp, daDyPoly))
      in
        add (f, daDx, mul (f, daDy, dydx))
      end

  fun fieldCtx (f : 'a field) : 'a elt RingCtx.field_ctx =
    let
      val bCtx = #baseCtx f
      val r = #ring bCtx
      val ring : 'a elt RingCtx.ring_ctx = {
        name = #name r ^ "(" ^ #xName f ^ ")[" ^ #yName f ^ "]",
        isCommutative = true,
        characteristic = #characteristic r,
        zero = zero f,
        one = one f,
        isZero = fn a => isZero (f, a),
        equal = fn (a, b) => equal (f, a, b),
        compare = fn (a, b) => compare (f, a, b),
        toString = fn a => toString (f, a),
        add = fn (a, b) => add (f, a, b),
        sub = fn (a, b) => sub (f, a, b),
        neg = fn a => neg (f, a),
        mul = fn (a, b) => mul (f, a, b),
        fromInt = fn k => fromBase (f, #fromInt r k),
        invOpt = fn a => if isZero (f, a) then NONE else SOME (inv (f, a))
      }
    in
      {ring = ring,
       inv = fn a => inv (f, a),
       divF = fn (a, b) => divF (f, a, b),
       fromRational = fn q => fromBase (f, #fromRational bCtx q)}
    end

  (* ---- Exact constant field and genus via finite + infinite maximal orders ---- *)

  fun intCoordsToElt (f : 'a field, vInt : 'a RatFunc.rfrac vector) : 'a elt =
    let
      val bCtx = #baseCtx f
      val r = #ring bCtx
      val dScale = #intScale f
    in
      Vector.tabulate (#degree f, fn i =>
        let val di = C.rfracFromPoly bCtx (C.polyPow r (dScale, i)) in
          RatFunc.mul bCtx (Vector.sub (vInt, i), di)
        end)
    end

  fun factorBaseOptOf (f : 'a field) : ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) option =
    case #cap f of
      CapNone => NONE
    | _ => SOME (fn p => factorBasePoly (f, p))

  fun computeMaximalOrdersAndConst (f : 'a field) =
    if not (#separable f) then
      MathError.raiseError (MathError.Unsupported, "AlgFunField",
        "maximal orders and genus require a separable extension over K(x)")
    else
      let
        val bdg = #budget f
        val bCtx = #baseCtx f
        val ffOpt = finiteFieldOpt f
        val facOpt = factorBaseOptOf f
        val intDefRF = liftPolyPoly (bCtx, #intDefPoly f)
        val infDefRF = liftPolyPoly (bCtx, #infDefPoly f)
        val finOrd = C.maximalOrderCore (bdg, bCtx, ffOpt, facOpt, intDefRF, false)
        val infOrd = C.maximalOrderCore (bdg, bCtx, ffOpt, facOpt, infDefRF, true)
        val constRes =
          C.computeExactConstantFieldCore
            (bdg, bCtx, intDefRF, #infScaleExp f, #basisMat finOrd, #basisMatInv infOrd)
      in
        {finDisc = #discPoly finOrd,
         infDisc = #discPoly infOrd,
         constDeg = #constDeg constRes,
         basisIntCoords = #basisIntCoords constRes}
      end

  fun exactConstantField (f : 'a field) : 'a constant_field_info =
    let
      val bCtx = #baseCtx f
      val r = #ring bCtx
      val {constDeg, basisIntCoords, ...} = computeMaximalOrdersAndConst f
      val basisElts = Vector.map (fn v => intCoordsToElt (f, v)) basisIntCoords
    in
      if constDeg <= 1 then
        {degree = 1,
         basis = Vector.fromList [one f],
         generator = one f,
         minPoly = PolyCtx.normalize r (Vector.fromList [#neg r (#one r), #one r])}
      else
        let
          (* Extract constant minimal polynomial over K of an algebraic constant alpha in F *)
          fun constMinPoly (alpha : 'a elt) : 'a PolyCtx.poly =
            let
              val mpKt = minPoly (f, alpha)
            in
              PolyCtx.normalize r (Vector.map (fn rf =>
                if C.rfracIsZero rf then #zero r else Vector.sub (RatFunc.numerator rf, 0)) mpKt)
            end
          fun findGen (idx : int) : 'a elt * 'a PolyCtx.poly =
            if idx < constDeg then
              let
                val cand = Vector.sub (basisElts, idx)
                val mp = constMinPoly cand
              in
                if PolyCtx.degree mp = constDeg then (cand, mp)
                else findGen (idx + 1)
              end
            else
              let
                fun tryComb (k : int) =
                  if k > 100 then (Vector.sub (basisElts, 0), constMinPoly (Vector.sub (basisElts, 0)))
                  else
                    let
                      val kS = #fromInt r (IntInf.fromInt k)
                      fun build (i, cPow, acc) =
                        if i >= constDeg then acc
                        else
                          let
                            val term = mul (f, fromBase (f, cPow), Vector.sub (basisElts, i))
                          in
                            build (i + 1, #mul r (cPow, kS), add (f, acc, term))
                          end
                      val cand = build (0, #one r, zero f)
                      val mp = constMinPoly cand
                    in
                      if PolyCtx.degree mp = constDeg then (cand, mp)
                      else tryComb (k + 1)
                    end
              in
                tryComb 1
              end
          val (genElt, mp) = findGen 0
        in
          {degree = constDeg,
           basis = basisElts,
           generator = genElt,
           minPoly = mp}
        end
    end

  fun exactConstantDegree (f : 'a field) : int =
    #constDeg (computeMaximalOrdersAndConst f)

  fun genus (f : 'a field) : int =
    let
      val bCtx = #baseCtx f
      val {finDisc, infDisc, constDeg, ...} = computeMaximalOrdersAndConst f
      val degFin = Int.max (0, PolyCtx.degree finDisc)
      val valInf = C.polyValAt bCtx (infDisc, C.xPoly bCtx)
      val num = ~2 * (#degree f) + degFin + valInf
      val den = 2 * constDeg
    in
      if num mod den <> 0 then
        MathError.raiseError (MathError.Singular, "AlgFunField.genus",
          "Hurwitz formula yielded non-integer genus")
      else
        1 + (num div den)
    end

  (* ---- Relative extension towers F = E[z]/(h(z)) over E / K(x) ---- *)

  fun extend (baseE : 'a field, relPoly0 : 'a elt PolyCtx.poly, genName : string) : 'a tower_ext =
    let
      val bdg = #budget baseE
      val bCtx = #baseCtx baseE
      val r = #ring bCtx
      val ktCtx = #ktCtx baseE
      val ktR = #ring ktCtx
      val eCtx = fieldCtx baseE
      val eR = #ring eCtx
      val relPolyNorm = PolyCtx.normalize eR relPoly0
      val m = PolyCtx.degree relPolyNorm
      val nE = #degree baseE
      val totalN = m * nE
    in
      if m < 1 then
        MathError.raiseError (MathError.Domain, "AlgFunField.extend",
          "relative defining polynomial must have degree >= 1")
      else
        let
          val () = FunFieldBudget.checkExtensionDegree (bdg, "AlgFunField.extend", totalN)
          val relPoly = PolyCtx.makeMonic eCtx relPolyNorm
          (* Represent elements of E[z]/(relPoly) as length-m vectors over E,
             and flatten to length-totalN vectors over K(x) via basis {y^i * z^j} (index j*nE + i). *)
          fun relMul (a : 'a elt vector, b : 'a elt vector) : 'a elt vector =
            let
              val prod = PolyCtx.mul eR (PolyCtx.normalize eR a, PolyCtx.normalize eR b)
              val (_, rem) = PolyCtx.divRem eCtx (prod, relPoly)
              val len = Vector.length rem
            in
              Vector.tabulate (m, fn j => if j < len then Vector.sub (rem, j) else zero baseE)
            end
          fun relAdd (a : 'a elt vector, b : 'a elt vector) : 'a elt vector =
            Vector.tabulate (m, fn j => add (baseE, Vector.sub (a, j), Vector.sub (b, j)))
          fun relOne () : 'a elt vector =
            Vector.tabulate (m, fn j => if j = 0 then one baseE else zero baseE)
          fun relZ () : 'a elt vector =
            if m = 1 then Vector.fromList [neg (baseE, Vector.sub (relPoly, 0))]
            else Vector.tabulate (m, fn j => if j = 1 then one baseE else zero baseE)
          fun relFromE (e : 'a elt) : 'a elt vector =
            Vector.tabulate (m, fn j => if j = 0 then e else zero baseE)
          fun flatten (v : 'a elt vector) : 'a RatFunc.rfrac vector =
            Vector.tabulate (totalN, fn idx =>
              let
                val j = idx div nE
                val i = idx mod nE
              in
                Vector.sub (Vector.sub (v, j), i)
              end)
          (* Search for s in K[x] such that w = z + s * y is a primitive element of F / K(x) *)
          fun candS (step : int) : 'a RatFunc.rfrac =
            if step = 0 then C.rfracZero bCtx
            else if step = 1 then C.rfracOne bCtx
            else if step <= 10 then
              (* Polynomial x^(step - 1) *)
              C.rfracFromPoly bCtx (C.polyPow r (C.xPoly bCtx, step - 1))
            else
              (* x + (step - 10) *)
              C.rfracFromPoly bCtx
                (PolyCtx.normalize r (Vector.fromList [#fromInt r (IntInf.fromInt (step - 10)), #one r]))
          fun findPrimitive (step : int) =
            if step > 40 then
              MathError.raiseError (MathError.NotIrreducible, "AlgFunField.extend",
                "failed to find primitive element for tower extension (relative polynomial may be reducible)")
            else
              let
                val s = candS step
                val sy = fromRatFunc (baseE, s)
                val w = relAdd (relZ (), relFromE (mul (baseE, sy, gen baseE)))
                (* Build power matrix V whose k-th row is flatten(w^k) for k = 0..totalN-1 *)
                fun buildV (k, cur, acc) =
                  if k >= totalN then (Vector.fromList (List.rev acc), cur)
                  else buildV (k + 1, relMul (cur, w), flatten cur :: acc)
                val (vMat, wPowN) = buildV (0, relOne (), [])
              in
                case MatCtx.invOpt ktCtx vMat of
                  NONE => findPrimitive (step + 1)
                | SOME vInv =>
                    let
                      val wNFlat = flatten wPowN
                      val coeffs = C.vecMatMul ktR (wNFlat, vInv)
                      (* w^N = sum c_k w^k => minPoly(w) = W^N - sum c_k W^k *)
                      val absDefPoly =
                        Vector.tabulate (totalN + 1, fn k =>
                          if k = totalN then #one ktR else #neg ktR (Vector.sub (coeffs, k)))
                    in
                      (absDefPoly, vInv)
                    end
              end
          val (absDefPoly, vInv) = findPrimitive 0
          val extF =
            makeField (bdg, bCtx, #cap baseE, absDefPoly, {xName = #xName baseE, yName = genName},
              fn _ => ())
          (* Row i of vInv (for 0 <= i < nE) expresses y^i in {1, w, ..., w^(totalN-1)} *)
          fun embedFn (e : 'a elt) : 'a elt =
            let
              val out = Array.array (totalN, #zero ktR)
              fun loopI i =
                if i >= nE then ()
                else
                  let val ci = Vector.sub (e, i) in
                    if C.rfracIsZero ci then loopI (i + 1)
                    else
                      let
                        val row = Vector.sub (vInv, i)
                        fun loopK k =
                          if k >= totalN then ()
                          else
                            (Array.update (out, k, #add ktR (Array.sub (out, k), #mul ktR (ci, Vector.sub (row, k))));
                             loopK (k + 1))
                      in
                        loopK 0;
                        loopI (i + 1)
                      end
                  end
              val () = loopI 0
            in
              Array.vector out
            end
          (* Preimage E <- F via solving sum_{i=0}^{nE-1} c_i * embed(y^i) = alpha over K(x) *)
          val embBasisMat = Vector.tabulate (nE, fn i => Vector.sub (vInv, i))
          fun preimageFn (alpha : 'a elt) : 'a elt option =
            case MatCtx.inverseImage ktCtx (embBasisMat, Vector.fromList [alpha]) of
              SOME sol => SOME (Vector.sub (sol, 0))
            | NONE => NONE
          val relGenElt =
            let
              val zFlat = flatten (relZ ())
            in
              C.vecMatMul ktR (zFlat, vInv)
            end
          val embedMap = MathMap.totalMap {
            domainName = #name (#ring eCtx),
            codomainName = #name (#ring (fieldCtx extF)),
            apply = embedFn,
            preimageOpt = SOME preimageFn
          }
          val embedHom = MathMap.makeHom {
            kind = MathMap.FieldHom,
            map = embedMap,
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME (m = 1),
            kernelGensOpt = SOME [],
            imageGensOpt = NONE
          }
        in
          {baseField = baseE,
           extField = extF,
           embed = embedHom,
           relGen = relGenElt,
           relDegree = m}
        end
    end

  (* ---- Relative trace, norm, and minimal polynomial over E <= F ---- *)

  fun relRepMatrix ({baseField, extField, embed, relGen, relDegree} : 'a tower_ext, a : 'a elt)
        : 'a elt MatCtx.mat =
    let
      (* Basis of F over E is 1, z, z^2, ..., z^(m-1) *)
      val ktCtx = #ktCtx extField
      val nE = #degree baseField
      val totalN = #degree extField
      val eBasisInF =
        let
          fun build (j, zPow, acc) =
            if j >= relDegree then Vector.fromList (List.rev acc)
            else build (j + 1, mul (extField, zPow, relGen), zPow :: acc)
        in
          build (0, one extField, [])
        end
      (* Full K(x)-basis of F ordered as {embed(y^i) * z^j} *)
      val yInF = MathMap.applyHom (embed, gen baseField)
      val yPows =
        let
          fun build (i, cur, acc) =
            if i >= nE then Vector.fromList (List.rev acc)
            else build (i + 1, mul (extField, cur, yInF), cur :: acc)
        in
          build (0, one extField, [])
        end
      val changeMat =
        Vector.tabulate (totalN, fn idx =>
          let
            val j = idx div nE
            val i = idx mod nE
          in
            mul (extField, Vector.sub (yPows, i), Vector.sub (eBasisInF, j))
          end)
      val changeInv =
        case MatCtx.invOpt ktCtx changeMat of
          SOME invM => invM
        | NONE => MathError.raiseError (MathError.Singular, "AlgFunField.relRepMatrix",
            "relative basis matrix is singular")
      val ktR = #ring ktCtx
      fun toRelCoords (x : 'a elt) : 'a elt vector =
        let val flat = C.vecMatMul ktR (x, changeInv) in
          Vector.tabulate (relDegree, fn j =>
            Vector.tabulate (nE, fn i => Vector.sub (flat, j * nE + i)))
        end
    in
      Vector.tabulate (relDegree, fn j =>
        toRelCoords (mul (extField, Vector.sub (eBasisInF, j), a)))
    end

  fun relTrace (tower : 'a tower_ext, a : 'a elt) : 'a elt =
    let
      val eF = #baseField tower
      val mat = relRepMatrix (tower, a)
      val m = #relDegree tower
      fun sumDiag (i, acc) =
        if i >= m then acc
        else sumDiag (i + 1, add (eF, acc, Vector.sub (Vector.sub (mat, i), i)))
    in
      sumDiag (0, zero eF)
    end

  fun relNorm (tower : 'a tower_ext, a : 'a elt) : 'a elt =
    MatCtx.det (fieldCtx (#baseField tower)) (relRepMatrix (tower, a))

  fun relMinPoly (tower : 'a tower_ext, a : 'a elt) : 'a elt PolyCtx.poly =
    MatCtx.minPoly (fieldCtx (#baseField tower)) (relRepMatrix (tower, a))
end
