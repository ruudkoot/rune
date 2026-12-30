(* Algebraic curves bridging `Scheme` and `AlgFunField`: arithmetic and
   geometric genus, local singularities and exact delta invariants via
   iterated quadratic blowups, Fulton local intersection multiplicities,
   places, divisors, Hess Riemann-Roch spaces, exact adjoint linear systems,
   canonical embeddings, hyperelliptic detection and Weierstrass models,
   Weierstrass places, finite automorphism groups with permutation actions,
   isomorphism testing, rational parametrization, and zeta L-polynomials.

   Implements: ALG_CURVE where type 'a ambient = 'a Scheme.ambient
   where type 'a scheme = 'a Scheme.scheme
   where type 'a scheme_map = 'a SchemeMap.scheme_map
   where type 'a linear_system = 'a LinearSystem.linear_system *)

structure AlgCurve :> ALG_CURVE
    where type 'a ambient = 'a Scheme.ambient
    where type 'a scheme = 'a Scheme.scheme
    where type 'a scheme_map = 'a SchemeMap.scheme_map
    where type 'a linear_system = 'a LinearSystem.linear_system =
struct
  structure SC = Scheme
  structure SM = SchemeMap
  structure LS = LinearSystem
  structure SB = SchemeBudget
  structure MP = MPoly
  structure PC = PolyCtx
  structure RF = RatFunc
  structure PF = PolyFactor
  structure PI = PolyIdeal
  structure GC = GroebnerCtx
  structure MC = MatCtx
  structure RC = RingCtx
  structure AC = AlgClosure
  structure QF = QuadForm
  structure PS = PowerSeries
  structure AF = AlgFunField
  structure FO = FunOrder
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch
  structure CG = FunClassGroup
  structure MM = MathMap
  structure PM = Perm
  structure E = MathError
  structure R = Rational

  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  type 'a ambient = 'a SC.ambient
  type 'a scheme = 'a SC.scheme
  type 'a scheme_map = 'a SM.scheme_map
  type 'a linear_system = 'a LS.linear_system

  type 'a curve = {
    scheme : 'a scheme,
    defPolyOpt : 'a MP.mpoly option,
    funFieldOpt : 'a AF.field option
  }

  type 'a point = 'a vector

  type 'a singular_point = {
    point : 'a point,
    multiplicity : int,
    isNode : bool,
    isCusp : bool,
    deltaInvariant : int
  }

  type 'a divisor_group = {
    curve : 'a curve,
    funField : 'a AF.field,
    canonicalDivisor : 'a DV.divisor
  }

  type 'a rr_space = {
    divisor : 'a DV.divisor,
    dim : int,
    basis : 'a AF.elt vector,
    map : ('a vector, 'a AF.elt) MM.hom
  }

  type 'a weierstrass_point = {
    place : 'a PL.place,
    weight : int,
    gaps : int list
  }

  type 'a curve_aut = {
    schemeMap : 'a scheme_map,
    orderOpt : int option
  }

  type 'a aut_group_info = {
    generators : 'a curve_aut list,
    order : IntInf.int,
    permAction : PM.t list
  }

  type 'a hyperelliptic_info = {
    isHyperelliptic : bool,
    weierstrassModel : 'a curve option,
    isomorphism : 'a scheme_map option
  }

  type 'a ff_bridge = {
    funField : 'a AF.field,
    patchIdx : int,                     (* ~1 for affine, >= 0 for projective patch *)
    xCoordIdx : int,                    (* affine coordinate index mapped to baseGen *)
    yCoordIdx : int,                    (* affine coordinate index mapped to gen, or ~1 for space primitive *)
    coordElts : 'a AF.elt vector,       (* affine coordinates in K(C) *)
    homElts : 'a AF.elt vector,         (* projective/affine ambient coordinates in K(C) *)
    patchDefPolyOpt : 'a MP.mpoly option (* dehomogenized bivariate polynomial when plane *)
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Budget and basic helpers ---- *)

  fun validateBudget (bdg : budget, oper : string) : unit =
    SB.validate (bdg, oper)

  fun toCommAlgBudget (bdg : budget) : PI.budget =
    SB.toCommAlgBudget bdg

  fun toFunFieldBudget (bdg : budget) : FunFieldBudget.t =
    SB.toFunFieldBudget bdg

  fun requireDecided (oper : string, d : ('a, 'p) E.decision) : 'a =
    case d of
      E.Decided v => v
    | E.Undetermined {reason, ...} => E.raiseError (E.Budget, oper, reason)

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalSpec (s1 : MP.ring_spec, s2 : MP.ring_spec) : bool =
    equalStringVec (#vars s1, #vars s2)

  fun equalAmbientKind (SC.Affine a, SC.Affine b) = a = b
    | equalAmbientKind (SC.Projective a, SC.Projective b) = a = b
    | equalAmbientKind (SC.WeightedProjective a, SC.WeightedProjective b) = equalIntVec (a, b)
    | equalAmbientKind (SC.ProductProjective a, SC.ProductProjective b) = equalIntVec (a, b)
    | equalAmbientKind _ = false

  fun equalAmbient (a1 : 'a ambient, a2 : 'a ambient) : bool =
    let
      val r1 = #ring (SC.ambientField a1)
      val r2 = #ring (SC.ambientField a2)
    in
      equalAmbientKind (SC.ambientKind a1, SC.ambientKind a2)
      andalso equalSpec (SC.ambientRingSpec a1, SC.ambientRingSpec a2)
      andalso #characteristic r1 = #characteristic r2
      andalso #name r1 = #name r2
    end

  fun freshVarName (used : string vector, base : string) : string =
    let
      val n = Vector.length used
      fun exists s =
        let fun go i = i < n andalso (Vector.sub (used, i) = s orelse go (i + 1)) in go 0 end
      fun tryK k =
        let val cand = if k = 0 then base else base ^ Int.toString k in
          if exists cand then tryK (k + 1) else cand
        end
    in
      tryK 0
    end

  fun polyConst (r : 'a RC.ring_ctx) (c : 'a) : 'a PC.poly =
    if #isZero r c then Vector.fromList [] else Vector.fromList [c]

  fun polyOne (r : 'a RC.ring_ctx) : 'a PC.poly = Vector.fromList [#one r]
  fun polyX (r : 'a RC.ring_ctx) : 'a PC.poly = Vector.fromList [#zero r, #one r]

  fun polyPow (r : 'a RC.ring_ctx) (p : 'a PC.poly, e : int) : 'a PC.poly =
    if e <= 0 then polyOne r
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then PC.mul r (acc, base) else acc in
              if k <= 1 then acc'
              else go (PC.mul r (base, base), k div 2, acc')
            end
      in
        go (p, e, polyOne r)
      end

  fun polyLead (r : 'a RC.ring_ctx) (p : 'a PC.poly) : 'a =
    let val n = Vector.length p in
      if n = 0 then #zero r else Vector.sub (p, n - 1)
    end

  fun polyScale (r : 'a RC.ring_ctx) (c : 'a, p : 'a PC.poly) : 'a PC.poly =
    if #isZero r c then Vector.fromList []
    else PC.normalize r (Vector.map (fn x => #mul r (c, x)) p)

  fun mpolyMono (r : 'a RC.ring_ctx, sp : MP.ring_spec, m : MP.mono) : 'a MP.mpoly =
    MP.fromTerms r (sp, [(#one r, m)])

  fun mpolyGcdList (fctx : 'a RC.field_ctx, ps : 'a MP.mpoly list) : 'a MP.mpoly option =
    let val nz = List.filter (fn p => not (MP.isZero p)) ps in
      case nz of
        [] => NONE
      | p0 :: rest => SOME (List.foldl (fn (p, acc) => MP.gcdField fctx (acc, p)) p0 rest)
    end

  fun simplifyPolyVec (fctx : 'a RC.field_ctx, v : 'a MP.mpoly vector) : 'a MP.mpoly vector =
    let val ps = Vector.foldr (op ::) [] v in
      case mpolyGcdList (fctx, ps) of
        NONE => v
      | SOME g =>
          if MP.isZero g orelse MP.totalDegree g <= 0 then v
          else
            Vector.map (fn p =>
              if MP.isZero p then p
              else Option.getOpt (MP.exactDivField fctx (p, g), p)) v
    end

  fun equalPoint (r : 'a RC.ring_ctx) (a : 'a point, b : 'a point) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (#equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun normalizeProjPoint (fctx : 'a RC.field_ctx, pt : 'a point) : 'a point =
    let
      val r = #ring fctx
      val n = Vector.length pt
      fun findFirst i =
        if i >= n then NONE
        else if not (#isZero r (Vector.sub (pt, i))) then SOME i
        else findFirst (i + 1)
    in
      case findFirst 0 of
        NONE => pt
      | SOME k =>
          let val invK = #inv fctx (Vector.sub (pt, k)) in
            Vector.map (fn c => #mul r (invK, c)) pt
          end
    end

  (* ---- Field capability and univariate factorizer synthesis ---- *)

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (exp, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, base), m) else acc
            val exp' = IntInf.~>> (exp, 0w1)
          in
            if exp' = zeroI then acc'
            else go (IntInf.mod (IntInf.* (base, base), m), exp', acc')
          end
    in
      go (IntInf.mod (b, m), e, oneI)
    end

  fun smallestPrimRootModP (p : IntInf.int) : IntInf.int =
    if p <= twoI then oneI
    else
      let
        val pm1 = IntInf.- (p, oneI)
        val facs = #factors (FactorInt.factorInt pm1)
        val exps = List.map (fn (q, _) => IntInf.quot (pm1, q)) facs
        fun search g =
          if List.all (fn e => modPowInf (g, e, p) <> oneI) exps then g
          else search (IntInf.+ (g, oneI))
      in
        search twoI
      end

  fun isPrimeFieldName (name : string, p : IntInf.int) : bool =
    let
      val pStr = IntInf.toString p
    in
      name = "F_" ^ pStr
      orelse name = "F_{" ^ pStr ^ "^1}"
      orelse name = "GF(" ^ pStr ^ ")"
      orelse name = "Z/" ^ pStr ^ "Z"
      orelse name = "Fp(" ^ pStr ^ ")"
      orelse (p = twoI andalso name = "F_2")
    end

  fun parseFiniteFieldDegree (name : string, p : IntInf.int) : int option =
    if isPrimeFieldName (name, p) then SOME 1
    else
      let
        val prefix = "F_{" ^ IntInf.toString p ^ "^"
        val pLen = String.size prefix
        val nLen = String.size name
      in
        if nLen > pLen + 1
           andalso String.substring (name, 0, pLen) = prefix
           andalso String.sub (name, nLen - 1) = #"}"
        then
          let val degStr = String.substring (name, pLen, nLen - pLen - 1) in
            case Int.fromString degStr of
              SOME d => if d >= 1 then SOME d else NONE
            | NONE => NONE
          end
        else NONE
      end

  fun intInfPow (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then oneI
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
              if k <= 1 then acc'
              else go (IntInf.* (base, base), k div 2, acc')
            end
      in
        go (b, e, oneI)
      end

  (* Construct a finite_field_ctx for prime fields F_p and (when a primitive/generating
     element is observable among sample elements) extension fields F_{p^n}. *)
  fun detectFiniteFieldCtx (fctx : 'a RC.field_ctx, sampleElts : 'a list)
        : 'a RC.finite_field_ctx option =
    let
      val r = #ring fctx
      val p = #characteristic r
    in
      if IntInf.<= (p, zeroI) then NONE
      else
        case parseFiniteFieldDegree (#name r, p) of
          SOME 1 =>
            let val g = #fromInt r (smallestPrimRootModP p) in
              SOME {
                field = fctx,
                prime = p,
                degree = 1,
                order = p,
                primRoot = g,
                frobenius = fn (a, _) => a
              }
            end
        | SOME d =>
            let
              val q = intInfPow (p, d)
              val qm1 = IntInf.- (q, oneI)
              val facs = #factors (FactorInt.factorInt qm1)
              val exps = List.map (fn (ell, _) => IntInf.quot (qm1, ell)) facs
              fun isPrim (a : 'a) : bool =
                not (#isZero r a)
                andalso List.all (fn e => not (#equal r (RC.pow r (a, e), #one r))) exps
              fun frob (a : 'a, k : int) : 'a =
                let val km = ((k mod d) + d) mod d in
                  if km = 0 then a else RC.pow r (a, intInfPow (p, km))
                end
              (* Search small F_p-linear combinations of sampleElts for a primitive root *)
              val pSmall = if IntInf.> (p, IntInf.fromInt 17) then 17 else IntInf.toInt p
              val cands =
                List.concat (List.map (fn a =>
                  if #isZero r a then []
                  else List.tabulate (pSmall, fn k => #add r (a, #fromInt r (IntInf.fromInt k)))) sampleElts)
              fun findPrim [] = NONE
                | findPrim (x :: xs) = if isPrim x then SOME x else findPrim xs
            in
              case findPrim cands of
                SOME g =>
                  SOME {
                    field = fctx,
                    prime = p,
                    degree = d,
                    order = q,
                    primRoot = g,
                    frobenius = frob
                  }
              | NONE => NONE
            end
        | NONE => NONE
    end

  fun tryLiftRat (fctx : 'a RC.field_ctx) (c : 'a) : R.t option =
    let val r = #ring fctx in
      if #isZero r c then SOME R.zero
      else if #equal r (c, #one r) then SOME R.one
      else
        case R.fromString (#toString r c) of
          SOME q => if #equal r (#fromRational fctx q, c) then SOME q else NONE
        | NONE => NONE
    end

  fun tryLiftFp (fctx : 'a RC.field_ctx, p : IntInf.int) (c : 'a) : IntInf.int option =
    let val r = #ring fctx in
      if #isZero r c then SOME zeroI
      else if #equal r (c, #one r) then SOME oneI
      else
        case IntInf.fromString (#toString r c) of
          SOME k =>
            let val km = IntInf.mod (k, p) in
              if #equal r (#fromInt r km, c) then SOME km else NONE
            end
        | NONE => NONE
    end

  fun defaultFactorUni (fctx : 'a RC.field_ctx, ffOpt : 'a RC.finite_field_ctx option)
        : 'a PC.poly -> 'a * ('a PC.poly * int) list =
    let val r = #ring fctx in
      case ffOpt of
        SOME ffCtx => PC.factorFiniteField ffCtx
      | NONE =>
          fn p0 =>
            let
              val p = PC.normalize r p0
              val deg = PC.degree p
            in
              if deg < 0 then
                E.raiseError (E.Domain, "AlgCurve.factorUni", "cannot factor zero polynomial")
              else if deg = 0 then (Vector.sub (p, 0), [])
              else if deg = 1 then (polyLead r p, [(PC.makeMonic fctx p, 1)])
              else
                let
                  val lc = polyLead r p
                  val pm = PC.makeMonic fctx p
                  val pChar = #characteristic r
                in
                  if pChar = zeroI then
                    let
                      fun collect (i, acc) =
                        if i > deg then SOME (Vector.fromList (List.rev acc))
                        else
                          case tryLiftRat fctx (Vector.sub (pm, i)) of
                            NONE => NONE
                          | SOME q => collect (i + 1, q :: acc)
                    in
                      case collect (0, []) of
                        SOME qVec =>
                          let
                            val (_, facsQ) = PF.factorRatPoly (RatPoly.fromCoeffs qVec)
                            val lifted =
                              List.map (fn (g, e) =>
                                (PC.makeMonic fctx (Vector.map (#fromRational fctx) (RatPoly.toCoeffs g)), e)) facsQ
                          in
                            (lc, lifted)
                          end
                      | NONE => (lc, PC.factorSqfField fctx pm)
                    end
                  else
                    let
                      fun collect (i, acc) =
                        if i > deg then SOME (Vector.fromList (List.rev acc))
                        else
                          case tryLiftFp (fctx, pChar) (Vector.sub (pm, i)) of
                            NONE => NONE
                          | SOME k => collect (i + 1, k :: acc)
                    in
                      case collect (0, []) of
                        SOME fpVec =>
                          let
                            val ip = IntPoly.fromCoeffs fpVec
                            val (_, facsP) = PC.factorModPrime (pChar, ip)
                            val lifted =
                              List.map (fn (g, e) =>
                                (PC.makeMonic fctx (Vector.map (#fromInt r) (IntPoly.toCoeffs g)), e)) facsP
                          in
                            (lc, lifted)
                          end
                      | NONE => (lc, PC.factorSqfField fctx pm)
                    end
                end
            end
    end

  fun sampleCoeffsOfScheme (sch : 'a scheme) : 'a list =
    List.concat (List.map (fn p => List.map #1 (MP.toTerms p)) (SC.definingPolys sch))

  (* ---- Construction and basic inspection ---- *)

  fun detectSingleDefPoly (bdg : budget, sch : 'a scheme) : 'a MP.mpoly option =
    let
      val amb = SC.ambientOf sch
    in
      if SC.ambientDim amb <> 2 then NONE
      else
        let
          val ps = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys sch)
        in
          case ps of
            [f] => SOME f
          | _ =>
              (case SC.saturatedIdeal bdg sch of
                 E.Decided sat =>
                   let val gs = List.filter (fn p => not (MP.isZero p)) (PI.gens sat) in
                     case gs of [f] => SOME f | _ => NONE
                   end
               | E.Undetermined _ => NONE)
        end
    end

  fun fromScheme (bdg : budget) (x : 'a scheme)
        : ('a curve, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.fromScheme") in
      case SC.dimension bdg x of
        E.Undetermined u => E.Undetermined u
      | E.Decided d =>
          if d <> 1 then
            E.raiseError (E.Domain, "AlgCurve.fromScheme",
              "scheme does not have dimension 1 (got " ^ Int.toString d ^ ")")
          else
            E.Decided {
              scheme = x,
              defPolyOpt = detectSingleDefPoly (bdg, x),
              funFieldOpt = NONE
            }
    end

  fun planeCurve (amb : 'a ambient, f : 'a MP.mpoly) : 'a curve =
    if SC.ambientDim amb <> 2 then
      E.raiseError (E.Domain, "AlgCurve.planeCurve",
        "planeCurve requires a 2-dimensional ambient space")
    else
      let val sch = SC.hypersurface (amb, f) in
        {scheme = sch, defPolyOpt = SOME f, funFieldOpt = NONE}
      end

  fun projectivePlaneCurve (fctx : 'a RC.field_ctx, vars : string vector, f : 'a MP.mpoly) : 'a curve =
    if Vector.length vars <> 3 then
      E.raiseError (E.DimensionMismatch, "AlgCurve.projectivePlaneCurve",
        "projective plane P^2 requires exactly 3 homogeneous variables")
    else
      planeCurve (SC.projectiveSpace (fctx, vars), f)

  fun affinePlaneCurve (fctx : 'a RC.field_ctx, vars : string vector, f : 'a MP.mpoly) : 'a curve =
    if Vector.length vars <> 2 then
      E.raiseError (E.DimensionMismatch, "AlgCurve.affinePlaneCurve",
        "affine plane A^2 requires exactly 2 affine variables")
    else
      planeCurve (SC.affineSpace (fctx, vars), f)

  fun toScheme (c : 'a curve) : 'a scheme = #scheme c
  fun ambientOf (c : 'a curve) : 'a ambient = SC.ambientOf (#scheme c)
  fun definingPolyOpt (c : 'a curve) : 'a MP.mpoly option = #defPolyOpt c
  fun isPlaneCurve (c : 'a curve) : bool = SC.ambientDim (ambientOf c) = 2

  (* ---- AlgFunField bridge ---- *)

  fun bivMPolyToPolyPoly (fctx : 'a RC.field_ctx, p : 'a MP.mpoly, xVar : int, yVar : int)
        : 'a PC.poly PC.poly =
    let
      val r = #ring fctx
      val degY = MP.degreeIn (p, yVar)
      val degX = Int.max (0, MP.degreeIn (p, xVar))
      val arr = Array.tabulate (degY + 1, fn _ => Array.array (degX + 1, #zero r))
      val () =
        List.app (fn (c, m) =>
          let
            val ex = Vector.sub (m, xVar)
            val ey = Vector.sub (m, yVar)
            val row = Array.sub (arr, ey)
          in
            Array.update (row, ex, #add r (Array.sub (row, ex), c))
          end) (MP.toTerms p)
    in
      Vector.tabulate (degY + 1, fn j => PC.normalize r (Array.vector (Array.sub (arr, j))))
    end

  fun buildFunFieldFromBiv
        (bdg : budget, fctx : 'a RC.field_ctx, ffOpt : 'a RC.finite_field_ctx option,
         f : 'a MP.mpoly, xVar : int, yVar : int, xName : string, yName : string)
        : 'a AF.field =
    let
      val r = #ring fctx
      val ffBdg = toFunFieldBudget bdg
      val facUni = defaultFactorUni (fctx, ffOpt)
      val pp = bivMPolyToPolyPoly (fctx, f, xVar, yVar)
      val ktPoly = Vector.map (fn p => RF.make fctx (p, polyOne r)) pp
      val names = {xName = xName, yName = yName}
      (* Check bivariate irreducibility when degree >= 2 *)
      val () =
        if MP.totalDegree f >= 2 then
          let
            val (_, facs) = MP.factorField fctx facUni f
          in
            case facs of
              [(_, 1)] => ()
            | _ =>
                E.raiseError (E.Domain, "AlgCurve.functionField",
                  "curve is reducible or non-reduced")
          end
        else ()
      val fld =
        (case ffOpt of
           SOME ffCtx => AF.createFiniteFieldPoly (ffBdg, ffCtx, pp, names)
         | NONE => AF.createWithFactor (ffBdg, fctx, facUni, ktPoly, names))
        handle E.Error {kind = E.NotIrreducible, oper, msg} =>
          E.raiseError (E.Domain, oper, msg)
    in
      if not (AF.isSeparable fld) then
        E.raiseError (E.Domain, "AlgCurve.functionField",
          "curve extension is inseparable over projection variable")
      else fld
    end

  fun chooseProjectionVars (r : 'a RC.ring_ctx, f : 'a MP.mpoly) : (int * int) option =
    let
      val d0 = MP.degreeIn (f, 0)
      val d1 = MP.degreeIn (f, 1)
      val sep0 = d0 >= 1 andalso not (MP.isZero (MP.deriv r (f, 0)))
      val sep1 = d1 >= 1 andalso not (MP.isZero (MP.deriv r (f, 1)))
    in
      if sep1 andalso sep0 then
        if d1 <= d0 then SOME (0, 1) else SOME (1, 0)
      else if sep1 then SOME (0, 1)
      else if sep0 then SOME (1, 0)
      else NONE
    end

  fun evalMPolyInFunField (fld : 'a AF.field, p : 'a MP.mpoly, vals : 'a AF.elt vector) : 'a AF.elt =
    let
      val terms = MP.toTerms p
      val nv = Vector.length vals
      fun evalMono m =
        let
          fun go (i, acc) =
            if i >= nv then acc
            else
              let val e = Vector.sub (m, i) in
                if e = 0 then go (i + 1, acc)
                else go (i + 1, AF.mul (fld, acc, AF.pow (fld, Vector.sub (vals, i), IntInf.fromInt e)))
              end
        in
          go (0, AF.one fld)
        end
    in
      List.foldl (fn ((c, m), acc) =>
        AF.add (fld, acc, AF.mul (fld, AF.fromBase (fld, c), evalMono m))) (AF.zero fld) terms
    end

  fun buildPlaneBridge
        (bdg : budget, ffOpt0 : 'a RC.finite_field_ctx option, c : 'a curve, defF : 'a MP.mpoly)
        : ('a ff_bridge, 'a GC.poly list) E.decision =
    let
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val ffOpt =
        case ffOpt0 of
          SOME _ => ffOpt0
        | NONE => detectFiniteFieldCtx (fctx, sampleCoeffsOfScheme (#scheme c))
    in
      case SC.ambientKind amb of
        SC.Affine 2 =>
          (case chooseProjectionVars (r, defF) of
             NONE =>
               E.raiseError (E.Domain, "AlgCurve.functionField",
                 "plane curve is constant or purely inseparable in both coordinates")
           | SOME (xVar, yVar) =>
               let
                 val vars = #vars (SC.ambientRingSpec amb)
                 val fld =
                   case (#funFieldOpt c, ffOpt0) of
                     (SOME f0, NONE) => f0
                   | _ => buildFunFieldFromBiv (bdg, fctx, ffOpt, defF, xVar, yVar,
                            Vector.sub (vars, xVar), Vector.sub (vars, yVar))
                 val xE = AF.baseGen fld
                 val yE = AF.gen fld
                 val coords = Vector.tabulate (2, fn i => if i = xVar then xE else yE)
               in
                 E.Decided {
                   funField = fld,
                   patchIdx = ~1,
                   xCoordIdx = xVar,
                   yCoordIdx = yVar,
                   coordElts = coords,
                   homElts = coords,
                   patchDefPolyOpt = SOME defF
                 }
               end)
      | SC.Projective 2 =>
          let
            fun tryPatches [] =
                  E.raiseError (E.Domain, "AlgCurve.functionField",
                    "no separable affine patch found for projective plane curve")
              | tryPatches (idx :: rest) =
                  let
                    val pInfo = SC.affinePatch (#scheme c, idx)
                    val pPolys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#patchScheme pInfo))
                  in
                    case pPolys of
                      [fAff] =>
                        if MP.totalDegree fAff < 1 then tryPatches rest
                        else
                          (case chooseProjectionVars (r, fAff) of
                             NONE => tryPatches rest
                           | SOME (xVar, yVar) =>
                               let
                                 val affVars = #vars (SC.ambientRingSpec (#affineAmbient pInfo))
                                 val fld =
                                   case (#funFieldOpt c, ffOpt0) of
                                     (SOME f0, NONE) =>
                                       if idx = 2 andalso xVar = 0 andalso yVar = 1 then f0
                                       else buildFunFieldFromBiv (bdg, fctx, ffOpt, fAff, xVar, yVar,
                                              Vector.sub (affVars, xVar), Vector.sub (affVars, yVar))
                                   | _ => buildFunFieldFromBiv (bdg, fctx, ffOpt, fAff, xVar, yVar,
                                            Vector.sub (affVars, xVar), Vector.sub (affVars, yVar))
                                 val xE = AF.baseGen fld
                                 val yE = AF.gen fld
                                 val affCoords = Vector.tabulate (2, fn i => if i = xVar then xE else yE)
                                 val homCoords =
                                   Vector.tabulate (3, fn k =>
                                     if k = idx then AF.one fld
                                     else if k < idx then Vector.sub (affCoords, k)
                                     else Vector.sub (affCoords, k - 1))
                               in
                                 E.Decided {
                                   funField = fld,
                                   patchIdx = idx,
                                   xCoordIdx = xVar,
                                   yCoordIdx = yVar,
                                   coordElts = affCoords,
                                   homElts = homCoords,
                                   patchDefPolyOpt = SOME fAff
                                 }
                               end)
                    | _ => tryPatches rest
                  end
          in
            tryPatches [2, 1, 0]
          end
      | _ => E.raiseError (E.Domain, "AlgCurve.functionField", "unsupported plane ambient")
    end

  (* General space curve bridge via elimination Lex Groebner basis *)
  fun buildSpaceBridge
        (bdg : budget, ffOpt0 : 'a RC.finite_field_ctx option, c : 'a curve)
        : ('a ff_bridge, 'a GC.poly list) E.decision =
    let
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val ffOpt =
        case ffOpt0 of
          SOME _ => ffOpt0
        | NONE => detectFiniteFieldCtx (fctx, sampleCoeffsOfScheme (#scheme c))
      val nvAmb = Vector.length (#vars (SC.ambientRingSpec amb))

      fun pickAffinePatch () : (int * 'a scheme, 'a GC.poly list) E.decision =
        if SC.isAffineAmbient amb then E.Decided (~1, #scheme c)
        else
          let
            fun tryP i =
              if i < 0 then
                E.raiseError (E.Domain, "AlgCurve.functionField",
                  "no 1-dimensional affine patch found for curve")
              else
                let val pInfo = SC.affinePatch (#scheme c, i) in
                  case SC.dimension bdg (#patchScheme pInfo) of
                    E.Undetermined u => E.Undetermined u
                  | E.Decided 1 => E.Decided (i, #patchScheme pInfo)
                  | E.Decided _ => tryP (i - 1)
                end
          in
            tryP (nvAmb - 1)
          end
    in
      case pickAffinePatch () of
        E.Undetermined u => E.Undetermined u
      | E.Decided (patchIdx, affSch) =>
          let
            val affAmb = SC.ambientOf affSch
            val affSp = SC.ambientRingSpec affAmb
            val affVars = #vars affSp
            val nAff = Vector.length affVars
            val affId = SC.definingIdeal affSch
          in
            case PI.independentSets cBdg fctx affId of
              E.Undetermined u => E.Undetermined u
            | E.Decided indepSets =>
                let
                  val xIdx =
                    case List.find (fn s => List.length s = 1) indepSets of
                      SOME [v] => v
                    | _ =>
                        E.raiseError (E.Domain, "AlgCurve.functionField",
                          "curve has no 1-element transcendence basis")
                  val otherIdxs = List.filter (fn i => i <> xIdx) (List.tabulate (nAff, fn i => i))
                  (* Try placing each other variable yIdx as the primitive algebraic generator *)
                  fun tryPrim [] =
                        E.raiseError (E.Domain, "AlgCurve.functionField",
                          "could not extract primitive plane projection for space curve")
                    | tryPrim (yIdx :: restY) =
                        let
                          val remOthers = List.filter (fn i => i <> yIdx) otherIdxs
                          val permList = remOthers @ [yIdx, xIdx]
                          val permVec = Vector.fromList permList
                          val invArr = Array.array (nAff, 0)
                          val () = Vector.appi (fn (newI, oldI) => Array.update (invArr, oldI, newI)) permVec
                          val invPerm = Array.vector invArr
                          val reordSp : MP.ring_spec = {
                            vars = Vector.tabulate (nAff, fn i => Vector.sub (affVars, Vector.sub (permVec, i)))
                          }
                          val reordRing : GC.ring = {spec = reordSp, order = GC.Lex}
                          fun permPoly (p : 'a MP.mpoly) : 'a MP.mpoly =
                            MP.fromTerms r (reordSp,
                              List.map (fn (co, m) =>
                                (co, Vector.tabulate (nAff, fn newI => Vector.sub (m, Vector.sub (permVec, newI)))))
                                (MP.toTerms p))
                          val idReord = PI.fromGens fctx (reordRing, List.map permPoly (SC.definingPolys affSch))
                        in
                          case PI.groebnerBasis cBdg fctx idReord of
                            E.Undetermined u => E.Undetermined u
                          | E.Decided (_, gbLex) =>
                              let
                                val polys = List.map (GC.toMPoly r) gbLex
                                val yPos = nAff - 2
                                val xPos = nAff - 1
                                (* Find minimal polynomial in (xPos, yPos) only *)
                                fun usesOnlyXY p =
                                  List.all (fn (_, m) =>
                                    List.all (fn i => i >= yPos orelse Vector.sub (m, i) = 0)
                                      (List.tabulate (nAff, fn i => i))) (MP.toTerms p)
                                val xyPolys = List.filter (fn p => usesOnlyXY p andalso MP.degreeIn (p, yPos) >= 1) polys
                              in
                                case xyPolys of
                                  [] => tryPrim restY
                                | fMin :: _ =>
                                    let
                                      val bivSp : MP.ring_spec = {
                                        vars = Vector.fromList [Vector.sub (affVars, xIdx), Vector.sub (affVars, yIdx)]
                                      }
                                      val fBiv =
                                        MP.fromTerms r (bivSp,
                                          List.map (fn (co, m) =>
                                            (co, Vector.fromList [Vector.sub (m, xPos), Vector.sub (m, yPos)]))
                                            (MP.toTerms fMin))
                                      val fld =
                                        buildFunFieldFromBiv (bdg, fctx, ffOpt, fBiv, 0, 1,
                                          Vector.sub (affVars, xIdx), Vector.sub (affVars, yIdx))
                                      val xE = AF.baseGen fld
                                      val yE = AF.gen fld
                                      (* Extract linear relations for each remaining variable u_k *)
                                      fun evalXYPart (p : 'a MP.mpoly) : 'a AF.elt =
                                        let
                                          val biv =
                                            MP.fromTerms r (bivSp,
                                              List.map (fn (co, m) =>
                                                (co, Vector.fromList [Vector.sub (m, xPos), Vector.sub (m, yPos)]))
                                                (MP.toTerms p))
                                        in
                                          evalMPolyInFunField (fld, biv, Vector.fromList [xE, yE])
                                        end
                                      fun extractVar (newPos : int) : 'a AF.elt option =
                                        let
                                          fun isLinInK p =
                                            MP.degreeIn (p, newPos) = 1
                                            andalso List.all (fn (_, m) =>
                                              List.all (fn i =>
                                                i = newPos orelse i >= yPos orelse Vector.sub (m, i) = 0)
                                                (List.tabulate (nAff, fn i => i))) (MP.toTerms p)
                                        in
                                          case List.find isLinInK polys of
                                            NONE => NONE
                                          | SOME g =>
                                              let
                                                val (c1Terms, c0Terms) =
                                                  List.foldl (fn ((co, m), (a1, a0)) =>
                                                    if Vector.sub (m, newPos) = 1 then
                                                      let val m0 = Vector.tabulate (nAff, fn i => if i = newPos then 0 else Vector.sub (m, i)) in
                                                        ((co, m0) :: a1, a0)
                                                      end
                                                    else (a1, (co, m) :: a0)) ([], []) (MP.toTerms g)
                                                val aElt = evalXYPart (MP.fromTerms r (reordSp, c1Terms))
                                                val bElt = evalXYPart (MP.fromTerms r (reordSp, c0Terms))
                                              in
                                                if AF.isZero (fld, aElt) then NONE
                                                else SOME (AF.divF (fld, AF.neg (fld, bElt), aElt))
                                              end
                                        end
                                      val coordArr = Array.array (nAff, AF.zero fld)
                                      val () = Array.update (coordArr, xIdx, xE)
                                      val () = Array.update (coordArr, yIdx, yE)
                                      fun fillRem [] = true
                                        | fillRem (oldK :: rs) =
                                            case extractVar (Vector.sub (invPerm, oldK)) of
                                              NONE => false
                                            | SOME eltK => (Array.update (coordArr, oldK, eltK); fillRem rs)
                                    in
                                      if fillRem remOthers then
                                        let
                                          val affCoords = Array.vector coordArr
                                          val homCoords =
                                            if patchIdx < 0 then affCoords
                                            else
                                              Vector.tabulate (nvAmb, fn k =>
                                                if k = patchIdx then AF.one fld
                                                else if k < patchIdx then Vector.sub (affCoords, k)
                                                else Vector.sub (affCoords, k - 1))
                                        in
                                          E.Decided {
                                            funField = fld,
                                            patchIdx = patchIdx,
                                            xCoordIdx = xIdx,
                                            yCoordIdx = yIdx,
                                            coordElts = affCoords,
                                            homElts = homCoords,
                                            patchDefPolyOpt = NONE
                                          }
                                        end
                                      else tryPrim restY
                                    end
                              end
                        end
                in
                  tryPrim otherIdxs
                end
          end
    end

  fun buildFunFieldBridge (bdg : budget, ffOpt : 'a RC.finite_field_ctx option, c : 'a curve)
        : ('a ff_bridge, 'a GC.poly list) E.decision =
    case #defPolyOpt c of
      SOME defF => buildPlaneBridge (bdg, ffOpt, c, defF)
    | NONE =>
        (case detectSingleDefPoly (bdg, #scheme c) of
           SOME defF => buildPlaneBridge (bdg, ffOpt, c, defF)
         | NONE => buildSpaceBridge (bdg, ffOpt, c))

  fun functionField (bdg : budget) (c : 'a curve)
        : ('a AF.field, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.functionField") in
      case #funFieldOpt c of
        SOME fld => E.Decided fld
      | NONE =>
          (case buildFunFieldBridge (bdg, NONE, c) of
             E.Undetermined u => E.Undetermined u
           | E.Decided br => E.Decided (#funField br))
    end

  fun fromFunctionField (bdg : budget) (fld : 'a AF.field)
        : ('a curve, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.fromFunctionField")
      val fctx = AF.baseCtx fld
      val r = #ring fctx
      val defP = AF.definingPoly fld
      val n = AF.degree fld
      val {xName, yName} = AF.varNames fld
      val zName = freshVarName (Vector.fromList [xName, yName], "z")
      val vars = Vector.fromList [xName, yName, zName]
      val amb = SC.projectiveSpace (fctx, vars)
      val sp = SC.ambientRingSpec amb
      (* Clear denominators of definingPoly fld in K(x)[y] to get exact polynomial in (x, y) *)
      val lcmDen =
        Vector.foldl (fn (rf, acc) =>
          let val d = RF.denominator rf in
            if PC.degree d <= 0 then acc else PC.lcm fctx (acc, d)
          end) (polyOne r) defP
      val bivTerms =
        let
          fun loopY (j, acc) =
            if j > n then acc
            else
              let
                val rf = Vector.sub (defP, j)
                val num = RF.numerator rf
                val den = RF.denominator rf
              in
                if Vector.length num = 0 then loopY (j + 1, acc)
                else
                  let
                    val q = Option.valOf (PC.exactDiv fctx (lcmDen, den))
                    val pX = PC.mul r (num, q)
                    val lenX = Vector.length pX
                    fun loopX (i, a2) =
                      if i >= lenX then a2
                      else
                        let val c = Vector.sub (pX, i) in
                          if #isZero r c then loopX (i + 1, a2)
                          else loopX (i + 1, (c, i, j) :: a2)
                        end
                  in
                    loopY (j + 1, loopX (0, acc))
                  end
              end
        in
          loopY (0, [])
        end
      val maxDeg = List.foldl (fn ((_, i, j), mx) => Int.max (mx, i + j)) 0 bivTerms
      val homTerms =
        List.map (fn (c, i, j) => (c, Vector.fromList [i, j, maxDeg - i - j])) bivTerms
      val homPoly = MP.fromTerms r (sp, homTerms)
      val sch = SC.hypersurface (amb, homPoly)
    in
      E.Decided {scheme = sch, defPolyOpt = SOME homPoly, funFieldOpt = SOME fld}
    end

  (* ---- Genera, smoothness, and absolute irreducibility ---- *)

  fun degree (bdg : budget) (c : 'a curve) : (IntInf.int, 'a GC.poly list) E.decision =
    (validateBudget (bdg, "AlgCurve.degree"); SC.degree bdg (#scheme c))

  fun arithmeticGenus (bdg : budget) (c : 'a curve) : (int, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.arithmeticGenus") in
      if SC.isProjective (#scheme c) then
        SC.arithmeticGenus bdg (#scheme c)
      else
        case SC.projectiveClosure bdg (#scheme c) of
          E.Undetermined u => E.Undetermined u
        | E.Decided cl => SC.arithmeticGenus bdg cl
    end

  fun geometricGenus (bdg : budget) (c : 'a curve) : (int, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.geometricGenus") in
      case functionField bdg c of
        E.Undetermined u => E.Undetermined u
      | E.Decided fld => E.Decided (AF.genus fld)
    end

  fun isNonsingular (bdg : budget) (c : 'a curve) : bool =
    (validateBudget (bdg, "AlgCurve.isNonsingular"); SC.isNonsingular bdg (#scheme c))

  fun isGeometricallyIrreducible (bdg : budget)
        (factorUni : 'a PC.poly -> 'a * ('a PC.poly * int) list)
        (c : 'a curve) : bool =
    let
      val () = validateBudget (bdg, "AlgCurve.isGeometricallyIrreducible")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val comps = requireDecided ("AlgCurve.isGeometricallyIrreducible",
                    SC.irreducibleComponents bdg factorUni (#scheme c))
    in
      case comps of
        [comp] =>
          let
            val compCurve : 'a curve = {
              scheme = comp,
              defPolyOpt = detectSingleDefPoly (bdg, comp),
              funFieldOpt = NONE
            }
            val ffOpt = detectFiniteFieldCtx (fctx, sampleCoeffsOfScheme comp)
            (* Build function field using caller's factorUni *)
            val checkFld =
              case #defPolyOpt compCurve of
                SOME defF =>
                  let
                    val pInfoOpt =
                      case SC.ambientKind amb of
                        SC.Affine 2 => SOME (defF, #vars (SC.ambientRingSpec amb))
                      | SC.Projective 2 =>
                          let
                            fun tryP [] = NONE
                              | tryP (i :: rs) =
                                  let
                                    val pi = SC.affinePatch (comp, i)
                                    val ps = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#patchScheme pi))
                                  in
                                    case ps of
                                      [fA] =>
                                        if MP.totalDegree fA >= 1 andalso Option.isSome (chooseProjectionVars (r, fA))
                                        then SOME (fA, #vars (SC.ambientRingSpec (#affineAmbient pi)))
                                        else tryP rs
                                    | _ => tryP rs
                                  end
                          in
                            tryP [2, 1, 0]
                          end
                      | _ => NONE
                  in
                    case pInfoOpt of
                      NONE => false
                    | SOME (fA, vs) =>
                        (case chooseProjectionVars (r, fA) of
                           NONE => false
                         | SOME (xVar, yVar) =>
                             let
                               val pp = bivMPolyToPolyPoly (fctx, fA, xVar, yVar)
                               val ktPoly = Vector.map (fn p => RF.make fctx (p, polyOne r)) pp
                               val names = {xName = Vector.sub (vs, xVar), yName = Vector.sub (vs, yVar)}
                               val fld =
                                 case ffOpt of
                                   SOME ffCtx => AF.createFiniteFieldPoly (toFunFieldBudget bdg, ffCtx, pp, names)
                                 | NONE => AF.createWithFactor (toFunFieldBudget bdg, fctx, factorUni, ktPoly, names)
                             in
                               AF.exactConstantDegree fld = 1
                             end
                             handle E.Error _ => false)
                  end
              | NONE =>
                  (case functionField bdg compCurve of
                     E.Decided fld => (AF.exactConstantDegree fld = 1 handle E.Error _ => false)
                   | E.Undetermined _ => false)
                  handle E.Error _ => false
          in
            checkFld
          end
      | _ => false
    end

  (* ---- Local plane-curve geometry: multiplicity, tangent cone, delta invariant, singularities ---- *)

  (* Extract local affine bivariate polynomial g(u, v) centered at pt = (0, 0),
     along with coordinate-back mapping (u -> linU, v -> linV) in ambient ring spec. *)
  fun localizePlaneCurveAt (oper : string, c : 'a curve, pt : 'a point)
        : {localSp : MP.ring_spec,
           localPoly : 'a MP.mpoly,
           backVars : 'a MP.mpoly vector} =
    let
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val sp = SC.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val () =
        if not (isPlaneCurve c) then
          E.raiseError (E.Domain, oper, "operation requires a plane curve")
        else if Vector.length pt <> nv then
          E.raiseError (E.DimensionMismatch, oper, "point coordinate length disagrees with ambient")
        else ()
      val defF =
        case #defPolyOpt c of
          SOME f => f
        | NONE => E.raiseError (E.Domain, oper, "plane curve has no single defining polynomial")
      val locSp : MP.ring_spec = {vars = Vector.fromList ["_u", "_v"]}
      val uP = MP.var r (locSp, 0)
      val vP = MP.var r (locSp, 1)
    in
      case SC.ambientKind amb of
        SC.Affine 2 =>
          let
            val a0 = Vector.sub (pt, 0)
            val a1 = Vector.sub (pt, 1)
            val rep0 = MP.add r (uP, MP.const r (locSp, a0))
            val rep1 = MP.add r (vP, MP.const r (locSp, a1))
            val locTerms =
              MP.fromTerms r (locSp,
                List.map (fn (co, m) => (co, m)) (MP.toTerms defF))
            val g = MP.substVec r (locTerms, Vector.fromList [0, 1], Vector.fromList [rep0, rep1])
            val lin0 = MP.sub r (MP.var r (sp, 0), MP.const r (sp, a0))
            val lin1 = MP.sub r (MP.var r (sp, 1), MP.const r (sp, a1))
          in
            {localSp = locSp, localPoly = g, backVars = Vector.fromList [lin0, lin1]}
          end
      | SC.Projective 2 =>
          let
            fun findPiv i =
              if i < 0 then E.raiseError (E.Domain, oper, "projective point cannot be all zeros")
              else if not (#isZero r (Vector.sub (pt, i))) then i
              else findPiv (i - 1)
            val piv = findPiv 2
            val invPiv = #inv fctx (Vector.sub (pt, piv))
            val otherIdxs = List.filter (fn i => i <> piv) [0, 1, 2]
            val i0 = List.nth (otherIdxs, 0)
            val i1 = List.nth (otherIdxs, 1)
            val a0 = #mul r (Vector.sub (pt, i0), invPiv)
            val a1 = #mul r (Vector.sub (pt, i1), invPiv)
            (* Dehomogenize defF at x_piv = 1 into locSp *)
            val dehom =
              MP.fromTerms r (locSp,
                List.map (fn (co, m) =>
                  (co, Vector.fromList [Vector.sub (m, i0), Vector.sub (m, i1)])) (MP.toTerms defF))
            val rep0 = MP.add r (uP, MP.const r (locSp, a0))
            val rep1 = MP.add r (vP, MP.const r (locSp, a1))
            val g = MP.substVec r (dehom, Vector.fromList [0, 1], Vector.fromList [rep0, rep1])
            val xPiv = MP.var r (sp, piv)
            val lin0 = MP.sub r (MP.var r (sp, i0), MP.scale r (a0, xPiv))
            val lin1 = MP.sub r (MP.var r (sp, i1), MP.scale r (a1, xPiv))
          in
            {localSp = locSp, localPoly = g, backVars = Vector.fromList [lin0, lin1]}
          end
      | _ => E.raiseError (E.Domain, oper, "unsupported plane ambient")
    end

  fun lowestTotalDegree (p : 'a MP.mpoly) : int =
    case MP.toTerms p of
      [] => ~1
    | terms =>
        List.foldl (fn ((_, m), mn) =>
          let val d = Vector.foldl (op +) 0 m in
            if mn < 0 orelse d < mn then d else mn
          end) ~1 terms

  fun homogeneousPart (r : 'a RC.ring_ctx, p : 'a MP.mpoly, deg : int) : 'a MP.mpoly =
    let
      val kept = List.filter (fn (_, m) => Vector.foldl (op +) 0 m = deg) (MP.toTerms p)
    in
      MP.fromTerms r (MP.spec p, kept)
    end

  fun evalLocalPolyAt (r : 'a RC.ring_ctx, targetSp : MP.ring_spec,
                       p : 'a MP.mpoly, reps : 'a MP.mpoly vector) : 'a MP.mpoly =
    let
      val oneP = MP.const r (targetSp, #one r)
      fun evalMono m =
        let
          val n = Vector.length reps
          fun go (i, acc) =
            if i >= n then acc
            else
              let val e = Vector.sub (m, i) in
                if e = 0 then go (i + 1, acc)
                else go (i + 1, MP.mul r (acc, MP.pow r (Vector.sub (reps, i), e)))
              end
        in
          go (0, oneP)
        end
    in
      List.foldl (fn ((c, m), acc) =>
        MP.add r (acc, MP.scale r (c, evalMono m))) (MP.zero targetSp) (MP.toTerms p)
    end

  fun multiplicityAt (c : 'a curve, pt : 'a point) : int =
    let
      val {localPoly, ...} = localizePlaneCurveAt ("AlgCurve.multiplicityAt", c, pt)
      val m = lowestTotalDegree localPoly
    in
      if m < 0 then 0 else m
    end

  fun tangentCone (c : 'a curve, pt : 'a point) : 'a MP.mpoly =
    let
      val amb = ambientOf c
      val r = #ring (SC.ambientField amb)
      val sp = SC.ambientRingSpec amb
      val {localPoly, backVars, ...} = localizePlaneCurveAt ("AlgCurve.tangentCone", c, pt)
      val m = lowestTotalDegree localPoly
    in
      if m <= 0 then
        E.raiseError (E.Domain, "AlgCurve.tangentCone", "point does not lie on curve")
      else
        let val tm = homogeneousPart (r, localPoly, m) in
          evalLocalPolyAt (r, sp, tm, backVars)
        end
    end

  (* Exact local delta-invariant via iterated quadratic blowups over AlgClosure:
     delta_P(C) = m(m - 1)/2 + sum_{Q -> P} delta_Q(strict transform). *)
  fun computeDeltaInvariant
        (bdg : budget, fctx : 'a RC.field_ctx, localPoly : 'a MP.mpoly) : int =
    let
      val ac0 = AC.init (#math bdg, fctx)
      val maxSteps = Int.max (4, #maxBlowupSteps bdg)
      (* Bivariate polynomial over AlgClosure as list of (coeff, eu, ev) *)
      type 'k bpoly = ('k AC.elt * int * int) list

      fun simplifyTerms (ac : 'a AC.closure, terms : 'a bpoly) : 'a AC.closure * 'a bpoly =
        let
          fun insert ((c, u, v), acc) =
            case acc of
              [] => [(c, u, v)]
            | (c0, u0, v0) :: rest =>
                if u = u0 andalso v = v0 then (AC.add (ac, c, c0), u0, v0) :: rest
                else if u < u0 orelse (u = u0 andalso v < v0) then (c, u, v) :: acc
                else (c0, u0, v0) :: insert ((c, u, v), rest)
          val grouped = List.foldl insert [] terms
          fun dropZ (curAc, [], out) = (curAc, List.rev out)
            | dropZ (curAc, (c, u, v) :: rs, out) =
                let val (ac', isZ) = AC.isZero (curAc, c) in
                  if isZ then dropZ (ac', rs, out) else dropZ (ac', rs, (c, u, v) :: out)
                end
        in
          dropZ (ac, grouped, [])
        end

      fun minDeg (bp : 'a bpoly) : int =
        List.foldl (fn ((_, u, v), mn) =>
          if mn < 0 orelse u + v < mn then u + v else mn) ~1 bp

      (* Shift v -> v + shiftVal *)
      fun shiftV (ac : 'a AC.closure, bp : 'a bpoly, sh : 'a AC.elt) : 'a AC.closure * 'a bpoly =
        let
          val (ac1, isZ) = AC.isZero (ac, sh)
        in
          if isZ then (ac1, bp)
          else
            let
              (* Precompute binomial coefficients up to max v degree *)
              fun binomPow (deg : int) : ('a AC.elt * int) list =
                let
                  fun step (k, cur) =
                    if k >= deg then cur
                    else
                      (* Multiply polynomial cur(v) by (v + sh) *)
                      let
                        val t1 = List.map (fn (c, e) => (c, e + 1)) cur
                        val t2 = List.map (fn (c, e) => (AC.mul (ac1, c, sh), e)) cur
                        fun merge ([], ys) = ys
                          | merge (xs, []) = xs
                          | merge ((c1, e1) :: xs, (c2, e2) :: ys) =
                              if e1 = e2 then (AC.add (ac1, c1, c2), e1) :: merge (xs, ys)
                              else if e1 < e2 then (c1, e1) :: merge (xs, (c2, e2) :: ys)
                              else (c2, e2) :: merge ((c1, e1) :: xs, ys)
                      in
                        step (k + 1, merge (t1, t2))
                      end
                in
                  step (0, [(AC.one ac1, 0)])
                end
              val expanded =
                List.concat (List.map (fn (c, u, v) =>
                  if v = 0 then [(c, u, 0)]
                  else List.map (fn (bc, ev) => (AC.mul (ac1, c, bc), u, ev)) (binomPow v)) bp)
            in
              simplifyTerms (ac1, expanded)
            end
        end

      fun blow (ac : 'a AC.closure, bp : 'a bpoly, depth : int) : 'a AC.closure * int =
        let val m = minDeg bp in
          if m <= 1 then (ac, 0)
          else if depth >= maxSteps then
            E.raiseError (E.Budget, "AlgCurve.singularPoints",
              "local singularity resolution exceeded maxBlowupSteps")
          else
            let
              val contrib = (m * (m - 1)) div 2
              (* Chart 1: v = u * t => strict transform g1(u, t) = g(u, u*t) / u^m *)
              val g1Raw = List.map (fn (c, u, v) => (c, u + v - m, v)) bp
              val (ac1, g1) = simplifyTerms (ac, g1Raw)
              (* Intersect with exceptional divisor u = 0: univariate poly in t *)
              val excTerms = List.filter (fn (_, u, _) => u = 0) g1
              val maxT = List.foldl (fn ((_, _, t), mx) => Int.max (mx, t)) ~1 excTerms
              val (ac2, sumChart1) =
                if maxT <= 1 then (ac1, 0)
                else
                  let
                    val pArr = Array.array (maxT + 1, AC.zero ac1)
                    val () = List.app (fn (c, _, t) =>
                      Array.update (pArr, t, AC.add (ac1, Array.sub (pArr, t), c))) excTerms
                    val (acR, rts) = AC.roots (ac1, Array.vector pArr)
                  in
                    List.foldl (fn ((rt, mult), (curAc, acc)) =>
                      if mult < 2 then (curAc, acc)
                      else
                        let
                          val (aS, g1Shifted) = shiftV (curAc, g1, rt)
                          val (aB, dChild) = blow (aS, g1Shifted, depth + 1)
                        in
                          (aB, acc + dChild)
                        end) (acR, 0) rts
                  end
              (* Chart 2: u = v * s => strict transform g2(s, v) = g(v*s, v) / v^m, check ONLY (s=0, v=0) *)
              val g2Raw = List.map (fn (c, u, v) => (c, u, u + v - m)) bp
              val (ac3, g2) = simplifyTerms (ac2, g2Raw)
              val (ac4, dChart2) =
                if minDeg g2 >= 2 then blow (ac3, g2, depth + 1)
                else (ac3, 0)
            in
              (ac4, contrib + sumChart1 + dChart2)
            end
        end

      val initTerms =
        List.map (fn (c, m) => (AC.fromBase (ac0, c), Vector.sub (m, 0), Vector.sub (m, 1)))
          (MP.toTerms localPoly)
      val (ac1, bp0) = simplifyTerms (ac0, initTerms)
      val (_, delta) = blow (ac1, bp0, 0)
    in
      delta
    end

  fun classifyDoublePoint (fctx : 'a RC.field_ctx, localPoly : 'a MP.mpoly, delta : int)
        : {isNode : bool, isCusp : bool} =
    let
      val r = #ring fctx
      val t2 = homogeneousPart (r, localPoly, 2)
      (* Binary quadratic form a*u^2 + b*u*v + c*v^2 *)
      val (a, b, c) =
        List.foldl (fn ((co, m), (aa, bb, cc)) =>
          case (Vector.sub (m, 0), Vector.sub (m, 1)) of
            (2, 0) => (#add r (aa, co), bb, cc)
          | (1, 1) => (aa, #add r (bb, co), cc)
          | (0, 2) => (aa, bb, #add r (cc, co))
          | _ => (aa, bb, cc)) (#zero r, #zero r, #zero r) (MP.toTerms t2)
      val disc =
        #sub r (#mul r (b, b), #mul r (#fromInt r (IntInf.fromInt 4), #mul r (a, c)))
      val twoDistinct =
        if #characteristic r = twoI then not (#isZero r b)
        else not (#isZero r disc)
    in
      if twoDistinct then {isNode = true, isCusp = false}
      else {isNode = false, isCusp = (delta = 1)}
    end

  fun singularPoints (bdg : budget)
        (factorUni : 'a PC.poly -> 'a * ('a PC.poly * int) list)
        (c : 'a curve) : ('a singular_point list, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.singularPoints")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
    in
      case SC.singularSubscheme bdg (#scheme c) of
        E.Undetermined u => E.Undetermined u
      | E.Decided singSch =>
          if SC.isEmpty bdg singSch then E.Decided []
          else
            case SC.rationalPointsZeroDim bdg factorUni singSch of
              E.Undetermined u => E.Undetermined u
            | E.Decided pts =>
                if isPlaneCurve c then
                  let
                    val res =
                      List.map (fn pt =>
                        let
                          val {localPoly, ...} = localizePlaneCurveAt ("AlgCurve.singularPoints", c, pt)
                          val m = lowestTotalDegree localPoly
                          val delta = computeDeltaInvariant (bdg, fctx, localPoly)
                          val {isNode, isCusp} =
                            if m = 2 then classifyDoublePoint (fctx, localPoly, delta)
                            else {isNode = false, isCusp = false}
                        in
                          {
                            point = pt,
                            multiplicity = m,
                            isNode = isNode,
                            isCusp = isCusp,
                            deltaInvariant = delta
                          }
                        end) pts
                  in
                    E.Decided res
                  end
                else
                  (* Space curve: estimate local invariants from genus difference when unique *)
                  let
                    val nPts = List.length pts
                    val diffOpt =
                      case (arithmeticGenus bdg c, geometricGenus bdg c) of
                        (E.Decided pa, E.Decided g) => SOME (Int.max (1, pa - g))
                      | _ => NONE
                  in
                    E.Decided (List.map (fn pt =>
                      let
                        val delta =
                          if nPts = 1 then Option.getOpt (diffOpt, 1) else 1
                      in
                        {
                          point = pt,
                          multiplicity = 2,
                          isNode = false,
                          isCusp = false,
                          deltaInvariant = delta
                        }
                      end) pts)
                  end
    end

  (* ---- Fulton's exact local intersection multiplicity I(P; C1 cap C2) ---- *)

  fun fultonLocalIntersection
        (bdg : budget, fctx : 'a RC.field_ctx, sp : MP.ring_spec,
         f0 : 'a MP.mpoly, g0 : 'a MP.mpoly) : int =
    let
      val r = #ring fctx
      val xVar = MP.var r (sp, 0)
      val yVar = MP.var r (sp, 1)
      val maxIters = Int.max (64, #maxDegree bdg * #maxDegree bdg * 4)

      (* Extract p(x) = F(x, 0) as univariate poly *)
      fun evalYZero (p : 'a MP.mpoly) : 'a PC.poly =
        let
          val xTerms = List.filter (fn (_, m) => Vector.sub (m, 1) = 0) (MP.toTerms p)
          val maxX = List.foldl (fn ((_, m), mx) => Int.max (mx, Vector.sub (m, 0))) ~1 xTerms
        in
          if maxX < 0 then Vector.fromList []
          else
            let
              val arr = Array.array (maxX + 1, #zero r)
              val () = List.app (fn (c, m) =>
                let val e = Vector.sub (m, 0) in
                  Array.update (arr, e, #add r (Array.sub (arr, e), c))
                end) xTerms
            in
              PC.normalize r (Array.vector arr)
            end
        end

      fun ordX (p : 'a PC.poly) : int =
        let
          val len = Vector.length p
          fun go i =
            if i >= len then ~1
            else if not (#isZero r (Vector.sub (p, i))) then i
            else go (i + 1)
        in
          go 0
        end

      fun divByY (p : 'a MP.mpoly) : 'a MP.mpoly =
        MP.fromTerms r (sp,
          List.map (fn (c, m) => (c, Vector.fromList [Vector.sub (m, 0), Vector.sub (m, 1) - 1]))
            (MP.toTerms p))

      fun go (iter : int, f : 'a MP.mpoly, g : 'a MP.mpoly, acc : int) : int =
        if iter > maxIters then
          E.raiseError (E.Budget, "AlgCurve.intersectionNumber",
            "local intersection recursion exceeded budget")
        else if MP.isZero f orelse MP.isZero g then
          E.raiseError (E.Domain, "AlgCurve.intersectionNumber",
            "curves share a component through point")
        else
          let
            val pf = evalYZero f
            val pg = evalYZero g
            val df = PC.degree pf
            val dg = PC.degree pg
          in
            if (df = 0) orelse (dg = 0) then acc
            else if df < 0 andalso dg < 0 then
              E.raiseError (E.Domain, "AlgCurve.intersectionNumber",
                "curves share component y = 0 through point")
            else if df < 0 then
              (* f = y * f1, I(0; y*f1, g) = ord_x(g(x, 0)) + I(0; f1, g) *)
              let val m = ordX pg in
                go (iter + 1, divByY f, g, acc + m)
              end
            else if dg < 0 then
              let val m = ordX pf in
                go (iter + 1, f, divByY g, acc + m)
              end
            else if df > dg then
              go (iter + 1, g, f, acc)
            else
              let
                val lf = polyLead r pf
                val lg = polyLead r pg
                val shiftX = MP.pow r (xVar, dg - df)
                val gNext = MP.sub r (MP.scale r (lf, g), MP.scale r (lg, MP.mul r (shiftX, f)))
              in
                go (iter + 1, f, gNext, acc)
              end
          end
      val _ = yVar
    in
      go (0, f0, g0, 0)
    end

  fun intersectionNumber (bdg : budget) (c1 : 'a curve, c2 : 'a curve, pt : 'a point)
        : (int, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.intersectionNumber")
      val amb1 = ambientOf c1
      val amb2 = ambientOf c2
      val () =
        if equalAmbient (amb1, amb2) then ()
        else E.raiseError (E.RingMismatch, "AlgCurve.intersectionNumber",
               "curves belong to different ambient spaces")
      val fctx = SC.ambientField amb1
      val loc1 = localizePlaneCurveAt ("AlgCurve.intersectionNumber", c1, pt)
      val loc2 = localizePlaneCurveAt ("AlgCurve.intersectionNumber", c2, pt)
      val f1 = #localPoly loc1
      val f2 = #localPoly loc2
      val g = MP.gcdField fctx (f1, f2)
      val zPt = Vector.fromList [#zero (#ring fctx), #zero (#ring fctx)]
      val () =
        if MP.totalDegree g >= 1 andalso #isZero (#ring fctx) (MP.eval (#ring fctx) (g, zPt)) then
          E.raiseError (E.Domain, "AlgCurve.intersectionNumber",
            "curves share a common component passing through the point")
        else ()
    in
      E.Decided (fultonLocalIntersection (bdg, fctx, #localSp loc1, f1, f2))
    end

  (* ---- Places, divisors, Riemann-Roch, and exact adjoint linear systems ---- *)

  fun places (bdg : budget) (c : 'a curve, deg : int)
        : ('a PL.place list, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.places")
      val () =
        if deg < 1 then
          E.raiseError (E.Domain, "AlgCurve.places", "place degree must be >= 1")
        else ()
    in
      case functionField bdg c of
        E.Undetermined u => E.Undetermined u
      | E.Decided fld =>
          if not (AF.isGlobal fld) then
            E.raiseError (E.Unsupported, "AlgCurve.places",
              "enumerating places of fixed degree requires a finite base field")
          else
            E.Decided (PL.placesOfDegree (fld, deg))
    end

  fun placesAtPoint (bdg : budget) (c : 'a curve, pt : 'a point)
        : ('a PL.place list, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.placesAtPoint")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
    in
      if not (SC.isPointOn (#scheme c, pt)) then E.Decided []
      else
        case buildFunFieldBridge (bdg, NONE, c) of
          E.Undetermined u => E.Undetermined u
        | E.Decided br =>
            let
              val fld = #funField br
              val hom = #homElts br
              val nv = Vector.length hom
              fun placeMatchesProj (pl : 'a PL.place) : bool =
                let
                  (* Find min valuation across nonzero coordinates hom[i] *)
                  fun findMin (i, mnOpt) =
                    if i >= nv then mnOpt
                    else
                      let val hi = Vector.sub (hom, i) in
                        if AF.isZero (fld, hi) then findMin (i + 1, mnOpt)
                        else
                          let val v = PL.valuation (pl, hi) in
                            findMin (i + 1,
                              case mnOpt of NONE => SOME (i, v)
                              | SOME (bi, bv) => if v < bv then SOME (i, v) else SOME (bi, bv))
                          end
                      end
                in
                  case findMin (0, NONE) of
                    NONE => false
                  | SOME (jMin, _) =>
                      let
                        val pj = Vector.sub (pt, jMin)
                      in
                        if #isZero r pj then false
                        else
                          let
                            val hj = Vector.sub (hom, jMin)
                            val invPj = #inv fctx pj
                            fun checkAll i =
                              if i >= nv then true
                              else
                                let
                                  val target = #mul r (Vector.sub (pt, i), invPj)
                                  val ratio = AF.divF (fld, Vector.sub (hom, i), hj)
                                in
                                  case PL.evaluateOpt (pl, ratio) of
                                    NONE => false
                                  | SOME res =>
                                      (case PL.residueToBaseOpt (pl, res) of
                                         NONE => false
                                       | SOME v => #equal r (v, target) andalso checkAll (i + 1))
                                end
                          in
                            checkAll 0
                          end
                      end
                end
              fun placeMatchesAff (pl : 'a PL.place) : bool =
                let
                  fun checkAll i =
                    if i >= nv then true
                    else
                      case PL.evaluateOpt (pl, Vector.sub (hom, i)) of
                        NONE => false
                      | SOME res =>
                          (case PL.residueToBaseOpt (pl, res) of
                             NONE => false
                           | SOME v => #equal r (v, Vector.sub (pt, i)) andalso checkAll (i + 1))
                in
                  checkAll 0
                end
              fun dedupPlaces [] = []
                | dedupPlaces (p :: ps) =
                    if List.exists (fn q => PL.equal (p, q)) ps then dedupPlaces ps
                    else p :: dedupPlaces ps
            in
              if #patchIdx br < 0 then
                let
                  val x0 = Vector.sub (pt, #xCoordIdx br)
                  val cands = PL.placesAboveLinear (fld, x0)
                in
                  E.Decided (dedupPlaces (List.filter placeMatchesAff cands))
                end
              else if not (#isZero r (Vector.sub (pt, #patchIdx br))) then
                let
                  val invP = #inv fctx (Vector.sub (pt, #patchIdx br))
                  val xAmbIdx =
                    if #xCoordIdx br < #patchIdx br then #xCoordIdx br else #xCoordIdx br + 1
                  val x0 = #mul r (Vector.sub (pt, xAmbIdx), invP)
                  val cands = PL.placesAboveLinear (fld, x0)
                in
                  E.Decided (dedupPlaces (List.filter placeMatchesProj cands))
                end
              else
                let
                  val infCands = PL.infinitePlaces fld
                  val poleCands =
                    List.concat (List.tabulate (nv, fn i =>
                      let val hi = Vector.sub (hom, i) in
                        if AF.isZero (fld, hi) then []
                        else List.map #1 (PL.poles (fld, hi))
                      end))
                  val cands = dedupPlaces (infCands @ poleCands)
                in
                  E.Decided (List.filter placeMatchesProj cands)
                end
            end
    end

  fun divisorGroup (bdg : budget) (c : 'a curve)
        : ('a divisor_group, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.divisorGroup") in
      case functionField bdg c of
        E.Undetermined u => E.Undetermined u
      | E.Decided fld =>
          E.Decided {
            curve = c,
            funField = fld,
            canonicalDivisor = DV.canonicalDivisor fld
          }
    end

  fun divisorFromPlaces (dg : 'a divisor_group, terms : ('a PL.place * int) list) : 'a DV.divisor =
    DV.fromList (#funField dg, terms)

  fun principalDivisor (dg : 'a divisor_group, f : 'a AF.elt) : 'a DV.divisor =
    DV.principalDivisor (#funField dg, f)

  fun riemannRochSpace (bdg : budget) (_ : 'a curve, d : 'a DV.divisor)
        : ('a rr_space, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.riemannRochSpace")
      val rr = RR.riemannRochSpace d
    in
      E.Decided {
        divisor = #divisor rr,
        dim = #dim rr,
        basis = #basis rr,
        map = #map rr
      }
    end

  (* Compute the hyperplane divisor H and conductor divisor C = (d - 3)*H - div(dx / f_y)
     for a projective plane curve of degree d. *)
  fun hyperplaneAndConductor
        (fctx : 'a RC.field_ctx, br : 'a ff_bridge, degC : int)
        : {hyperplane : 'a DV.divisor,
           conductor : 'a DV.divisor,
           baseDiff : 'a DV.differential} =
    let
      val r = #ring fctx
      val fld = #funField br
      val fAff =
        case #patchDefPolyOpt br of
          SOME f => f
        | NONE => E.raiseError (E.Domain, "AlgCurve.adjointLinearSystem", "expected plane curve")
      val yVar = #yCoordIdx br
      val dfdy = MP.deriv r (fAff, yVar)
      val dfdyElt = evalMPolyInFunField (fld, dfdy, #coordElts br)
      val omega0 = DV.differential (fld, AF.inv (fld, dfdyElt))
      val divOmega0 = DV.divisorOfDifferential omega0
      (* H = -sum_P min(v_P(u0), v_P(u1), 0) * P = lcm(div_oo(u0), div_oo(u1)) *)
      val u0 = Vector.sub (#coordElts br, 0)
      val u1 = Vector.sub (#coordElts br, 1)
      val p0 = if AF.isZero (fld, u0) then DV.zero fld else DV.poleDivisor (fld, u0)
      val p1 = if AF.isZero (fld, u1) then DV.zero fld else DV.poleDivisor (fld, u1)
      val hDiv = DV.lcm (p0, p1)
      val condDiv = DV.sub (DV.scale (degC - 3, hDiv), divOmega0)
    in
      {hyperplane = hDiv, conductor = condDiv, baseDiff = omega0}
    end

  fun enumMonosDeg (nv : int, deg : int) : MP.mono list =
    let
      fun go (varIdx, rem) =
        if varIdx = nv - 1 then [[rem]]
        else
          List.concat (List.tabulate (rem + 1, fn e =>
            let val cur = rem - e in
              List.map (fn tail => cur :: tail) (go (varIdx + 1, e))
            end))
    in
      if deg < 0 then []
      else List.map Vector.fromList (go (0, deg))
    end

  fun adjointLinearSystem (bdg : budget) (c : 'a curve, deg : int)
        : ('a linear_system, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.adjointLinearSystem")
      val () = SB.checkDegree (bdg, "AlgCurve.adjointLinearSystem", deg)
      val () =
        if not (isPlaneCurve c) then
          E.raiseError (E.Domain, "AlgCurve.adjointLinearSystem",
            "adjointLinearSystem requires a plane curve")
        else ()
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val sp = SC.ambientRingSpec amb
      val lsFull = LS.completeWithBudget bdg (amb, deg)
    in
      if SC.isNonsingular bdg (#scheme c) then
        E.Decided lsFull
      else
        let
          val projCurveDec =
            if SC.isProjective (#scheme c) then E.Decided c
            else
              case SC.projectiveClosure bdg (#scheme c) of
                E.Undetermined u => E.Undetermined u
              | E.Decided cl => fromScheme bdg cl
        in
          case projCurveDec of
            E.Undetermined u => E.Undetermined u
          | E.Decided projC =>
              (case degree bdg projC of
                 E.Undetermined u => E.Undetermined u
               | E.Decided degInf =>
                   let val degC = IntInf.toInt degInf in
                     case buildFunFieldBridge (bdg, NONE, projC) of
                       E.Undetermined u => E.Undetermined u
                     | E.Decided br =>
                         let
                           val fld = #funField br
                           val {hyperplane = hDiv, conductor = condDiv, ...} =
                             hyperplaneAndConductor (fctx, br, degC)
                           val condTerms = List.filter (fn (_, m) => m > 0) (DV.toList condDiv)
                         in
                           if List.null condTerms then E.Decided lsFull
                           else
                             let
                               val projAmb = ambientOf projC
                               val projSp = SC.ambientRingSpec projAmb
                               val monos = enumMonosDeg (3, deg)
                               val nMonos = List.length monos
                               val homElts = #homElts br
                               val monoElts =
                                 Vector.fromList (List.map (fn m =>
                                   evalMPolyInFunField (fld, mpolyMono (r, projSp, m), homElts)) monos)
                               (* Build K-linear constraint columns: for each (P, cP) in condTerms,
                                  require v_P(G(homElts)) >= cP - deg * v_P(H). *)
                               fun colsForPlace (pl : 'a PL.place, cP : int) : 'a vector list =
                                 let
                                   val vH = DV.valuation (hDiv, pl)
                                   val minOrd = ~(deg * vH)
                                   val reqOrd = cP - deg * vH
                                   val nTerms = reqOrd - minOrd
                                   val resDeg = PL.residueDegree pl
                                   val resCtx = PL.residueFieldCtx pl
                                   val resR = #ring resCtx
                                 in
                                   if nTerms <= 0 then []
                                   else
                                     let
                                       (* Expand each monoElt at pl up to order reqOrd *)
                                       val expanded =
                                         Vector.tabulate (nMonos, fn j =>
                                           let val a = Vector.sub (monoElts, j) in
                                             if AF.isZero (fld, a) then NONE
                                             else
                                               let val v = PL.valuation (pl, a) in
                                                 if v >= reqOrd then NONE
                                                 else SOME (PL.expandAtPlace (pl, a, reqOrd - v + 1))
                                               end
                                           end)
                                       fun buildOrd (ordK, accCols) =
                                         if ordK >= reqOrd then accCols
                                         else
                                           let
                                             val coordRows =
                                               Vector.tabulate (nMonos, fn j =>
                                                 case Vector.sub (expanded, j) of
                                                   NONE => Vector.tabulate (resDeg, fn _ => #zero r)
                                                 | SOME ser =>
                                                     if ordK < PS.valuation ser then
                                                       Vector.tabulate (resDeg, fn _ => #zero r)
                                                     else
                                                       PL.residueToCoords (pl, PS.coeff resR (ser, ordK)))
                                             val newCols =
                                               List.tabulate (resDeg, fn cIdx =>
                                                 Vector.tabulate (nMonos, fn j =>
                                                   Vector.sub (Vector.sub (coordRows, j), cIdx)))
                                           in
                                             buildOrd (ordK + 1, newCols @ accCols)
                                           end
                                     in
                                       buildOrd (minOrd, [])
                                     end
                                 end
                               val allCols = List.concat (List.map colsForPlace condTerms)
                               val nCols = List.length allCols
                             in
                               if nCols = 0 then E.Decided lsFull
                               else
                                 let
                                   val colVec = Vector.fromList allCols
                                   (* Matrix M of size nMonos x nCols: left kernel v * M = 0 *)
                                   val mat =
                                     Vector.tabulate (nMonos, fn i =>
                                       Vector.tabulate (nCols, fn j => Vector.sub (Vector.sub (colVec, j), i)))
                                   val ker = MC.ker fctx mat
                                   val monoVec = Vector.fromList monos
                                   val forms =
                                     Vector.foldr (op ::) [] (Vector.map (fn row =>
                                       let
                                         val terms =
                                           List.mapPartial (fn j =>
                                             let val co = Vector.sub (row, j) in
                                               if #isZero r co then NONE
                                               else SOME (co, Vector.sub (monoVec, j))
                                             end) (List.tabulate (nMonos, fn j => j))
                                         val pProj = MP.fromTerms r (projSp, terms)
                                       in
                                         if SC.isProjective (#scheme c) then pProj
                                         else
                                           (* Dehomogenize last coordinate = 1 for affine curve *)
                                           MP.fromTerms r (sp,
                                             List.map (fn (co, m) =>
                                               (co, Vector.fromList [Vector.sub (m, 0), Vector.sub (m, 1)]))
                                               (MP.toTerms pProj))
                                       end) ker)
                                 in
                                   if List.null forms then
                                     E.Decided (LS.fromSections (amb, []))
                                   else
                                     E.Decided (LS.fromSections (amb, forms))
                                 end
                             end
                         end
                   end)
        end
    end

  (* ---- Converting AlgFunField elements to polynomial vectors on a curve ---- *)

  (* Given rational functions e_0, ..., e_{m-1} in K(C) (where C has plane model (x, y)),
     clear common denominators to obtain polynomial numerators P_0, ..., P_{m-1} in ambient ring. *)
  fun funFieldEltsToAmbientPolys
        (fctx : 'a RC.field_ctx, amb : 'a ambient, br : 'a ff_bridge, elts : 'a AF.elt vector)
        : 'a MP.mpoly vector =
    let
      val r = #ring fctx
      val fld = #funField br
      val sp = SC.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val m = Vector.length elts
      val nDeg = AF.degree fld
      (* Clear LCM of all K(x) denominators across all elts *)
      val lcmDen =
        Vector.foldl (fn (e, acc) =>
          Vector.foldl (fn (rf, a2) =>
            let val d = RF.denominator rf in
              if PC.degree d <= 0 then a2 else PC.lcm fctx (a2, d)
            end) acc (AF.toCoeffs (fld, e))) (polyOne r) elts
      (* Convert each elt * lcmDen into bivariate terms (coeff, ex, ey) *)
      val bivLists =
        Vector.tabulate (m, fn k =>
          let
            val cs = AF.toCoeffs (fld, Vector.sub (elts, k))
            fun loopY (j, acc) =
              if j >= nDeg then acc
              else
                let
                  val rf = Vector.sub (cs, j)
                  val num = RF.numerator rf
                  val den = RF.denominator rf
                in
                  if Vector.length num = 0 then loopY (j + 1, acc)
                  else
                    let
                      val q = Option.valOf (PC.exactDiv fctx (lcmDen, den))
                      val pX = PC.mul r (num, q)
                      val lenX = Vector.length pX
                      fun loopX (i, a2) =
                        if i >= lenX then a2
                        else
                          let val c = Vector.sub (pX, i) in
                            if #isZero r c then loopX (i + 1, a2)
                            else loopX (i + 1, (c, i, j) :: a2)
                          end
                    in
                      loopY (j + 1, loopX (0, acc))
                    end
                end
          in
            loopY (0, [])
          end)
      val pIdx = #patchIdx br
      val xAmb = if pIdx < 0 orelse #xCoordIdx br < pIdx then #xCoordIdx br else #xCoordIdx br + 1
      val yAmb = if pIdx < 0 orelse #yCoordIdx br < pIdx then #yCoordIdx br else #yCoordIdx br + 1
      val maxDeg =
        Vector.foldl (fn (ts, mx) =>
          List.foldl (fn ((_, ex, ey), m2) => Int.max (m2, ex + ey)) mx ts) 0 bivLists
      val rawPolys =
        Vector.tabulate (m, fn k =>
          let
            val ts = Vector.sub (bivLists, k)
            val mTerms =
              List.map (fn (c, ex, ey) =>
                (c, Vector.tabulate (nv, fn idx =>
                  if idx = xAmb then ex
                  else if idx = yAmb then ey
                  else if pIdx >= 0 andalso idx = pIdx then maxDeg - ex - ey
                  else 0))) ts
          in
            MP.fromTerms r (sp, mTerms)
          end)
    in
      simplifyPolyVec (fctx, rawPolys)
    end

  (* ---- Canonical map, canonical image, hyperelliptic, and Weierstrass points ---- *)

  fun canonicalMap (bdg : budget) (c : 'a curve)
        : ('a scheme_map, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.canonicalMap")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
    in
      case buildFunFieldBridge (bdg, NONE, c) of
        E.Undetermined u => E.Undetermined u
      | E.Decided br =>
          let
            val fld = #funField br
            val g = AF.genus fld
            val () =
              if g < 1 then
                E.raiseError (E.Domain, "AlgCurve.canonicalMap",
                  "canonical map requires geometric genus >= 1 (got " ^ Int.toString g ^ ")")
              else ()
          in
            (* Prefer exact degree-(d - 3) adjoint system for projective plane curves *)
            if isPlaneCurve c andalso SC.isProjective (#scheme c) then
              case degree bdg c of
                E.Undetermined u => E.Undetermined u
              | E.Decided dInf =>
                  let val d = IntInf.toInt dInf in
                    if d >= 3 then
                      case adjointLinearSystem bdg (c, d - 3) of
                        E.Undetermined u => E.Undetermined u
                      | E.Decided ls =>
                          if LS.vectorSpaceDim ls = g then
                            E.Decided (LS.definingMap (ls, #scheme c))
                          else
                            let
                              val diffs = RR.holomorphicDifferentials fld
                              val coeffs = Vector.map DV.differentialCoeff (#basis diffs)
                              val eqs = funFieldEltsToAmbientPolys (fctx, amb, br, coeffs)
                              val pgVars = Vector.tabulate (g, fn i => "t" ^ Int.toString i)
                              val pgAmb = SC.projectiveSpace (fctx, pgVars)
                            in
                              E.Decided (SM.create (#scheme c, SC.ambientAsScheme pgAmb, eqs))
                            end
                    else
                      E.raiseError (E.Domain, "AlgCurve.canonicalMap", "genus >= 1 plane curve has degree >= 3")
                  end
            else
              let
                val diffs = RR.holomorphicDifferentials fld
                val coeffs = Vector.map DV.differentialCoeff (#basis diffs)
                val eqs = funFieldEltsToAmbientPolys (fctx, amb, br, coeffs)
                val pgVars = Vector.tabulate (g, fn i => "t" ^ Int.toString i)
                val pgAmb = SC.projectiveSpace (fctx, pgVars)
              in
                E.Decided (SM.create (#scheme c, SC.ambientAsScheme pgAmb, eqs))
              end
          end
    end

  fun canonicalImage (bdg : budget) (c : 'a curve)
        : ('a curve * 'a scheme_map, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.canonicalImage")
    in
      case geometricGenus bdg c of
        E.Undetermined u => E.Undetermined u
      | E.Decided g =>
          if g < 2 then
            E.raiseError (E.Domain, "AlgCurve.canonicalImage",
              "canonical image requires geometric genus >= 2 (got " ^ Int.toString g ^ ")")
          else
            case canonicalMap bdg c of
              E.Undetermined u => E.Undetermined u
            | E.Decided cmap =>
                (case SM.image bdg cmap of
                   E.Undetermined u => E.Undetermined u
                 | E.Decided imgSch =>
                     (case fromScheme bdg imgSch of
                        E.Undetermined u => E.Undetermined u
                      | E.Decided imgCurve =>
                          let
                            val restr = SM.restriction (cmap, #scheme c, imgSch)
                          in
                            E.Decided (imgCurve, restr)
                          end))
    end

  (* K-linear relations among elements of AlgFunField via clearing K(x) denominators *)
  fun funFieldLinearRelations (fld : 'a AF.field, elts : 'a AF.elt vector) : 'a MC.mat =
    let
      val fctx = AF.baseCtx fld
      val r = #ring fctx
      val m = Vector.length elts
      val nDeg = AF.degree fld
    in
      if m = 0 then Vector.fromList []
      else
        let
          val lcmDen =
            Vector.foldl (fn (e, acc) =>
              Vector.foldl (fn (rf, a2) =>
                let val d = RF.denominator rf in
                  if PC.degree d <= 0 then a2 else PC.lcm fctx (a2, d)
                end) acc (AF.toCoeffs (fld, e))) (polyOne r) elts
          val polyRows =
            Vector.tabulate (m, fn i =>
              let val cs = AF.toCoeffs (fld, Vector.sub (elts, i)) in
                Vector.tabulate (nDeg, fn j =>
                  let
                    val rf = Vector.sub (cs, j)
                    val num = RF.numerator rf
                    val den = RF.denominator rf
                  in
                    if Vector.length num = 0 then Vector.fromList []
                    else PC.mul r (num, Option.valOf (PC.exactDiv fctx (lcmDen, den)))
                  end)
              end)
          val maxXDeg =
            Vector.foldl (fn (row, mx) =>
              Vector.foldl (fn (p, m2) => Int.max (m2, PC.degree p)) mx row) 0 polyRows
          val stride = maxXDeg + 1
          val nCols = nDeg * stride
          val mat =
            Vector.tabulate (m, fn i =>
              let val pRow = Vector.sub (polyRows, i) in
                Vector.tabulate (nCols, fn col =>
                  let
                    val j = col div stride
                    val d = col mod stride
                    val p = Vector.sub (pRow, j)
                  in
                    if d < Vector.length p then Vector.sub (p, d) else #zero r
                  end)
              end)
        in
          MC.ker fctx mat
        end
    end

  (* Express target element a in K(C) as a rational function P(t) / Q(t) in K(t)
     with minimal degree <= maxDeg. *)
  fun expressAsRatFuncOf
        (fld : 'a AF.field, t : 'a AF.elt, a : 'a AF.elt, maxDeg : int)
        : ('a PC.poly * 'a PC.poly) option =
    let
      val fctx = AF.baseCtx fld
      val r = #ring fctx
      fun tryDeg d =
        if d > maxDeg then NONE
        else
          let
            val tPows = Array.array (d + 1, AF.one fld)
            fun fill i =
              if i > d then ()
              else (Array.update (tPows, i, AF.mul (fld, Array.sub (tPows, i - 1), t)); fill (i + 1))
            val () = if d >= 1 then fill 1 else ()
            val elts =
              Vector.tabulate (2 * d + 2, fn i =>
                if i <= d then Array.sub (tPows, i)
                else AF.neg (fld, AF.mul (fld, a, Array.sub (tPows, i - d - 1))))
            val ker = funFieldLinearRelations (fld, elts)
            fun findGood i =
              if i >= Vector.length ker then NONE
              else
                let
                  val row = Vector.sub (ker, i)
                  val p = PC.normalize r (Vector.tabulate (d + 1, fn j => Vector.sub (row, j)))
                  val q = PC.normalize r (Vector.tabulate (d + 1, fn j => Vector.sub (row, d + 1 + j)))
                in
                  if Vector.length q = 0 then findGood (i + 1)
                  else
                    let
                      val g = PC.gcd fctx (p, q)
                      val pRed = Option.valOf (PC.exactDiv fctx (p, g))
                      val qRed = Option.valOf (PC.exactDiv fctx (q, g))
                      val lcQ = polyLead r qRed
                      val invLc = #inv fctx lcQ
                    in
                      SOME (polyScale r (invLc, pRed), polyScale r (invLc, qRed))
                    end
                end
          in
            case findGood 0 of
              SOME res => SOME res
            | NONE => tryDeg (d + 1)
          end
    in
      tryDeg 0
    end

  (* ---- Rational parametrization (genus 0) ---- *)

  (* Find a K-rational point on a projective plane conic F(x, y, z) = 0 *)
  fun findConicPoint (fctx : 'a RC.field_ctx, f : 'a MP.mpoly) : 'a point option =
    let
      val r = #ring fctx
      val z0 = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      val t2 = #fromInt r twoI
      val m2 = #neg r t2
      val simplePts = [
        [o1, z0, z0], [z0, o1, z0], [z0, z0, o1],
        [o1, o1, z0], [o1, m1, z0], [o1, z0, o1], [o1, z0, m1], [z0, o1, o1], [z0, o1, m1],
        [o1, o1, o1], [o1, m1, o1], [o1, o1, m1], [m1, o1, o1],
        [t2, o1, o1], [o1, t2, o1], [o1, o1, t2], [m2, o1, o1]
      ]
      fun trySimple [] = NONE
        | trySimple (xs :: rest) =
            let val v = Vector.fromList xs in
              if #isZero r (MP.eval r (f, v)) then SOME v else trySimple rest
            end
    in
      case trySimple simplePts of
        SOME pt => SOME pt
      | NONE =>
          let val pChar = #characteristic r in
            if pChar = zeroI then
              (* Lift symmetric 3x3 matrix 2*F(v) = v^T G v over Q and call Simon's QuadForm.solve! *)
              let
                fun getCoeff (e0, e1, e2) : R.t option =
                  let
                    val c =
                      List.foldl (fn ((co, m), acc) =>
                        if Vector.sub (m, 0) = e0 andalso Vector.sub (m, 1) = e1 andalso Vector.sub (m, 2) = e2
                        then #add r (acc, co) else acc) z0 (MP.toTerms f)
                  in
                    tryLiftRat fctx c
                  end
              in
                case (getCoeff (2, 0, 0), getCoeff (0, 2, 0), getCoeff (0, 0, 2),
                      getCoeff (1, 1, 0), getCoeff (1, 0, 1), getCoeff (0, 1, 1)) of
                  (SOME a00, SOME a11, SOME a22, SOME a01, SOME a02, SOME a12) =>
                    let
                      val twoQ = R.fromInt 2
                      val entries = [
                        R.* (twoQ, a00), a01, a02,
                        a01, R.* (twoQ, a11), a12,
                        a02, a12, R.* (twoQ, a22)
                      ]
                      val lcmD = List.foldl (fn (q, acc) => R.lcm (acc, R.den q)) oneI entries
                      fun toZ q = IntInf.* (R.num q, IntInf.quot (lcmD, R.den q))
                      val matZ =
                        IntMat.fromRows (Vector.fromList [
                          Vector.fromList [toZ (R.* (twoQ, a00)), toZ a01, toZ a02],
                          Vector.fromList [toZ a01, toZ (R.* (twoQ, a11)), toZ a12],
                          Vector.fromList [toZ a02, toZ a12, toZ (R.* (twoQ, a22))]
                        ])
                    in
                      case QF.solve matZ of
                        QF.LocalObstruction _ => NONE
                      | QF.Isotropic vZ =>
                          let val pt = Vector.map (#fromInt r) vZ in
                            if #isZero r (MP.eval r (f, pt)) then SOME pt else NONE
                          end
                    end
                | _ => NONE
              end
            else
              (* Finite field or positive char: scan coordinate lines and solve univariate quadratics *)
              case detectFiniteFieldCtx (fctx, List.map #1 (MP.toTerms f)) of
                SOME ffCtx =>
                  let
                    val p2 = SC.projectiveSpace (fctx, #vars (MP.spec f))
                    val cSch = SC.hypersurface (p2, f)
                    val smallBdg : budget = {
                      math = MathBudget.default, maxAmbientDim = 4, maxDegree = 8,
                      maxBasisSize = 32, maxBlowupSteps = 4, maxTwistRange = 4,
                      maxPoints = 8, maxPrecisionBits = 64, maxQuadratureNodes = 16, maxFanCones = 16
                    }
                  in
                    case SC.rationalPoints smallBdg ffCtx cSch of
                      E.Decided (pt :: _) => SOME pt
                    | E.Undetermined {partial = pt :: _, ...} => SOME pt
                    | _ => NONE
                  end
              | NONE => NONE
          end
    end

  (* Exact characteristic-free stereographic parametrization of smooth projective conic F(x, y, z) = 0
     from a known rational point P0: returns phi : P^1 -> C with explicit inverse! *)
  fun stereographicConicParam
        (fctx : 'a RC.field_ctx, conicSch : 'a scheme, f : 'a MP.mpoly, p0 : 'a point)
        : 'a scheme_map =
    let
      val r = #ring fctx
      val sp = SC.ambientRingSpec (SC.ambientOf conicSch)
      val p1Amb = SC.projectiveSpace (fctx, Vector.fromList ["s", "t"])
      val p1Sp = SC.ambientRingSpec p1Amb
      val p1Sch = SC.ambientAsScheme p1Amb
      val sP = MP.var r (p1Sp, 0)
      val tP = MP.var r (p1Sp, 1)

      (* Pick pivot coordinate where p0[piv] <> 0; let Q1, Q2 be the other two standard basis vectors *)
      val piv =
        if not (#isZero r (Vector.sub (p0, 2))) then 2
        else if not (#isZero r (Vector.sub (p0, 1))) then 1
        else 0
      val others = List.filter (fn i => i <> piv) [0, 1, 2]
      val i1 = List.nth (others, 0)
      val i2 = List.nth (others, 1)
      (* W(s, t) has s at i1, t at i2, 0 at piv *)
      val wVec = Vector.tabulate (3, fn k =>
        if k = i1 then sP else if k = i2 then tP else MP.zero p1Sp)
      val fw = evalLocalPolyAt (r, p1Sp, f, wVec)
      val grad0 = Vector.tabulate (3, fn k => MP.eval r (MP.deriv r (f, k), p0))
      val bP0W =
        MP.add r (MP.scale r (Vector.sub (grad0, i1), sP),
                  MP.scale r (Vector.sub (grad0, i2), tP))
      (* phi(s, t) = -F(W) * P0 + B(P0, W) * W *)
      val fwdRaw =
        Vector.tabulate (3, fn k =>
          MP.sub r (MP.mul r (bP0W, Vector.sub (wVec, k)),
                    MP.scale r (Vector.sub (p0, k), fw)))
      val fwd = simplifyPolyVec (fctx, fwdRaw)
      (* Inverse projection from P0: X = alpha*P0 + s*e_{i1} + t*e_{i2}
         => s : t = (p0[piv]*X[i1] - p0[i1]*X[piv]) : (p0[piv]*X[i2] - p0[i2]*X[piv]) *)
      val pPiv = Vector.sub (p0, piv)
      val xPiv = MP.var r (sp, piv)
      val inv0 = MP.sub r (MP.scale r (pPiv, MP.var r (sp, i1)), MP.scale r (Vector.sub (p0, i1), xPiv))
      val inv1 = MP.sub r (MP.scale r (pPiv, MP.var r (sp, i2)), MP.scale r (Vector.sub (p0, i2), xPiv))
      val bwd = simplifyPolyVec (fctx, Vector.fromList [inv0, inv1])
    in
      SM.createWithInverse (p1Sch, conicSch, fwd, bwd)
    end

  (* Build P^1 -> C parametrization from a degree-1 generator t in K(C) *)
  fun buildParamFromDegreeOneGen
        (bdg : budget, fctx : 'a RC.field_ctx, br : 'a ff_bridge, c : 'a curve,
         tElt : 'a AF.elt, maxDeg : int) : 'a scheme_map option =
    let
      val r = #ring fctx
      val fld = #funField br
      val amb = ambientOf c
      val homElts = #homElts br
      val nv = Vector.length homElts
      fun expressAll (i, acc) =
        if i >= nv then SOME (List.rev acc)
        else
          case expressAsRatFuncOf (fld, tElt, Vector.sub (homElts, i), maxDeg) of
            NONE => NONE
          | SOME pq => expressAll (i + 1, pq :: acc)
    in
      case expressAll (0, []) of
        NONE => NONE
      | SOME pqList =>
          let
            val lcmQ = List.foldl (fn ((_, q), acc) => PC.lcm fctx (acc, q)) (polyOne r) pqList
            val numPolys =
              List.map (fn (p, q) =>
                PC.mul r (p, Option.valOf (PC.exactDiv fctx (lcmQ, q)))) pqList
            val isPolyAff = SC.isAffineAmbient amb andalso PC.degree lcmQ = 0
          in
            if isPolyAff then
              let
                val a1Amb = SC.affineSpace (fctx, Vector.fromList ["t"])
                val a1Sp = SC.ambientRingSpec a1Amb
                val eqs =
                  Vector.fromList (List.map (fn p =>
                    let val len = Vector.length p in
                      MP.fromTerms r (a1Sp,
                        List.mapPartial (fn j =>
                          let val co = Vector.sub (p, j) in
                            if #isZero r co then NONE else SOME (co, Vector.fromList [j])
                          end) (List.tabulate (len, fn j => j)))
                    end) numPolys)
                val ok =
                  List.all (fn g => MP.isZero (evalLocalPolyAt (r, a1Sp, g, eqs))) (SC.definingPolys (#scheme c))
              in
                if ok then SOME (SM.create (SC.ambientAsScheme a1Amb, #scheme c, eqs))
                else NONE
              end
            else
              let
                val (targetSch, fullNums) =
                  if SC.isProjective (#scheme c) then (#scheme c, numPolys)
                  else
                    case SC.projectiveClosure bdg (#scheme c) of
                      E.Decided cl => (cl, numPolys @ [lcmQ])
                    | E.Undetermined _ => (#scheme c, numPolys)
              in
                if SC.isAffine targetSch then NONE
                else
                  let
                    val p1Amb = SC.projectiveSpace (fctx, Vector.fromList ["s", "t"])
                    val p1Sp = SC.ambientRingSpec p1Amb
                    val maxD = List.foldl (fn (p, mx) => Int.max (mx, PC.degree p)) 0 fullNums
                    val homEqs =
                      simplifyPolyVec (fctx, Vector.fromList (List.map (fn p =>
                        let val len = Vector.length p in
                          MP.fromTerms r (p1Sp,
                            List.mapPartial (fn j =>
                              let val co = Vector.sub (p, j) in
                                if #isZero r co then NONE
                                else SOME (co, Vector.fromList [maxD - j, j])
                              end) (List.tabulate (len, fn j => j)))
                        end) fullNums))
                    val ok =
                      List.all (fn g => MP.isZero (evalLocalPolyAt (r, p1Sp, g, homEqs)))
                        (SC.definingPolys targetSch)
                  in
                    if not ok then NONE
                    else
                      let
                        val targetAmb = SC.ambientOf targetSch
                        val invEqsOpt =
                          if equalAmbient (targetAmb, amb) then
                            let
                              val invPolys = funFieldEltsToAmbientPolys (fctx, amb, br, Vector.fromList [AF.one fld, tElt])
                              (* Verify inverse composition sends [s : t] -> [c*s : c*t] *)
                              val comp0 = evalLocalPolyAt (r, p1Sp, Vector.sub (invPolys, 0), homEqs)
                              val comp1 = evalLocalPolyAt (r, p1Sp, Vector.sub (invPolys, 1), homEqs)
                              val sP = MP.var r (p1Sp, 0)
                              val tP = MP.var r (p1Sp, 1)
                              val cross = MP.sub r (MP.mul r (comp0, tP), MP.mul r (comp1, sP))
                            in
                              if MP.isZero cross andalso (not (MP.isZero comp0) orelse not (MP.isZero comp1))
                              then SOME invPolys
                              else NONE
                            end
                            handle E.Error _ => NONE
                          else NONE
                      in
                        case invEqsOpt of
                          SOME invEqs => SOME (SM.createWithInverse (SC.ambientAsScheme p1Amb, targetSch, homEqs, invEqs))
                        | NONE => SOME (SM.create (SC.ambientAsScheme p1Amb, targetSch, homEqs))
                      end
                  end
              end
          end
    end

  fun parametrizeRational (bdg : budget) (c : 'a curve, basePtOpt : 'a point option)
        : ('a scheme_map option, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.parametrizeRational")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
    in
      case buildFunFieldBridge (bdg, NONE, c) of
        E.Undetermined u => E.Undetermined u
      | E.Decided br =>
          let
            val fld = #funField br
            val g = AF.genus fld
          in
            if g <> 0 then E.Decided NONE
            else if AF.exactConstantDegree fld <> 1 then E.Decided NONE
            else
              case degree bdg c of
                E.Undetermined u => E.Undetermined u
              | E.Decided degInf =>
                  let val d = IntInf.toInt degInf in
                    (* Fast exact paths for projective lines and smooth conics *)
                    if isPlaneCurve c andalso SC.isProjective (#scheme c) andalso d = 1 then
                      let
                        val defF = Option.valOf (#defPolyOpt c)
                        val row =
                          Vector.tabulate (3, fn j =>
                            List.foldl (fn ((co, m), acc) =>
                              if Vector.sub (m, j) = 1 then #add r (acc, co) else acc) (#zero r) (MP.toTerms defF))
                        val ker = MC.ker fctx (MC.transpose (Vector.fromList [row]))
                        val pA = Vector.sub (ker, 0)
                        val pB = Vector.sub (ker, 1)
                        val p1Amb = SC.projectiveSpace (fctx, Vector.fromList ["s", "t"])
                        val p1Sp = SC.ambientRingSpec p1Amb
                        val sP = MP.var r (p1Sp, 0)
                        val tP = MP.var r (p1Sp, 1)
                        val eqs =
                          Vector.tabulate (3, fn k =>
                            MP.add r (MP.scale r (Vector.sub (pA, k), sP),
                                      MP.scale r (Vector.sub (pB, k), tP)))
                      in
                        E.Decided (SOME (SM.create (SC.ambientAsScheme p1Amb, #scheme c, eqs)))
                      end
                    else if isPlaneCurve c andalso SC.isProjective (#scheme c) andalso d = 2 then
                      let
                        val defF = Option.valOf (#defPolyOpt c)
                        val ptOpt =
                          case basePtOpt of
                            SOME pt =>
                              if SC.isPointOn (#scheme c, pt) then SOME pt
                              else E.raiseError (E.Domain, "AlgCurve.parametrizeRational",
                                     "supplied base point does not lie on curve")
                          | NONE => findConicPoint (fctx, defF)
                      in
                        case ptOpt of
                          NONE => E.Decided NONE
                        | SOME p0 => E.Decided (SOME (stereographicConicParam (fctx, #scheme c, defF, p0)))
                      end
                    else
                      (* General genus-0 parametrization via adjoints / degree-1 divisor / anticanonical conic! *)
                      let
                        val kDiv = DV.canonicalDivisor fld
                        val deg1GenOpt : 'a AF.elt option =
                          (* 1. Try degree-1 divisor from basePtOpt *)
                          let
                            val fromBasePt =
                              case basePtOpt of
                                NONE => NONE
                              | SOME pt =>
                                  (case placesAtPoint bdg (c, pt) of
                                     E.Decided pls =>
                                       (case List.find (fn pl => PL.degree pl = 1) pls of
                                          SOME pl =>
                                            let
                                              val rr = RR.riemannRochSpace (DV.fromPlace pl)
                                            in
                                              if #dim rr >= 2 then
                                                SOME (AF.divF (fld, Vector.sub (#basis rr, 1), Vector.sub (#basis rr, 0)))
                                              else NONE
                                            end
                                        | NONE => NONE)
                                   | E.Undetermined _ => NONE)
                          in
                            case fromBasePt of
                              SOME t => SOME t
                            | NONE =>
                                (* 2. Try degree-(d-2) adjoint pencil for plane curves (e.g. cubics!) *)
                                let
                                  val fromAdj =
                                    if isPlaneCurve c andalso SC.isProjective (#scheme c) andalso d >= 3 then
                                      case adjointLinearSystem bdg (c, d - 2) of
                                        E.Decided ls =>
                                          if LS.vectorSpaceDim ls = 2 then
                                            let
                                              val secs = LS.sections ls
                                              val e0 = evalMPolyInFunField (fld, Vector.sub (secs, 0), #homElts br)
                                              val e1 = evalMPolyInFunField (fld, Vector.sub (secs, 1), #homElts br)
                                            in
                                              if AF.isZero (fld, e0) then NONE
                                              else SOME (AF.divF (fld, e1, e0))
                                            end
                                          else NONE
                                      | E.Undetermined _ => NONE
                                    else NONE
                                in
                                  case fromAdj of
                                    SOME t => SOME t
                                  | NONE =>
                                      (* 3. Look for any odd-degree divisor (e.g. hyperplane if d odd, or degree-1 place) *)
                                      let
                                        val deg1DivOpt =
                                          let
                                            val infPls = PL.infinitePlaces fld
                                            val suppK = DV.support kDiv
                                            val allPls = infPls @ suppK
                                          in
                                            case List.find (fn pl => PL.degree pl = 1) allPls of
                                              SOME pl => SOME (DV.fromPlace pl)
                                            | NONE =>
                                                (* Odd-degree curve: H + ((d - 1)/2) * K_C has degree 1! *)
                                                if d mod 2 = 1 andalso isPlaneCurve c then
                                                  let
                                                    val u0 = Vector.sub (#coordElts br, 0)
                                                    val u1 = Vector.sub (#coordElts br, 1)
                                                    val p0 = if AF.isZero (fld, u0) then DV.zero fld else DV.poleDivisor (fld, u0)
                                                    val p1 = if AF.isZero (fld, u1) then DV.zero fld else DV.poleDivisor (fld, u1)
                                                    val hDiv = DV.lcm (p0, p1)
                                                    val dh = DV.degree hDiv
                                                  in
                                                    if dh mod 2 = 1 then
                                                      SOME (DV.add (hDiv, DV.scale ((dh - 1) div 2, kDiv)))
                                                    else NONE
                                                  end
                                                else NONE
                                          end
                                      in
                                        case deg1DivOpt of
                                          SOME d1 =>
                                            let val rr = RR.riemannRochSpace d1 in
                                              if #dim rr >= 2 then
                                                SOME (AF.divF (fld, Vector.sub (#basis rr, 1), Vector.sub (#basis rr, 0)))
                                              else NONE
                                            end
                                        | NONE =>
                                            (* 4. Anticanonical conic L(-K_C) of dimension 3 -> solve conic -> stereographic t! *)
                                            let
                                              val rrAnt = RR.riemannRochSpace (DV.neg kDiv)
                                            in
                                              if #dim rrAnt <> 3 then NONE
                                              else
                                                let
                                                  val b0 = Vector.sub (#basis rrAnt, 0)
                                                  val b1 = Vector.sub (#basis rrAnt, 1)
                                                  val b2 = Vector.sub (#basis rrAnt, 2)
                                                  val quadElts = Vector.fromList [
                                                    AF.mul (fld, b0, b0), AF.mul (fld, b0, b1), AF.mul (fld, b0, b2),
                                                    AF.mul (fld, b1, b1), AF.mul (fld, b1, b2), AF.mul (fld, b2, b2)
                                                  ]
                                                  val ker = funFieldLinearRelations (fld, quadElts)
                                                in
                                                  if Vector.length ker = 0 then NONE
                                                  else
                                                    let
                                                      val row = Vector.sub (ker, 0)
                                                      val cSp : MP.ring_spec = {vars = Vector.fromList ["X", "Y", "Z"]}
                                                      val monos = [
                                                        [2, 0, 0], [1, 1, 0], [1, 0, 1],
                                                        [0, 2, 0], [0, 1, 1], [0, 0, 2]
                                                      ]
                                                      val conicF =
                                                        MP.fromTerms r (cSp,
                                                          List.mapPartial (fn i =>
                                                            let val co = Vector.sub (row, i) in
                                                              if #isZero r co then NONE
                                                              else SOME (co, Vector.fromList (List.nth (monos, i)))
                                                            end) (List.tabulate (6, fn i => i)))
                                                    in
                                                      case findConicPoint (fctx, conicF) of
                                                        NONE => NONE
                                                      | SOME p0 =>
                                                          let
                                                            val piv =
                                                              if not (#isZero r (Vector.sub (p0, 2))) then 2
                                                              else if not (#isZero r (Vector.sub (p0, 1))) then 1
                                                              else 0
                                                            val others = List.filter (fn i => i <> piv) [0, 1, 2]
                                                            val i1 = List.nth (others, 0)
                                                            val i2 = List.nth (others, 1)
                                                            val bVec = Vector.fromList [b0, b1, b2]
                                                            val bPiv = Vector.sub (bVec, piv)
                                                            val pPiv = Vector.sub (p0, piv)
                                                            val num = AF.sub (fld,
                                                              AF.mul (fld, AF.fromBase (fld, pPiv), Vector.sub (bVec, i1)),
                                                              AF.mul (fld, AF.fromBase (fld, Vector.sub (p0, i1)), bPiv))
                                                            val den = AF.sub (fld,
                                                              AF.mul (fld, AF.fromBase (fld, pPiv), Vector.sub (bVec, i2)),
                                                              AF.mul (fld, AF.fromBase (fld, Vector.sub (p0, i2)), bPiv))
                                                          in
                                                            if AF.isZero (fld, den) then NONE
                                                            else SOME (AF.divF (fld, num, den))
                                                          end
                                                    end
                                                end
                                            end
                                      end
                                end
                          end
                      in
                        case deg1GenOpt of
                          NONE => E.Decided NONE
                        | SOME tElt =>
                            E.Decided (buildParamFromDegreeOneGen (bdg, fctx, br, c, tElt, Int.max (d + 2, 4)))
                      end
                  end
          end
    end

  (* ---- Hyperelliptic detection and Weierstrass models ---- *)

  fun isHyperelliptic (bdg : budget) (c : 'a curve)
        : ('a hyperelliptic_info, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.isHyperelliptic")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
    in
      case buildFunFieldBridge (bdg, NONE, c) of
        E.Undetermined u => E.Undetermined u
      | E.Decided br =>
          let
            val fld = #funField br
            val g = AF.genus fld
          in
            if g < 2 then
              E.Decided {isHyperelliptic = false, weierstrassModel = NONE, isomorphism = NONE}
            else
              case canonicalImage bdg c of
                E.Undetermined u => E.Undetermined u
              | E.Decided (imgCurve, cmap) =>
                  (case degree bdg imgCurve of
                     E.Undetermined u => E.Undetermined u
                   | E.Decided imgDegInf =>
                       let
                         val imgDeg = IntInf.toInt imgDegInf
                         val isHyp = (imgDeg = g - 1)
                       in
                         if not isHyp then
                           E.Decided {isHyperelliptic = false, weierstrassModel = NONE, isomorphism = NONE}
                         else
                           (* Obtain degree-2 hyperelliptic function u : C -> P^1 *)
                           let
                             val uEltOpt : 'a AF.elt option =
                               if g = 2 then
                                 let
                                   val eqs = SM.definingEquations cmap
                                   val e0 = evalMPolyInFunField (fld, Vector.sub (eqs, 0), #homElts br)
                                   val e1 = evalMPolyInFunField (fld, Vector.sub (eqs, 1), #homElts br)
                                 in
                                   if AF.isZero (fld, e0) then NONE
                                   else SOME (AF.divF (fld, e1, e0))
                                 end
                               else
                                 (* g >= 3: parametrize the rational normal curve imgCurve -> invert -> compose *)
                                 case parametrizeRational bdg (imgCurve, NONE) of
                                   E.Decided (SOME paramMap) =>
                                     (case SM.inverseOpt bdg paramMap of
                                        E.Decided (SOME invP) =>
                                          let
                                            val toP1 = SM.compose (cmap, invP)
                                            val eqs = SM.definingEquations toP1
                                            val e0 = evalMPolyInFunField (fld, Vector.sub (eqs, 0), #homElts br)
                                            val e1 = evalMPolyInFunField (fld, Vector.sub (eqs, 1), #homElts br)
                                          in
                                            if AF.isZero (fld, e0) then NONE
                                            else SOME (AF.divF (fld, e1, e0))
                                          end
                                      | _ => NONE)
                                 | _ => NONE
                           in
                             case uEltOpt of
                               NONE =>
                                 E.Decided {isHyperelliptic = true, weierstrassModel = NONE, isomorphism = NONE}
                             | SOME uElt =>
                                 let
                                   (* Find v in L((g + 1) * div_oo(u)) \ span(1, u, ..., u^(g+1)) *)
                                   val dU = DV.poleDivisor (fld, uElt)
                                   val rr = RR.riemannRochSpace (DV.scale (g + 1, dU))
                                   val uPows =
                                     Vector.tabulate (g + 2, fn k => AF.pow (fld, uElt, IntInf.fromInt k))
                                   fun isInUSpan (cand : 'a AF.elt) : bool =
                                     let
                                       val vec = Vector.tabulate (g + 3, fn i =>
                                         if i < g + 2 then Vector.sub (uPows, i) else cand)
                                       val ker = funFieldLinearRelations (fld, vec)
                                     in
                                       Vector.exists (fn row => not (#isZero r (Vector.sub (row, g + 2)))) ker
                                     end
                                   val vOpt =
                                     let
                                       val len = Vector.length (#basis rr)
                                       fun scan i =
                                         if i >= len then NONE
                                         else
                                           let val b = Vector.sub (#basis rr, i) in
                                             if isInUSpan b then scan (i + 1) else SOME b
                                           end
                                     in
                                       scan 0
                                     end
                                 in
                                   case vOpt of
                                     NONE =>
                                       E.Decided {isHyperelliptic = true, weierstrassModel = NONE, isomorphism = NONE}
                                   | SOME vElt =>
                                       let
                                         (* Find monic quadratic relation v^2 + h(u)*v - f(u) = 0:
                                            linear relation among [v^2, v, v*u, ..., v*u^(g+1), 1, u, ..., u^(2g+2)] *)
                                         val nH = g + 2
                                         val nF = 2 * g + 3
                                         val uPows2 =
                                           Vector.tabulate (nF, fn k => AF.pow (fld, uElt, IntInf.fromInt k))
                                         val relElts =
                                           Vector.tabulate (1 + nH + nF, fn i =>
                                             if i = 0 then AF.mul (fld, vElt, vElt)
                                             else if i <= nH then AF.mul (fld, vElt, Vector.sub (uPows2, i - 1))
                                             else Vector.sub (uPows2, i - 1 - nH))
                                         val ker = funFieldLinearRelations (fld, relElts)
                                         val rowOpt =
                                           let
                                             fun scan i =
                                               if i >= Vector.length ker then NONE
                                               else
                                                 let val row = Vector.sub (ker, i) in
                                                   if not (#isZero r (Vector.sub (row, 0))) then SOME row
                                                   else scan (i + 1)
                                                 end
                                           in
                                             scan 0
                                           end
                                       in
                                         case rowOpt of
                                           NONE =>
                                             E.Decided {isHyperelliptic = true, weierstrassModel = NONE, isomorphism = NONE}
                                         | SOME row =>
                                             let
                                               val inv0 = #inv fctx (Vector.sub (row, 0))
                                               val wAmb = SC.projectiveSpace (fctx, Vector.fromList ["x", "y", "z"])
                                               val wSp = SC.ambientRingSpec wAmb
                                               val degW = 2 * g + 2
                                               val terms1 = [(#one r, Vector.fromList [0, 2, degW - 2])]
                                               val termsH =
                                                 List.mapPartial (fn k =>
                                                   let val co = #mul r (inv0, Vector.sub (row, 1 + k)) in
                                                     if #isZero r co then NONE
                                                     else SOME (co, Vector.fromList [k, 1, degW - 1 - k])
                                                   end) (List.tabulate (nH, fn k => k))
                                               val termsF =
                                                 List.mapPartial (fn k =>
                                                   let val co = #mul r (inv0, Vector.sub (row, 1 + nH + k)) in
                                                     if #isZero r co then NONE
                                                     else SOME (co, Vector.fromList [k, 0, degW - k])
                                                   end) (List.tabulate (nF, fn k => k))
                                               val wPolyRaw = MP.fromTerms r (wSp, terms1 @ termsH @ termsF)
                                               (* Strip any overall factor of z if deg(f) = 2g+1 *)
                                               val minZ =
                                                 List.foldl (fn ((_, m), mn) =>
                                                   Int.min (mn, Vector.sub (m, 2))) degW (MP.toTerms wPolyRaw)
                                               val wPoly =
                                                 if minZ > 0 then
                                                   MP.fromTerms r (wSp,
                                                     List.map (fn (co, m) =>
                                                       (co, Vector.fromList [Vector.sub (m, 0), Vector.sub (m, 1), Vector.sub (m, 2) - minZ]))
                                                       (MP.toTerms wPolyRaw))
                                                 else wPolyRaw
                                               val wCurve = planeCurve (wAmb, wPoly)
                                               val eqs =
                                                 funFieldEltsToAmbientPolys (fctx, amb, br,
                                                   Vector.fromList [uElt, vElt, AF.one fld])
                                               val isoMap = SM.create (#scheme c, #scheme wCurve, eqs)
                                             in
                                               E.Decided {
                                                 isHyperelliptic = true,
                                                 weierstrassModel = SOME wCurve,
                                                 isomorphism = SOME isoMap
                                               }
                                             end
                                       end
                                 end
                           end
                       end)
          end
    end

  fun weierstrassPoints (bdg : budget) (c : 'a curve)
        : ('a weierstrass_point list, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.weierstrassPoints") in
      case functionField bdg c of
        E.Undetermined u => E.Undetermined u
      | E.Decided fld =>
          if AF.genus fld < 2 then E.Decided []
          else
            let
              val wps = RR.weierstrassPlaces fld
              val out =
                List.map (fn (pl, wt) => {
                  place = pl,
                  weight = wt,
                  gaps = RR.gapNumbers pl
                }) wps
            in
              E.Decided out
            end
    end

  (* ---- Automorphism group and isomorphism testing ---- *)

  fun fieldAutoOrder (fld : 'a AF.field, aut : 'a RR.field_auto, maxOrd : int) : int option =
    let
      val x0 = AF.baseGen fld
      val y0 = AF.gen fld
      fun loop (k, curX, curY) =
        if k > maxOrd then NONE
        else if AF.equal (fld, curX, x0) andalso AF.equal (fld, curY, y0) then SOME k
        else loop (k + 1, MM.applyHom (#hom aut, curX), MM.applyHom (#hom aut, curY))
    in
      loop (1, #xImage aut, #yImage aut)
    end

  fun fieldAutoToSchemeMap
        (fctx : 'a RC.field_ctx, c : 'a curve, br : 'a ff_bridge, aut : 'a RR.field_auto)
        : 'a scheme_map =
    let
      val fld = #funField br
      val amb = ambientOf c
      val imgHom = Vector.map (fn h => MM.applyHom (#hom aut, h)) (#homElts br)
      val eqs = funFieldEltsToAmbientPolys (fctx, amb, br, imgHom)
    in
      SM.create (#scheme c, #scheme c, eqs)
    end

  (* Enumerate projective linear monomial automorphisms of a projective plane curve F(x, y, z) = 0
     (handles e.g. Fermat quartic x^4 + y^4 + z^4 = 0 over Q where RiemannRoch.automorphisms only
     scans x-fixing maps). *)
  fun monomialPlaneAutos (fctx : 'a RC.field_ctx, c : 'a curve, defF : 'a MP.mpoly)
        : 'a MC.mat list =
    let
      val r = #ring fctx
      val sp = MP.spec defF
      val z0 = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      val perms3 = [
        [0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]
      ]
      (* Candidate scalar multipliers: 1, -1, plus roots of unity of small order if in F_q or K *)
      val scalars =
        if #equal r (o1, m1) then [o1] else [o1, m1]
      fun applyLinear (mat : 'a MC.mat) : 'a MP.mpoly =
        let
          val reps =
            Vector.tabulate (3, fn i =>
              let val row = Vector.sub (mat, i) in
                MP.add r (MP.scale r (Vector.sub (row, 0), MP.var r (sp, 0)),
                  MP.add r (MP.scale r (Vector.sub (row, 1), MP.var r (sp, 1)),
                            MP.scale r (Vector.sub (row, 2), MP.var r (sp, 2))))
              end)
        in
          evalLocalPolyAt (r, sp, defF, reps)
        end
      fun isScalarMultiple (g : 'a MP.mpoly) : bool =
        case (MP.toTerms defF, MP.toTerms g) of
          ((c1, m1) :: _, (c2, m2) :: _) =>
            if equalIntVec (m1, m2) then
              let val ratio = #divF fctx (c2, c1) in
                MP.equal r (g, MP.scale r (ratio, defF))
              end
            else false
        | _ => false
      fun buildMat (perm : int list, s1 : 'a, s2 : 'a) : 'a MC.mat =
        let val sVec = Vector.fromList [o1, s1, s2] in
          Vector.tabulate (3, fn i =>
            let val p = List.nth (perm, i) in
              Vector.tabulate (3, fn j => if j = p then Vector.sub (sVec, i) else z0)
            end)
        end
      val cands =
        List.concat (List.map (fn perm =>
          List.concat (List.map (fn s1 =>
            List.map (fn s2 => buildMat (perm, s1, s2)) scalars) scalars)) perms3)
    in
      List.filter (fn m => isScalarMultiple (applyLinear m)) cands
    end

  fun matToPlaneSchemeMap (fctx : 'a RC.field_ctx, sch : 'a scheme, mat : 'a MC.mat) : 'a scheme_map =
    let
      val r = #ring fctx
      val sp = SC.ambientRingSpec (SC.ambientOf sch)
      val eqs =
        Vector.tabulate (3, fn i =>
          let val row = Vector.sub (mat, i) in
            MP.add r (MP.scale r (Vector.sub (row, 0), MP.var r (sp, 0)),
              MP.add r (MP.scale r (Vector.sub (row, 1), MP.var r (sp, 1)),
                        MP.scale r (Vector.sub (row, 2), MP.var r (sp, 2))))
          end)
    in
      SM.create (sch, sch, eqs)
    end

  fun pglMatEqual (fctx : 'a RC.field_ctx, a : 'a MC.mat, b : 'a MC.mat) : bool =
    let
      val r = #ring fctx
      fun findNz (i, j) =
        if i >= 3 then NONE
        else if j >= 3 then findNz (i + 1, 0)
        else
          let val ai = Vector.sub (Vector.sub (a, i), j) in
            if not (#isZero r ai) then SOME (i, j, ai) else findNz (i, j + 1)
          end
    in
      case findNz (0, 0) of
        NONE => false
      | SOME (i0, j0, a0) =>
          let val b0 = Vector.sub (Vector.sub (b, i0), j0) in
            if #isZero r b0 then false
            else
              let val ratio = #divF fctx (b0, a0) in
                List.all (fn i =>
                  List.all (fn j =>
                    #equal r (#mul r (ratio, Vector.sub (Vector.sub (a, i), j)),
                              Vector.sub (Vector.sub (b, i), j))) [0, 1, 2]) [0, 1, 2]
              end
          end
    end

  fun pglMatOrder (fctx : 'a RC.field_ctx, a : 'a MC.mat, maxOrd : int) : int option =
    let
      val r = #ring fctx
      val id3 = Vector.tabulate (3, fn i => Vector.tabulate (3, fn j => if i = j then #one r else #zero r))
      fun go (k, cur) =
        if k > maxOrd then NONE
        else if pglMatEqual (fctx, cur, id3) then SOME k
        else go (k + 1, MC.mul r (cur, a))
    in
      go (1, a)
    end

  (* Build faithful right-action permutation representation and compact generating set
     from a closed finite group given as a list of elements with equality and multiplication. *)
  fun buildGroupAction
        (eqFn : 'g * 'g -> bool, mulFn : 'g * 'g -> 'g, elems : 'g list)
        : {genIndices : int list, perms : PM.t list} =
    let
      val n = List.length elems
      val vec = Vector.fromList elems
      fun indexOf (g : 'g) : int =
        let
          fun scan i =
            if i >= n then 0
            else if eqFn (Vector.sub (vec, i), g) then i
            else scan (i + 1)
        in
          scan 0
        end
      (* Right-regular permutation: i^g = indexOf(vec[i] * g) (1-based) *)
      fun regPerm (g : 'g) : PM.t =
        PM.fromImages (Vector.tabulate (n, fn i =>
          indexOf (mulFn (Vector.sub (vec, i), g)) + 1))
      (* Select a minimal generating set using BFS closure in the regular representation *)
      val allPerms = Vector.tabulate (n, fn i => regPerm (Vector.sub (vec, i)))
      val idP = PM.identity n
      fun closure (gens : PM.t list) : PM.t list =
        let
          fun mem (p, xs) = List.exists (fn q => p = q) xs
          fun bfs ([], visited) = visited
            | bfs (q :: qs, visited) =
                let
                  val nexts =
                    List.filter (fn r => not (mem (r, visited)))
                      (List.map (fn g => PM.compose (q, g)) gens)
                in
                  bfs (qs @ nexts, nexts @ visited)
                end
        in
          bfs ([idP], [idP])
        end
      fun selectGens (i, curGens, curIdx, curSub) =
        if i >= n orelse List.length curSub = n then
          {genIndices = List.rev curIdx, perms = List.rev curGens}
        else
          let val pi = Vector.sub (allPerms, i) in
            if List.exists (fn q => q = pi) curSub then
              selectGens (i + 1, curGens, curIdx, curSub)
            else
              let
                val nextGens = pi :: curGens
                val nextSub = closure nextGens
              in
                selectGens (i + 1, nextGens, i :: curIdx, nextSub)
              end
          end
    in
      if n <= 1 then {genIndices = if n = 1 then [0] else [], perms = if n = 1 then [PM.identity 1] else []}
      else selectGens (0, [], [], [idP])
    end

  fun automorphismGroup (bdg : budget) (c : 'a curve)
        : ('a aut_group_info, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.automorphismGroup")
      val amb = ambientOf c
      val fctx = SC.ambientField amb
      val r = #ring fctx
    in
      case buildFunFieldBridge (bdg, NONE, c) of
        E.Undetermined u => E.Undetermined u
      | E.Decided br =>
          let
            val fld = #funField br
            val g = AF.genus fld
            val () =
              if g < 2 then
                E.raiseError (E.Domain, "AlgCurve.automorphismGroup",
                  "automorphism group is infinite for curves of genus < 2")
              else ()
            val maxOrd = 84 * (g - 1)
            (* Collect field automorphisms via RiemannRoch.automorphisms *)
            val fieldAutos = RR.automorphisms fld handle E.Error _ => []
            (* Also collect projective linear monomial automorphisms for smooth projective plane curves *)
            val planeMats =
              case (#defPolyOpt c, SC.ambientKind amb) of
                (SOME defF, SC.Projective 2) =>
                  if MP.totalDegree defF >= 4 then monomialPlaneAutos (fctx, c, defF) else []
              | _ => []
          in
            if List.length planeMats > List.length fieldAutos then
              let
                val {genIndices, perms} =
                  buildGroupAction (fn (a, b) => pglMatEqual (fctx, a, b),
                                    fn (a, b) => MC.mul r (a, b),
                                    planeMats)
                val matVec = Vector.fromList planeMats
                val gens =
                  List.map (fn idx =>
                    let val m = Vector.sub (matVec, idx) in
                      {schemeMap = matToPlaneSchemeMap (fctx, #scheme c, m),
                       orderOpt = pglMatOrder (fctx, m, maxOrd)}
                    end) genIndices
              in
                E.Decided {
                  generators = gens,
                  order = IntInf.fromInt (List.length planeMats),
                  permAction = perms
                }
              end
            else
              let
                fun eqAuto (a : 'a RR.field_auto, b : 'a RR.field_auto) : bool =
                  AF.equal (fld, #xImage a, #xImage b) andalso AF.equal (fld, #yImage a, #yImage b)
                fun mulAuto (a : 'a RR.field_auto, b : 'a RR.field_auto) : 'a RR.field_auto =
                  let
                    val h = MM.composeHom (#hom a, #hom b)
                  in
                    {field = fld,
                     xImage = MM.applyHom (h, AF.baseGen fld),
                     yImage = MM.applyHom (h, AF.gen fld),
                     hom = h}
                  end
                val {genIndices, perms} = buildGroupAction (eqAuto, mulAuto, fieldAutos)
                val autoVec = Vector.fromList fieldAutos
                val gens =
                  List.map (fn idx =>
                    let val a = Vector.sub (autoVec, idx) in
                      {schemeMap = fieldAutoToSchemeMap (fctx, c, br, a),
                       orderOpt = fieldAutoOrder (fld, a, maxOrd)}
                    end) genIndices
              in
                E.Decided {
                  generators = gens,
                  order = IntInf.fromInt (List.length fieldAutos),
                  permAction = perms
                }
              end
          end
    end

  (* Test Weierstrass isomorphism between y^2*z = x^3 + A_i*x*z^2 + B_i*z^3 (char <> 2, 3) *)
  fun tryWeierstrassEllipticIso (fctx : 'a RC.field_ctx, c1 : 'a curve, c2 : 'a curve)
        : (bool * 'a scheme_map option) option =
    let
      val r = #ring fctx
      val pChar = #characteristic r
    in
      if pChar = twoI orelse pChar = IntInf.fromInt 3 then NONE
      else
        case (#defPolyOpt c1, #defPolyOpt c2, SC.ambientKind (ambientOf c1), SC.ambientKind (ambientOf c2)) of
          (SOME f1, SOME f2, SC.Projective 2, SC.Projective 2) =>
            let
              (* Extract (A, B) if f = c*(y^2*z - x^3 - A*x*z^2 - B*z^3) *)
              fun extractAB (f : 'a MP.mpoly) : ('a * 'a) option =
                let
                  val z0 = #zero r
                  val cY2Z = Array.array (1, z0)
                  val cX3 = Array.array (1, z0)
                  val cXZ2 = Array.array (1, z0)
                  val cZ3 = Array.array (1, z0)
                  val bad = Array.array (1, false)
                  val () =
                    List.app (fn (co, m) =>
                      case (Vector.sub (m, 0), Vector.sub (m, 1), Vector.sub (m, 2)) of
                        (0, 2, 1) => Array.update (cY2Z, 0, #add r (Array.sub (cY2Z, 0), co))
                      | (3, 0, 0) => Array.update (cX3, 0, #add r (Array.sub (cX3, 0), co))
                      | (1, 0, 2) => Array.update (cXZ2, 0, #add r (Array.sub (cXZ2, 0), co))
                      | (0, 0, 3) => Array.update (cZ3, 0, #add r (Array.sub (cZ3, 0), co))
                      | _ => Array.update (bad, 0, true)) (MP.toTerms f)
                  val cy = Array.sub (cY2Z, 0)
                  val cx = Array.sub (cX3, 0)
                in
                  if Array.sub (bad, 0) orelse #isZero r cy orelse not (#equal r (cx, #neg r cy)) then NONE
                  else
                    let val invNeg = #inv fctx cx in
                      SOME (#mul r (Array.sub (cXZ2, 0), invNeg), #mul r (Array.sub (cZ3, 0), invNeg))
                    end
                end
              fun findNthRoot (n : int, a : 'a) : 'a option =
                let
                  val ffOpt = detectFiniteFieldCtx (fctx, sampleCoeffsOfScheme (#scheme c1) @ sampleCoeffsOfScheme (#scheme c2))
                  val facUni = defaultFactorUni (fctx, ffOpt)
                  val p = Vector.tabulate (n + 1, fn i => if i = 0 then #neg r a else if i = n then #one r else #zero r)
                  val (_, facs) = facUni p
                in
                  case List.find (fn (g, _) => PC.degree g = 1) facs of
                    SOME (g, _) => SOME (#neg r (#divF fctx (Vector.sub (g, 0), Vector.sub (g, 1))))
                  | NONE => NONE
                end
            in
              case (extractAB f1, extractAB f2) of
                (SOME (a1, b1), SOME (a2, b2)) =>
                  let
                    val uOpt =
                      if not (#isZero r a1) andalso not (#isZero r b1) then
                        if #isZero r a2 orelse #isZero r b2 then NONE
                        else
                          let
                            val ratioA = #divF fctx (a2, a1)
                            val ratioB = #divF fctx (b2, b1)
                            val u2 = #divF fctx (ratioB, ratioA)
                          in
                            if #equal r (#mul r (u2, u2), ratioA) then findNthRoot (2, u2)
                            else NONE
                          end
                      else if #isZero r a1 andalso #isZero r a2 then
                        if #isZero r b1 orelse #isZero r b2 then NONE
                        else findNthRoot (6, #divF fctx (b2, b1))
                      else if #isZero r b1 andalso #isZero r b2 then
                        if #isZero r a1 orelse #isZero r a2 then NONE
                        else findNthRoot (4, #divF fctx (a2, a1))
                      else NONE
                  in
                    case uOpt of
                      NONE => SOME (false, NONE)
                    | SOME u =>
                        let
                          val u2 = #mul r (u, u)
                          val u3 = #mul r (u2, u)
                          val invU = #inv fctx u
                          val invU2 = #mul r (invU, invU)
                          val invU3 = #mul r (invU2, invU)
                          val sp1 = SC.ambientRingSpec (ambientOf c1)
                          val sp2 = SC.ambientRingSpec (ambientOf c2)
                          val fwd = Vector.fromList [
                            MP.scale r (u2, MP.var r (sp1, 0)),
                            MP.scale r (u3, MP.var r (sp1, 1)),
                            MP.var r (sp1, 2)
                          ]
                          val bwd = Vector.fromList [
                            MP.scale r (invU2, MP.var r (sp2, 0)),
                            MP.scale r (invU3, MP.var r (sp2, 1)),
                            MP.var r (sp2, 2)
                          ]
                        in
                          SOME (true, SOME (SM.createWithInverse (#scheme c1, #scheme c2, fwd, bwd)))
                        end
                  end
              | _ => NONE
            end
        | _ => NONE
    end

  (* Check signed coordinate permutation between two projective plane curves of equal degree *)
  fun trySignedPermPlaneIso (fctx : 'a RC.field_ctx, c1 : 'a curve, c2 : 'a curve)
        : 'a scheme_map option =
    let val r = #ring fctx in
      case (#defPolyOpt c1, #defPolyOpt c2, SC.ambientKind (ambientOf c1), SC.ambientKind (ambientOf c2)) of
        (SOME df1, SOME df2, SC.Projective 2, SC.Projective 2) =>
          if MP.totalDegree df1 <> MP.totalDegree df2 then NONE
          else
            let
              val sp1 = MP.spec df1
              val sp2 = MP.spec df2
              val perms3 = [[0,1,2],[0,2,1],[1,0,2],[1,2,0],[2,0,1],[2,1,0]]
              val signs = if #equal r (#one r, #neg r (#one r)) then [#one r]
                          else [#one r, #neg r (#one r)]
              fun checkPerm (p, s1, s2) =
                let
                  val sc = Vector.fromList [#one r, s1, s2]
                  val reps = Vector.tabulate (3, fn i =>
                    MP.scale r (Vector.sub (sc, i), MP.var r (sp1, List.nth (p, i))))
                  val pb = evalLocalPolyAt (r, sp1, df2, reps)
                in
                  case (MP.toTerms df1, MP.toTerms pb) of
                    ((cA, mA) :: _, (cB, mB) :: _) =>
                      if equalIntVec (mA, mB)
                         andalso MP.equal r (pb, MP.scale r (#divF fctx (cB, cA), df1))
                      then
                        let
                          (* Inverse map: y_i = sc[i] * x_{p[i]} => x_{p[i]} = sc[i]^(-1) * y_i *)
                          val invArr = Array.array (3, MP.zero sp2)
                          val () = List.app (fn i =>
                            Array.update (invArr, List.nth (p, i),
                              MP.scale r (#inv fctx (Vector.sub (sc, i)), MP.var r (sp2, i)))) [0, 1, 2]
                        in
                          SOME (SM.createWithInverse (#scheme c1, #scheme c2, reps, Array.vector invArr))
                        end
                      else NONE
                  | _ => NONE
                end
            in
              List.foldl (fn (p, acc) =>
                case acc of SOME _ => acc
                | NONE =>
                    List.foldl (fn (s1, a2) =>
                      case a2 of SOME _ => a2
                      | NONE =>
                          List.foldl (fn (s2, a3) =>
                            case a3 of SOME _ => a3
                            | NONE => checkPerm (p, s1, s2)) NONE signs) NONE signs)
                NONE perms3
            end
      | _ => NONE
    end

  fun isIsomorphic (bdg : budget) (c1 : 'a curve, c2 : 'a curve)
        : (bool * 'a scheme_map option, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgCurve.isIsomorphic")
      val amb1 = ambientOf c1
      val amb2 = ambientOf c2
      val fctx1 = SC.ambientField amb1
      val fctx2 = SC.ambientField amb2
      val r1 = #ring fctx1
      val r2 = #ring fctx2
    in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, "AlgCurve.isIsomorphic",
          "curves are defined over different base fields")
      else if equalAmbient (amb1, amb2) andalso SC.equal bdg (#scheme c1, #scheme c2) then
        E.Decided (true, SOME (SM.identity (#scheme c1)))
      else
        case geometricGenus bdg c1 of
          E.Undetermined u => E.Undetermined u
        | E.Decided g1 =>
            (case geometricGenus bdg c2 of
               E.Undetermined u => E.Undetermined u
             | E.Decided g2 =>
                 if g1 <> g2 then E.Decided (false, NONE)
                 else if g1 = 0 then
                   (* Genus 0: isomorphic over K iff both parametrize by P^1 (or both are equivalent pointless conics) *)
                   (case parametrizeRational bdg (c1, NONE) of
                      E.Undetermined u => E.Undetermined u
                    | E.Decided p1Opt =>
                        (case parametrizeRational bdg (c2, NONE) of
                           E.Undetermined u => E.Undetermined u
                         | E.Decided p2Opt =>
                             (case (p1Opt, p2Opt) of
                                (SOME phi1, SOME phi2) =>
                                  (case SM.inverseOpt bdg phi1 of
                                     E.Undetermined u => E.Undetermined u
                                   | E.Decided (SOME inv1) =>
                                       if equalAmbient (SC.ambientOf (SM.codomain inv1),
                                                        SC.ambientOf (SM.domain phi2))
                                       then E.Decided (true, SOME (SM.compose (inv1, phi2)))
                                       else E.Decided (true, SOME phi2)
                                   | E.Decided NONE => E.Decided (true, SOME phi2))
                              | (NONE, NONE) => E.Decided (false, NONE)
                              | _ => E.Decided (false, NONE))))
                 else if g1 >= 2 then
                   (* Check direct signed coordinate permutation first for plane curves *)
                   (case trySignedPermPlaneIso (fctx1, c1, c2) of
                      SOME iso => E.Decided (true, SOME iso)
                    | NONE =>
                        (* Check hyperelliptic status *)
                        (case isHyperelliptic bdg c1 of
                           E.Undetermined u => E.Undetermined u
                         | E.Decided h1 =>
                             (case isHyperelliptic bdg c2 of
                                E.Undetermined u => E.Undetermined u
                              | E.Decided h2 =>
                                  if #isHyperelliptic h1 <> #isHyperelliptic h2 then
                                    E.Decided (false, NONE)
                                  else
                                    (case (canonicalImage bdg c1, canonicalImage bdg c2) of
                                       (E.Decided (ci1, m1), E.Decided (ci2, m2)) =>
                                         if equalAmbient (ambientOf ci1, ambientOf ci2)
                                            andalso SC.equal bdg (#scheme ci1, #scheme ci2)
                                            andalso not (#isHyperelliptic h1)
                                         then
                                           (case SM.inverseOpt bdg m2 of
                                              E.Decided (SOME inv2) =>
                                                E.Decided (true, SOME (SM.compose (m1, inv2)))
                                            | _ => E.Decided (true, NONE))
                                         else
                                           (case trySignedPermPlaneIso (fctx1, ci1, ci2) of
                                              SOME pIso =>
                                                (case SM.inverseOpt bdg m2 of
                                                   E.Decided (SOME inv2) =>
                                                     E.Decided (true, SOME (SM.compose (SM.compose (m1, pIso), inv2)))
                                                 | _ => E.Decided (true, SOME (SM.compose (m1, pIso))))
                                            | NONE => E.Decided (false, NONE))
                                     | _ => E.Decided (false, NONE)))))
                 else
                   (* Genus 1: check Weierstrass isomorphism (j-invariant & scaling) or plane permutation *)
                   (case tryWeierstrassEllipticIso (fctx1, c1, c2) of
                      SOME res => E.Decided res
                    | NONE =>
                        (case trySignedPermPlaneIso (fctx1, c1, c2) of
                           SOME iso => E.Decided (true, SOME iso)
                         | NONE => E.Decided (false, NONE))))
    end

  (* ---- Finite-field rational points and zeta function L-polynomial ---- *)

  fun rationalPoints (bdg : budget) (ffCtx : 'a RC.finite_field_ctx) (c : 'a curve)
        : ('a point list, 'a point list) E.decision =
    (validateBudget (bdg, "AlgCurve.rationalPoints");
     SC.rationalPoints bdg ffCtx (#scheme c))

  fun zetaNumerator (bdg : budget) (ffCtx : 'a RC.finite_field_ctx) (c : 'a curve)
        : (IntPoly.t, 'a point list) E.decision =
    let val () = validateBudget (bdg, "AlgCurve.zetaNumerator") in
      case buildFunFieldBridge (bdg, SOME ffCtx, c) of
        E.Undetermined {reason, ...} => E.Undetermined {reason = reason, partial = []}
      | E.Decided br =>
          E.Decided (CG.lPolynomial (#funField br))
    end
end
