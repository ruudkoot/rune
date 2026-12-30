(* Loeffler-Weinstein smooth admissible representations of GL_2(Q_p) and local
   components of classical newforms: principal series, Steinberg and twisted
   special, dihedral and exceptional supercuspidal types, minimal twist
   conductors, Euler factors, local root numbers, and LocalGalRep bridge.

   Implements: ADMISSIBLE_GL2 *)

structure AdmissibleGL2 :> ADMISSIBLE_GL2 =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i4 : IntInf.int = IntInf.fromInt 4
  val r0 = Rational.zero
  val r1 = Rational.one

  datatype rep_kind =
      PrincipalSeries
    | Special
    | Supercuspidal

  datatype supercuspidal_kind =
      DihedralUnramified
    | DihedralRamified
    | Exceptional

  type newform_data = {
    prime : IntInf.int,
    level : IntInf.int,
    weight : int,
    nebentypusConductor : IntInf.int,
    ap : Rational.t,
    apCharPoly : RatPoly.t option,
    atkinLehnerSign : int option,
    minimalTwistLevel : IntInf.int option
  }

  type t = {
    p : IntInf.int,
    repKind : rep_kind,
    scKind : supercuspidal_kind option,
    condExp : int,
    centCond : int,
    minTwistCond : int,
    tempered : bool,
    euler : RatPoly.t,
    rootNumFn : (int -> ComplexBall.t) option,
    wdOpt : LocalGalRep.rep option,
    desc : string
  }

  (* ---- Arithmetic helpers ---- *)

  fun checkPrime (oper : string, p : IntInf.int) : unit =
    if IntInf.< (p, i2) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, oper, "expected a rational prime")
    else ()

  fun pVal (n : IntInf.int, p : IntInf.int) : int =
    if n = i0 then 0
    else
      let
        fun loop (x, c) =
          if IntInf.rem (x, p) = i0 then loop (IntInf.quot (x, p), c + 1)
          else c
      in
        loop (IntInf.abs n, 0)
      end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then i1
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in go (IntInf.* (base, base), k div 2, acc') end
      in
        go (b, e, i1)
      end

  fun linEuler (alpha : Rational.t) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList [r1, Rational.~ alpha])

  fun quadEuler (ap : Rational.t, detTerm : Rational.t) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList [r1, Rational.~ ap, detTerm])

  (* Roots of x^2 - s*x + prod = 0 as ComplexBall.t at prec bits *)
  fun quadRootsBall (prec : int, s : Rational.t, prod : Rational.t) : ComplexBall.t * ComplexBall.t =
    let
      val sB = RealBall.fromRational prec s
      val pB = RealBall.fromRational prec prod
      val twoB = RealBall.fromInt 2
      val fourB = RealBall.fromInt 4
      val disc = RealBall.sub prec (RealBall.mul prec (sB, sB), RealBall.mul prec (fourB, pB))
      val halfS = RealBall.divide prec (sB, twoB)
    in
      if RealBall.isNegative disc then
        let
          val im = RealBall.divide prec (RealBall.sqrt prec (RealBall.neg disc), twoB)
        in
          (ComplexBall.rect (halfS, im), ComplexBall.rect (halfS, RealBall.neg im))
        end
      else
        let
          val sq = RealBall.divide prec (RealBall.sqrt prec disc, twoB)
        in
          (ComplexBall.fromRealBall (RealBall.add prec (halfS, sq)),
           ComplexBall.fromRealBall (RealBall.sub prec (halfS, sq)))
        end
    end

  (* Build a canonical ramified 1D character of Q_p^* of exact conductor p^c (c >= 1) *)
  fun canonicalRamifiedChar (p : IntInf.int, c : int) : LocalGalRep.rep =
    if c <= 0 then LocalGalRep.trivial p
    else if c = 1 andalso p <> i2 then
      let val pMinus1 = IntInf.toInt (IntInf.- (p, i1)) in
        LocalGalRep.tameChar (p, ComplexBall.one, pMinus1, 1)
      end
    else
      let
        val pc = powInf (p, c)
        val g = ZnStar.init pc
        val cyc = AbelianGroup.invariants (ZnStar.abelianGroup g)
        (* Pick exponent vector with 1 on the largest-order cyclic factor so conductor is exact p^c *)
        val nCyc = List.length cyc
        val exps = List.tabulate (nCyc, fn i => if i = nCyc - 1 then i1 else i0)
        val chi = ZnStar.charFromVec (g, exps)
      in
        LocalGalRep.localChar (p, ComplexBall.one, g, chi)
      end

  (* Build a canonical quadratic LocalField.field over Q_p (unramified or ramified) *)
  fun unramQuadLocalField (p : IntInf.int) : LocalField.field =
    LocalField.fromTower (PadicExt.unramified (p, 2, PadicExt.FreePrec 20))

  fun ramQuadLocalField (p : IntInf.int, discHintOpt : IntInf.int option) : LocalField.field =
    let
      val intP =
        if p = i2 then
          case discHintOpt of
            SOME d =>
              let val d8 = IntInf.mod (d, IntInf.fromInt 8) in
                if d8 = IntInf.fromInt 5 orelse d8 = IntInf.fromInt 1 then
                  (* x^2 + 1 has discVal 2 *)
                  IntPoly.fromCoeffs (Vector.fromList [i1, i0, i1])
                else if d8 = IntInf.fromInt 4 then
                  (* Q_2(i): x^2 + 1, discVal = 2 *)
                  IntPoly.fromCoeffs (Vector.fromList [i1, i0, i1])
                else
                  (* x^2 - 2 or x^2 + 2: discVal = 3 *)
                  IntPoly.fromCoeffs (Vector.fromList [i2, i0, i1])
              end
          | NONE => IntPoly.fromCoeffs (Vector.fromList [i1, i0, i1]) (* Q_2(i), discVal = 2 *)
        else
          (* Eisenstein x^2 + p (or x^2 - p): ramified quadratic with discVal = 1 *)
          IntPoly.fromCoeffs (Vector.fromList [p, i0, i1])
    in
      LocalField.fromIntPoly (p, intP, PadicExt.FreePrec 20)
    end

  (* ---- Direct constructors ---- *)

  fun principalSeries {prime = p, chi1, chi2} : t =
    let
      val () = checkPrime ("AdmissibleGL2.principalSeries", p)
      val () =
        if LocalGalRep.prime chi1 <> p orelse LocalGalRep.prime chi2 <> p then
          MathError.raiseError (MathError.RingMismatch, "AdmissibleGL2.principalSeries",
            "characters must be defined over prime")
        else if LocalGalRep.dimension chi1 <> 1 orelse LocalGalRep.dimension chi2 <> 1 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.principalSeries",
            "principalSeries requires 1-dimensional characters")
        else ()
      val c1 = LocalGalRep.artinConductor chi1
      val c2 = LocalGalRep.artinConductor chi2
      val cond = c1 + c2
      val detRep = LocalGalRep.tensor (chi1, chi2)
      val centC = LocalGalRep.artinConductor detRep
      val wd = LocalGalRep.principalSeries (chi1, chi2)
      (* Minimal twist conductor: twist by chi1^-1 gives PS(1, chi2 * chi1^-1) of conductor a(chi2 * chi1^-1) *)
      val ratio12 = LocalGalRep.tensor (chi2, LocalGalRep.dual chi1)
      val minTw = Int.min (cond, LocalGalRep.artinConductor ratio12)
      val euler =
        case LocalGalRep.eulerFactorRatOpt wd of
          SOME poly => poly
        | NONE => RatPoly.one
      val desc = "PrincipalSeries(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString cond ^
                 ", c_chi=" ^ Int.toString centC ^ ")"
    in
      {
        p = p, repKind = PrincipalSeries, scKind = NONE,
        condExp = cond, centCond = centC, minTwistCond = minTw,
        tempered = true, euler = euler,
        rootNumFn = SOME (fn prec => LocalGalRep.rootNumber prec wd),
        wdOpt = SOME wd, desc = desc
      }
    end

  fun unramifiedPrincipalSeries {prime = p, weight = k, ap, chiAtP} : t =
    let
      val () = checkPrime ("AdmissibleGL2.unramifiedPrincipalSeries", p)
      val () =
        if k < 1 orelse Rational.isZero chiAtP then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.unramifiedPrincipalSeries",
            "weight must be >= 1 and chiAtP must be nonzero")
        else ()
      val detTerm = Rational.* (chiAtP, Rational.fromIntInf (powInf (p, k - 1)))
      val euler = quadEuler (ap, detTerm)
      val (aBall, bBall) = quadRootsBall (128, ap, detTerm)
      val wd = LocalGalRep.principalSeries (
        LocalGalRep.unramifiedChar (p, aBall),
        LocalGalRep.unramifiedChar (p, bBall))
      val desc = "UnramifiedPS(p=" ^ IntInf.toString p ^ ", k=" ^ Int.toString k ^
                 ", ap=" ^ Rational.toString ap ^ ")"
    in
      {
        p = p, repKind = PrincipalSeries, scKind = NONE,
        condExp = 0, centCond = 0, minTwistCond = 0,
        tempered = true, euler = euler,
        rootNumFn = SOME (fn _ => ComplexBall.one),
        wdOpt = SOME wd, desc = desc
      }
    end

  fun steinberg {prime = p, sign, weight = k} : t =
    let
      val () = checkPrime ("AdmissibleGL2.steinberg", p)
      val () =
        if (sign <> 1 andalso sign <> ~1) orelse k < 2 orelse k mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.steinberg",
            "sign must be +/- 1 and weight must be even >= 2")
        else ()
      val ap = Rational.* (Rational.fromInt sign, Rational.fromIntInf (powInf (p, (k - 2) div 2)))
      val baseChar = LocalGalRep.unramifiedCharRat (p, Rational.* (ap, Rational.fromIntInf p))
      val wd = LocalGalRep.special (2, baseChar)
      val euler = linEuler ap
      val epsSign = ~sign
      val desc = "Steinberg(p=" ^ IntInf.toString p ^ ", sign=" ^ Int.toString sign ^
                 ", eps=" ^ Int.toString epsSign ^ ")"
    in
      {
        p = p, repKind = Special, scKind = NONE,
        condExp = 1, centCond = 0, minTwistCond = 1,
        tempered = true, euler = euler,
        rootNumFn = SOME (fn _ => ComplexBall.fromInt epsSign),
        wdOpt = SOME wd, desc = desc
      }
    end

  fun special {prime = p, twist} : t =
    let
      val () = checkPrime ("AdmissibleGL2.special", p)
      val () =
        if LocalGalRep.prime twist <> p then
          MathError.raiseError (MathError.RingMismatch, "AdmissibleGL2.special",
            "twist character prime mismatch")
        else if LocalGalRep.dimension twist <> 1 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.special",
            "twist must be 1-dimensional")
        else ()
      val wd = LocalGalRep.special (2, twist)
      val cond = LocalGalRep.artinConductor wd
      val centC = LocalGalRep.artinConductor (LocalGalRep.determinant wd)
      val euler =
        case LocalGalRep.eulerFactorRatOpt wd of
          SOME poly => poly
        | NONE => RatPoly.one
      val desc =
        if cond = 1 then "Steinberg(p=" ^ IntInf.toString p ^ ")"
        else "Special(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString cond ^ ")"
    in
      {
        p = p, repKind = Special, scKind = NONE,
        condExp = cond, centCond = centC, minTwistCond = 1,
        tempered = true, euler = euler,
        rootNumFn = SOME (fn prec => LocalGalRep.rootNumber prec wd),
        wdOpt = SOME wd, desc = desc
      }
    end

  fun dihedralSupercuspidal {prime = p, quadField, condExp, centralCharCond, frobVal, unitPhase} : t =
    let
      val () = checkPrime ("AdmissibleGL2.dihedralSupercuspidal", p)
      val () =
        if LocalField.prime quadField <> p then
          MathError.raiseError (MathError.RingMismatch, "AdmissibleGL2.dihedralSupercuspidal",
            "quadField prime does not match prime")
        else if LocalField.degree quadField <> 2 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.dihedralSupercuspidal",
            "quadField must be a quadratic extension of Q_p")
        else if condExp < 1 orelse centralCharCond < 0 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.dihedralSupercuspidal",
            "supercuspidal induction requires condExp >= 1 and centralCharCond >= 0")
        else ()
      val wd = LocalGalRep.inducedQuad {
        quadField = quadField, frobVal = frobVal,
        condExp = condExp, unitPhase = unitPhase
      }
      val cond = LocalGalRep.artinConductor wd
      val sk =
        if LocalField.ramIndex quadField = 1 then DihedralUnramified
        else DihedralRamified
      val desc =
        (case sk of
           DihedralUnramified => "DihedralUnramifiedSC"
         | DihedralRamified => "DihedralRamifiedSC"
         | Exceptional => "ExceptionalSC") ^
        "(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString cond ^ ")"
    in
      {
        p = p, repKind = Supercuspidal, scKind = SOME sk,
        condExp = cond, centCond = centralCharCond, minTwistCond = cond,
        tempered = true, euler = RatPoly.one,
        rootNumFn = SOME (fn prec => LocalGalRep.rootNumber prec wd),
        wdOpt = SOME wd, desc = desc
      }
    end

  (* ---- Loeffler-Weinstein classification from classical newform data ---- *)

  fun buildSupercuspidal (p : IntInf.int, c : int, cChi : int, cMin : int,
                          sk : supercuspidal_kind, discHintOpt : IntInf.int option,
                          alSignOpt : int option) : t =
    let
      val wdOpt =
        case sk of
          DihedralUnramified =>
            if c >= 2 andalso c mod 2 = 0 then
              let
                val qf = unramQuadLocalField p
                val aE = c div 2
                val wd =
                  if aE = 1 then
                    let
                      val qMinus1 = IntInf.toInt (IntInf.- (IntInf.* (p, p), i1))
                      (* Pick order dividing p+1 (not dividing p-1) so character doesn't factor through norm! *)
                      val pPlus1 = IntInf.toInt (IntInf.+ (p, i1))
                    in
                      LocalGalRep.inducedQuadTame {
                        quadField = qf, frobVal = ComplexBall.one,
                        orderM = pPlus1, expK = 1
                      }
                    end
                  else
                    LocalGalRep.inducedQuad {
                      quadField = qf, frobVal = ComplexBall.one,
                      condExp = aE, unitPhase = fn _ => r0
                    }
                val _ = (if aE = 1 then 0 else 1)
              in
                SOME wd
              end
            else NONE
        | DihedralRamified =>
            let
              val qf =
                if p = i2 andalso c >= 3 andalso c mod 2 = 1 andalso not (Option.isSome discHintOpt) then
                  (* Q_2(i) has discVal = 2, so aE = c - 2 >= 1; for c = 3, 5 this gives exact conductor c! *)
                  ramQuadLocalField (p, SOME (IntInf.fromInt ~4))
                else ramQuadLocalField (p, discHintOpt)
              val dv = LocalField.discVal qf
              val aE = c - dv
            in
              if aE >= 1 then
                SOME (LocalGalRep.inducedQuad {
                  quadField = qf, frobVal = ComplexBall.one,
                  condExp = aE, unitPhase = fn _ => r0
                })
              else NONE
            end
        | Exceptional => NONE
      val rootFnOpt =
        case alSignOpt of
          SOME w => SOME (fn _ => ComplexBall.fromInt w)
        | NONE => NONE
      val label =
        case sk of
          DihedralUnramified => "DihedralUnramifiedSC"
        | DihedralRamified => "DihedralRamifiedSC"
        | Exceptional => "ExceptionalSC"
    in
      {
        p = p, repKind = Supercuspidal, scKind = SOME sk,
        condExp = c, centCond = cChi, minTwistCond = cMin,
        tempered = true, euler = RatPoly.one,
        rootNumFn = rootFnOpt, wdOpt = wdOpt,
        desc = label ^ "(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString c ^ ")"
      }
    end

  fun classifyLocal (data : newform_data, chiAtPOpt : Rational.t option,
                     localCharOpt : LocalGalRep.rep option,
                     cmDiscOpt : IntInf.int option,
                     selfTwistRam : bool) : t =
    let
      val p = #prime data
      val () = checkPrime ("AdmissibleGL2.localComponent", p)
      val lev = #level data
      val k = #weight data
      val nCond = #nebentypusConductor data
      val () =
        if IntInf.< (lev, i1) orelse k < 1 orelse IntInf.< (nCond, i1) then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.localComponent",
            "level >= 1, weight >= 1, nebentypusConductor >= 1 required")
        else if IntInf.rem (lev, nCond) <> i0 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.localComponent",
            "nebentypusConductor must divide level")
        else ()
      val () =
        case #atkinLehnerSign data of
          NONE => ()
        | SOME s =>
            if s <> 1 andalso s <> ~1 then
              MathError.raiseError (MathError.Domain, "AdmissibleGL2.localComponent",
                "atkinLehnerSign must be +/- 1")
            else ()
      val c = pVal (lev, p)
      val cChi = pVal (nCond, p)
      val ap = #ap data
      val cMinOpt = Option.map (fn ml => pVal (ml, p)) (#minimalTwistLevel data)
      val () =
        case cMinOpt of
          NONE => ()
        | SOME cm =>
            if cm < 0 orelse cm > c then
              MathError.raiseError (MathError.Domain, "AdmissibleGL2.localComponent",
                "minimalTwistLevel p-valuation must be in [0, v_p(level)]")
            else ()
    in
      if c = 0 then
        (* Case 0: Unramified Principal Series *)
        let val chiP = Option.getOpt (chiAtPOpt, r1) in
          unramifiedPrincipalSeries {prime = p, weight = k, ap = ap, chiAtP = chiP}
        end
      else if c = 1 andalso cChi = 0 then
        (* Case 1a: Steinberg (unramified twist of Sp(2)) *)
        let
          val () =
            if k < 2 orelse k mod 2 <> 0 then
              MathError.raiseError (MathError.Domain, "AdmissibleGL2.localComponent",
                "Steinberg local component with trivial central character requires even weight >= 2")
            else ()
          val pScale = Rational.fromIntInf (powInf (p, (k - 2) div 2))
          val signVal =
            if not (Rational.isZero ap) then
              if Rational.> (ap, r0) then 1 else ~1
            else
              case #atkinLehnerSign data of
                SOME w => ~w
              | NONE => 1
          val apEff = if not (Rational.isZero ap) then ap else Rational.* (Rational.fromInt signVal, pScale)
          val epsSign =
            case #atkinLehnerSign data of
              SOME w => w
            | NONE => ~signVal
          val baseChar = LocalGalRep.unramifiedCharRat (p, Rational.* (apEff, Rational.fromIntInf p))
          val wd = LocalGalRep.special (2, baseChar)
        in
          {
            p = p, repKind = Special, scKind = NONE,
            condExp = 1, centCond = 0, minTwistCond = 1,
            tempered = true, euler = linEuler apEff,
            rootNumFn = SOME (fn _ => ComplexBall.fromInt epsSign),
            wdOpt = SOME wd,
            desc = "Steinberg(p=" ^ IntInf.toString p ^ ", ap=" ^ Rational.toString apEff ^
                   ", eps=" ^ Int.toString epsSign ^ ")"
          }
        end
      else if cChi = c then
        (* Case 1b / 2a: Ramified Principal Series PS(mu, mu^-1 * chi_p) with conductor matching central char! *)
        let
          val euler =
            if not (Rational.isZero ap) then linEuler ap
            else
              case #apCharPoly data of
                SOME _ => RatPoly.one
              | NONE => RatPoly.one
          val muRep =
            if not (Rational.isZero ap) then LocalGalRep.unramifiedCharRat (p, ap)
            else LocalGalRep.trivial p
          val chi2Rep =
            case localCharOpt of
              SOME chiP => LocalGalRep.tensor (LocalGalRep.dual muRep, chiP)
            | NONE => canonicalRamifiedChar (p, c)
          val wd = LocalGalRep.principalSeries (muRep, chi2Rep)
          val rootFnOpt =
            case #atkinLehnerSign data of
              SOME w => SOME (fn _ => ComplexBall.fromInt w)
            | NONE =>
                (case localCharOpt of
                   SOME _ => SOME (fn prec => LocalGalRep.rootNumber prec wd)
                 | NONE => NONE)
        in
          {
            p = p, repKind = PrincipalSeries, scKind = NONE,
            condExp = c, centCond = cChi, minTwistCond = c,
            tempered = true, euler = euler,
            rootNumFn = rootFnOpt, wdOpt = SOME wd,
            desc = "RamifiedPS(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString c ^
                   ", c_chi=" ^ Int.toString cChi ^ ")"
          }
        end
      else
        (* Case 2b: c >= 2 and cChi < c (totally ramified, V^I = 0, L_p(T) = 1!) *)
        let
          val cMin =
            case cMinOpt of
              SOME cm => cm
            | NONE =>
                (* Without explicit minimalTwistLevel: odd c >= 3 with cChi = 0 is ALWAYS minimal supercuspidal *)
                if cChi = 0 andalso c >= 3 andalso c mod 2 = 1 then c
                else c
        in
          if cMin = 0 then
            (* Twist of unramified Principal Series by ramified character of conductor c/2 *)
            let
              val halfC = c div 2
              val tw = canonicalRamifiedChar (p, Int.max (1, halfC))
              val wd = LocalGalRep.principalSeries (tw, LocalGalRep.dual tw)
            in
              {
                p = p, repKind = PrincipalSeries, scKind = NONE,
                condExp = c, centCond = cChi, minTwistCond = 0,
                tempered = true, euler = RatPoly.one,
                rootNumFn = Option.map (fn w => fn _ => ComplexBall.fromInt w) (#atkinLehnerSign data),
                wdOpt = SOME wd,
                desc = "TwistedUnramPS(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString c ^ ")"
              }
            end
          else if cMin = 1 andalso cChi = 0 then
            (* Twist of Steinberg by ramified character of conductor c/2 *)
            let
              val halfC = c div 2
              val tw = canonicalRamifiedChar (p, Int.max (1, halfC))
              val wd = LocalGalRep.special (2, tw)
            in
              {
                p = p, repKind = Special, scKind = NONE,
                condExp = c, centCond = cChi, minTwistCond = 1,
                tempered = true, euler = RatPoly.one,
                rootNumFn = Option.map (fn w => fn _ => ComplexBall.fromInt w) (#atkinLehnerSign data),
                wdOpt = SOME wd,
                desc = "TwistedSteinberg(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString c ^ ")"
              }
            end
          else if cMin < c andalso cMin <= c div 2 then
            (* Twist of a ramified Principal Series PS(1, psi) *)
            let
              val halfC = c div 2
              val tw1 = canonicalRamifiedChar (p, Int.max (1, halfC))
              val tw2 = canonicalRamifiedChar (p, Int.max (1, c - halfC))
              val wd = LocalGalRep.principalSeries (tw1, tw2)
            in
              {
                p = p, repKind = PrincipalSeries, scKind = NONE,
                condExp = c, centCond = cChi, minTwistCond = cMin,
                tempered = true, euler = RatPoly.one,
                rootNumFn = Option.map (fn w => fn _ => ComplexBall.fromInt w) (#atkinLehnerSign data),
                wdOpt = SOME wd,
                desc = "TwistedRamifiedPS(p=" ^ IntInf.toString p ^ ", c=" ^ Int.toString c ^
                       ", c_min=" ^ Int.toString cMin ^ ")"
              }
            end
          else
            (* Supercuspidal! Distinguish DihedralUnramified vs DihedralRamified vs Exceptional *)
            let
              val sk =
                case cmDiscOpt of
                  SOME dCm =>
                    if IntInf.rem (dCm, p) = i0 then DihedralRamified
                    else DihedralUnramified
                | NONE =>
                    if selfTwistRam then DihedralRamified
                    else if c mod 2 = 1 then DihedralRamified
                    else if p = i2 andalso c = 2 then DihedralUnramified
                    else if p = i2 andalso (c = 4 orelse c = 6) then Exceptional
                    else DihedralUnramified
            in
              buildSupercuspidal (p, c, cChi, cMin, sk, cmDiscOpt, #atkinLehnerSign data)
            end
        end
    end

  fun localComponent (data : newform_data) : t =
    classifyLocal (data, NONE, NONE, NONE, false)

  fun localComponentFromModForm (space : ModForm.space, form : ModForm.form, p : IntInf.int) : t =
    let
      val () = checkPrime ("AdmissibleGL2.localComponentFromModForm", p)
      val ({level = levInt, weight = wtRat, nebentypus = (gN, chiN)}, fieldPoly) = ModForm.params form
      val () =
        if Rational.den wtRat <> i1 then
          MathError.raiseError (MathError.Domain, "AdmissibleGL2.localComponentFromModForm",
            "localComponentFromModForm requires integer weight")
        else ()
      val k = IntInf.toInt (Rational.num wtRat)
      val lev = IntInf.fromInt levInt
      val nCond = ZnStar.charConductor (gN, chiN)
      val pInt = IntInf.toInt p
      val apPoly = ModForm.coef (form, pInt)
      val degF = IntPoly.degree fieldPoly
      val (apRat, apCharOpt) =
        if degF <= 1 then
          (if RatPoly.isZero apPoly then r0 else RatPoly.coeff (apPoly, 0), NONE)
        else
          let
            val fRat = RatPoly.makeMonic (RatPoly.fromIntPoly fieldPoly)
            val aConstOpt =
              if RatPoly.degree apPoly <= 0 then
                SOME (if RatPoly.isZero apPoly then r0 else RatPoly.coeff (apPoly, 0))
              else NONE
          in
            case aConstOpt of
              SOME a0 => (a0, NONE)
            | NONE => (r0, SOME fRat)
          end
      val c = pVal (lev, p)
      val cChi = pVal (nCond, p)
      val chiAtPOpt =
        if c = 0 then
          if ZnStar.charOrder (gN, chiN) = i1 then SOME r1
          else
            let val rPhase = ZnStar.charEvalRat (gN, chiN, p) in
              if rPhase = r0 then SOME r1
              else if rPhase = Rational.make (i1, i2) then SOME (Rational.fromInt ~1)
              else NONE
            end
        else NONE
      val localCharOpt =
        if c > 0 andalso cChi = c then
          let
            val (gPrim, chiPrim) = ZnStar.charToPrimitive (gN, chiN)
          in
            SOME (LocalGalRep.fromDirichletCharAtPrime (p, gPrim, chiPrim))
          end
        else NONE
      val cmDiscOpt = ModForm.isCm form
      (* When c >= 2 and cChi < c, test quadratic twists by p-power discriminants to determine
         minimalTwistLevel and self-twist ramified supercuspidal behavior! *)
      val (minTwLevOpt, selfTwistRam) =
        if c >= 2 andalso cChi < c then
          let
            val quadDiscs =
              if p = i2 then [IntInf.fromInt ~4, IntInf.fromInt 8, IntInf.fromInt ~8]
              else
                let val pStar = if IntInf.mod (p, i4) = i1 then p else IntInf.~ p in
                  [pStar]
                end
            fun testTwists ([], bestLev, selfRam) = (SOME bestLev, selfRam)
              | testTwists (dQ :: ds, bestLev, selfRam) =
                  let
                    val twF = ModForm.twist (form, dQ)
                    val isSelf = ModForm.isEqual (twF, form)
                    val ({level = twLevInt, ...}, _) = ModForm.params twF
                    val twLev = IntInf.fromInt twLevInt
                    val best' = if IntInf.< (twLev, bestLev) then twLev else bestLev
                  in
                    testTwists (ds, best', selfRam orelse isSelf)
                  end
          in
            testTwists (quadDiscs, lev, false)
          end
        else (NONE, false)
      val alSignOpt =
        if c = 1 andalso cChi = 0 andalso degF <= 1 then
          let
            val eigs = ModForm.atkinEigenvalues (space, pInt)
          in
            case eigs of
              [v] =>
                if Vector.length v > 0 then
                  let val re = ComplexBall.re (Vector.sub (v, 0)) in
                    if RealBall.isPositive re then SOME 1
                    else if RealBall.isNegative re then SOME ~1
                    else NONE
                  end
                else NONE
            | _ => NONE
          end
        else NONE
      val data : newform_data = {
        prime = p, level = lev, weight = k,
        nebentypusConductor = nCond, ap = apRat,
        apCharPoly = apCharOpt, atkinLehnerSign = alSignOpt,
        minimalTwistLevel = minTwLevOpt
      }
    in
      classifyLocal (data, chiAtPOpt, localCharOpt, cmDiscOpt, selfTwistRam)
    end

  (* ---- Predicates and invariants ---- *)

  fun prime (pi : t) : IntInf.int = #p pi
  fun kind (pi : t) : rep_kind = #repKind pi
  fun supercuspidalKind (pi : t) : supercuspidal_kind option = #scKind pi
  fun conductorExponent (pi : t) : int = #condExp pi
  fun centralCharacterConductor (pi : t) : int = #centCond pi
  fun isUnramified (pi : t) : bool = #condExp pi = 0
  fun isPrincipalSeries (pi : t) : bool = #repKind pi = PrincipalSeries
  fun isSpecial (pi : t) : bool = #repKind pi = Special
  fun isSteinberg (pi : t) : bool = #repKind pi = Special andalso #condExp pi = 1
  fun isSupercuspidal (pi : t) : bool = #repKind pi = Supercuspidal
  fun isTempered (pi : t) : bool = #tempered pi
  fun isMinimal (pi : t) : bool = #condExp pi = #minTwistCond pi
  fun minimalTwistConductor (pi : t) : int = #minTwistCond pi
  fun hasNonzeroMonodromy (pi : t) : bool = #repKind pi = Special
  fun eulerFactor (pi : t) : RatPoly.t = #euler pi
  fun localRootNumber (prec : int) (pi : t) : ComplexBall.t option =
    Option.map (fn f => f prec) (#rootNumFn pi)
  fun weilDeligne (pi : t) : LocalGalRep.rep option = #wdOpt pi
  fun toString (pi : t) : string = #desc pi
end
