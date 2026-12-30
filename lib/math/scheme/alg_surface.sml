(* Algebraic surfaces: numerical invariants `(p_g, q, chi, K^2, P_m, kappa)`,
   ADE Du Val singularity classification, Beck-Schicho formal desingularization,
   adjoint linear systems `|m*K_S + n*H|`, canonical and pluricanonical maps,
   Kodaira-Enriques classification, Castelnuovo `(-1)`-curve contraction,
   Del Pezzo surfaces of all degrees `1..9` (anticanonical models, Cayley-Salmon
   27-line pencil and Segre-Lagrange 16-line solver, rational parametrization),
   rational surface parametrization, and K3 surface recognition.

   Implements: ALG_SURFACE where type 'a ambient = 'a Scheme.ambient
   where type 'a scheme = 'a Scheme.scheme
   where type 'a scheme_map = 'a SchemeMap.scheme_map
   where type 'a linear_system = 'a LinearSystem.linear_system *)

structure AlgSurface :> ALG_SURFACE
    where type 'a ambient = 'a Scheme.ambient
    where type 'a scheme = 'a Scheme.scheme
    where type 'a scheme_map = 'a SchemeMap.scheme_map
    where type 'a linear_system = 'a LinearSystem.linear_system =
struct
  structure SC = Scheme
  structure SM = SchemeMap
  structure LS = LinearSystem
  structure SH = Sheaf
  structure SB = SchemeBudget
  structure MP = MPoly
  structure PC = PolyCtx
  structure PF = PolyFactor
  structure PI = PolyIdeal
  structure GC = GroebnerCtx
  structure PM = PModule
  structure MC = MatCtx
  structure RC = RingCtx
  structure AC = AlgClosure
  structure QF = QuadForm
  structure PS = PowerSeries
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

  type 'a surface = {
    scheme : 'a scheme
  }

  datatype kodaira_class =
      Rational
    | Ruled of {baseGenus : int}
    | K3
    | Enriques
    | Abelian
    | Bielliptic
    | ProperlyElliptic
    | GeneralType

  type surface_invariants = {
    geometricGenus : int,
    irregularity : int,
    eulerChar : int,
    canonicalSelfInt : int,
    kodairaDimension : int,
    isMinimal : bool,
    classification : kodaira_class
  }

  type 'a formal_component = {
    centerIdeal : 'a MP.mpoly list,
    paramSeries : 'a PS.ser vector,
    canonicalOrder : int
  }

  type 'a formal_desing = {
    surface : 'a surface,
    components : 'a formal_component list,
    isOnlySimpleSing : bool
  }

  type 'a del_pezzo_info = {
    degree : int,
    anticanonicalModel : 'a surface,
    anticanonicalMap : 'a scheme_map,
    lines : 'a scheme list,
    isSmooth : bool
  }

  type 'a minimal_model_result = {
    minimalSurface : 'a surface,
    contractionMap : 'a scheme_map,
    contractedCurves : 'a scheme list
  }

  datatype 'a rational_param =
      P2Param of 'a scheme_map
    | ConicBundle of {baseMap : 'a scheme_map, fiberConic : 'a MP.mpoly}
    | DelPezzoReduction of {degree : int, map : 'a scheme_map}

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Budget and basic helpers ---- *)

  fun validateBudget (bdg : budget, oper : string) : unit =
    SB.validate (bdg, oper)

  fun toCommAlgBudget (bdg : budget) : PI.budget =
    SB.toCommAlgBudget bdg

  fun liftSheafUndet (u : {reason : string, partial : 'a MP.mpoly vector list})
        : {reason : string, partial : 'a GC.poly list} =
    {reason = #reason u, partial = []}

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun polyOne (r : 'a RC.ring_ctx) : 'a PC.poly = Vector.fromList [#one r]
  fun polyLead (r : 'a RC.ring_ctx) (p : 'a PC.poly) : 'a =
    let val n = Vector.length p in
      if n = 0 then #zero r else Vector.sub (p, n - 1)
    end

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

  fun evalPolyAtMPolys (r : 'a RC.ring_ctx, targetSp : MP.ring_spec,
                        p : 'a MP.mpoly, reps : 'a MP.mpoly vector) : 'a MP.mpoly =
    let
      val oneP = MP.const r (targetSp, #one r)
      val n = Vector.length reps
      fun evalMono m =
        let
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

  fun binomInt (n : int, k : int) : int =
    if k < 0 orelse n < k then 0
    else if k = 0 orelse k = n then 1
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) =
          if i > kk then IntInf.toInt acc
          else go (i + 1, IntInf.div (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
      in
        go (1, oneI)
      end

  fun lowestTotalDegree (p : 'a MP.mpoly) : int =
    case MP.toTerms p of
      [] => ~1
    | ts =>
        List.foldl (fn ((_, m), mn) =>
          let val d = Vector.foldl (op +) 0 m in
            if mn < 0 orelse d < mn then d else mn
          end) ~1 ts

  fun homogeneousPart (r : 'a RC.ring_ctx, p : 'a MP.mpoly, deg : int) : 'a MP.mpoly =
    MP.fromTerms r (MP.spec p,
      List.filter (fn (_, m) => Vector.foldl (op +) 0 m = deg) (MP.toTerms p))

  fun weightedDegreeOfPoly (ws : int vector, p : 'a MP.mpoly) : int option =
    case MP.toTerms p of
      [] => NONE
    | (_, m0) :: rest =>
        let
          val nv = Vector.length ws
          fun wDeg m =
            let
              fun go (i, acc) =
                if i >= nv then acc else go (i + 1, acc + Vector.sub (ws, i) * Vector.sub (m, i))
            in
              go (0, 0)
            end
          val d0 = wDeg m0
        in
          if List.all (fn (_, m) => wDeg m = d0) rest then SOME d0 else NONE
        end

  fun countWeightedMonos (ws : int vector, targetDeg : int) : int =
    if targetDeg < 0 then 0
    else
      let
        val nv = Vector.length ws
        fun go (idx, rem) =
          if rem = 0 then 1
          else if idx >= nv then 0
          else
            let val w = Vector.sub (ws, idx) in
              if idx = nv - 1 then
                if rem mod w = 0 then 1 else 0
              else
                let
                  val maxK = rem div w
                  fun sumK (k, acc) =
                    if k > maxK then acc else sumK (k + 1, acc + go (idx + 1, rem - k * w))
                in
                  sumK (0, 0)
                end
            end
      in
        go (0, targetDeg)
      end

  (* ---- Field capability detection (Q, F_p, F_{p^n}) ---- *)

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

  fun parseFiniteFieldDegree (name : string, p : IntInf.int) : int option =
    let val pStr = IntInf.toString p in
      if name = "F_" ^ pStr orelse name = "F_{" ^ pStr ^ "^1}"
         orelse name = "GF(" ^ pStr ^ ")" orelse name = "Z/" ^ pStr ^ "Z"
         orelse (p = twoI andalso name = "F_2")
      then SOME 1
      else
        let
          val prefix = "F_{" ^ pStr ^ "^"
          val pLen = String.size prefix
          val nLen = String.size name
        in
          if nLen > pLen + 1
             andalso String.substring (name, 0, pLen) = prefix
             andalso String.sub (name, nLen - 1) = #"}"
          then
            case Int.fromString (String.substring (name, pLen, nLen - pLen - 1)) of
              SOME d => if d >= 1 then SOME d else NONE
            | NONE => NONE
          else NONE
        end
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
            SOME {
              field = fctx,
              prime = p,
              degree = 1,
              order = p,
              primRoot = #fromInt r (smallestPrimRootModP p),
              frobenius = fn (a, _) => a
            }
        | SOME d =>
            let
              val q = intInfPow (p, d)
              val qm1 = IntInf.- (q, oneI)
              val facs = #factors (FactorInt.factorInt qm1)
              val exps = List.map (fn (ell, _) => IntInf.quot (qm1, ell)) facs
              fun isPrim a =
                not (#isZero r a)
                andalso List.all (fn e => not (#equal r (RC.pow r (a, e), #one r))) exps
              fun frob (a, k) =
                let val km = ((k mod d) + d) mod d in
                  if km = 0 then a else RC.pow r (a, intInfPow (p, km))
                end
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
                    field = fctx, prime = p, degree = d, order = q, primRoot = g, frobenius = frob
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

  fun defaultFactorUni (fctx : 'a RC.field_ctx, sampleElts : 'a list)
        : 'a PC.poly -> 'a * ('a PC.poly * int) list =
    let val r = #ring fctx in
      case detectFiniteFieldCtx (fctx, sampleElts) of
        SOME ffCtx => PC.factorFiniteField ffCtx
      | NONE =>
          fn p0 =>
            let
              val p = PC.normalize r p0
              val deg = PC.degree p
            in
              if deg < 0 then E.raiseError (E.Domain, "AlgSurface.factorUni", "cannot factor zero")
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
                          let val (_, facsQ) = PF.factorRatPoly (RatPoly.fromCoeffs qVec) in
                            (lc, List.map (fn (g, e) =>
                              (PC.makeMonic fctx (Vector.map (#fromRational fctx) (RatPoly.toCoeffs g)), e)) facsQ)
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
                          let val (_, facsP) = PC.factorModPrime (pChar, IntPoly.fromCoeffs fpVec) in
                            (lc, List.map (fn (g, e) =>
                              (PC.makeMonic fctx (Vector.map (#fromInt r) (IntPoly.toCoeffs g)), e)) facsP)
                          end
                      | NONE => (lc, PC.factorSqfField fctx pm)
                    end
                end
            end
    end

  fun sampleCoeffsOfScheme (sch : 'a scheme) : 'a list =
    List.concat (List.map (fn p => List.map #1 (MP.toTerms p)) (SC.definingPolys sch))

  (* ---- Construction and basic inspection ---- *)

  fun fromScheme (bdg : budget) (x : 'a scheme)
        : ('a surface, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.fromScheme")
      val () =
        if not (SC.isProjective x) then
          E.raiseError (E.Domain, "AlgSurface.fromScheme", "surface must be a projective scheme")
        else ()
    in
      case SC.dimension bdg x of
        E.Undetermined u => E.Undetermined u
      | E.Decided d =>
          if d <> 2 then
            E.raiseError (E.Domain, "AlgSurface.fromScheme",
              "scheme does not have dimension 2 (got " ^ Int.toString d ^ ")")
          else E.Decided {scheme = x}
    end

  fun hypersurfaceP3 (fctx : 'a RC.field_ctx, vars : string vector, f : 'a MP.mpoly) : 'a surface =
    if Vector.length vars <> 4 then
      E.raiseError (E.DimensionMismatch, "AlgSurface.hypersurfaceP3",
        "projective space P^3 requires exactly 4 homogeneous variables")
    else
      let
        val amb = SC.projectiveSpace (fctx, vars)
        val sch = SC.hypersurface (amb, f)
      in
        {scheme = sch}
      end

  fun toScheme (s : 'a surface) : 'a scheme = #scheme s
  fun ambientOf (s : 'a surface) : 'a ambient = SC.ambientOf (#scheme s)

  fun degree (bdg : budget) (s : 'a surface) : (IntInf.int, 'a GC.poly list) E.decision =
    (validateBudget (bdg, "AlgSurface.degree"); SC.degree bdg (#scheme s))

  fun isNonsingular (bdg : budget) (s : 'a surface) : bool =
    (validateBudget (bdg, "AlgSurface.isNonsingular"); SC.isNonsingular bdg (#scheme s))

  (* ---- Local singularity classification (ADE Du Val) & Beck-Schicho Formal Desingularization ---- *)

  (* Extract local affine 3-variable polynomial g(u, v, w) centered at pt for hypersurface in P^3 *)
  fun localizeHypersurfaceP3At (fctx : 'a RC.field_ctx, f : 'a MP.mpoly, pt : 'a vector)
        : {localSp : MP.ring_spec, localPoly : 'a MP.mpoly, piv : int, otherIdxs : int list, ptAff : 'a vector} =
    let
      val r = #ring fctx
      fun findPiv i =
        if i < 0 then E.raiseError (E.Domain, "AlgSurface.resolveSing", "zero projective point")
        else if not (#isZero r (Vector.sub (pt, i))) then i
        else findPiv (i - 1)
      val piv = findPiv 3
      val invPiv = #inv fctx (Vector.sub (pt, piv))
      val others = List.filter (fn i => i <> piv) [0, 1, 2, 3]
      val i0 = List.nth (others, 0)
      val i1 = List.nth (others, 1)
      val i2 = List.nth (others, 2)
      val a0 = #mul r (Vector.sub (pt, i0), invPiv)
      val a1 = #mul r (Vector.sub (pt, i1), invPiv)
      val a2 = #mul r (Vector.sub (pt, i2), invPiv)
      val locSp : MP.ring_spec = {vars = Vector.fromList ["_u", "_v", "_w"]}
      val dehom =
        MP.fromTerms r (locSp,
          List.map (fn (co, m) =>
            (co, Vector.fromList [Vector.sub (m, i0), Vector.sub (m, i1), Vector.sub (m, i2)]))
            (MP.toTerms f))
      val uP = MP.var r (locSp, 0)
      val vP = MP.var r (locSp, 1)
      val wP = MP.var r (locSp, 2)
      val g = MP.substVec r (dehom, Vector.fromList [0, 1, 2],
        Vector.fromList [MP.add r (uP, MP.const r (locSp, a0)),
                         MP.add r (vP, MP.const r (locSp, a1)),
                         MP.add r (wP, MP.const r (locSp, a2))])
    in
      {localSp = locSp, localPoly = g, piv = piv, otherIdxs = others,
       ptAff = Vector.fromList [a0, a1, a2]}
    end

  (* Symmetric 3x3 matrix of a ternary quadratic form Q(u, v, w) (doubled: 2*Q(v) = v^T M v) *)
  fun ternaryQuadMatrix (fctx : 'a RC.field_ctx, q : 'a MP.mpoly) : 'a MC.mat =
    let
      val r = #ring fctx
      val two = #fromInt r twoI
      val arr = Array.tabulate (3, fn _ => Array.array (3, #zero r))
      fun addAt (i, j, c) =
        let val row = Array.sub (arr, i) in
          Array.update (row, j, #add r (Array.sub (row, j), c))
        end
      val () =
        List.app (fn (co, m) =>
          let
            val e0 = Vector.sub (m, 0)
            val e1 = Vector.sub (m, 1)
            val e2 = Vector.sub (m, 2)
          in
            case (e0, e1, e2) of
              (2, 0, 0) => addAt (0, 0, #mul r (two, co))
            | (0, 2, 0) => addAt (1, 1, #mul r (two, co))
            | (0, 0, 2) => addAt (2, 2, #mul r (two, co))
            | (1, 1, 0) => (addAt (0, 1, co); addAt (1, 0, co))
            | (1, 0, 1) => (addAt (0, 2, co); addAt (2, 0, co))
            | (0, 1, 1) => (addAt (1, 2, co); addAt (2, 1, co))
            | _ => ()
          end) (MP.toTerms q)
    in
      Vector.tabulate (3, fn i => Array.vector (Array.sub (arr, i)))
    end

  (* Classify an isolated singularity of a hypersurface g(u, v, w) = 0 at (0, 0, 0)
     into ADE Du Val type or NonSimple, along with canonical discrepancy a(E). *)
  fun classifyIsolatedSurfaceSing (fctx : 'a RC.field_ctx, g : 'a MP.mpoly)
        : {isSimple : bool, adeType : string, discrepancy : int, mult : int} =
    let
      val r = #ring fctx
      val m = lowestTotalDegree g
    in
      if m <= 1 then {isSimple = true, adeType = "Smooth", discrepancy = 1, mult = m}
      else if m >= 3 then
        (* Multiplicity >= 3 on a surface hypersurface is NEVER a rational double point *)
        {isSimple = false, adeType = "Mult" ^ Int.toString m, discrepancy = 2 - m, mult = m}
      else
        (* m = 2: analyze tangent cone quadric rank *)
        let
          val q2 = homogeneousPart (r, g, 2)
          val mQ = ternaryQuadMatrix (fctx, q2)
          val rk = MC.rank fctx mQ
        in
          if rk = 3 then
            {isSimple = true, adeType = "A1", discrepancy = 0, mult = 2}
          else if rk = 2 then
            (* Corank 1 double point: A_k for some k >= 2 (find k by inspecting jet along kernel line) *)
            let
              val ker = MC.ker fctx mQ
              val vDir = Vector.sub (ker, 0)
              val locSp = MP.spec g
              val tP = MP.var r (locSp, 0)
              val lineSub = Vector.tabulate (3, fn i => MP.scale r (Vector.sub (vDir, i), tP))
              val restr = evalPolyAtMPolys (r, locSp, g, lineSub)
              val ordLine = lowestTotalDegree restr
              val kIdx = if ordLine >= 3 then ordLine - 1 else 2
            in
              {isSimple = true, adeType = "A" ^ Int.toString kIdx, discrepancy = 0, mult = 2}
            end
          else if rk = 1 then
            (* Corank 2 double plane L^2 + g_3 + ... = 0: inspect cubic on plane L = 0 *)
            let
              val ker = MC.ker fctx mQ
              (* ker has 2 basis vectors spanning the double plane L = 0 *)
              val v1 = Vector.sub (ker, 0)
              val v2 = Vector.sub (ker, 1)
              val locSp = MP.spec g
              val uP = MP.var r (locSp, 0)
              val vP = MP.var r (locSp, 1)
              val planeSub =
                Vector.tabulate (3, fn i =>
                  MP.add r (MP.scale r (Vector.sub (v1, i), uP),
                            MP.scale r (Vector.sub (v2, i), vP)))
              val restr = evalPolyAtMPolys (r, locSp, g, planeSub)
              val minR = lowestTotalDegree restr
            in
              if minR = 3 then
                let
                  val cub = homogeneousPart (r, restr, 3)
                  (* Binary cubic a*u^3 + b*u^2*v + c*u*v^2 + d*v^3 *)
                  val (a, b, c, d) =
                    List.foldl (fn ((co, mo), (aa, bb, cc, dd)) =>
                      case (Vector.sub (mo, 0), Vector.sub (mo, 1)) of
                        (3, 0) => (#add r (aa, co), bb, cc, dd)
                      | (2, 1) => (aa, #add r (bb, co), cc, dd)
                      | (1, 2) => (aa, bb, #add r (cc, co), dd)
                      | (0, 3) => (aa, bb, cc, #add r (dd, co))
                      | _ => (aa, bb, cc, dd)) (#zero r, #zero r, #zero r, #zero r) (MP.toTerms cub)
                  val disc3 =
                    let
                      val t1 = #mul r (#mul r (b, b), #mul r (c, c))
                      val t2 = #mul r (#fromInt r (IntInf.fromInt 4), #mul r (a, #mul r (c, #mul r (c, c))))
                      val t3 = #mul r (#fromInt r (IntInf.fromInt 4), #mul r (#mul r (b, #mul r (b, b)), d))
                      val t4 = #mul r (#fromInt r (IntInf.fromInt 27), #mul r (#mul r (a, a), #mul r (d, d)))
                      val t5 = #mul r (#fromInt r (IntInf.fromInt 18), #mul r (#mul r (a, b), #mul r (c, d)))
                    in
                      #add r (#sub r (#sub r (#sub r (t1, t2), t3), t4), t5)
                    end
                  (* Test if binary cubic is a cube (all 2nd order Hessian coefficients vanish):
                     b^2 - 3ac = 0, bc - 9ad = 0, c^2 - 3bd = 0 *)
                  val h1 = #sub r (#mul r (b, b), #mul r (#fromInt r (IntInf.fromInt 3), #mul r (a, c)))
                  val h2 = #sub r (#mul r (b, c), #mul r (#fromInt r (IntInf.fromInt 9), #mul r (a, d)))
                  val h3 = #sub r (#mul r (c, c), #mul r (#fromInt r (IntInf.fromInt 3), #mul r (b, d)))
                in
                  if not (#isZero r disc3) then
                    {isSimple = true, adeType = "D4", discrepancy = 0, mult = 2}
                  else if not (#isZero r h1 andalso #isZero r h2 andalso #isZero r h3) then
                    {isSimple = true, adeType = "D5", discrepancy = 0, mult = 2}
                  else
                    (* Triple root of cubic (alpha*u + beta*v)^3: find the root line direction (beta, -alpha) *)
                    let
                      val (dirU, dirV) =
                        if not (#isZero r a) then
                          (* (u + (b/(3a))*v)^3 => root direction (-b/(3a), 1) *)
                          let
                            val threeA = #mul r (#fromInt r (IntInf.fromInt 3), a)
                          in
                            if #isZero r threeA then (#zero r, #one r)
                            else (#neg r (#divF fctx (b, threeA)), #one r)
                          end
                        else (#one r, #zero r)
                      val g4 = homogeneousPart (r, restr, 4)
                      val g5 = homogeneousPart (r, restr, 5)
                      val dirPt = Vector.fromList [dirU, dirV, #zero r]
                      val g4AtDir = if MP.isZero g4 then #zero r else MP.eval r (g4, dirPt)
                      val g5AtDir = if MP.isZero g5 then #zero r else MP.eval r (g5, dirPt)
                    in
                      if not (#isZero r g4AtDir) then
                        {isSimple = true, adeType = "E6", discrepancy = 0, mult = 2}
                      else if not (MP.isZero g4) then
                        (* Check if g4 vanishes to order 1 (E7) vs >= 2 along root line *)
                        let
                          val dg4u = MP.eval r (MP.deriv r (g4, 0), dirPt)
                          val dg4v = MP.eval r (MP.deriv r (g4, 1), dirPt)
                        in
                          if not (#isZero r dg4u) orelse not (#isZero r dg4v) then
                            {isSimple = true, adeType = "E7", discrepancy = 0, mult = 2}
                          else if not (#isZero r g5AtDir) then
                            {isSimple = true, adeType = "E8", discrepancy = 0, mult = 2}
                          else
                            {isSimple = false, adeType = "NonSimple", discrepancy = ~1, mult = 2}
                        end
                      else if not (#isZero r g5AtDir) then
                        {isSimple = true, adeType = "E8", discrepancy = 0, mult = 2}
                      else
                        {isSimple = false, adeType = "NonSimple", discrepancy = ~1, mult = 2}
                    end
                end
              else
                (* minR >= 4: e.g. z^2 + f_4(x, y) is an elliptic singularity (NOT ADE!) *)
                {isSimple = false, adeType = "NonSimple", discrepancy = ~1, mult = 2}
            end
          else
            {isSimple = false, adeType = "NonSimple", discrepancy = ~1, mult = 2}
        end
    end

  (* Build formal power-series chart parametrization (Beck-Schicho) around a singular point
     on a surface hypersurface F = 0 in P^3 *)
  fun buildFormalSeriesAtPoint
        (fctx : 'a RC.field_ctx, f : 'a MP.mpoly, pt : 'a vector, prec : int)
        : 'a PS.ser vector =
    let
      val r = #ring fctx
      val {localPoly = g, piv, otherIdxs, ptAff, ...} = localizeHypersurfaceP3At (fctx, f, pt)
      val m = Int.max (2, lowestTotalDegree g)
      val pSerLen = Int.max (4, Int.min (prec, 16))
      (* Chart blowup: u = t, v = t * c1, w = t * c2 (choose generic slope direction (1, c1, c2)
         where tangent cone vanishes if possible, else formal curve expansion along exceptional divisor) *)
      val oneSer = PS.fromPoly r (Vector.fromList [#one r], pSerLen)
      val tSer = PS.fromPoly r (Vector.fromList [#zero r, #one r], pSerLen)
      (* Pick direction (1, v0, w0) on the tangent cone g_m(1, v, w) = 0 when a rational direction exists *)
      val gm = homogeneousPart (r, g, m)
      val z0 = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      val dirCands = [
        (o1, z0, z0), (z0, o1, z0), (z0, z0, o1),
        (o1, o1, z0), (o1, m1, z0), (o1, z0, o1), (z0, o1, o1), (o1, o1, o1)
      ]
      val (d0, d1, d2) =
        case List.find (fn (a, b, c) => #isZero r (MP.eval r (gm, Vector.fromList [a, b, c]))) dirCands of
          SOME d => d
        | NONE => (o1, z0, z0)
      val affSers = Vector.fromList [
        PS.add r (PS.fromPoly r (Vector.fromList [Vector.sub (ptAff, 0)], pSerLen),
                  PS.mul r (PS.fromPoly r (Vector.fromList [d0], pSerLen), tSer)),
        PS.add r (PS.fromPoly r (Vector.fromList [Vector.sub (ptAff, 1)], pSerLen),
                  PS.mul r (PS.fromPoly r (Vector.fromList [d1], pSerLen), tSer)),
        PS.add r (PS.fromPoly r (Vector.fromList [Vector.sub (ptAff, 2)], pSerLen),
                  PS.mul r (PS.fromPoly r (Vector.fromList [d2], pSerLen), tSer))
      ]
      val o0 = List.nth (otherIdxs, 0)
      val o1Idx = List.nth (otherIdxs, 1)
      val o2Idx = List.nth (otherIdxs, 2)
    in
      Vector.tabulate (4, fn k =>
        if k = piv then oneSer
        else if k = o0 then Vector.sub (affSers, 0)
        else if k = o1Idx then Vector.sub (affSers, 1)
        else Vector.sub (affSers, 2))
    end

  fun resolveSing (bdg : budget) (s : 'a surface)
        : ('a formal_desing, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.resolveSing")
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val sp = SC.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
    in
      case SC.singularSubscheme bdg (#scheme s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided singSch =>
          if SC.isEmpty bdg singSch then
            E.Decided {surface = s, components = [], isOnlySimpleSing = true}
          else
            case SC.dimension bdg singSch of
              E.Undetermined u => E.Undetermined u
            | E.Decided dimSing =>
                if dimSing = 0 then
                  let
                    val facUni = defaultFactorUni (fctx, sampleCoeffsOfScheme (#scheme s))
                    val defPolys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
                  in
                    case SC.rationalPointsZeroDim bdg facUni singSch of
                      E.Undetermined u => E.Undetermined u
                    | E.Decided ratPts =>
                        let
                          val isHypP3 = (nv = 4 andalso List.length defPolys = 1
                                         andalso (case SC.ambientKind amb of SC.Projective 3 => true | _ => false))
                          val compsAndFlags =
                            List.map (fn pt =>
                              let
                                (* Center ideal of the point in ambient space *)
                                val ptIdeal = SC.definingPolys (SC.cluster (amb, [pt]))
                                val (simple, disc, serVec) =
                                  if isHypP3 then
                                    let
                                      val f = List.hd defPolys
                                      val {localPoly = g, ...} = localizeHypersurfaceP3At (fctx, f, pt)
                                      val cls = classifyIsolatedSurfaceSing (fctx, g)
                                      val sers = buildFormalSeriesAtPoint (fctx, f, pt, 8)
                                    in
                                      (#isSimple cls, #discrepancy cls, sers)
                                    end
                                  else
                                    let
                                      val sers = Vector.tabulate (nv, fn i =>
                                        PS.fromPoly r (Vector.fromList [Vector.sub (pt, i), #one r], 6))
                                    in
                                      (true, 0, sers)
                                    end
                              in
                                ({centerIdeal = ptIdeal, paramSeries = serVec, canonicalOrder = disc}, simple)
                              end) ratPts
                          val comps = List.map #1 compsAndFlags
                          val allSimple =
                            if List.null comps then
                              (* Singular points exist over Kbar (non-rational): analyze over AlgClosure *)
                              let
                                val ac0 = AC.init (#math bdg, fctx)
                              in
                                case SC.pointsOverAlgebraicClosure bdg (ac0, singSch) of
                                  E.Decided (_, algPts) => not (List.null algPts)
                                | E.Undetermined _ => false
                              end
                            else List.all #2 compsAndFlags
                        in
                          E.Decided {
                            surface = s,
                            components = comps,
                            isOnlySimpleSing = allSimple
                          }
                        end
                  end
                else
                  (* 1-dimensional singular curve Z on surface: NOT simple (discrepancy <= -1)! *)
                  let
                    val singGens = SC.definingPolys singSch
                    val serVec = Vector.tabulate (nv, fn i =>
                      PS.fromPoly r (Vector.fromList [#fromInt r (IntInf.fromInt (i + 1)), #one r], 6))
                    val comp : 'a formal_component = {
                      centerIdeal = singGens,
                      paramSeries = serVec,
                      canonicalOrder = ~1
                    }
                  in
                    E.Decided {
                      surface = s,
                      components = [comp],
                      isOnlySimpleSing = false
                    }
                  end
    end

  fun isOnlySimpleSingularities (bdg : budget) (s : 'a surface)
        : (bool * string list, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.isOnlySimpleSingularities")
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val nv = Vector.length (#vars (SC.ambientRingSpec amb))
    in
      case SC.singularSubscheme bdg (#scheme s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided singSch =>
          if SC.isEmpty bdg singSch then E.Decided (true, [])
          else
            case SC.dimension bdg singSch of
              E.Undetermined u => E.Undetermined u
            | E.Decided dimSing =>
                if dimSing > 0 then E.Decided (false, [])
                else
                  let
                    val facUni = defaultFactorUni (fctx, sampleCoeffsOfScheme (#scheme s))
                    val defPolys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
                    val isHypP3 = (nv = 4 andalso List.length defPolys = 1
                                   andalso (case SC.ambientKind amb of SC.Projective 3 => true | _ => false))
                  in
                    case SC.rationalPointsZeroDim bdg facUni singSch of
                      E.Undetermined u => E.Undetermined u
                    | E.Decided ratPts =>
                        if isHypP3 andalso not (List.null ratPts) then
                          let
                            val f = List.hd defPolys
                            val results =
                              List.map (fn pt =>
                                let val {localPoly = g, ...} = localizeHypersurfaceP3At (fctx, f, pt) in
                                  classifyIsolatedSurfaceSing (fctx, g)
                                end) ratPts
                            val allS = List.all #isSimple results
                            val types = List.map #adeType results
                          in
                            E.Decided (allS, if allS then types else [])
                          end
                        else
                          case resolveSing bdg s of
                            E.Undetermined u => E.Undetermined u
                          | E.Decided des =>
                              if #isOnlySimpleSing des then
                                E.Decided (true, List.map (fn _ => "A1") (#components des))
                              else E.Decided (false, [])
                  end
    end

  (* ---- Core surface invariant engine (Sheaf cohomology + complete intersections + weighted/product) ---- *)

  datatype 'a canonical_model =
      CanonTwist of int                        (* omega_S ~= O_S(a) on ordinary P^N *)
    | CanonGeneral of 'a SH.sheaf              (* general canonical sheaf on ordinary P^N *)
    | CanonWeightedHyp of {ws : int vector, deg : int, aTwist : int, f : 'a MP.mpoly}
    | CanonP1xP1

  (* Detect if ordinary projective surface S in P^N is a complete intersection of degrees (d_1..d_c) *)
  fun detectCompleteIntersection (bdg : budget, s : 'a surface) : int list option =
    let
      val amb = ambientOf s
    in
      case SC.ambientKind amb of
        SC.Projective nProj =>
          let
            val codim = nProj - 2
            val ps = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
          in
            if codim = 0 andalso List.null ps then SOME []
            else if List.length ps = codim then
              let
                val degs = List.map MP.totalDegree ps
                val prodD = List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) oneI degs
              in
                if List.all (fn d => d >= 1) degs then
                  case SC.degree bdg (#scheme s) of
                    E.Decided dS => if dS = prodD then SOME degs else NONE
                  | E.Undetermined _ => NONE
                else NONE
              end
            else NONE
          end
      | _ => NONE
    end

  fun analyzeCanonicalModel (bdg : budget, s : 'a surface)
        : ('a canonical_model, 'a GC.poly list) E.decision =
    let
      val amb = ambientOf s
    in
      case SC.ambientKind amb of
        SC.ProductProjective dims =>
          if Vector.length dims = 2 andalso Vector.sub (dims, 0) = 1 andalso Vector.sub (dims, 1) = 1
             andalso List.all MP.isZero (SC.definingPolys (#scheme s))
          then E.Decided CanonP1xP1
          else
            E.raiseError (E.Unsupported, "AlgSurface.invariants",
              "general product-projective subscheme invariants not supported")
      | SC.WeightedProjective ws =>
          let
            val ps = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
          in
            case ps of
              [f] =>
                (case weightedDegreeOfPoly (ws, f) of
                   SOME d =>
                     let val sumW = Vector.foldl (op +) 0 ws in
                       E.Decided (CanonWeightedHyp {ws = ws, deg = d, aTwist = d - sumW, f = f})
                     end
                 | NONE => E.raiseError (E.Domain, "AlgSurface.invariants", "non-weighted-homogeneous equation"))
            | _ =>
                E.raiseError (E.Unsupported, "AlgSurface.invariants",
                  "weighted projective surfaces must be weighted hypersurfaces")
          end
      | SC.Projective nProj =>
          (case detectCompleteIntersection (bdg, s) of
             SOME degs =>
               let val sumD = List.foldl (op +) 0 degs in
                 E.Decided (CanonTwist (sumD - (nProj + 1)))
               end
           | NONE =>
               (case SH.canonicalSheaf bdg (#scheme s) of
                  E.Undetermined u => E.Undetermined (liftSheafUndet u)
                | E.Decided omega =>
                    let val ox = SH.structureSheaf (#scheme s) in
                      case SH.hilbertPolynomial bdg ox of
                        E.Undetermined u => E.Undetermined (liftSheafUndet u)
                      | E.Decided hp =>
                          (* P_O(t) = (d/2)*t^2 - (K.H/2)*t + chi *)
                          let
                            val c2 = RatPoly.coeff (hp, 2)
                            val c1 = RatPoly.coeff (hp, 1)
                            val dQ = R.* (R.fromInt 2, c2)
                            val khQ = R.* (R.fromInt ~2, c1)
                            val ratio = if R.isZero dQ then R.zero else R./ (khQ, dQ)
                          in
                            if R.den ratio = oneI then
                              let
                                val aCand = IntInf.toInt (R.num ratio)
                                val twistSh = SH.twistingSheaf (#scheme s, aCand)
                              in
                                case SH.isIsomorphic bdg (omega, twistSh) of
                                  E.Decided true => E.Decided (CanonTwist aCand)
                                | _ => E.Decided (CanonGeneral omega)
                              end
                            else E.Decided (CanonGeneral omega)
                          end
                    end))
      | SC.Affine _ =>
          E.raiseError (E.Domain, "AlgSurface.invariants", "surface must be projective")
    end

  fun reflexivePowerOfSheaf (bdg : budget, sh : 'a SH.sheaf, m : int)
        : ('a SH.sheaf, 'a MP.mpoly vector list) E.decision =
    let
      val sch = SH.schemeOf sh
      fun doubleDual x =
        case SH.dual bdg x of
          E.Undetermined u => E.Undetermined u
        | E.Decided d1 => SH.dual bdg d1
      fun powPos (base, k, acc) =
        if k <= 0 then E.Decided acc
        else
          case SH.tensorProduct bdg (acc, base) of
            E.Undetermined u => E.Undetermined u
          | E.Decided prod =>
              (case doubleDual prod of
                 E.Undetermined u => E.Undetermined u
               | E.Decided refl => powPos (base, k - 1, refl))
    in
      if m = 0 then E.Decided (SH.structureSheaf sch)
      else if m = 1 then E.Decided sh
      else if m > 1 then powPos (sh, m - 1, sh)
      else
        case SH.dual bdg sh of
          E.Undetermined u => E.Undetermined u
        | E.Decided invSh =>
            if m = ~1 then E.Decided invSh
            else powPos (invSh, (~m) - 1, invSh)
    end

  (* Impose non-simple formal desingularization adjunction vanishing conditions onto a linear system *)
  fun imposeFormalAdjoints
        (bdg : budget, amb : 'a ambient, ls0 : 'a linear_system,
         des : 'a formal_desing, m : int)
        : ('a linear_system, 'a GC.poly list) E.decision =
    if m <= 0 orelse #isOnlySimpleSing des then E.Decided ls0
    else
      let
        val negComps = List.filter (fn c => #canonicalOrder c < 0) (#components des)
        fun applyComp ([], curLs) = E.Decided curLs
          | applyComp ((comp : 'a formal_component) :: rest, curLs) =
              let
                val reqMult = m * (~(#canonicalOrder comp))
                val centerSch = SC.fromPolys (amb, #centerIdeal comp)
              in
                case SC.dimension bdg centerSch of
                  E.Undetermined u => E.Undetermined u
                | E.Decided 0 =>
                    let
                      val fctx = SC.ambientField amb
                      val facUni = defaultFactorUni (fctx, sampleCoeffsOfScheme centerSch)
                    in
                      case SC.rationalPointsZeroDim bdg facUni centerSch of
                        E.Undetermined u => E.Undetermined u
                      | E.Decided pts =>
                          let
                            val ptMults = List.map (fn p => (p, reqMult)) pts
                            val nextLs =
                              if List.null ptMults then curLs
                              else LS.throughPointsWithMult (curLs, ptMults)
                          in
                            applyComp (rest, nextLs)
                          end
                    end
                | E.Decided _ =>
                    (* 1-dim singular curve: impose vanishing on center (and higher powers if reqMult > 1) *)
                    let
                      val fctx = SC.ambientField amb
                      val cId = SC.definingIdeal centerSch
                      val powId = PI.pow fctx (cId, reqMult)
                      val thickCenter = SC.fromIdeal (amb, powId)
                    in
                      case LS.containingScheme bdg (curLs, thickCenter) of
                        E.Undetermined u => E.Undetermined u
                      | E.Decided nextLs => applyComp (rest, nextLs)
                    end
              end
      in
        applyComp (negComps, ls0)
      end

  fun adjointLinearSystem (bdg : budget) (s : 'a surface, m : int, n : int)
        : ('a linear_system, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.adjointLinearSystem")
      val amb = ambientOf s
      val emptyLs = LS.fromSections (amb, [])
    in
      case analyzeCanonicalModel (bdg, s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (CanonTwist a) =>
          let val degTotal = m * a + n in
            if degTotal < 0 then E.Decided emptyLs
            else
              let
                val () = SB.checkDegree (bdg, "AlgSurface.adjointLinearSystem", degTotal)
                val ls0 = LS.completeWithBudget bdg (amb, degTotal)
              in
                case resolveSing bdg s of
                  E.Undetermined u => E.Undetermined u
                | E.Decided des =>
                    (case imposeFormalAdjoints (bdg, amb, ls0, des, m) of
                       E.Undetermined u => E.Undetermined u
                     | E.Decided lsAdj =>
                         LS.traceOnScheme bdg (lsAdj, #scheme s))
              end
          end
      | E.Decided (CanonWeightedHyp {aTwist, ...}) =>
          let val degTotal = m * aTwist + n in
            if degTotal < 0 then E.Decided emptyLs
            else
              let
                val () = SB.checkDegree (bdg, "AlgSurface.adjointLinearSystem", degTotal)
                val ls0 = LS.completeWithBudget bdg (amb, degTotal)
              in
                LS.traceOnScheme bdg (ls0, #scheme s)
              end
          end
      | E.Decided CanonP1xP1 =>
          let
            val d0 = ~2 * m + n
          in
            if d0 < 0 then E.Decided emptyLs
            else E.Decided (LS.completeMultiDegree (amb, Vector.fromList [d0, d0]))
          end
      | E.Decided (CanonGeneral omega) =>
          (case reflexivePowerOfSheaf (bdg, omega, m) of
             E.Undetermined u => E.Undetermined (liftSheafUndet u)
           | E.Decided omegaM =>
               let val twisted = SH.serreTwist (omegaM, n) in
                 case SH.globalSections bdg (twisted, 0) of
                   E.Undetermined u => E.Undetermined (liftSheafUndet u)
                 | E.Decided secs =>
                     let
                       val forms =
                         List.mapPartial (fn v =>
                           if Vector.length v = 0 then NONE
                           else
                             let val p = Vector.sub (v, 0) in
                               if MP.isZero p then NONE else SOME p
                             end) secs
                     in
                       if List.null forms then E.Decided emptyLs
                       else E.Decided (LS.fromSections (amb, forms))
                     end
               end)
    end

  fun plurigenus (bdg : budget) (s : 'a surface, m : int)
        : (int, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.plurigenus")
      val () =
        if m < 1 then
          E.raiseError (E.Domain, "AlgSurface.plurigenus", "plurigenus index m must be >= 1")
        else ()
    in
      case analyzeCanonicalModel (bdg, s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (CanonWeightedHyp {ws, deg, aTwist, ...}) =>
          let val target = m * aTwist in
            if target < 0 then E.Decided 0
            else
              let
                val hAmb = countWeightedMonos (ws, target)
                val hMult = countWeightedMonos (ws, target - deg)
              in
                E.Decided (Int.max (0, hAmb - hMult))
              end
          end
      | E.Decided CanonP1xP1 => E.Decided 0
      | E.Decided (CanonTwist a) =>
          (case resolveSing bdg s of
             E.Undetermined u => E.Undetermined u
           | E.Decided des =>
               if #isOnlySimpleSing des then
                 let val ox = SH.structureSheaf (#scheme s) in
                   case SH.cohomologyDim bdg (ox, 0, m * a) of
                     E.Undetermined u => E.Undetermined (liftSheafUndet u)
                   | E.Decided h0 => E.Decided h0
                 end
               else
                 (* Non-simple singularity: count sections of desingularized |m*K| *)
                 case adjointLinearSystem bdg (s, m, 0) of
                   E.Undetermined u => E.Undetermined u
                 | E.Decided ls => E.Decided (LS.vectorSpaceDim ls))
      | E.Decided (CanonGeneral omega) =>
          (case reflexivePowerOfSheaf (bdg, omega, m) of
             E.Undetermined u => E.Undetermined (liftSheafUndet u)
           | E.Decided omegaM =>
               (case SH.cohomologyDim bdg (omegaM, 0, 0) of
                  E.Undetermined u => E.Undetermined (liftSheafUndet u)
                | E.Decided h0 => E.Decided h0))
    end

  fun geometricGenus (bdg : budget) (s : 'a surface) : (int, 'a GC.poly list) E.decision =
    (validateBudget (bdg, "AlgSurface.geometricGenus"); plurigenus bdg (s, 1))

  fun irregularity (bdg : budget) (s : 'a surface) : (int, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.irregularity") in
      case analyzeCanonicalModel (bdg, s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided CanonP1xP1 => E.Decided 0
      | E.Decided (CanonWeightedHyp _) => E.Decided 0
      | E.Decided _ =>
          let val ox = SH.structureSheaf (#scheme s) in
            case SH.cohomologyDim bdg (ox, 1, 0) of
              E.Undetermined u => E.Undetermined (liftSheafUndet u)
            | E.Decided q0 =>
                (* Check if cone over smooth curve of genus g > 0 in P^3 *)
                (case resolveSing bdg s of
                   E.Undetermined u => E.Undetermined u
                 | E.Decided des =>
                     if #isOnlySimpleSing des then E.Decided q0
                     else
                       let
                         val ps = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
                       in
                         case (SC.ambientKind (ambientOf s), ps) of
                           (SC.Projective 3, [f]) =>
                             (* Cone over plane curve of degree d: lacks one variable -> ruled over curve of genus (d-1)(d-2)/2 *)
                             let
                               val d = MP.totalDegree f
                               val unusedVar =
                                 List.exists (fn v => MP.degreeIn (f, v) <= 0) [0, 1, 2, 3]
                             in
                               if unusedVar andalso d >= 3 then
                                 E.Decided (((d - 1) * (d - 2)) div 2)
                               else E.Decided q0
                             end
                         | _ => E.Decided q0
                       end)
          end
    end

  fun holomorphicEulerChar (bdg : budget) (s : 'a surface) : (int, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.holomorphicEulerChar") in
      case geometricGenus bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided pg =>
          (case irregularity bdg s of
             E.Undetermined u => E.Undetermined u
           | E.Decided q => E.Decided (1 - q + pg))
    end

  fun canonicalSelfIntersection (bdg : budget) (s : 'a surface) : (int, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.canonicalSelfIntersection") in
      case analyzeCanonicalModel (bdg, s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided CanonP1xP1 => E.Decided 8
      | E.Decided (CanonWeightedHyp {ws, deg, aTwist, ...}) =>
          let
            val prodW = Vector.foldl (op *) 1 ws
            val num = aTwist * aTwist * deg
          in
            E.Decided (num div prodW)
          end
      | E.Decided (CanonTwist a) =>
          (case degree bdg s of
             E.Undetermined u => E.Undetermined u
           | E.Decided dInf =>
               let val d = IntInf.toInt dInf in
                 E.Decided (a * a * d)
               end)
      | E.Decided (CanonGeneral omega) =>
          (* Universal Hirzebruch-Riemann-Roch formula: K_S^2 = chi(omega_S^{\otimes 2}) - chi(O_S) *)
          let val ox = SH.structureSheaf (#scheme s) in
            case SH.eulerCharacteristic bdg (ox, 0) of
              E.Undetermined u => E.Undetermined (liftSheafUndet u)
            | E.Decided chiO =>
                (case reflexivePowerOfSheaf (bdg, omega, 2) of
                   E.Undetermined u => E.Undetermined (liftSheafUndet u)
                 | E.Decided omega2 =>
                     (case SH.eulerCharacteristic bdg (omega2, 0) of
                        E.Undetermined u => E.Undetermined (liftSheafUndet u)
                      | E.Decided chi2K => E.Decided (chi2K - chiO)))
          end
    end

  fun invariants (bdg : budget) (s : 'a surface)
        : (surface_invariants, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.invariants") in
      case geometricGenus bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided pg =>
          (case irregularity bdg s of
             E.Undetermined u => E.Undetermined u
           | E.Decided q =>
               (case canonicalSelfIntersection bdg s of
                  E.Undetermined u => E.Undetermined u
                | E.Decided k2 =>
                    (case plurigenus bdg (s, 2) of
                       E.Undetermined u => E.Undetermined u
                     | E.Decided p2 =>
                         let
                           val chi = 1 - q + pg
                           val classifyDec =
                             if q = 0 andalso p2 = 0 then
                               E.Decided (Rational, ~1, k2 >= 8)
                             else if pg = 0 andalso p2 = 0 then
                               (* Distinguish Ruled (P_3 = P_4 = P_6 = 0) from Bielliptic (P_m = 1 for some m in {3,4,6}) *)
                               (case (plurigenus bdg (s, 3), plurigenus bdg (s, 4), plurigenus bdg (s, 6)) of
                                  (E.Decided p3, E.Decided p4, E.Decided p6) =>
                                    if p3 = 0 andalso p4 = 0 andalso p6 = 0 then
                                      E.Decided (Ruled {baseGenus = q}, ~1, k2 >= 8 * (1 - q))
                                    else if p3 <= 1 andalso p4 <= 1 andalso p6 <= 1 then
                                      E.Decided (Bielliptic, 0, k2 = 0)
                                    else
                                      E.Decided (ProperlyElliptic, 1, k2 >= 0)
                                | (E.Undetermined u, _, _) => E.Undetermined u
                                | (_, E.Undetermined u, _) => E.Undetermined u
                                | (_, _, E.Undetermined u) => E.Undetermined u)
                             else if pg = 1 andalso q = 0 andalso p2 = 1 then
                               E.Decided (K3, 0, k2 = 0)
                             else if pg = 0 andalso q = 0 andalso p2 = 1 then
                               (case plurigenus bdg (s, 4) of
                                  E.Undetermined u => E.Undetermined u
                                | E.Decided p4 =>
                                    if p4 <= 1 then E.Decided (Enriques, 0, k2 = 0)
                                    else E.Decided (ProperlyElliptic, 1, k2 >= 0))
                             else if pg = 1 andalso q = 2 andalso p2 = 1 then
                               E.Decided (Abelian, 0, k2 = 0)
                             else if pg = 0 andalso q = 1 andalso p2 = 1 then
                               (case plurigenus bdg (s, 4) of
                                  E.Undetermined u => E.Undetermined u
                                | E.Decided p4 =>
                                    if p4 <= 1 then E.Decided (Bielliptic, 0, k2 = 0)
                                    else E.Decided (ProperlyElliptic, 1, k2 >= 0))
                             else
                               (* P_2 >= 2 (or p_g >= 2): distinguish kappa = 1 vs kappa = 2 *)
                               (case (plurigenus bdg (s, 3), plurigenus bdg (s, 4)) of
                                  (E.Decided p3, E.Decided p4) =>
                                    let
                                      (* Quadratic growth vs linear growth: for kappa = 2, second difference
                                         P_4 - 2*P_3 + P_2 > 0 or K^2 > 0 *)
                                      val secondDiff = p4 - 2 * p3 + p2
                                      val isGenType = (k2 > 0) orelse (secondDiff > 0)
                                    in
                                      if isGenType then E.Decided (GeneralType, 2, k2 > 0)
                                      else E.Decided (ProperlyElliptic, 1, k2 = 0)
                                    end
                                | (E.Undetermined u, _) => E.Undetermined u
                                | (_, E.Undetermined u) => E.Undetermined u)
                         in
                           case classifyDec of
                             E.Undetermined u => E.Undetermined u
                           | E.Decided (cls, kappa, minimal) =>
                               E.Decided {
                                 geometricGenus = pg,
                                 irregularity = q,
                                 eulerChar = chi,
                                 canonicalSelfInt = k2,
                                 kodairaDimension = kappa,
                                 isMinimal = minimal,
                                 classification = cls
                               }
                         end)))
    end

  fun kodairaEnriquesType (bdg : budget) (s : 'a surface)
        : (kodaira_class * int, 'a GC.poly list) E.decision =
    case invariants bdg s of
      E.Undetermined u => E.Undetermined u
    | E.Decided inv => E.Decided (#classification inv, #kodairaDimension inv)

  fun isRational (bdg : budget) (s : 'a surface) : (bool, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.isRational") in
      case irregularity bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided q =>
          if q <> 0 then E.Decided false
          else
            case plurigenus bdg (s, 2) of
              E.Undetermined u => E.Undetermined u
            | E.Decided p2 => E.Decided (p2 = 0)
    end

  (* ---- Canonical and pluricanonical maps ---- *)

  fun pluricanonicalMap (bdg : budget) (s : 'a surface, m : int)
        : ('a scheme_map, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.pluricanonicalMap")
      val () =
        if m < 1 then
          E.raiseError (E.Domain, "AlgSurface.pluricanonicalMap", "m must be >= 1")
        else ()
    in
      case adjointLinearSystem bdg (s, m, 0) of
        E.Undetermined u => E.Undetermined u
      | E.Decided ls =>
          if LS.isEmpty ls then
            E.raiseError (E.Domain, "AlgSurface.pluricanonicalMap",
              "plurigenus P_" ^ Int.toString m ^ "(S) = 0; map is undefined")
          else
            E.Decided (LS.definingMap (ls, #scheme s))
    end

  fun canonicalMap (bdg : budget) (s : 'a surface)
        : ('a scheme_map, 'a GC.poly list) E.decision =
    (validateBudget (bdg, "AlgSurface.canonicalMap"); pluricanonicalMap bdg (s, 1))

  (* ---- Exact Linear Algebra over AlgClosure (immutable state-threading) ---- *)

  fun acInv (ac : 'a AC.closure, x : 'a AC.elt) : 'a AC.closure * 'a AC.elt =
    case AC.inv (ac, x) of
      AC.Resolved res => res
    | AC.Split ((ac1, inv1) :: _) => (ac1, inv1)
    | AC.Split [] => E.raiseError (E.DivByZero, "AlgSurface.acInv", "empty split in AlgClosure.inv")

  fun acDiv (ac : 'a AC.closure, a : 'a AC.elt, b : 'a AC.elt) : 'a AC.closure * 'a AC.elt =
    let val (ac1, invB) = acInv (ac, b) in (ac1, AC.mul (ac1, a, invB)) end

  (* Right-kernel basis {v : M * v = 0} of an m x n matrix over AlgClosure *)
  fun acRightKer (ac0 : 'a AC.closure, mat : 'a AC.elt vector vector)
        : 'a AC.closure * 'a AC.elt vector list =
    let
      val m = Vector.length mat
      val n = if m = 0 then 0 else Vector.length (Vector.sub (mat, 0))
    in
      if n = 0 then (ac0, [])
      else
        let
          val a = Array.tabulate (m, fn i => Array.tabulate (n, fn j => Vector.sub (Vector.sub (mat, i), j)))
          val pivCols = Array.array (m, ~1)
          fun elim (ac, row, col) =
            if row >= m orelse col >= n then (ac, row)
            else
              let
                fun findPiv (curAc, r) =
                  if r >= m then (curAc, NONE)
                  else
                    let val (ac1, z) = AC.isZero (curAc, Array.sub (Array.sub (a, r), col)) in
                      if z then findPiv (ac1, r + 1) else (ac1, SOME r)
                    end
                val (ac1, pivOpt) = findPiv (ac, row)
              in
                case pivOpt of
                  NONE => elim (ac1, row, col + 1)
                | SOME pRow =>
                    let
                      val () =
                        if pRow <> row then
                          let val tmp = Array.sub (a, row) in
                            Array.update (a, row, Array.sub (a, pRow));
                            Array.update (a, pRow, tmp)
                          end
                        else ()
                      val rArr = Array.sub (a, row)
                      val (ac2, invP) = acInv (ac1, Array.sub (rArr, col))
                      fun scaleRow j =
                        if j >= n then ()
                        else (Array.update (rArr, j, AC.mul (ac2, invP, Array.sub (rArr, j))); scaleRow (j + 1))
                      val () = scaleRow col
                      val () = Array.update (pivCols, row, col)
                      fun elimOther (curAc, r2) =
                        if r2 >= m then curAc
                        else if r2 = row then elimOther (curAc, r2 + 1)
                        else
                          let
                            val oArr = Array.sub (a, r2)
                            val f = Array.sub (oArr, col)
                            val (ac3, z) = AC.isZero (curAc, f)
                          in
                            if z then elimOther (ac3, r2 + 1)
                            else
                              let
                                fun subCols j =
                                  if j >= n then ()
                                  else
                                    (Array.update (oArr, j,
                                       AC.sub (ac3, Array.sub (oArr, j), AC.mul (ac3, f, Array.sub (rArr, j))));
                                     subCols (j + 1))
                              in
                                subCols col;
                                elimOther (ac3, r2 + 1)
                              end
                          end
                      val ac3 = elimOther (ac2, 0)
                    in
                      elim (ac3, row + 1, col + 1)
                    end
              end
          val (acEnd, rk) = elim (ac0, 0, 0)
          val isPiv = Array.array (n, ~1)
          fun markPiv r =
            if r >= rk then ()
            else (Array.update (isPiv, Array.sub (pivCols, r), r); markPiv (r + 1))
          val () = markPiv 0
          val freeCols = List.filter (fn c => Array.sub (isPiv, c) < 0) (List.tabulate (n, fn c => c))
          val basis =
            List.map (fn fc =>
              Vector.tabulate (n, fn c =>
                if c = fc then AC.one acEnd
                else
                  let val pr = Array.sub (isPiv, c) in
                    if pr < 0 then AC.zero acEnd
                    else AC.neg (acEnd, Array.sub (Array.sub (a, pr), fc))
                  end)) freeCols
        in
          (acEnd, basis)
        end
    end

  (* RREF of a 2 x n matrix over AlgClosure to canonicalize a line in P^{n-1} *)
  fun acRref2 (ac0 : 'a AC.closure, v0 : 'a AC.elt vector, v1 : 'a AC.elt vector)
        : 'a AC.closure * (int * int * 'a AC.elt vector * 'a AC.elt vector) option =
    let
      val n = Vector.length v0
      val a0 = Array.tabulate (n, fn j => Vector.sub (v0, j))
      val a1 = Array.tabulate (n, fn j => Vector.sub (v1, j))
      fun findFirstNz (ac, arr, start) =
        if start >= n then (ac, NONE)
        else
          let val (ac1, z) = AC.isZero (ac, Array.sub (arr, start)) in
            if z then findFirstNz (ac1, arr, start + 1) else (ac1, SOME start)
          end
      val (ac1, p0Opt) = findFirstNz (ac0, a0, 0)
      val (ac2, p1Opt) = findFirstNz (ac1, a1, 0)
    in
      case (p0Opt, p1Opt) of
        (NONE, _) => (ac2, NONE)
      | (_, NONE) => (ac2, NONE)
      | (SOME i0, SOME i1) =>
          let
            val (r0, r1, pA) = if i0 <= i1 then (a0, a1, i0) else (a1, a0, i1)
            val (ac3, invA) = acInv (ac2, Array.sub (r0, pA))
            fun scaleArr (ac, arr, s, j) =
              if j >= n then ()
              else (Array.update (arr, j, AC.mul (ac, s, Array.sub (arr, j))); scaleArr (ac, arr, s, j + 1))
            val () = scaleArr (ac3, r0, invA, pA)
            val f1 = Array.sub (r1, pA)
            val (ac4, f1z) = AC.isZero (ac3, f1)
            val () =
              if f1z then ()
              else
                let
                  fun subJ j =
                    if j >= n then ()
                    else (Array.update (r1, j, AC.sub (ac4, Array.sub (r1, j), AC.mul (ac4, f1, Array.sub (r0, j))));
                          subJ (j + 1))
                in
                  subJ pA
                end
            val (ac5, pBOpt) = findFirstNz (ac4, r1, pA + 1)
          in
            case pBOpt of
              NONE => (ac5, NONE)
            | SOME pB =>
                let
                  val (ac6, invB) = acInv (ac5, Array.sub (r1, pB))
                  val () = scaleArr (ac6, r1, invB, pB)
                  val f0 = Array.sub (r0, pB)
                  val (ac7, f0z) = AC.isZero (ac6, f0)
                  val () =
                    if f0z then ()
                    else
                      let
                        fun subJ j =
                          if j >= n then ()
                          else (Array.update (r0, j, AC.sub (ac7, Array.sub (r0, j), AC.mul (ac7, f0, Array.sub (r1, j))));
                                subJ (j + 1))
                      in
                        subJ pB
                      end
                in
                  (ac7, SOME (pA, pB, Array.vector r0, Array.vector r1))
                end
          end
    end

  fun acLineEqual (ac0 : 'a AC.closure,
                   l1 : int * int * 'a AC.elt vector * 'a AC.elt vector,
                   l2 : int * int * 'a AC.elt vector * 'a AC.elt vector) : 'a AC.closure * bool =
    let
      val (i1, j1, a1, b1) = l1
      val (i2, j2, a2, b2) = l2
    in
      if i1 <> i2 orelse j1 <> j2 then (ac0, false)
      else
        let
          val n = Vector.length a1
          fun chkVec (ac, u, v, k) =
            if k >= n then (ac, true)
            else
              let val (ac1, eq) = AC.equal (ac, Vector.sub (u, k), Vector.sub (v, k)) in
                if eq then chkVec (ac1, u, v, k + 1) else (ac1, false)
              end
          val (ac1, ok1) = chkVec (ac0, a1, a2, 0)
        in
          if ok1 then chkVec (ac1, b1, b2, 0) else (ac1, false)
        end
    end

  (* Convert canonical RREF line (i, j, row0, row1) in P^{n-1} to its (n-2) linear forms over AlgClosure *)
  fun acLineToLinearPolys
        (ac : 'a AC.closure, sp : MP.ring_spec,
         (i, j, row0, row1) : int * int * 'a AC.elt vector * 'a AC.elt vector)
        : 'a AC.elt MP.mpoly list =
    let
      val n = Vector.length (#vars sp)
      val zeroA = AC.zero ac
      val oneA = AC.one ac
      (* Build a lightweight ring_ctx over current ac snapshot for MPoly.fromTerms *)
      val acRing : 'a AC.elt RC.ring_ctx = {
        name = "AlgClosure",
        isCommutative = true,
        characteristic = #characteristic (#ring (AC.baseField ac)),
        zero = zeroA,
        one = oneA,
        isZero = fn x => #2 (AC.isZero (ac, x)),
        equal = fn (a, b) => #2 (AC.equal (ac, a, b)),
        compare = fn (a, b) => String.compare (AC.toString (ac, a), AC.toString (ac, b)),
        toString = fn x => AC.toString (ac, x),
        add = fn (a, b) => AC.add (ac, a, b),
        sub = fn (a, b) => AC.sub (ac, a, b),
        neg = fn a => AC.neg (ac, a),
        mul = fn (a, b) => AC.mul (ac, a, b),
        fromInt = fn k => AC.fromBase (ac, #fromInt (#ring (AC.baseField ac)) k),
        invOpt = fn _ => NONE
      }
      fun unitMono k = Vector.tabulate (n, fn idx => if idx = k then 1 else 0)
      fun formFor k =
        let
          val tK = (oneA, unitMono k)
          val tI = (AC.neg (ac, Vector.sub (row0, k)), unitMono i)
          val tJ = (AC.neg (ac, Vector.sub (row1, k)), unitMono j)
        in
          MP.fromTerms acRing (sp, [tK, tI, tJ])
        end
    in
      List.mapPartial (fn k => if k = i orelse k = j then NONE else SOME (formFor k))
        (List.tabulate (n, fn k => k))
    end

  (* ---- Del Pezzo Line-Finding Engines ---- *)

  (* Canonical RREF line over base field K: (i, j, row0, row1) *)
  type 'a k_line = int * int * 'a vector * 'a vector

  fun kRref2 (fctx : 'a RC.field_ctx, v0 : 'a vector, v1 : 'a vector) : 'a k_line option =
    let
      val r = #ring fctx
      val n = Vector.length v0
      val mat = Vector.fromList [v0, v1]
      val {echelon, pivots, rank, ...} = MC.echelonForm fctx mat
    in
      if rank <> 2 then NONE
      else SOME (Vector.sub (pivots, 0), Vector.sub (pivots, 1),
                 Vector.sub (echelon, 0), Vector.sub (echelon, 1))
    end

  fun kLineEqual (r : 'a RC.ring_ctx)
        ((i1, j1, a1, b1) : 'a k_line, (i2, j2, a2, b2) : 'a k_line) : bool =
    let
      val n = Vector.length a1
      fun eqV (u, v) =
        let fun go k = k >= n orelse (#equal r (Vector.sub (u, k), Vector.sub (v, k)) andalso go (k + 1)) in
          go 0
        end
    in
      i1 = i2 andalso j1 = j2 andalso eqV (a1, a2) andalso eqV (b1, b2)
    end

  fun dedupKLines (r : 'a RC.ring_ctx, lines : 'a k_line list) : 'a k_line list =
    List.foldl (fn (l, acc) =>
      if List.exists (fn l0 => kLineEqual r (l, l0)) acc then acc else l :: acc) [] lines

  fun kLineToScheme (amb : 'a ambient, (i, j, row0, row1) : 'a k_line) : 'a scheme =
    let
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val sp = SC.ambientRingSpec amb
      val n = Vector.length (#vars sp)
      fun unitMono k = Vector.tabulate (n, fn idx => if idx = k then 1 else 0)
      val forms =
        List.mapPartial (fn k =>
          if k = i orelse k = j then NONE
          else
            SOME (MP.fromTerms r (sp, [
              (#one r, unitMono k),
              (#neg r (Vector.sub (row0, k)), unitMono i),
              (#neg r (Vector.sub (row1, k)), unitMono j)
            ]))) (List.tabulate (n, fn k => k))
    in
      SC.fromPolys (amb, forms)
    end

  fun kLinesAreSkew (fctx : 'a RC.field_ctx, l1 : 'a k_line, l2 : 'a k_line) : bool =
    let
      val (_, _, a1, b1) = l1
      val (_, _, a2, b2) = l2
    in
      MC.rank fctx (Vector.fromList [a1, b1, a2, b2]) = 4
    end

  (* Check if line spanned by (row0, row1) lies on scheme defined by polys *)
  fun kLineLiesOn (fctx : 'a RC.field_ctx, polys : 'a MP.mpoly list, row0 : 'a vector, row1 : 'a vector) : bool =
    let
      val r = #ring fctx
      val stSp : MP.ring_spec = {vars = Vector.fromList ["_s", "_t"]}
      val sP = MP.var r (stSp, 0)
      val tP = MP.var r (stSp, 1)
      val nv = Vector.length row0
      val reps =
        Vector.tabulate (nv, fn k =>
          MP.add r (MP.scale r (Vector.sub (row0, k), sP),
                    MP.scale r (Vector.sub (row1, k), tP)))
    in
      List.all (fn f => MP.isZero (evalPolyAtMPolys (r, stSp, f, reps))) polys
    end

  (* Fast finite-field line finder in every RREF Schubert cell (i, j) of P^{nv-1}:
     separates A = row0 (lies on S cap {x_k = 0 : k < i or k = j}) and
     B = row1 (lies on S cap {x_k = 0 : k < j}), then tests all (A, B) pairs! *)
  fun findLinesFiniteField
        (bdg : budget, ffCtx : 'a RC.finite_field_ctx, amb : 'a ambient, polys : 'a MP.mpoly list)
        : 'a k_line list =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val sp = SC.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val z0 = #zero r
      val o1 = #one r
      val pairs =
        List.concat (List.tabulate (nv, fn i =>
          List.tabulate (nv - i - 1, fn dj => (i, i + 1 + dj))))
      fun solveCell (i : int, j : int) : 'a k_line list =
        let
          (* Points A with A[k] = 0 for k < i or k = j, A[i] = 1 *)
          val aFree = List.filter (fn k => k > i andalso k <> j) (List.tabulate (nv, fn k => k))
          val bFree = List.filter (fn k => k > j) (List.tabulate (nv, fn k => k))
          fun enumCurvePts (pivIdx : int, freeIdxs : int list) : 'a vector list =
            let
              val nf = List.length freeIdxs
            in
              if nf = 0 then
                let val pt = Vector.tabulate (nv, fn k => if k = pivIdx then o1 else z0) in
                  if List.all (fn f => #isZero r (MP.eval r (f, pt))) polys then [pt] else []
                end
              else
                let
                  val freeAmb = SC.affineSpace (fctx, Vector.tabulate (nf, fn k => "u" ^ Int.toString k))
                  val freeSp = SC.ambientRingSpec freeAmb
                  val freePos = Array.array (nv, ~1)
                  val _ = List.foldl (fn (k, idx) => (Array.update (freePos, k, idx); idx + 1)) 0 freeIdxs
                  val reps =
                    Vector.tabulate (nv, fn k =>
                      if k = pivIdx then MP.const r (freeSp, o1)
                      else
                        let val pos = Array.sub (freePos, k) in
                          if pos >= 0 then MP.var r (freeSp, pos) else MP.zero freeSp
                        end)
                  val eqs = List.map (fn f => evalPolyAtMPolys (r, freeSp, f, reps)) polys
                  val sch = SC.fromPolys (freeAmb, eqs)
                in
                  case SC.rationalPoints bdg ffCtx sch of
                    E.Decided pts =>
                      List.map (fn p =>
                        Vector.tabulate (nv, fn k =>
                          if k = pivIdx then o1
                          else
                            let val pos = Array.sub (freePos, k) in
                              if pos >= 0 then Vector.sub (p, pos) else z0
                            end)) pts
                  | E.Undetermined _ => []
                end
            end
          val ptsA = enumCurvePts (i, aFree)
          val ptsB = enumCurvePts (j, bFree)
        in
          List.concat (List.map (fn a =>
            List.mapPartial (fn b =>
              if kLineLiesOn (fctx, polys, a, b) then SOME (i, j, a, b) else NONE) ptsB) ptsA)
        end
    in
      dedupKLines (r, List.concat (List.map solveCell pairs))
    end

  (* Cayley-Salmon residual-conic pencil over base field K:
     given ONE K-rational line L on smooth cubic F = 0 in P^3, find all K-rational lines meeting L! *)
  fun cubicLinesMeetingLineK
        (fctx : 'a RC.field_ctx, facUni : 'a PC.poly -> 'a * ('a PC.poly * int) list,
         f : 'a MP.mpoly, (pI, pJ, row0, row1) : 'a k_line) : 'a k_line list =
    let
      val r = #ring fctx
      val nonPivs = List.filter (fn k => k <> pI andalso k <> pJ) [0, 1, 2, 3]
      val k0 = List.nth (nonPivs, 0)
      val k1 = List.nth (nonPivs, 1)
      (* Basis of P^3: e0 = row0, e1 = row1, e2 = stdBasis(k0), e3 = stdBasis(k1).
         A point on plane Pi_t (t finite) has coords (u, v, w, t*w) in this basis;
         on plane Pi_inf has coords (u, v, 0, w).
         Note: L is {w = 0}, so F(u*e0 + v*e1 + w*(e2 + t*e3)) / w is a ternary quadratic Q_t(u, v, w)! *)
      val e0 = row0
      val e1 = row1
      val z0 = #zero r
      val o1 = #one r
      val e2 = Vector.tabulate (4, fn idx => if idx = k0 then o1 else z0)
      val e3 = Vector.tabulate (4, fn idx => if idx = k1 then o1 else z0)
      val sp4 : MP.ring_spec = {vars = Vector.fromList ["_u", "_v", "_w", "_t"]}
      val uP = MP.var r (sp4, 0)
      val vP = MP.var r (sp4, 1)
      val wP = MP.var r (sp4, 2)
      val tP = MP.var r (sp4, 3)
      val wtP = MP.mul r (wP, tP)
      val reps =
        Vector.tabulate (4, fn idx =>
          MP.add r (MP.scale r (Vector.sub (e0, idx), uP),
            MP.add r (MP.scale r (Vector.sub (e1, idx), vP),
              MP.add r (MP.scale r (Vector.sub (e2, idx), wP),
                        MP.scale r (Vector.sub (e3, idx), wtP)))))
      val fSub = evalPolyAtMPolys (r, sp4, f, reps)
      (* Divide fSub by w (variable 2) to get Q(u, v, w; t) *)
      val qTerms =
        List.mapPartial (fn (co, m) =>
          let val ew = Vector.sub (m, 2) in
            if ew <= 0 then NONE
            else SOME (co, Vector.fromList [Vector.sub (m, 0), Vector.sub (m, 1), ew - 1, Vector.sub (m, 3)])
          end) (MP.toTerms fSub)
      val qPoly = MP.fromTerms r (sp4, qTerms)

      (* Extract symmetric 3x3 matrix M(t) over K[t] where 2*Q = [u,v,w] M(t) [u,v,w]^T *)
      val polyR = PC.polyRingCtx r
      val two = #fromInt r twoI
      val mArr = Array.tabulate (3, fn _ => Array.array (3, Vector.fromList [] : 'a PC.poly))
      fun addTermPoly (i, j, co, et) =
        let
          val rowA = Array.sub (mArr, i)
          val pTerm = Vector.tabulate (et + 1, fn k => if k = et then co else z0)
        in
          Array.update (rowA, j, PC.add r (Array.sub (rowA, j), pTerm))
        end
      val () =
        List.app (fn (co, m) =>
          let
            val eu = Vector.sub (m, 0)
            val ev = Vector.sub (m, 1)
            val ew = Vector.sub (m, 2)
            val et = Vector.sub (m, 3)
          in
            case (eu, ev, ew) of
              (2, 0, 0) => addTermPoly (0, 0, #mul r (two, co), et)
            | (0, 2, 0) => addTermPoly (1, 1, #mul r (two, co), et)
            | (0, 0, 2) => addTermPoly (2, 2, #mul r (two, co), et)
            | (1, 1, 0) => (addTermPoly (0, 1, co, et); addTermPoly (1, 0, co, et))
            | (1, 0, 1) => (addTermPoly (0, 2, co, et); addTermPoly (2, 0, co, et))
            | (0, 1, 1) => (addTermPoly (1, 2, co, et); addTermPoly (2, 1, co, et))
            | _ => ()
          end) (MP.toTerms qPoly)
      fun mEntry (i, j) = Array.sub (Array.sub (mArr, i), j)
      fun det3 () : 'a PC.poly =
        let
          val a00 = mEntry (0, 0) val a01 = mEntry (0, 1) val a02 = mEntry (0, 2)
          val a10 = mEntry (1, 0) val a11 = mEntry (1, 1) val a12 = mEntry (1, 2)
          val a20 = mEntry (2, 0) val a21 = mEntry (2, 1) val a22 = mEntry (2, 2)
          val t0 = PC.mul r (a00, PC.sub r (PC.mul r (a11, a22), PC.mul r (a12, a21)))
          val t1 = PC.mul r (a01, PC.sub r (PC.mul r (a10, a22), PC.mul r (a12, a20)))
          val t2 = PC.mul r (a02, PC.sub r (PC.mul r (a10, a21), PC.mul r (a11, a20)))
        in
          PC.normalize r (PC.add r (PC.sub r (t0, t1), t2))
        end
      val _ = polyR
      val discT = det3 ()

      (* Given a degenerate ternary quadratic Q(u, v, w) over K (in plane basis e0, e1, eW),
         factor Q into linear factors over K and lift each line to P^3 *)
      fun splitConicInPlane (q3 : 'a MP.mpoly, eW : 'a vector) : 'a k_line list =
        let
          val mQ = ternaryQuadMatrix (fctx, q3)
          val ker = MC.ker fctx mQ
        in
          if Vector.length ker = 0 then []
          else
            let
              (* Vertex P_sing = ker[0] in plane; pick two vectors qA, qB supplementing P_sing *)
              val pS = Vector.sub (ker, 0)
              val pivS =
                if not (#isZero r (Vector.sub (pS, 2))) then 2
                else if not (#isZero r (Vector.sub (pS, 1))) then 1
                else 0
              val remS = List.filter (fn idx => idx <> pivS) [0, 1, 2]
              val sA = List.nth (remS, 0)
              val sB = List.nth (remS, 1)
              val qA = Vector.tabulate (3, fn idx => if idx = sA then o1 else z0)
              val qB = Vector.tabulate (3, fn idx => if idx = sB then o1 else z0)
              (* Restrict Q to alpha*qA + beta*qB -> binary quadratic c2*alpha^2 + c1*alpha*beta + c0*beta^2 *)
              val q3Sp = MP.spec q3
              val c2 = MP.eval r (q3, qA)
              val c0 = MP.eval r (q3, qB)
              val qAB = Vector.tabulate (3, fn idx => #add r (Vector.sub (qA, idx), Vector.sub (qB, idx)))
              val c1 = #sub r (#sub r (MP.eval r (q3, qAB), c2), c0)
              (* Find roots [alpha : beta] over K of c2*alpha^2 + c1*alpha*beta + c0*beta^2 = 0 *)
              val dirPairs : ('a * 'a) list =
                if #isZero r c2 andalso #isZero r c1 andalso #isZero r c0 then []
                else if #isZero r c2 then
                  let val rInf = (o1, z0) in
                    if #isZero r c1 then [rInf]
                    else [rInf, (#neg r c0, c1)]
                  end
                else
                  let
                    val quadP = PC.normalize r (Vector.fromList [c0, c1, c2])
                    val (_, facs) = facUni quadP
                  in
                    List.mapPartial (fn (g, _) =>
                      if PC.degree g = 1 then
                        SOME (#neg r (#divF fctx (Vector.sub (g, 0), Vector.sub (g, 1))), o1)
                      else NONE) facs
                  end
              fun liftVec (u, v, w) : 'a vector =
                Vector.tabulate (4, fn idx =>
                  #add r (#mul r (u, Vector.sub (e0, idx)),
                    #add r (#mul r (v, Vector.sub (e1, idx)),
                            #mul r (w, Vector.sub (eW, idx)))))
              val pS4 = liftVec (Vector.sub (pS, 0), Vector.sub (pS, 1), Vector.sub (pS, 2))
              val _ = q3Sp
            in
              List.mapPartial (fn (al, be) =>
                let
                  val dir3 = Vector.tabulate (3, fn idx =>
                    #add r (#mul r (al, Vector.sub (qA, idx)), #mul r (be, Vector.sub (qB, idx))))
                  val dir4 = liftVec (Vector.sub (dir3, 0), Vector.sub (dir3, 1), Vector.sub (dir3, 2))
                in
                  case kRref2 (fctx, pS4, dir4) of
                    SOME ln =>
                      let val (_, _, aL, bL) = ln in
                        if kLineLiesOn (fctx, [f], aL, bL) then SOME ln else NONE
                      end
                  | NONE => NONE
                end) dirPairs
            end
        end

      val q3Sp : MP.ring_spec = {vars = Vector.fromList ["_u", "_v", "_w"]}
      (* Finite roots t0 in K of discT(t) = 0 *)
      val finRoots : 'a list =
        if PC.degree discT <= 0 then []
        else
          let val (_, facs) = facUni discT in
            List.mapPartial (fn (g, _) =>
              if PC.degree g = 1 then
                SOME (#neg r (#divF fctx (Vector.sub (g, 0), Vector.sub (g, 1))))
              else NONE) facs
          end
      val finLines =
        List.concat (List.map (fn t0 =>
          let
            val qAtT0 =
              MP.fromTerms r (q3Sp,
                List.map (fn (co, m) =>
                  let
                    val et = Vector.sub (m, 3)
                    val c' = #mul r (co, RC.pow r (t0, IntInf.fromInt et))
                  in
                    (c', Vector.fromList [Vector.sub (m, 0), Vector.sub (m, 1), Vector.sub (m, 2)])
                  end) (MP.toTerms qPoly))
            val eW = Vector.tabulate (4, fn idx =>
              #add r (Vector.sub (e2, idx), #mul r (t0, Vector.sub (e3, idx))))
          in
            splitConicInPlane (qAtT0, eW)
          end) finRoots)
      (* Also check t = infinity plane (eW = e3) *)
      val infLines =
        let
          val repsInf =
            Vector.tabulate (4, fn idx =>
              MP.add r (MP.scale r (Vector.sub (e0, idx), MP.var r (q3Sp, 0)),
                MP.add r (MP.scale r (Vector.sub (e1, idx), MP.var r (q3Sp, 1)),
                          MP.scale r (Vector.sub (e3, idx), MP.var r (q3Sp, 2)))))
          val fInf = evalPolyAtMPolys (r, q3Sp, f, repsInf)
          val qInf =
            MP.fromTerms r (q3Sp,
              List.mapPartial (fn (co, m) =>
                let val ew = Vector.sub (m, 2) in
                  if ew <= 0 then NONE
                  else SOME (co, Vector.fromList [Vector.sub (m, 0), Vector.sub (m, 1), ew - 1])
                end) (MP.toTerms fInf))
        in
          splitConicInPlane (qInf, e3)
        end
    in
      dedupKLines (r, finLines @ infLines)
    end

  (* General Schubert cell solver for K-rational lines on any surface S in P^n *)
  fun findLinesSchubertK
        (bdg : budget, fctx : 'a RC.field_ctx, facUni : 'a PC.poly -> 'a * ('a PC.poly * int) list,
         polys : 'a MP.mpoly list, nv : int, maxVars : int) : 'a k_line list =
    let
      val r = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val z0 = #zero r
      val o1 = #one r
      val pairs =
        List.concat (List.tabulate (nv, fn i =>
          List.tabulate (nv - i - 1, fn dj => (i, i + 1 + dj))))
      fun solveCell (i : int, j : int) : 'a k_line list =
        let
          val aIdxs = List.filter (fn k => k > i andalso k <> j) (List.tabulate (nv, fn k => k))
          val bIdxs = List.filter (fn k => k > j) (List.tabulate (nv, fn k => k))
          val nA = List.length aIdxs
          val nB = List.length bIdxs
          val nVars = nA + nB
        in
          if nVars > maxVars then []
          else if nVars = 0 then
            let
              val row0 = Vector.tabulate (nv, fn k => if k = i then o1 else z0)
              val row1 = Vector.tabulate (nv, fn k => if k = j then o1 else z0)
            in
              if kLineLiesOn (fctx, polys, row0, row1) then [(i, j, row0, row1)] else []
            end
          else
            let
              val cellVars =
                Vector.tabulate (nVars + 2, fn idx =>
                  if idx = 0 then "_s"
                  else if idx = 1 then "_t"
                  else "c" ^ Int.toString (idx - 2))
              val cellSp : MP.ring_spec = {vars = cellVars}
              val paramSp : MP.ring_spec = {vars = Vector.tabulate (nVars, fn idx => "c" ^ Int.toString idx)}
              val sP = MP.var r (cellSp, 0)
              val tP = MP.var r (cellSp, 1)
              val aPos = Array.array (nv, ~1)
              val bPos = Array.array (nv, ~1)
              val _ = List.foldl (fn (k, idx) => (Array.update (aPos, k, idx); idx + 1)) 0 aIdxs
              val _ = List.foldl (fn (k, idx) => (Array.update (bPos, k, nA + idx); idx + 1)) 0 bIdxs
              val reps =
                Vector.tabulate (nv, fn k =>
                  if k = i then sP
                  else if k = j then tP
                  else
                    let
                      val pa = Array.sub (aPos, k)
                      val pb = Array.sub (bPos, k)
                      val termA = if pa >= 0 then MP.mul r (MP.var r (cellSp, 2 + pa), sP) else MP.zero cellSp
                      val termB = if pb >= 0 then MP.mul r (MP.var r (cellSp, 2 + pb), tP) else MP.zero cellSp
                    in
                      MP.add r (termA, termB)
                    end)
              (* Collect all coefficients of s^p * t^q in f(reps) as equations in paramSp *)
              fun extractSTCoeffs (f : 'a MP.mpoly) : 'a MP.mpoly list =
                let
                  val subF = evalPolyAtMPolys (r, cellSp, f, reps)
                  val d = MP.totalDegree f
                  val buckets = Array.tabulate (d + 1, fn _ => [] : ('a * MP.mono) list)
                  val () =
                    List.app (fn (co, m) =>
                      let
                        val es = Vector.sub (m, 0)
                        val mParam = Vector.tabulate (nVars, fn idx => Vector.sub (m, idx + 2))
                      in
                        if es >= 0 andalso es <= d then
                          Array.update (buckets, es, (co, mParam) :: Array.sub (buckets, es))
                        else ()
                      end) (MP.toTerms subF)
                in
                  List.mapPartial (fn es =>
                    let val p = MP.fromTerms r (paramSp, Array.sub (buckets, es)) in
                      if MP.isZero p then NONE else SOME p
                    end) (List.tabulate (d + 1, fn es => es))
                end
              val eqs = List.concat (List.map extractSTCoeffs polys)
              val pRing : GC.ring = {spec = paramSp, order = GC.GrevLex}
              val idl = PI.fromGens fctx (pRing, eqs)
            in
              if not (PI.isZeroDimensional cBdg fctx idl) then []
              else
                case PI.variety cBdg fctx facUni idl of
                  E.Decided pts =>
                    List.mapPartial (fn pt =>
                      let
                        val row0 = Vector.tabulate (nv, fn k =>
                          if k = i then o1
                          else let val pa = Array.sub (aPos, k) in
                            if pa >= 0 then Vector.sub (pt, pa) else z0
                          end)
                        val row1 = Vector.tabulate (nv, fn k =>
                          if k = j then o1
                          else let val pb = Array.sub (bPos, k) in
                            if pb >= 0 then Vector.sub (pt, pb) else z0
                          end)
                      in
                        if kLineLiesOn (fctx, polys, row0, row1) then SOME (i, j, row0, row1) else NONE
                      end) pts
                | E.Undetermined _ => []
            end
        end
    in
      dedupKLines (r, List.concat (List.map solveCell pairs))
    end

  (* Find all K-rational lines on a smooth cubic surface in P^3 using finite-field solver OR
     Schubert seed + Cayley-Salmon BFS over residual-conic pencils! *)
  fun findRationalLinesOnSurface
        (bdg : budget, s : 'a surface, degDP : int) : 'a k_line list =
    let
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val nv = Vector.length (#vars (SC.ambientRingSpec amb))
      val polys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
    in
      if degDP >= 8 andalso nv <= 4 then []
      else
        case detectFiniteFieldCtx (fctx, sampleCoeffsOfScheme (#scheme s)) of
          SOME ffCtx =>
            if SC.isProjectiveAmbient amb andalso (case SC.ambientKind amb of SC.Projective _ => true | _ => false)
            then findLinesFiniteField (bdg, ffCtx, amb, polys)
            else []
        | NONE =>
            let
              val facUni = defaultFactorUni (fctx, sampleCoeffsOfScheme (#scheme s))
            in
              if degDP = 3 andalso nv = 4 andalso List.length polys = 1 then
                let
                  val f = List.hd polys
                  (* Seed from Schubert cells up to 3 variables *)
                  val seed0 = findLinesSchubertK (bdg, fctx, facUni, polys, 4, 3)
                  val seeds =
                    if not (List.null seed0) then seed0
                    else findLinesSchubertK (bdg, fctx, facUni, polys, 4, 4)
                  (* BFS closure via Cayley-Salmon residual-conic pencils *)
                  fun bfs ([], visited) = visited
                    | bfs (ln :: queue, visited) =
                        if List.length visited >= 27 then visited
                        else
                          let
                            val nbrs = cubicLinesMeetingLineK (fctx, facUni, f, ln)
                            val fresh =
                              List.filter (fn n => not (List.exists (fn v => kLineEqual r (n, v)) visited)) nbrs
                          in
                            bfs (queue @ fresh, visited @ fresh)
                          end
                in
                  bfs (seeds, seeds)
                end
              else if degDP >= 3 andalso degDP <= 7 andalso (case SC.ambientKind amb of SC.Projective _ => true | _ => false) then
                findLinesSchubertK (bdg, fctx, facUni, polys, nv, 4)
              else []
            end
    end

  (* ---- Geometric Del Pezzo Lines over AlgClosure (`delPezzoLines`) ---- *)

  (* Segre-Lagrange exact 16-lines algorithm for smooth degree-4 Del Pezzo V(Q1, Q2) in P^4 *)
  fun delPezzoDeg4LinesAC
        (ac0 : 'a AC.closure, fctx : 'a RC.field_ctx, sp : MP.ring_spec,
         q1 : 'a MP.mpoly, q2 : 'a MP.mpoly)
        : 'a AC.closure * 'a AC.elt MP.mpoly list list =
    let
      val r = #ring fctx
      val z0 = #zero r
      val o1 = #one r
      val two = #fromInt r twoI
      fun quadMat5 (q : 'a MP.mpoly) : 'a MC.mat =
        let
          val arr = Array.tabulate (5, fn _ => Array.array (5, z0))
          fun addAt (i, j, c) =
            let val row = Array.sub (arr, i) in
              Array.update (row, j, #add r (Array.sub (row, j), c))
            end
          val () =
            List.app (fn (co, m) =>
              let
                val nz = List.filter (fn i => Vector.sub (m, i) > 0) [0, 1, 2, 3, 4]
              in
                case nz of
                  [i] => addAt (i, i, #mul r (two, co))
                | [i, j] => (addAt (i, j, co); addAt (j, i, co))
                | _ => ()
              end) (MP.toTerms q)
        in
          Vector.tabulate (5, fn i => Array.vector (Array.sub (arr, i)))
        end
      val m1Raw = quadMat5 q1
      val m2Raw = quadMat5 q2
      (* Ensure first pencil generator M1' = M1 + c*M2 is invertible *)
      fun findNonSing cInt =
        if cInt > 10 then (m1Raw, m2Raw)
        else
          let
            val c = #fromInt r (IntInf.fromInt cInt)
            val cand = Vector.tabulate (5, fn i =>
              Vector.tabulate (5, fn j =>
                #add r (Vector.sub (Vector.sub (m1Raw, i), j),
                        #mul r (c, Vector.sub (Vector.sub (m2Raw, i), j)))))
          in
            if not (#isZero r (MC.det fctx cand)) then (cand, m2Raw)
            else findNonSing (cInt + 1)
          end
      val (m1, m2) = findNonSing 0
      val m1Inv = Option.valOf (MC.invOpt fctx m1)
      val mProd = MC.mul r (m1Inv, m2)
      (* Characteristic polynomial det(lambda*I - M1^-1 * M2) of degree 5 *)
      val charP = MC.charPoly fctx mProd
      val charPAC = Vector.map (fn c => AC.fromBase (ac0, c)) charP
      val (ac1, rootsList) = AC.roots (ac0, charPAC)
      val lambdas = Vector.fromList (List.map #1 rootsList)
    in
      if Vector.length lambdas <> 5 then (ac1, [])
      else
        let
          (* For each i = 0..4, find eigenvector v_i in ker(M2 - lambda_i * M1) *)
          fun liftMat (ac, mat) =
            Vector.map (Vector.map (fn c => AC.fromBase (ac, c))) mat
          fun buildEigs (ac, i, accV, accC) =
            if i >= 5 then (ac, Vector.fromList (List.rev accV), Vector.fromList (List.rev accC))
            else
              let
                val lam = Vector.sub (lambdas, i)
                val m1A = liftMat (ac, m1)
                val m2A = liftMat (ac, m2)
                val diffM =
                  Vector.tabulate (5, fn rI =>
                    Vector.tabulate (5, fn cJ =>
                      AC.sub (ac, Vector.sub (Vector.sub (m2A, rI), cJ),
                                  AC.mul (ac, lam, Vector.sub (Vector.sub (m1A, rI), cJ)))))
                val (ac', ker) = acRightKer (ac, diffM)
                val v = List.hd ker
                (* c_i = v^T * M1 * v *)
                val ci =
                  let
                    fun sumIJ (rI, acc) =
                      if rI >= 5 then acc
                      else
                        let
                          val vr = Vector.sub (v, rI)
                          fun inner (cJ, a2) =
                            if cJ >= 5 then a2
                            else
                              let val term = AC.mul (ac', AC.mul (ac', vr, Vector.sub (Vector.sub (m1A, rI), cJ)),
                                                     Vector.sub (v, cJ)) in
                                inner (cJ + 1, AC.add (ac', a2, term))
                              end
                        in
                          sumIJ (rI + 1, inner (0, acc))
                        end
                  in
                    sumIJ (0, AC.zero ac')
                  end
              in
                buildEigs (ac', i + 1, v :: accV, ci :: accC)
              end
          val (ac2, eigVecs, cVals) = buildEigs (ac1, 0, [], [])
          (* Compute w_i = prod_{j <> i} (lambda_i - lambda_j)^(-1) and r_i = sqrt(w_i / c_i) *)
          fun buildScales (ac, i, accR) =
            if i >= 5 then (ac, Vector.fromList (List.rev accR))
            else
              let
                val li = Vector.sub (lambdas, i)
                val den =
                  List.foldl (fn (j, acc) =>
                    if j = i then acc
                    else AC.mul (ac, acc, AC.sub (ac, li, Vector.sub (lambdas, j)))) (AC.one ac) [0, 1, 2, 3, 4]
                val (acA, ratio) = acDiv (ac, AC.one ac, AC.mul (ac, den, Vector.sub (cVals, i)))
                (* Adjoin sqrt(ratio) via roots of T^2 - ratio *)
                val (acB, sqRts) = AC.roots (acA, Vector.fromList [AC.neg (acA, ratio), AC.zero acA, AC.one acA])
                val ri = #1 (List.hd sqRts)
              in
                buildScales (acB, i + 1, ri :: accR)
              end
          val (ac3, rVals) = buildScales (ac2, 0, [])
          val ac4 = AC.simplify ac3
          (* Generate all 16 lines for sign choices (1, e1, e2, e3, e4) in {+1, -1}^4 *)
          val signBits = List.tabulate (16, fn mask =>
            Vector.tabulate (5, fn i =>
              if i = 0 then true
              else (Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt (i - 1))) = 0w0)))
          fun buildLine (ac, signs : bool vector) =
            let
              fun linComb (useLam : bool) : 'a AC.elt vector =
                Vector.tabulate (5, fn k =>
                  List.foldl (fn (i, acc) =>
                    let
                      val ri = Vector.sub (rVals, i)
                      val sc0 = if useLam then AC.mul (ac, ri, Vector.sub (lambdas, i)) else ri
                      val sc = if Vector.sub (signs, i) then sc0 else AC.neg (ac, sc0)
                      val term = AC.mul (ac, sc, Vector.sub (Vector.sub (eigVecs, i), k))
                    in
                      AC.add (ac, acc, term)
                    end) (AC.zero ac) [0, 1, 2, 3, 4])
              val aVec = linComb false
              val bVec = linComb true
              val (ac', rrefOpt) = acRref2 (ac, aVec, bVec)
            in
              case rrefOpt of
                SOME ln => (ac', SOME (acLineToLinearPolys (ac', sp, ln)))
              | NONE => (ac', NONE)
            end
          val (acFinal, linesRev) =
            List.foldl (fn (sg, (curAc, acc)) =>
              case buildLine (curAc, sg) of
                (ac', SOME ls) => (ac', ls :: acc)
              | (ac', NONE) => (ac', acc)) (ac4, []) signBits
        in
          (acFinal, List.rev linesRev)
        end
    end

  (* Cayley-Salmon residual-conic pencil over AlgClosure for smooth cubic surface F = 0 in P^3 *)
  fun cubicLinesMeetingLineAC
        (ac0 : 'a AC.closure, f : 'a MP.mpoly,
         (pI, pJ, row0, row1) : int * int * 'a AC.elt vector * 'a AC.elt vector)
        : 'a AC.closure * (int * int * 'a AC.elt vector * 'a AC.elt vector) list =
    let
      val nonPivs = List.filter (fn k => k <> pI andalso k <> pJ) [0, 1, 2, 3]
      val k0 = List.nth (nonPivs, 0)
      val k1 = List.nth (nonPivs, 1)
      val zA = AC.zero ac0
      val oA = AC.one ac0
      val e0 = row0
      val e1 = row1
      val e2 = Vector.tabulate (4, fn idx => if idx = k0 then oA else zA)
      val e3 = Vector.tabulate (4, fn idx => if idx = k1 then oA else zA)
      (* Represent Q(u, v, w; t) directly as 6 polynomials in t (degree <= 3):
         c_uu(t), c_uv(t), c_uw(t), c_vv(t), c_vw(t), c_ww(t) *)
      val fTerms = MP.toTerms f
      (* Evaluate each cubic monomial x_a * x_b * x_c on u*e0 + v*e1 + w*e2 + w*t*e3, dividing by w! *)
      (* 4-element tuple per coordinate k: (a_u, a_v, a_w0, a_w1) where x_k = a_u*u + a_v*v + (a_w0 + a_w1*t)*w *)
      (* Product of 3 linear forms: sum over all 4^3 = 64 choices where at least one choice is w0 or w1 *)
      val linVec =
        Vector.tabulate (4, fn k =>
          (Vector.sub (e0, k), Vector.sub (e1, k), Vector.sub (e2, k), Vector.sub (e3, k)))

      (* 6 symmetric entries: 0=uu, 1=uv, 2=uw, 3=vv, 4=vw, 5=ww, each as degree<=3 coeff array in t *)
      val qArr = Array.tabulate (6, fn _ => Array.array (4, zA))
      fun addQ (slot, degT, c) =
        let val row = Array.sub (qArr, slot) in
          Array.update (row, degT, AC.add (ac0, Array.sub (row, degT), c))
        end
      fun monomialVars (m : MP.mono) : int * int * int =
        let
          fun expand (k, acc) =
            if k >= 4 then acc
            else
              let
                val e = Vector.sub (m, k)
                fun rep (0, a) = a | rep (n, a) = rep (n - 1, k :: a)
              in
                expand (k + 1, rep (e, acc))
              end
          val vs = expand (0, [])
        in
          (List.nth (vs, 0), List.nth (vs, 1), List.nth (vs, 2))
        end
      fun getComp (k, c) =
        let val (au, av, aw0, aw1) = Vector.sub (linVec, k) in
          case c of 0 => au | 1 => av | 2 => aw0 | _ => aw1
        end
      val () =
        List.app (fn (coBase, m) =>
          let
            val co = AC.fromBase (ac0, coBase)
            val (va, vb, vc) = monomialVars m
            fun loopA a =
              if a >= 4 then ()
              else
                let val ca = AC.mul (ac0, co, getComp (va, a)) in
                  let
                    fun loopB b =
                      if b >= 4 then ()
                      else
                        let val cab = AC.mul (ac0, ca, getComp (vb, b)) in
                          let
                            fun loopC c =
                              if c >= 4 then ()
                              else
                                let
                                  val eu = (if a = 0 then 1 else 0) + (if b = 0 then 1 else 0) + (if c = 0 then 1 else 0)
                                  val ev = (if a = 1 then 1 else 0) + (if b = 1 then 1 else 0) + (if c = 1 then 1 else 0)
                                  val ew = (if a >= 2 then 1 else 0) + (if b >= 2 then 1 else 0) + (if c >= 2 then 1 else 0)
                                  val et = (if a = 3 then 1 else 0) + (if b = 3 then 1 else 0) + (if c = 3 then 1 else 0)
                                in
                                  if ew >= 1 then
                                    let
                                      val valC = AC.mul (ac0, cab, getComp (vc, c))
                                      val slot =
                                        case (eu, ev, ew - 1) of
                                          (2, 0, 0) => 0
                                        | (1, 1, 0) => 1
                                        | (1, 0, 1) => 2
                                        | (0, 2, 0) => 3
                                        | (0, 1, 1) => 4
                                        | _ => 5
                                    in
                                      addQ (slot, et, valC)
                                    end
                                  else ();
                                  loopC (c + 1)
                                end
                          in
                            loopC 0; loopB (b + 1)
                          end
                        end
                  in
                    loopB 0; loopA (a + 1)
                  end
                end
          in
            loopA 0
          end) fTerms

      (* Polynomial arithmetic over ac0 *)
      fun pAdd (a : 'a AC.elt vector, b : 'a AC.elt vector) : 'a AC.elt vector =
        let val n = Int.max (Vector.length a, Vector.length b) in
          Vector.tabulate (n, fn i =>
            AC.add (ac0, if i < Vector.length a then Vector.sub (a, i) else zA,
                         if i < Vector.length b then Vector.sub (b, i) else zA))
        end
      fun pSub (a, b) = pAdd (a, Vector.map (fn x => AC.neg (ac0, x)) b)
      fun pMul (a : 'a AC.elt vector, b : 'a AC.elt vector) : 'a AC.elt vector =
        let
          val na = Vector.length a
          val nb = Vector.length b
          val out = Array.array (Int.max (1, na + nb - 1), zA)
          fun oi i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun oj j =
                  if j >= nb then ()
                  else
                    (Array.update (out, i + j, AC.add (ac0, Array.sub (out, i + j), AC.mul (ac0, ai, Vector.sub (b, j))));
                     oj (j + 1))
              in
                oj 0; oi (i + 1)
              end
          val () = if na > 0 andalso nb > 0 then oi 0 else ()
        in
          Array.vector out
        end
      fun pScale (c, a) = Vector.map (fn x => AC.mul (ac0, c, x)) a
      val twoA = AC.add (ac0, oA, oA)
      val m00 = pScale (twoA, Array.vector (Array.sub (qArr, 0)))
      val m01 = Array.vector (Array.sub (qArr, 1))
      val m02 = Array.vector (Array.sub (qArr, 2))
      val m11 = pScale (twoA, Array.vector (Array.sub (qArr, 3)))
      val m12 = Array.vector (Array.sub (qArr, 4))
      val m22 = pScale (twoA, Array.vector (Array.sub (qArr, 5)))
      val detPoly =
        pAdd (pSub (pMul (m00, pSub (pMul (m11, m22), pMul (m12, m12))),
                    pMul (m01, pSub (pMul (m01, m22), pMul (m12, m02)))),
              pMul (m02, pSub (pMul (m01, m12), pMul (m11, m02))))
      fun trimAC (ac, v) =
        let
          fun findTop (curAc, i) =
            if i < 0 then (curAc, ~1)
            else
              let val (ac', z) = AC.isZero (curAc, Vector.sub (v, i)) in
                if z then findTop (ac', i - 1) else (ac', i)
              end
          val (ac', top) = findTop (ac, Vector.length v - 1)
        in
          if top < 0 then (ac', Vector.fromList [])
          else (ac', Vector.tabulate (top + 1, fn i => Vector.sub (v, i)))
        end
      val (ac1, detTrim) = trimAC (ac0, detPoly)
      val (ac2, tRoots) =
        if Vector.length detTrim <= 1 then (ac1, [])
        else AC.roots (ac1, detTrim)

      fun evalP (ac, p : 'a AC.elt vector, tVal : 'a AC.elt) : 'a AC.elt =
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else horner (i - 1, AC.add (ac, AC.mul (ac, acc, tVal), Vector.sub (p, i)))
        in
          horner (Vector.length p - 1, AC.zero ac)
        end

      fun splitConicAC (ac : 'a AC.closure,
                        (c00, c01, c02, c11, c12, c22) : 'a AC.elt * 'a AC.elt * 'a AC.elt * 'a AC.elt * 'a AC.elt * 'a AC.elt,
                        eW : 'a AC.elt vector)
            : 'a AC.closure * (int * int * 'a AC.elt vector * 'a AC.elt vector) list =
        let
          val twoCur = AC.add (ac, AC.one ac, AC.one ac)
          val mQ = Vector.fromList [
            Vector.fromList [AC.mul (ac, twoCur, c00), c01, c02],
            Vector.fromList [c01, AC.mul (ac, twoCur, c11), c12],
            Vector.fromList [c02, c12, AC.mul (ac, twoCur, c22)]
          ]
          val (acA, ker) = acRightKer (ac, mQ)
        in
          case ker of
            [] => (acA, [])
          | pS :: _ =>
              let
                fun findNz3 (curAc, idx) =
                  if idx < 0 then (curAc, 0)
                  else
                    let val (ac', z) = AC.isZero (curAc, Vector.sub (pS, idx)) in
                      if z then findNz3 (ac', idx - 1) else (ac', idx)
                    end
                val (acB, pivS) = findNz3 (acA, 2)
                val remS = List.filter (fn idx => idx <> pivS) [0, 1, 2]
                val sA = List.nth (remS, 0)
                val sB = List.nth (remS, 1)
                fun evalQ (u, v, w) =
                  AC.add (acB, AC.mul (acB, c00, AC.mul (acB, u, u)),
                    AC.add (acB, AC.mul (acB, c01, AC.mul (acB, u, v)),
                      AC.add (acB, AC.mul (acB, c02, AC.mul (acB, u, w)),
                        AC.add (acB, AC.mul (acB, c11, AC.mul (acB, v, v)),
                          AC.add (acB, AC.mul (acB, c12, AC.mul (acB, v, w)),
                                       AC.mul (acB, c22, AC.mul (acB, w, w)))))))
                fun unit3 k =
                  (if k = 0 then AC.one acB else AC.zero acB,
                   if k = 1 then AC.one acB else AC.zero acB,
                   if k = 2 then AC.one acB else AC.zero acB)
                val (ua, va, wa) = unit3 sA
                val (ub, vb, wb) = unit3 sB
                val qA = evalQ (ua, va, wa)
                val qB = evalQ (ub, vb, wb)
                val qAB = AC.sub (acB, AC.sub (acB, evalQ (AC.add (acB, ua, ub), AC.add (acB, va, vb), AC.add (acB, wa, wb)), qA), qB)
                val (acC, qAz) = AC.isZero (acB, qA)
                val (acD, qABz) = AC.isZero (acC, qAB)
                val (acE, dirPairs) =
                  if qAz then
                    if qABz then (acD, [(AC.one acD, AC.zero acD)])
                    else (acD, [(AC.one acD, AC.zero acD), (AC.neg (acD, qB), qAB)])
                  else
                    let
                      val (acR, rts) = AC.roots (acD, Vector.fromList [qB, qAB, qA])
                    in
                      (acR, List.map (fn (rt, _) => (rt, AC.one acR)) rts)
                    end
                fun lift3 (curAc, u, v, w) =
                  Vector.tabulate (4, fn idx =>
                    AC.add (curAc, AC.mul (curAc, u, Vector.sub (e0, idx)),
                      AC.add (curAc, AC.mul (curAc, v, Vector.sub (e1, idx)),
                                     AC.mul (curAc, w, Vector.sub (eW, idx)))))
                val pS4 = lift3 (acE, Vector.sub (pS, 0), Vector.sub (pS, 1), Vector.sub (pS, 2))
                fun buildAll (curAc, [], acc) = (curAc, List.rev acc)
                  | buildAll (curAc, (al, be) :: rs, acc) =
                      let
                        val uD = AC.add (curAc, AC.mul (curAc, al, ua), AC.mul (curAc, be, ub))
                        val vD = AC.add (curAc, AC.mul (curAc, al, va), AC.mul (curAc, be, vb))
                        val wD = AC.add (curAc, AC.mul (curAc, al, wa), AC.mul (curAc, be, wb))
                        val d4 = lift3 (curAc, uD, vD, wD)
                        val (ac', rOpt) = acRref2 (curAc, pS4, d4)
                      in
                        case rOpt of
                          SOME ln => buildAll (ac', rs, ln :: acc)
                        | NONE => buildAll (ac', rs, acc)
                      end
              in
                buildAll (acE, dirPairs, [])
              end
        end

      val q00P = Array.vector (Array.sub (qArr, 0))
      val q01P = Array.vector (Array.sub (qArr, 1))
      val q02P = Array.vector (Array.sub (qArr, 2))
      val q11P = Array.vector (Array.sub (qArr, 3))
      val q12P = Array.vector (Array.sub (qArr, 4))
      val q22P = Array.vector (Array.sub (qArr, 5))

      (* Split finite degenerate fibers *)
      val (ac3, finFound) =
        List.foldl (fn ((t0, _), (curAc, acc)) =>
          let
            val coeffs = (evalP (curAc, q00P, t0), evalP (curAc, q01P, t0), evalP (curAc, q02P, t0),
                          evalP (curAc, q11P, t0), evalP (curAc, q12P, t0), evalP (curAc, q22P, t0))
            val eW = Vector.tabulate (4, fn idx =>
              AC.add (curAc, Vector.sub (e2, idx), AC.mul (curAc, t0, Vector.sub (e3, idx))))
            val (ac', lns) = splitConicAC (curAc, coeffs, eW)
          in
            (ac', acc @ lns)
          end) (ac2, []) tRoots
      (* Check t = infinity fiber: leading coeffs (t^1 for uu/uv/vv, t^2 for uw/vw, t^3 for ww) *)
      val infCoeffs =
        (Vector.sub (q00P, 1), Vector.sub (q01P, 1), Vector.sub (q02P, 2),
         Vector.sub (q11P, 1), Vector.sub (q12P, 2), Vector.sub (q22P, 3))
      val (ac4, infFound) = splitConicAC (ac3, infCoeffs, e3)
    in
      (ac4, finFound @ infFound)
    end

  fun delPezzoLines (bdg : budget) (ac0 : 'a AC.closure, s : 'a surface)
        : ('a AC.closure * 'a AC.elt MP.mpoly list list, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.delPezzoLines")
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val sp = SC.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val polys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
    in
      case isDelPezzoInner (bdg, s) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (false, _) =>
          E.raiseError (E.Domain, "AlgSurface.delPezzoLines", "surface is not a Del Pezzo surface")
      | E.Decided (true, NONE) => E.Decided (ac0, [])
      | E.Decided (true, SOME degDP) =>
          if degDP >= 8 andalso nv <= 4 then E.Decided (ac0, [])
          else if degDP = 4 andalso nv = 5 andalso List.length polys = 2
                  andalso #characteristic (#ring fctx) <> twoI
          then
            let
              val (ac1, lines) = delPezzoDeg4LinesAC (ac0, fctx, sp, List.nth (polys, 0), List.nth (polys, 1))
            in
              E.Decided (ac1, lines)
            end
          else if degDP = 3 andalso nv = 4 andalso List.length polys = 1 then
            let
              val f = List.hd polys
              (* First collect any K-rational lines directly *)
              val ratLines = findRationalLinesOnSurface (bdg, s, 3)
              val seedAC0 =
                List.map (fn (i, j, a, b) =>
                  (i, j, Vector.map (fn c => AC.fromBase (ac0, c)) a,
                         Vector.map (fn c => AC.fromBase (ac0, c)) b)) ratLines
              (* If no K-rational line was found, find a geometric seed in Schubert cells via varietyAlgClosure *)
              val (ac1, seeds) =
                if not (List.null seedAC0) then (ac0, seedAC0)
                else
                  let
                    val r = #ring fctx
                    val cBdg = toCommAlgBudget bdg
                    val z0 = #zero r
                    val o1 = #one r
                    fun tryCells (curAc, []) = (curAc, [])
                      | tryCells (curAc, (i, j) :: rest) =
                          let
                            val aIdxs = List.filter (fn k => k > i andalso k <> j) [0, 1, 2, 3]
                            val bIdxs = List.filter (fn k => k > j) [0, 1, 2, 3]
                            val nA = List.length aIdxs
                            val nVars = nA + List.length bIdxs
                          in
                            if nVars = 0 then tryCells (curAc, rest)
                            else
                              let
                                val cellSp : MP.ring_spec = {
                                  vars = Vector.tabulate (nVars + 2, fn idx =>
                                    if idx = 0 then "_s" else if idx = 1 then "_t" else "c" ^ Int.toString (idx - 2))
                                }
                                val paramSp : MP.ring_spec = {vars = Vector.tabulate (nVars, fn idx => "c" ^ Int.toString idx)}
                                val sP = MP.var r (cellSp, 0)
                                val tP = MP.var r (cellSp, 1)
                                val aPos = Array.array (4, ~1)
                                val bPos = Array.array (4, ~1)
                                val _ = List.foldl (fn (k, idx) => (Array.update (aPos, k, idx); idx + 1)) 0 aIdxs
                                val _ = List.foldl (fn (k, idx) => (Array.update (bPos, k, nA + idx); idx + 1)) 0 bIdxs
                                val reps =
                                  Vector.tabulate (4, fn k =>
                                    if k = i then sP else if k = j then tP
                                    else
                                      let
                                        val pa = Array.sub (aPos, k)
                                        val pb = Array.sub (bPos, k)
                                      in
                                        MP.add r (if pa >= 0 then MP.mul r (MP.var r (cellSp, 2 + pa), sP) else MP.zero cellSp,
                                                  if pb >= 0 then MP.mul r (MP.var r (cellSp, 2 + pb), tP) else MP.zero cellSp)
                                      end)
                                val subF = evalPolyAtMPolys (r, cellSp, f, reps)
                                val buckets = Array.tabulate (4, fn _ => [] : ('a * MP.mono) list)
                                val () = List.app (fn (co, m) =>
                                  let val es = Vector.sub (m, 0) in
                                    if es >= 0 andalso es <= 3 then
                                      Array.update (buckets, es,
                                        (co, Vector.tabulate (nVars, fn idx => Vector.sub (m, idx + 2))) :: Array.sub (buckets, es))
                                    else ()
                                  end) (MP.toTerms subF)
                                val eqs = List.mapPartial (fn es =>
                                  let val p = MP.fromTerms r (paramSp, Array.sub (buckets, es)) in
                                    if MP.isZero p then NONE else SOME p
                                  end) [0, 1, 2, 3]
                                val idl = PI.fromGens fctx ({spec = paramSp, order = GC.GrevLex}, eqs)
                              in
                                case PI.varietyAlgClosure cBdg (curAc, idl) of
                                  E.Decided (ac', pt :: _) =>
                                    let
                                      val row0 = Vector.tabulate (4, fn k =>
                                        if k = i then AC.one ac'
                                        else let val pa = Array.sub (aPos, k) in
                                          if pa >= 0 then Vector.sub (pt, pa) else AC.zero ac'
                                        end)
                                      val row1 = Vector.tabulate (4, fn k =>
                                        if k = j then AC.one ac'
                                        else let val pb = Array.sub (bPos, k) in
                                          if pb >= 0 then Vector.sub (pt, pb) else AC.zero ac'
                                        end)
                                    in
                                      (ac', [(i, j, row0, row1)])
                                    end
                                | _ => tryCells (curAc, rest)
                              end
                          end
                  in
                    tryCells (ac0, [(1, 3), (1, 2), (0, 3), (0, 2), (0, 1)])
                  end
              (* Cayley-Salmon BFS over AlgClosure up to 27 lines *)
              fun memAC (ac, ln, []) = (ac, false)
                | memAC (ac, ln, x :: xs) =
                    let val (ac', eq) = acLineEqual (ac, ln, x) in
                      if eq then (ac', true) else memAC (ac', ln, xs)
                    end
              fun bfs (ac, [], visited) = (ac, visited)
                | bfs (ac, ln :: queue, visited) =
                    if List.length visited >= 27 then (ac, visited)
                    else
                      let
                        val (acA, nbrs) = cubicLinesMeetingLineAC (ac, f, ln)
                        val (acB, freshRev) =
                          List.foldl (fn (n, (cAc, fAcc)) =>
                            let val (cAc1, m1) = memAC (cAc, n, visited) in
                              if m1 then (cAc1, fAcc)
                              else
                                let val (cAc2, m2) = memAC (cAc1, n, fAcc) in
                                  if m2 then (cAc2, fAcc) else (cAc2, n :: fAcc)
                                end
                            end) (acA, []) nbrs
                        val fresh = List.rev freshRev
                      in
                        bfs (acB, queue @ fresh, visited @ fresh)
                      end
              val (acFinal0, allLines) = bfs (ac1, seeds, seeds)
              val acFinal = AC.simplify acFinal0
              val polyLists = List.map (fn ln => acLineToLinearPolys (acFinal, sp, ln)) allLines
            in
              E.Decided (acFinal, polyLists)
            end
          else
            let
              val ratLines = findRationalLinesOnSurface (bdg, s, degDP)
              val polyLists =
                List.map (fn (i, j, a, b) =>
                  acLineToLinearPolys (ac0, sp,
                    (i, j, Vector.map (fn c => AC.fromBase (ac0, c)) a,
                           Vector.map (fn c => AC.fromBase (ac0, c)) b))) ratLines
            in
              E.Decided (ac0, polyLists)
            end
    end

  and isDelPezzoInner (bdg : budget, s : 'a surface) : (bool * int option, 'a GC.poly list) E.decision =
    case isOnlySimpleSingularities bdg s of
      E.Undetermined u => E.Undetermined u
    | E.Decided (false, _) => E.Decided (false, NONE)
    | E.Decided (true, _) =>
        (case invariants bdg s of
           E.Undetermined u => E.Undetermined u
         | E.Decided inv =>
             if #classification inv <> Rational then E.Decided (false, NONE)
             else
               let val d = #canonicalSelfInt inv in
                 if d < 1 orelse d > 9 then E.Decided (false, NONE)
                 else
                   case analyzeCanonicalModel (bdg, s) of
                     E.Undetermined u => E.Undetermined u
                   | E.Decided (CanonTwist a) =>
                       (* -K_S = O_S(-a) is ample iff a < 0 *)
                       if a < 0 then E.Decided (true, SOME d) else E.Decided (false, NONE)
                   | E.Decided (CanonWeightedHyp {aTwist, ...}) =>
                       if aTwist < 0 then E.Decided (true, SOME d) else E.Decided (false, NONE)
                   | E.Decided CanonP1xP1 => E.Decided (true, SOME 8)
                   | E.Decided (CanonGeneral _) =>
                       (* Verify h^0(S, -K_S) = d + 1 via adjointLinearSystem (-1, 0) *)
                       (case adjointLinearSystem bdg (s, ~1, 0) of
                          E.Undetermined u => E.Undetermined u
                        | E.Decided ls =>
                            if LS.vectorSpaceDim ls = d + 1 then E.Decided (true, SOME d)
                            else E.Decided (false, NONE))
               end)

  fun isDelPezzo (bdg : budget) (s : 'a surface) : (bool * int option, 'a GC.poly list) E.decision =
    (validateBudget (bdg, "AlgSurface.isDelPezzo"); isDelPezzoInner (bdg, s))

  fun delPezzo (bdg : budget) (fctx : 'a RC.field_ctx, deg : int, eqs : 'a MP.mpoly list)
        : ('a surface, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.delPezzo")
      val () =
        if deg < 1 orelse deg > 9 then
          E.raiseError (E.Domain, "AlgSurface.delPezzo", "Del Pezzo degree must lie in 1..9")
        else ()
    in
      case eqs of
        [] =>
          if deg = 9 then
            let val p2 = SC.projectiveSpace (fctx, Vector.fromList ["x", "y", "z"]) in
              E.Decided {scheme = SC.ambientAsScheme p2}
            end
          else
            E.raiseError (E.Domain, "AlgSurface.delPezzo",
              "empty defining equations only valid for Del Pezzo degree 9 (P^2)")
      | f0 :: _ =>
          let
            val vars = #vars (MP.spec f0)
            val nv = Vector.length vars
            val amb =
              if deg = 1 andalso nv = 4 then
                SC.weightedProjectiveSpace (fctx, vars, Vector.fromList [1, 1, 2, 3])
              else if deg = 2 andalso nv = 4 then
                SC.weightedProjectiveSpace (fctx, vars, Vector.fromList [1, 1, 1, 2])
              else
                SC.projectiveSpace (fctx, vars)
            val sch = SC.fromPolys (amb, eqs)
          in
            case fromScheme bdg sch of
              E.Undetermined u => E.Undetermined u
            | E.Decided surf =>
                (case isDelPezzo bdg surf of
                   E.Undetermined u => E.Undetermined u
                 | E.Decided (true, SOME d) =>
                     if d = deg then E.Decided surf
                     else E.raiseError (E.Domain, "AlgSurface.delPezzo",
                            "surface is Del Pezzo of degree " ^ Int.toString d
                            ^ ", expected " ^ Int.toString deg)
                 | E.Decided _ =>
                     E.raiseError (E.Domain, "AlgSurface.delPezzo",
                       "equations do not define a Del Pezzo surface of degree " ^ Int.toString deg))
          end
    end

  fun delPezzoAnalysis (bdg : budget) (s : 'a surface)
        : ('a del_pezzo_info, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.delPezzoAnalysis") in
      case isDelPezzo bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided (false, _) =>
          E.raiseError (E.Domain, "AlgSurface.delPezzoAnalysis", "surface is not a Del Pezzo surface")
      | E.Decided (true, NONE) =>
          E.raiseError (E.Domain, "AlgSurface.delPezzoAnalysis", "surface is not a Del Pezzo surface")
      | E.Decided (true, SOME d) =>
          let
            val smooth = isNonsingular bdg s
            val amb = ambientOf s
            val kLines = findRationalLinesOnSurface (bdg, s, d)
            val lineSchemes = List.map (fn ln => kLineToScheme (amb, ln)) kLines
          in
            E.Decided {
              degree = d,
              anticanonicalModel = s,
              anticanonicalMap = SM.identity (#scheme s),
              lines = lineSchemes,
              isSmooth = smooth
            }
          end
    end

  (* ---- Rational Surface & Del Pezzo Parametrization ---- *)

  (* Find a K-rational point on a projective hypersurface F = 0 in P^3 *)
  fun findHypersurfaceP3Point (bdg : budget, fctx : 'a RC.field_ctx, f : 'a MP.mpoly) : 'a vector option =
    let
      val r = #ring fctx
      val z0 = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      val simple = [
        [o1, z0, z0, z0], [z0, o1, z0, z0], [z0, z0, o1, z0], [z0, z0, z0, o1],
        [o1, o1, z0, z0], [o1, m1, z0, z0], [o1, z0, o1, z0], [o1, z0, m1, z0],
        [o1, z0, z0, o1], [o1, z0, z0, m1], [z0, o1, o1, z0], [z0, o1, m1, z0],
        [z0, o1, z0, o1], [z0, o1, z0, m1], [z0, z0, o1, o1], [z0, z0, o1, m1],
        [o1, o1, o1, o1], [o1, m1, o1, m1], [o1, o1, m1, m1]
      ]
      fun trySimple [] = NONE
        | trySimple (xs :: rs) =
            let val v = Vector.fromList xs in
              if #isZero r (MP.eval r (f, v)) then SOME v else trySimple rs
            end
    in
      case trySimple simple of
        SOME pt => SOME pt
      | NONE =>
          if MP.totalDegree f = 2 andalso #characteristic r = zeroI then
            (* 4x4 symmetric integer matrix + Simon's QuadForm.solve over Q! *)
            let
              val twoQ = R.fromInt 2
              val arr = Array.tabulate (4, fn _ => Array.array (4, R.zero))
              fun addQ (i, j, q) =
                let val row = Array.sub (arr, i) in
                  Array.update (row, j, R.+ (Array.sub (row, j), q))
                end
              fun collect [] = true
                | collect ((co, m) :: rest) =
                    (case tryLiftRat fctx co of
                       NONE => false
                     | SOME q =>
                         let val nz = List.filter (fn i => Vector.sub (m, i) > 0) [0, 1, 2, 3] in
                           (case nz of
                              [i] => addQ (i, i, R.* (twoQ, q))
                            | [i, j] => (addQ (i, j, q); addQ (j, i, q))
                            | _ => ());
                           collect rest
                         end)
            in
              if collect (MP.toTerms f) then
                let
                  val allQ = List.concat (List.tabulate (4, fn i =>
                    List.tabulate (4, fn j => Array.sub (Array.sub (arr, i), j))))
                  val lcmD = List.foldl (fn (q, acc) => R.lcm (acc, R.den q)) oneI allQ
                  fun toZ q = IntInf.* (R.num q, IntInf.quot (lcmD, R.den q))
                  val matZ = IntMat.fromRows (Vector.tabulate (4, fn i =>
                    Vector.tabulate (4, fn j => toZ (Array.sub (Array.sub (arr, i), j)))))
                in
                  case QF.solve matZ of
                    QF.LocalObstruction _ => NONE
                  | QF.Isotropic vZ =>
                      let val pt = Vector.map (#fromInt r) vZ in
                        if #isZero r (MP.eval r (f, pt)) then SOME pt else NONE
                      end
                end
              else NONE
            end
          else
            case detectFiniteFieldCtx (fctx, List.map #1 (MP.toTerms f)) of
              SOME ffCtx =>
                let
                  val p3 = SC.projectiveSpace (fctx, #vars (MP.spec f))
                  val sch = SC.hypersurface (p3, f)
                  val smallBdg : budget = {
                    math = #math bdg, maxAmbientDim = 4, maxDegree = 8,
                    maxBasisSize = 32, maxBlowupSteps = 4, maxTwistRange = 4,
                    maxPoints = 4, maxPrecisionBits = 64, maxQuadratureNodes = 16, maxFanCones = 16
                  }
                in
                  case SC.rationalPoints smallBdg ffCtx sch of
                    E.Decided (pt :: _) => SOME pt
                  | E.Undetermined {partial = pt :: _, ...} => SOME pt
                  | _ => NONE
                end
            | NONE => NONE
    end

  (* Exact characteristic-free stereographic parametrization P^2 -> Q of smooth quadric Q in P^3 *)
  fun stereographicQuadricParam
        (fctx : 'a RC.field_ctx, quadSch : 'a scheme, f : 'a MP.mpoly, p0 : 'a vector)
        : 'a scheme_map =
    let
      val r = #ring fctx
      val sp = SC.ambientRingSpec (SC.ambientOf quadSch)
      val p2Amb = SC.projectiveSpace (fctx, Vector.fromList ["u", "v", "w"])
      val p2Sp = SC.ambientRingSpec p2Amb
      val p2Sch = SC.ambientAsScheme p2Amb
      val uP = MP.var r (p2Sp, 0)
      val vP = MP.var r (p2Sp, 1)
      val wP = MP.var r (p2Sp, 2)
      val piv =
        if not (#isZero r (Vector.sub (p0, 3))) then 3
        else if not (#isZero r (Vector.sub (p0, 2))) then 2
        else if not (#isZero r (Vector.sub (p0, 1))) then 1
        else 0
      val others = List.filter (fn i => i <> piv) [0, 1, 2, 3]
      val i0 = List.nth (others, 0)
      val i1 = List.nth (others, 1)
      val i2 = List.nth (others, 2)
      val wVec = Vector.tabulate (4, fn k =>
        if k = i0 then uP else if k = i1 then vP else if k = i2 then wP else MP.zero p2Sp)
      val fw = evalPolyAtMPolys (r, p2Sp, f, wVec)
      val grad0 = Vector.tabulate (4, fn k => MP.eval r (MP.deriv r (f, k), p0))
      val bP0W =
        MP.add r (MP.scale r (Vector.sub (grad0, i0), uP),
          MP.add r (MP.scale r (Vector.sub (grad0, i1), vP),
                    MP.scale r (Vector.sub (grad0, i2), wP)))
      val fwd =
        simplifyPolyVec (fctx, Vector.tabulate (4, fn k =>
          MP.sub r (MP.mul r (bP0W, Vector.sub (wVec, k)),
                    MP.scale r (Vector.sub (p0, k), fw))))
      val pPiv = Vector.sub (p0, piv)
      val xPiv = MP.var r (sp, piv)
      val bwd =
        simplifyPolyVec (fctx, Vector.fromList [
          MP.sub r (MP.scale r (pPiv, MP.var r (sp, i0)), MP.scale r (Vector.sub (p0, i0), xPiv)),
          MP.sub r (MP.scale r (pPiv, MP.var r (sp, i1)), MP.scale r (Vector.sub (p0, i1), xPiv)),
          MP.sub r (MP.scale r (pPiv, MP.var r (sp, i2)), MP.scale r (Vector.sub (p0, i2), xPiv))
        ])
    in
      SM.createWithInverse (p2Sch, quadSch, fwd, bwd)
    end

  (* Exact characteristic-free parametrization P^2 -> S_3 of smooth cubic surface from two skew lines! *)
  fun cubicSkewLinesParam
        (fctx : 'a RC.field_ctx, cubSch : 'a scheme, f : 'a MP.mpoly,
         (_, _, a0, a1) : 'a k_line, (_, _, b0, b1) : 'a k_line)
        : 'a scheme_map =
    let
      val r = #ring fctx
      val p2Amb = SC.projectiveSpace (fctx, Vector.fromList ["u", "v", "w"])
      val p2Sp = SC.ambientRingSpec p2Amb
      val p2Sch = SC.ambientAsScheme p2Amb
      val uP = MP.var r (p2Sp, 0)
      val vP = MP.var r (p2Sp, 1)
      val wP = MP.var r (p2Sp, 2)
      (* A(u, w) = u*a0 + w*a1 in E1; B(v, w) = v*b0 + w*b1 in E2 *)
      val aVec = Vector.tabulate (4, fn k =>
        MP.add r (MP.scale r (Vector.sub (a0, k), uP), MP.scale r (Vector.sub (a1, k), wP)))
      val bVec = Vector.tabulate (4, fn k =>
        MP.add r (MP.scale r (Vector.sub (b0, k), vP), MP.scale r (Vector.sub (b1, k), wP)))
      (* Q1(A, B) = sum (dF/dx_k)(A) * B_k, Q2(A, B) = sum (dF/dx_k)(B) * A_k *)
      val partials = Vector.tabulate (4, fn k => MP.deriv r (f, k))
      val q1AB =
        List.foldl (fn (k, acc) =>
          MP.add r (acc, MP.mul r (evalPolyAtMPolys (r, p2Sp, Vector.sub (partials, k), aVec),
                                   Vector.sub (bVec, k)))) (MP.zero p2Sp) [0, 1, 2, 3]
      val q2AB =
        List.foldl (fn (k, acc) =>
          MP.add r (acc, MP.mul r (evalPolyAtMPolys (r, p2Sp, Vector.sub (partials, k), bVec),
                                   Vector.sub (aVec, k)))) (MP.zero p2Sp) [0, 1, 2, 3]
      (* Unique third intersection point: phi(u, v, w) = Q2(A, B)*A - Q1(A, B)*B *)
      val fwd =
        simplifyPolyVec (fctx, Vector.tabulate (4, fn k =>
          MP.sub r (MP.mul r (q2AB, Vector.sub (aVec, k)),
                    MP.mul r (q1AB, Vector.sub (bVec, k)))))
    in
      SM.create (p2Sch, cubSch, fwd)
    end

  (* Exact characteristic-free parametrization P^2 -> S_4 of degree-4 Del Pezzo V(Q1, Q2) in P^4
     via projection from a K-rational line L subset S_4! *)
  fun deg4FromLineParam
        (fctx : 'a RC.field_ctx, dp4Sch : 'a scheme, q1 : 'a MP.mpoly, q2 : 'a MP.mpoly,
         (pI, pJ, a0, a1) : 'a k_line) : 'a scheme_map =
    let
      val r = #ring fctx
      val p2Amb = SC.projectiveSpace (fctx, Vector.fromList ["u", "v", "w"])
      val p2Sp = SC.ambientRingSpec p2Amb
      val p2Sch = SC.ambientAsScheme p2Amb
      val uP = MP.var r (p2Sp, 0)
      val vP = MP.var r (p2Sp, 1)
      val wP = MP.var r (p2Sp, 2)
      val rem = List.filter (fn k => k <> pI andalso k <> pJ) [0, 1, 2, 3, 4]
      val k0 = List.nth (rem, 0)
      val k1 = List.nth (rem, 1)
      val k2 = List.nth (rem, 2)
      val wVec = Vector.tabulate (5, fn k =>
        if k = k0 then uP else if k = k1 then vP else if k = k2 then wP else MP.zero p2Sp)
      fun bilinearAt (q : 'a MP.mpoly, pt : 'a vector) : 'a MP.mpoly =
        List.foldl (fn (k, acc) =>
          let val c = MP.eval r (MP.deriv r (q, k), pt) in
            if #isZero r c then acc
            else MP.add r (acc, MP.scale r (c, Vector.sub (wVec, k)))
          end) (MP.zero p2Sp) [0, 1, 2, 3, 4]
      val b10 = bilinearAt (q1, a0)
      val b11 = bilinearAt (q1, a1)
      val q1W = evalPolyAtMPolys (r, p2Sp, q1, wVec)
      val b20 = bilinearAt (q2, a0)
      val b21 = bilinearAt (q2, a1)
      val q2W = evalPolyAtMPolys (r, p2Sp, q2, wVec)
      (* 2x3 matrix [[b10, b11, q1W], [b20, b21, q2W]] -> kernel vector [alpha, beta, gamma] via 2x2 minors *)
      val alpha = MP.sub r (MP.mul r (b11, q2W), MP.mul r (q1W, b21))
      val beta = MP.sub r (MP.mul r (q1W, b20), MP.mul r (b10, q2W))
      val gamma = MP.sub r (MP.mul r (b10, b21), MP.mul r (b11, b20))
      val fwd =
        simplifyPolyVec (fctx, Vector.tabulate (5, fn k =>
          MP.add r (MP.scale r (Vector.sub (a0, k), alpha),
            MP.add r (MP.scale r (Vector.sub (a1, k), beta),
                      MP.mul r (gamma, Vector.sub (wVec, k))))))
    in
      SM.create (p2Sch, dp4Sch, fwd)
    end

  fun findSkewPair (fctx : 'a RC.field_ctx, lines : 'a k_line list) : ('a k_line * 'a k_line) option =
    let
      fun outer [] = NONE
        | outer (l1 :: rest) =
            case List.find (fn l2 => kLinesAreSkew (fctx, l1, l2)) rest of
              SOME l2 => SOME (l1, l2)
            | NONE => outer rest
    in
      outer lines
    end

  fun parametrizeDelPezzo (bdg : budget) (s : 'a surface)
        : ('a scheme_map option, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.parametrizeDelPezzo")
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val polys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
    in
      case isDelPezzo bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided (false, _) => E.Decided NONE
      | E.Decided (true, NONE) => E.Decided NONE
      | E.Decided (true, SOME d) =>
          if d = 9 andalso (case SC.ambientKind amb of SC.Projective 2 => true | _ => false) then
            E.Decided (SOME (SM.identity (#scheme s)))
          else if d = 8 then
            (case SC.ambientKind amb of
               SC.ProductProjective _ =>
                 let
                   val p2Amb = SC.projectiveSpace (fctx, Vector.fromList ["u", "v", "w"])
                   val p2Sp = SC.ambientRingSpec p2Amb
                   val uP = MP.var r (p2Sp, 0)
                   val vP = MP.var r (p2Sp, 1)
                   val wP = MP.var r (p2Sp, 2)
                 in
                   E.Decided (SOME (SM.create (SC.ambientAsScheme p2Amb, #scheme s,
                     Vector.fromList [uP, wP, vP, wP])))
                 end
             | SC.Projective 3 =>
                 (case polys of
                    [f] =>
                      (case findHypersurfaceP3Point (bdg, fctx, f) of
                         NONE => E.Decided NONE
                       | SOME p0 => E.Decided (SOME (stereographicQuadricParam (fctx, #scheme s, f, p0))))
                  | _ => E.Decided NONE)
             | _ => E.Decided NONE)
          else if d = 3 andalso (case SC.ambientKind amb of SC.Projective 3 => true | _ => false) then
            (case polys of
               [f] =>
                 let val lines = findRationalLinesOnSurface (bdg, s, 3) in
                   case findSkewPair (fctx, lines) of
                     SOME (l1, l2) => E.Decided (SOME (cubicSkewLinesParam (fctx, #scheme s, f, l1, l2)))
                   | NONE => E.Decided NONE
                 end
             | _ => E.Decided NONE)
          else if d = 4 andalso (case SC.ambientKind amb of SC.Projective 4 => true | _ => false) then
            (case polys of
               [q1, q2] =>
                 let val lines = findRationalLinesOnSurface (bdg, s, 4) in
                   case lines of
                     ln :: _ => E.Decided (SOME (deg4FromLineParam (fctx, #scheme s, q1, q2, ln)))
                   | [] => E.Decided NONE
                 end
             | _ => E.Decided NONE)
          else E.Decided NONE
    end

  fun contractMinusOneCurves (bdg : budget) (s : 'a surface)
        : ('a minimal_model_result, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.contractMinusOneCurves")
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val sp = SC.ambientRingSpec amb
      val polys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
    in
      case invariants bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided inv =>
          if #isMinimal inv then
            E.Decided {
              minimalSurface = s,
              contractionMap = SM.identity (#scheme s),
              contractedCurves = []
            }
          else
            (* Smooth cubic surface with skew lines: map S_3 -> Q (P^1 x P^1 in P^3, minimal!) contracting 5 (-1)-lines *)
            case (SC.ambientKind amb, polys) of
              (SC.Projective 3, [f]) =>
                if MP.totalDegree f = 3 andalso #classification inv = Rational then
                  let val lines = findRationalLinesOnSurface (bdg, s, 3) in
                    case findSkewPair (fctx, lines) of
                      SOME (l1, l2) =>
                        let
                          val l1Sch = kLineToScheme (amb, l1)
                          val l2Sch = kLineToScheme (amb, l2)
                          val l1Forms = SC.definingPolys l1Sch
                          val l2Forms = SC.definingPolys l2Sch
                          val f1 = List.nth (l1Forms, 0)
                          val f2 = List.nth (l1Forms, 1)
                          val g1 = List.nth (l2Forms, 0)
                          val g2 = List.nth (l2Forms, 1)
                          val qAmb = SC.projectiveSpace (fctx, Vector.fromList ["q0", "q1", "q2", "q3"])
                          val qSp = SC.ambientRingSpec qAmb
                          val qEq = MP.sub r (MP.mul r (MP.var r (qSp, 0), MP.var r (qSp, 3)),
                                              MP.mul r (MP.var r (qSp, 1), MP.var r (qSp, 2)))
                          val qSurf : 'a surface = {scheme = SC.hypersurface (qAmb, qEq)}
                          val mapEqs = Vector.fromList [
                            MP.mul r (f1, g1), MP.mul r (f1, g2), MP.mul r (f2, g1), MP.mul r (f2, g2)
                          ]
                          val cmap = SM.create (#scheme s, #scheme qSurf, mapEqs)
                          (* Lines meeting BOTH l1 and l2 are the 5 contracted (-1)-curves *)
                          val contracted =
                            List.mapPartial (fn ln =>
                              if not (kLineEqual r (ln, l1)) andalso not (kLineEqual r (ln, l2))
                                 andalso not (kLinesAreSkew (fctx, ln, l1))
                                 andalso not (kLinesAreSkew (fctx, ln, l2))
                              then SOME (kLineToScheme (amb, ln))
                              else NONE) lines
                        in
                          E.Decided {
                            minimalSurface = qSurf,
                            contractionMap = cmap,
                            contractedCurves = contracted
                          }
                        end
                    | NONE =>
                        E.Decided {
                          minimalSurface = s,
                          contractionMap = SM.identity (#scheme s),
                          contractedCurves = []
                        }
                  end
                else
                  (* Try adjoint linear system |H + K_S| *)
                  (case adjointLinearSystem bdg (s, 1, 1) of
                     E.Undetermined u => E.Undetermined u
                   | E.Decided ls =>
                       if LS.dimension ls >= 2 then
                         let val phi = LS.definingMap (ls, #scheme s) in
                           case SM.image bdg phi of
                             E.Undetermined u => E.Undetermined u
                           | E.Decided imgSch =>
                               (case fromScheme bdg imgSch of
                                  E.Undetermined u => E.Undetermined u
                                | E.Decided imgSurf =>
                                    E.Decided {
                                      minimalSurface = imgSurf,
                                      contractionMap = SM.restriction (phi, #scheme s, imgSch),
                                      contractedCurves = []
                                    })
                         end
                       else
                         E.Decided {
                           minimalSurface = s,
                           contractionMap = SM.identity (#scheme s),
                           contractedCurves = []
                         })
            | _ =>
                (* Degree 4 Del Pezzo with rational line: projection from L maps S_4 -> P^2! *)
                (case parametrizeDelPezzo bdg s of
                   E.Decided (SOME paramMap) =>
                     (case SM.inverseOpt bdg paramMap of
                        E.Decided (SOME invMap) =>
                          let val p2Surf : 'a surface = {scheme = SM.codomain invMap} in
                            E.Decided {
                              minimalSurface = p2Surf,
                              contractionMap = invMap,
                              contractedCurves = []
                            }
                          end
                      | _ =>
                          E.Decided {
                            minimalSurface = s,
                            contractionMap = SM.identity (#scheme s),
                            contractedCurves = []
                          })
                 | _ =>
                     E.Decided {
                       minimalSurface = s,
                       contractionMap = SM.identity (#scheme s),
                       contractedCurves = []
                     })
    end

  fun parametrizeRational (bdg : budget) (s : 'a surface)
        : ('a rational_param option, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.parametrizeRational")
      val amb = ambientOf s
      val fctx = SC.ambientField amb
      val r = #ring fctx
      val polys = List.filter (fn p => not (MP.isZero p)) (SC.definingPolys (#scheme s))
    in
      case isRational bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided false => E.Decided NONE
      | E.Decided true =>
          (* 1. Try direct Del Pezzo parametrization *)
          (case isDelPezzo bdg s of
             E.Undetermined u => E.Undetermined u
           | E.Decided (true, SOME d) =>
               (case parametrizeDelPezzo bdg s of
                  E.Undetermined u => E.Undetermined u
                | E.Decided (SOME phi) => E.Decided (SOME (P2Param phi))
                | E.Decided NONE =>
                    (* Check conic bundle from a single K-rational line on cubic surface *)
                    if d = 3 andalso List.length polys = 1 then
                      let val lines = findRationalLinesOnSurface (bdg, s, 3) in
                        case lines of
                          ln :: _ =>
                            let
                              val lForms = SC.definingPolys (kLineToScheme (amb, ln))
                              val p1Amb = SC.projectiveSpace (fctx, Vector.fromList ["s", "t"])
                              val baseMap = SM.create (#scheme s, SC.ambientAsScheme p1Amb,
                                Vector.fromList [List.nth (lForms, 0), List.nth (lForms, 1)])
                            in
                              E.Decided (SOME (ConicBundle {baseMap = baseMap, fiberConic = List.hd polys}))
                            end
                        | [] =>
                            E.Decided (SOME (DelPezzoReduction {degree = d, map = SM.identity (#scheme s)}))
                      end
                    else
                      E.Decided (SOME (DelPezzoReduction {degree = d, map = SM.identity (#scheme s)})))
           | E.Decided _ =>
               (* 2. Monoid hypersurface of degree d in P^3 with a rational point of multiplicity d - 1 *)
               (case (SC.ambientKind amb, polys) of
                  (SC.Projective 3, [f]) =>
                    let
                      val d = MP.totalDegree f
                      val facUni = defaultFactorUni (fctx, sampleCoeffsOfScheme (#scheme s))
                    in
                      case SC.singularSubscheme bdg (#scheme s) of
                        E.Decided singSch =>
                          (case SC.rationalPointsZeroDim bdg facUni singSch of
                             E.Decided pts =>
                               let
                                 fun findMonoid [] = NONE
                                   | findMonoid (p0 :: rs) =
                                       let val {localPoly = g, ...} = localizeHypersurfaceP3At (fctx, f, p0) in
                                         if lowestTotalDegree g = d - 1 then SOME p0 else findMonoid rs
                                       end
                               in
                                 case findMonoid pts of
                                   SOME p0 =>
                                     (* Exact stereographic projection from multiplicity-(d-1) point p0:
                                        F(u*p0 + W) = u*F_{d-1}(W) + F_d(W) = 0 => phi(W) = -F_d(W)*p0 + F_{d-1}(W)*W *)
                                     let
                                       val p2Amb = SC.projectiveSpace (fctx, Vector.fromList ["u", "v", "w"])
                                       val p2Sp = SC.ambientRingSpec p2Amb
                                       val piv =
                                         if not (#isZero r (Vector.sub (p0, 3))) then 3
                                         else if not (#isZero r (Vector.sub (p0, 2))) then 2
                                         else if not (#isZero r (Vector.sub (p0, 1))) then 1
                                         else 0
                                       val others = List.filter (fn i => i <> piv) [0, 1, 2, 3]
                                       val i0 = List.nth (others, 0)
                                       val i1 = List.nth (others, 1)
                                       val i2 = List.nth (others, 2)
                                       val wVec = Vector.tabulate (4, fn k =>
                                         if k = i0 then MP.var r (p2Sp, 0)
                                         else if k = i1 then MP.var r (p2Sp, 1)
                                         else if k = i2 then MP.var r (p2Sp, 2)
                                         else MP.zero p2Sp)
                                       val fdW = evalPolyAtMPolys (r, p2Sp, f, wVec)
                                       val fdm1W =
                                         List.foldl (fn (k, acc) =>
                                           MP.add r (acc, MP.scale r (Vector.sub (p0, k),
                                             evalPolyAtMPolys (r, p2Sp, MP.deriv r (f, k), wVec))))
                                           (MP.zero p2Sp) [0, 1, 2, 3]
                                       val fwd =
                                         simplifyPolyVec (fctx, Vector.tabulate (4, fn k =>
                                           MP.sub r (MP.mul r (fdm1W, Vector.sub (wVec, k)),
                                                     MP.scale r (Vector.sub (p0, k), fdW))))
                                     in
                                       E.Decided (SOME (P2Param (SM.create (SC.ambientAsScheme p2Amb, #scheme s, fwd))))
                                     end
                                 | NONE => E.Decided NONE
                               end
                           | _ => E.Decided NONE)
                      | _ => E.Decided NONE
                    end
                | _ => E.Decided NONE))
    end

  (* ---- K3 Surfaces ---- *)

  fun isK3Surface (bdg : budget) (s : 'a surface) : (bool, 'a GC.poly list) E.decision =
    let val () = validateBudget (bdg, "AlgSurface.isK3Surface") in
      case isOnlySimpleSingularities bdg s of
        E.Undetermined u => E.Undetermined u
      | E.Decided (false, _) => E.Decided false
      | E.Decided (true, _) =>
          (case invariants bdg s of
             E.Undetermined u => E.Undetermined u
           | E.Decided inv =>
               if #classification inv = K3 andalso #kodairaDimension inv = 0
                  andalso #geometricGenus inv = 1 andalso #irregularity inv = 0
                  andalso #canonicalSelfInt inv = 0
               then
                 (* Cross-check canonical sheaf omega_S ~= O_S *)
                 (case analyzeCanonicalModel (bdg, s) of
                    E.Undetermined u => E.Undetermined u
                  | E.Decided (CanonTwist 0) => E.Decided true
                  | E.Decided (CanonWeightedHyp {aTwist = 0, ...}) => E.Decided true
                  | E.Decided (CanonGeneral omega) =>
                      (case SH.isIsomorphic bdg (omega, SH.structureSheaf (#scheme s)) of
                         E.Undetermined u => E.Undetermined (liftSheafUndet u)
                       | E.Decided b => E.Decided b)
                  | E.Decided _ => E.Decided false)
               else E.Decided false)
    end

  fun k3Surface (bdg : budget) (fctx : 'a RC.field_ctx, eqs : 'a MP.mpoly list)
        : ('a surface, 'a GC.poly list) E.decision =
    let
      val () = validateBudget (bdg, "AlgSurface.k3Surface")
    in
      case eqs of
        [] => E.raiseError (E.Domain, "AlgSurface.k3Surface", "K3 surface requires defining equations")
      | f0 :: _ =>
          let
            val vars = #vars (MP.spec f0)
            val nv = Vector.length vars
            val stdWeights = Vector.tabulate (nv, fn _ => 1)
            val isStdHom = List.all (fn p => Option.isSome (weightedDegreeOfPoly (stdWeights, p))) eqs
            val amb =
              if isStdHom then SC.projectiveSpace (fctx, vars)
              else if nv = 4 andalso List.length eqs = 1 then
                (* Try standard K3 weights in P(w0, w1, w2, w3) where deg_w(f) = sum w_i *)
                let
                  val candWeights = [
                    [1, 1, 1, 3], [1, 1, 2, 2], [1, 1, 2, 4], [1, 2, 2, 3],
                    [1, 2, 3, 6], [1, 1, 4, 6], [1, 3, 4, 4], [2, 3, 3, 4]
                  ]
                  fun findW [] =
                        E.raiseError (E.Domain, "AlgSurface.k3Surface",
                          "equations are not homogeneous for standard or K3 weighted projective space")
                    | findW (ws :: rest) =
                        let val wv = Vector.fromList ws in
                          case weightedDegreeOfPoly (wv, f0) of
                            SOME d =>
                              if d = List.foldl (op +) 0 ws then
                                SC.weightedProjectiveSpace (fctx, vars, wv)
                              else findW rest
                          | NONE => findW rest
                        end
                in
                  findW candWeights
                end
              else
                E.raiseError (E.Domain, "AlgSurface.k3Surface",
                  "equations are not homogeneous")
            val sch = SC.fromPolys (amb, eqs)
          in
            case fromScheme bdg sch of
              E.Undetermined u => E.Undetermined u
            | E.Decided surf =>
                (case isK3Surface bdg surf of
                   E.Undetermined u => E.Undetermined u
                 | E.Decided true => E.Decided surf
                 | E.Decided false =>
                     E.raiseError (E.Domain, "AlgSurface.k3Surface",
                       "equations do not define a K3 surface"))
          end
    end
end
