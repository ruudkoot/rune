(* Caruso-Roe-Vaccon `p`-adic slope rings `S^nu` of power series over `Q_p`
   converging on the closed disc `v_p(x) >= nu`, with Gauss valuation `v_nu`,
   slope-`nu` Newton polygons, Weierstrass preparation (`f = u * P`),
   Weierstrass division (`g = q * f + r`), Hensel factorization, and `RingCtx`
   adapters.

   Implements: SLOPE_RING *)

structure SlopeRing :> SLOPE_RING =
struct
  type ring = {
    p : IntInf.int,
    qp : Padic.field,
    slope : Rational.t,
    defPrec : int
  }

  type elt = {
    absPrec : Rational.t,
    coeffs : Padic.t vector
  }

  type weierstrass_prep = {
    unit : elt,
    distPoly : Padic.t PolyCtx.poly,
    degree : int
  }

  type weierstrass_div = {
    quot : elt,
    rem : Padic.t PolyCtx.poly
  }

  type slope_factor = {
    unit : elt,
    factors : (Padic.t PolyCtx.poly * int) list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Rational ceiling/floor helpers ---- *)

  fun ceilRat (q : Rational.t) : int =
    let
      val n = Rational.num q
      val d = Rational.den q
    in
      if IntInf.>= (n, zeroI) then
        IntInf.toInt (IntInf.quot (IntInf.+ (n, IntInf.- (d, oneI)), d))
      else
        IntInf.toInt (IntInf.quot (n, d))
    end

  fun floorRat (q : Rational.t) : int =
    let
      val n = Rational.num q
      val d = Rational.den q
    in
      if IntInf.>= (n, zeroI) then
        IntInf.toInt (IntInf.quot (n, d))
      else
        IntInf.toInt (IntInf.~ (IntInf.quot (IntInf.+ (IntInf.~ n, IntInf.- (d, oneI)), d)))
    end

  fun minRat (a : Rational.t, b : Rational.t) : Rational.t =
    if Rational.<= (a, b) then a else b

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun termVal (r : ring, c : Padic.t, idx : int) : Rational.t =
    Rational.+ (Rational.fromInt (Padic.valuation c),
                Rational.* (Rational.fromInt idx, #slope r))

  fun termAbsPrec (r : ring, c : Padic.t, idx : int) : Rational.t =
    let
      val cpAbs = Padic.valuation c + Padic.relPrec c
    in
      Rational.+ (Rational.fromInt cpAbs, Rational.* (Rational.fromInt idx, #slope r))
    end

  (* Canonicalize a coefficient vector modulo v_nu >= absP *)
  fun normalize (r : ring, cs : Padic.t vector, absP : Rational.t) : elt =
    let
      val qp = #qp r
      val nu = #slope r
      val len = Vector.length cs
      (* Effective absPrec cannot exceed any coefficient's individual absPrec *)
      fun findEff (i, cur) =
        if i >= len then cur
        else
          let
            val ci = Vector.sub (cs, i)
            val ti = termAbsPrec (r, ci, i)
          in
            findEff (i + 1, minRat (cur, ti))
          end
      val effAbs = findEff (0, absP)
      fun cleanCoeff (i : int, ci : Padic.t) : Padic.t =
        let
          val cutP = ceilRat (Rational.- (effAbs, Rational.* (Rational.fromInt i, nu)))
        in
          if Padic.isZero ci then Padic.zero (qp, cutP)
          else
            let
              val vi = Padic.valuation ci
            in
              if vi >= cutP then Padic.zero (qp, cutP)
              else
                let
                  val needRel = cutP - vi
                  val curRel = Padic.relPrec ci
                in
                  if curRel <= needRel then ci
                  else Padic.changePrec (qp, ci, needRel)
                end
            end
        end
      val cleaned = Vector.tabulate (len, fn i => cleanCoeff (i, Vector.sub (cs, i)))
      fun lastNz i =
        if i < 0 then ~1
        else if Padic.isZero (Vector.sub (cleaned, i)) then lastNz (i - 1)
        else i
      val d = lastNz (len - 1)
      val trimmed =
        if d < 0 then Vector.fromList []
        else Vector.tabulate (d + 1, fn i => Vector.sub (cleaned, i))
    in
      {absPrec = effAbs, coeffs = trimmed}
    end

  (* ---- Ring construction and inspection ---- *)

  fun make (p : IntInf.int, slope : Rational.t, defPrec : int) : ring =
    let
      val qp = Padic.makeField p
      val () =
        if defPrec < 1 then
          MathError.raiseError (MathError.Precision, "SlopeRing.make",
            "defaultPrec must be >= 1")
        else ()
    in
      {p = p, qp = qp, slope = slope, defPrec = defPrec}
    end

  fun prime (r : ring) : IntInf.int = #p r
  fun baseField (r : ring) : Padic.field = #qp r
  fun slope (r : ring) : Rational.t = #slope r
  fun defaultPrec (r : ring) : int = #defPrec r

  (* ---- Element construction and inspection ---- *)

  fun zero (_ : ring, absP : Rational.t) : elt =
    {absPrec = absP, coeffs = Vector.fromList []}

  fun one (r : ring) : elt =
    let
      val dp = #defPrec r
    in
      {absPrec = Rational.fromInt dp,
       coeffs = Vector.fromList [Padic.fromInt (#qp r, oneI, dp)]}
    end

  fun var (r : ring) : elt =
    let
      val qp = #qp r
      val nu = #slope r
      val dp = #defPrec r
      val absP = Rational.+ (nu, Rational.fromInt dp)
    in
      normalize (r, Vector.fromList [Padic.zero (qp, ceilRat absP), Padic.fromInt (qp, oneI, dp)], absP)
    end

  fun const (r : ring, c : Padic.t) : elt =
    let
      val absP = Rational.fromInt (Padic.valuation c + Padic.relPrec c)
    in
      normalize (r, Vector.fromList [c], absP)
    end

  fun fromPadicPoly (r : ring, poly : Padic.t PolyCtx.poly, absP : Rational.t) : elt =
    normalize (r, poly, absP)

  fun fromCoeffs (r : ring, cs : Padic.t vector, absP : Rational.t) : elt =
    normalize (r, cs, absP)

  fun fromRatPoly (r : ring, poly : RatPoly.t, relPrec : int) : elt =
    if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "SlopeRing.fromRatPoly",
        "relPrec must be >= 1")
    else if RatPoly.isZero poly then
      zero (r, Rational.fromInt relPrec)
    else
      let
        val qp = #qp r
        val nu = #slope r
        val d = RatPoly.degree poly
        (* Compute exact Gauss valuation of poly *)
        fun findMinV (i, best) =
          if i > d then best
          else
            let val ci = RatPoly.coeff (poly, i)
            in
              if Rational.isZero ci then findMinV (i + 1, best)
              else
                let
                  val vi = Padic.valuation (Padic.fromRat (qp, ci, 1))
                  val ti = Rational.+ (Rational.fromInt vi, Rational.* (Rational.fromInt i, nu))
                in
                  case best of
                    NONE => findMinV (i + 1, SOME ti)
                  | SOME b => findMinV (i + 1, SOME (minRat (ti, b)))
                end
            end
        val minV = Option.valOf (findMinV (0, NONE))
        val absP = Rational.+ (minV, Rational.fromInt relPrec)
        val cs = Vector.tabulate (d + 1, fn i =>
          let
            val ci = RatPoly.coeff (poly, i)
            val cutP = ceilRat (Rational.- (absP, Rational.* (Rational.fromInt i, nu)))
          in
            if Rational.isZero ci then Padic.zero (qp, cutP)
            else
              let
                val vi = Padic.valuation (Padic.fromRat (qp, ci, 1))
                val need = cutP - vi
              in
                if need <= 0 then Padic.zero (qp, cutP)
                else Padic.fromRat (qp, ci, need)
              end
          end)
      in
        normalize (r, cs, absP)
      end

  fun fromIntPoly (r : ring, poly : IntPoly.t, relPrec : int) : elt =
    fromRatPoly (r, RatPoly.fromIntPoly poly, relPrec)

  fun toCoeffs (f : elt) : Padic.t vector = #coeffs f
  fun absPrec (f : elt) : Rational.t = #absPrec f
  fun isZero (f : elt) : bool = Vector.length (#coeffs f) = 0

  fun coeff (r : ring, f : elt, n : int) : Padic.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SlopeRing.coeff",
        "coefficient index must be >= 0")
    else
      let
        val cs = #coeffs f
      in
        if n < Vector.length cs then Vector.sub (cs, n)
        else
          let
            val cutP = ceilRat (Rational.- (#absPrec f, Rational.* (Rational.fromInt n, #slope r)))
          in
            Padic.zero (#qp r, cutP)
          end
      end

  fun gaussVal (r : ring, f : elt) : Rational.t option =
    let
      val cs = #coeffs f
      val len = Vector.length cs
      fun go (i, best) =
        if i >= len then best
        else
          let val ci = Vector.sub (cs, i)
          in
            if Padic.isZero ci then go (i + 1, best)
            else
              let val ti = termVal (r, ci, i)
              in
                case best of
                  NONE => go (i + 1, SOME ti)
                | SOME b => go (i + 1, SOME (minRat (ti, b)))
              end
          end
    in
      go (0, NONE)
    end

  fun weierstrassDegree (r : ring, f : elt) : int =
    case gaussVal (r, f) of
      NONE => ~1
    | SOME vf =>
        let
          val cs = #coeffs f
          val len = Vector.length cs
          fun go (i, bestD) =
            if i >= len then bestD
            else
              let val ci = Vector.sub (cs, i)
              in
                if not (Padic.isZero ci) andalso Rational.compare (termVal (r, ci, i), vf) = EQUAL then
                  go (i + 1, i)
                else
                  go (i + 1, bestD)
              end
        in
          go (0, ~1)
        end

  fun isUnit (r : ring, f : elt) : bool = weierstrassDegree (r, f) = 0

  fun changePrec (r : ring, f : elt, newAbsPrec : Rational.t) : elt =
    let
      val qp = #qp r
      val nu = #slope r
      val cs = #coeffs f
      val len = Vector.length cs
      val lifted = Vector.tabulate (len, fn i =>
        let
          val ci = Vector.sub (cs, i)
          val cutP = ceilRat (Rational.- (newAbsPrec, Rational.* (Rational.fromInt i, nu)))
        in
          if Padic.isZero ci then Padic.zero (qp, cutP)
          else
            let
              val vi = Padic.valuation ci
              val need = cutP - vi
            in
              if need <= 0 then Padic.zero (qp, cutP)
              else Padic.changePrec (qp, ci, need)
            end
        end)
    in
      normalize (r, lifted, newAbsPrec)
    end

  (* ---- Arithmetic ---- *)

  fun neg (r : ring, a : elt) : elt =
    {absPrec = #absPrec a, coeffs = Vector.map (fn c => Padic.neg (#qp r, c)) (#coeffs a)}

  fun add (r : ring, a : elt, b : elt) : elt =
    let
      val qp = #qp r
      val nu = #slope r
      val absP = minRat (#absPrec a, #absPrec b)
      val ca = #coeffs a
      val cb = #coeffs b
      val la = Vector.length ca
      val lb = Vector.length cb
      val len = Int.max (la, lb)
      fun get (v, l, i) =
        if i < l then Vector.sub (v, i)
        else Padic.zero (qp, ceilRat (Rational.- (absP, Rational.* (Rational.fromInt i, nu))))
      val raw = Vector.tabulate (len, fn i => Padic.add (qp, get (ca, la, i), get (cb, lb, i)))
    in
      normalize (r, raw, absP)
    end

  fun sub (r : ring, a : elt, b : elt) : elt = add (r, a, neg (r, b))

  fun equalToPrec (r : ring, a : elt, b : elt, targetAbs : Rational.t) : bool =
    let
      val d = sub (r, a, b)
    in
      case gaussVal (r, d) of
        NONE => Rational.>= (#absPrec d, targetAbs)
      | SOME vd => Rational.>= (vd, targetAbs)
    end

  fun scale (r : ring, c : Padic.t, a : elt) : elt =
    let
      val qp = #qp r
      val vc = Rational.fromInt (Padic.valuation c)
      val ac = Rational.fromInt (Padic.valuation c + Padic.relPrec c)
    in
      case gaussVal (r, a) of
        NONE => zero (r, Rational.+ (vc, #absPrec a))
      | SOME va =>
          let
            val absP = minRat (Rational.+ (vc, #absPrec a), Rational.+ (ac, va))
          in
            if Padic.isZero c then zero (r, absP)
            else normalize (r, Vector.map (fn ai => Padic.mul (qp, c, ai)) (#coeffs a), absP)
          end
    end

  fun mul (r : ring, a : elt, b : elt) : elt =
    let
      val qp = #qp r
      val nu = #slope r
    in
      case (gaussVal (r, a), gaussVal (r, b)) of
        (NONE, _) => zero (r, Rational.+ (#absPrec a, case gaussVal (r, b) of NONE => #absPrec b | SOME vb => vb))
      | (_, NONE) => zero (r, Rational.+ (Option.valOf (gaussVal (r, a)), #absPrec b))
      | (SOME va, SOME vb) =>
          let
            val absP = minRat (Rational.+ (va, #absPrec b), Rational.+ (vb, #absPrec a))
            val ca = #coeffs a
            val cb = #coeffs b
            val la = Vector.length ca
            val lb = Vector.length cb
            val len = la + lb - 1
            val acc = Array.tabulate (len, fn k =>
              Padic.zero (qp, ceilRat (Rational.- (absP, Rational.* (Rational.fromInt k, nu))) + 2))
            fun outer i =
              if i >= la then ()
              else
                let val ai = Vector.sub (ca, i)
                in
                  if Padic.isZero ai then outer (i + 1)
                  else
                    let
                      val vai = termVal (r, ai, i)
                      fun inner j =
                        if j >= lb then ()
                        else
                          let val bj = Vector.sub (cb, j)
                          in
                            if Padic.isZero bj then inner (j + 1)
                            else
                              let
                                val termV = Rational.+ (vai, termVal (r, bj, j))
                              in
                                if Rational.>= (termV, absP) then inner (j + 1)
                                else
                                  let
                                    val k = i + j
                                    val prod = Padic.mul (qp, ai, bj)
                                  in
                                    Array.update (acc, k, Padic.add (qp, Array.sub (acc, k), prod));
                                    inner (j + 1)
                                  end
                              end
                          end
                    in
                      inner 0;
                      outer (i + 1)
                    end
                end
            val () = outer 0
          in
            normalize (r, Array.vector acc, absP)
          end
    end

  (* Invert a unit in S^nu via quadratic Newton iteration u_{k+1} = u_k * (2 - a * u_k) *)
  fun inv (r : ring, a : elt) : elt =
    if not (isUnit (r, a)) then
      MathError.raiseError (MathError.DivByZero, "SlopeRing.inv",
        "element is not a unit in slope ring S^nu (Weierstrass degree <> 0)")
    else
      let
        val qp = #qp r
        val a0 = Vector.sub (#coeffs a, 0)
        val va = Rational.fromInt (Padic.valuation a0)
        val relTarget = Rational.- (#absPrec a, va)
        val outAbs = Rational.- (relTarget, va)
        val invA0 = Padic.inv (qp, a0)
        val a0InvElt = normalize (r, Vector.fromList [invA0], outAbs)
        val twoRel = ceilRat relTarget + 2
        val twoElt = normalize (r, Vector.fromList [Padic.fromInt (qp, IntInf.fromInt 2, Int.max (1, twoRel))],
                                Rational.fromInt (Int.max (1, twoRel)))
        val oneElt = normalize (r, Vector.fromList [Padic.fromInt (qp, oneI, Int.max (1, twoRel))],
                                Rational.fromInt (Int.max (1, twoRel)))
        fun newton (u : elt, iter : int) : elt =
          if iter > 60 then changePrec (r, u, outAbs)
          else
            let
              val au = mul (r, a, u)
              val err = sub (r, oneElt, au)
            in
              case gaussVal (r, err) of
                NONE => changePrec (r, u, outAbs)
              | SOME ve =>
                  if Rational.>= (ve, relTarget) then changePrec (r, u, outAbs)
                  else
                    let
                      val twoMinusAu = sub (r, twoElt, au)
                      val uNext = changePrec (r, mul (r, u, twoMinusAu), outAbs)
                    in
                      newton (uNext, iter + 1)
                    end
            end
      in
        newton (a0InvElt, 0)
      end

  fun pow (r : ring, a : elt, n : int) : elt =
    if n = 0 then one r
    else if n < 0 then pow (r, inv (r, a), ~n)
    else
      let
        fun go (base, k, acc) =
          if k <= 0 then acc
          else
            let val acc' = if k mod 2 = 1 then mul (r, acc, base) else acc
            in go (mul (r, base, base), k div 2, acc') end
      in
        go (a, n, one r)
      end

  fun deriv (r : ring, a : elt) : elt =
    let
      val qp = #qp r
      val nu = #slope r
      val cs = #coeffs a
      val len = Vector.length cs
      val outAbs = Rational.- (#absPrec a, nu)
    in
      if len <= 1 then zero (r, outAbs)
      else
        let
          val raw = Vector.tabulate (len - 1, fn i =>
            let
              val cNext = Vector.sub (cs, i + 1)
              val rp = Int.max (1, Padic.relPrec cNext + 2)
            in
              Padic.mul (qp, Padic.fromInt (qp, IntInf.fromInt (i + 1), rp), cNext)
            end)
        in
          normalize (r, raw, outAbs)
        end
    end

  fun eval (r : ring, f : elt, x : Padic.t) : Padic.t =
    let
      val qp = #qp r
      val nu = #slope r
      val () =
        if not (Padic.isZero x) andalso Rational.< (Rational.fromInt (Padic.valuation x), nu) then
          MathError.raiseError (MathError.Domain, "SlopeRing.eval",
            "evaluation point lies outside convergence disc v_p(x) >= nu")
        else ()
      val cs = #coeffs f
      val len = Vector.length cs
      val cutP = ceilRat (#absPrec f)
    in
      if len = 0 then Padic.zero (qp, cutP)
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else horner (i - 1, Padic.add (qp, Padic.mul (qp, acc, x), Vector.sub (cs, i)))
        in
          horner (len - 2, Vector.sub (cs, len - 1))
        end
    end

  (* ---- Newton polygons ---- *)

  fun newtonPolygon (_ : ring, f : elt) : NewtonPoly.polygon =
    let
      val cs = #coeffs f
      val len = Vector.length cs
      fun collect (i, acc) =
        if i >= len then List.rev acc
        else
          let val ci = Vector.sub (cs, i)
          in
            if Padic.isZero ci then collect (i + 1, acc)
            else collect (i + 1, (i, Padic.valuation ci) :: acc)
          end
    in
      NewtonPoly.fromIntPoints (collect (0, []))
    end

  fun slopesInDisc (r : ring, f : elt) : (Rational.t * int) list =
    let
      val np = newtonPolygon (r, f)
      val negNu = Rational.~ (#slope r)
      val faces = NewtonPoly.faces np
    in
      List.mapPartial (fn face =>
        if Rational.<= (#slope face, negNu) then
          let
            val mult = IntInf.toInt (Rational.num (Rational.- (#1 (#right face), #1 (#left face))))
          in
            SOME (#slope face, mult)
          end
        else NONE) faces
    end

  (* ---- Weierstrass division and preparation ---- *)

  (* Exact polynomial division of h by fLe (deg fLe = d, leading coeff fLe[d] nonzero) in Q_p[x] *)
  fun polyDivRemQp (r : ring, h : Padic.t vector, fLe : Padic.t vector, d : int,
                    absRem : Rational.t) : Padic.t vector * Padic.t vector =
    let
      val qp = #qp r
      val nu = #slope r
      val lenH = Vector.length h
      val fd = Vector.sub (fLe, d)
      val fdInv = Padic.inv (qp, fd)
    in
      if lenH <= d then
        (Vector.fromList [], h)
      else
        let
          val rem = Array.tabulate (lenH, fn i => Vector.sub (h, i))
          val qArr = Array.tabulate (lenH - d, fn i =>
            Padic.zero (qp, ceilRat (Rational.- (absRem, Rational.* (Rational.fromInt (i + d), nu))) + 2))
          fun step m =
            if m < d then ()
            else
              let
                val hm = Array.sub (rem, m)
              in
                if Padic.isZero hm then step (m - 1)
                else
                  let
                    val qCoeff = Padic.mul (qp, hm, fdInv)
                    val sh = m - d
                    val () = Array.update (qArr, sh, qCoeff)
                    fun subJ j =
                      if j > d then ()
                      else
                        let
                          val idx = sh + j
                          val prod = Padic.mul (qp, qCoeff, Vector.sub (fLe, j))
                        in
                          Array.update (rem, idx, Padic.sub (qp, Array.sub (rem, idx), prod));
                          subJ (j + 1)
                        end
                  in
                    subJ 0;
                    Array.update (rem, m,
                      Padic.zero (qp, ceilRat (Rational.- (absRem, Rational.* (Rational.fromInt m, nu)))));
                    step (m - 1)
                  end
              end
          val () = step (lenH - 1)
          val rVec = Vector.tabulate (d, fn i => Array.sub (rem, i))
        in
          (Array.vector qArr, rVec)
        end
    end

  fun weierstrassDiv (r : ring, g : elt, f : elt) : weierstrass_div =
    case gaussVal (r, f) of
      NONE =>
        MathError.raiseError (MathError.DivByZero, "SlopeRing.weierstrassDiv",
          "Weierstrass division by zero")
    | SOME vf =>
        let
          val qp = #qp r
          val nu = #slope r
          val d = weierstrassDegree (r, f)
          val fRel = Rational.- (#absPrec f, vf)
          val targetRemAbs =
            case gaussVal (r, g) of
              NONE => #absPrec g
            | SOME vg => minRat (#absPrec g, Rational.+ (vg, fRel))
          val targetQuotAbs = Rational.- (targetRemAbs, vf)
          val cf = #coeffs f
          val lf = Vector.length cf
          val fLe = Vector.tabulate (d + 1, fn i => Vector.sub (cf, i))
          val fGtVec =
            if lf <= d + 1 then Vector.fromList []
            else
              Vector.tabulate (lf, fn i =>
                if i <= d then Padic.zero (qp, ceilRat (Rational.- (#absPrec f, Rational.* (Rational.fromInt i, nu))))
                else Vector.sub (cf, i))
          val fGt = normalize (r, fGtVec, #absPrec f)

          fun loop (h : elt, qAcc : elt, rAcc : elt, iters : int) : elt * elt =
            if isZero h orelse iters > 500 then (qAcc, rAcc)
            else
              case gaussVal (r, h) of
                NONE => (qAcc, rAcc)
              | SOME vh =>
                  if Rational.>= (vh, targetRemAbs) then (qAcc, rAcc)
                  else
                    let
                      val (qkVec, rkVec) = polyDivRemQp (r, #coeffs h, fLe, d, targetRemAbs)
                      val qk = normalize (r, qkVec, targetQuotAbs)
                      val rk = normalize (r, rkVec, targetRemAbs)
                      val qNext = add (r, qAcc, qk)
                      val rNext = add (r, rAcc, rk)
                      val hNext =
                        if isZero fGt orelse isZero qk then zero (r, targetRemAbs)
                        else changePrec (r, neg (r, mul (r, qk, fGt)), targetRemAbs)
                    in
                      loop (hNext, qNext, rNext, iters + 1)
                    end

          val (qFin, rFin) = loop (changePrec (r, g, targetRemAbs),
                                   zero (r, targetQuotAbs),
                                   zero (r, targetRemAbs), 0)
          val rPoly =
            let
              val rc = #coeffs rFin
              val lenR = Int.min (d, Vector.length rc)
              fun lastNz i =
                if i < 0 then ~1
                else if Padic.isZero (Vector.sub (rc, i)) then lastNz (i - 1)
                else i
              val dr = lastNz (lenR - 1)
            in
              if dr < 0 then Vector.fromList []
              else Vector.tabulate (dr + 1, fn i => Vector.sub (rc, i))
            end
        in
          {quot = changePrec (r, qFin, targetQuotAbs), rem = rPoly}
        end

  fun weierstrassPrep (r : ring, f : elt) : weierstrass_prep =
    case gaussVal (r, f) of
      NONE =>
        MathError.raiseError (MathError.DivByZero, "SlopeRing.weierstrassPrep",
          "Weierstrass preparation requires nonzero series")
    | SOME vf =>
        let
          val qp = #qp r
          val nu = #slope r
          val d = weierstrassDegree (r, f)
          val fRel = Rational.- (#absPrec f, vf)
          val dNu = Rational.* (Rational.fromInt d, nu)
          val polyAbs = Rational.+ (dNu, fRel)
          val relDigits = Int.max (1, ceilRat fRel + 2)
        in
          if d = 0 then
            {
              unit = f,
              distPoly = Vector.fromList [Padic.fromInt (qp, oneI, relDigits)],
              degree = 0
            }
          else
            let
              val xD = normalize (r, Vector.tabulate (d + 1, fn i =>
                if i = d then Padic.fromInt (qp, oneI, relDigits)
                else Padic.zero (qp, ceilRat (Rational.- (polyAbs, Rational.* (Rational.fromInt i, nu))) + 2)),
                polyAbs)
              val {quot = q, rem = remP} = weierstrassDiv (r, xD, f)
              val u = inv (r, q)
              val distPoly = Vector.tabulate (d + 1, fn i =>
                if i = d then Padic.fromInt (qp, oneI, Int.max (1, ceilRat fRel))
                else if i < Vector.length remP then Padic.neg (qp, Vector.sub (remP, i))
                else Padic.zero (qp, ceilRat (Rational.- (polyAbs, Rational.* (Rational.fromInt i, nu)))))
            in
              {unit = u, distPoly = distPoly, degree = d}
            end
        end

  (* ---- Factorization and roots in S^nu ---- *)

  fun factor (r : ring, f : elt) : slope_factor =
    let
      val {unit, distPoly, degree = d} = weierstrassPrep (r, f)
    in
      if d = 0 then {unit = unit, factors = []}
      else
        let
          val qp = #qp r
          val p = #p r
          val nu = #slope r
          val vf = Option.valOf (gaussVal (r, f))
          val relDigits = Int.max (1, ceilRat (Rational.- (#absPrec f, vf)))
          (* Scale X = p^s * Y where s = floor(nu) so all roots have v_p(Y) >= 0 (monic Z_p[Y]) *)
          val s = floorRat nu
          val pScale = Padic.fromInt (qp, p, relDigits + 4)
          val scaledRat = Vector.tabulate (d + 1, fn i =>
            if i = d then Rational.one
            else
              let
                val ci = Vector.sub (distPoly, i)
                val sh = ~(s * (d - i))
                val cSh =
                  if sh = 0 then ci
                  else Padic.mul (qp, ci, Padic.pow (qp, pScale, IntInf.fromInt sh))
              in
                Padic.lift (qp, cSh)
              end)
          val rPoly = RatPoly.fromCoeffs scaledRat
          val (zPoly, _) = RatPoly.clearDenom rPoly
          val facsY = PadicPoly.factorPadic (qp, zPoly, relDigits + 4)

          (* Unscale Y = p^{-s} * X and make monic *)
          fun unscaleFactor (fp : Padic.t PolyCtx.poly, mult : int) : Padic.t PolyCtx.poly * int =
            let
              val df = Vector.length fp - 1
              val leadInv = Padic.inv (qp, Vector.sub (fp, df))
              val raw = Vector.tabulate (df + 1, fn i =>
                if i = df then Padic.fromInt (qp, oneI, relDigits)
                else
                  let
                    val ci = Padic.mul (qp, Vector.sub (fp, i), leadInv)
                    val sh = s * (df - i)
                    val cOut =
                      if sh = 0 then ci
                      else Padic.mul (qp, ci, Padic.pow (qp, pScale, IntInf.fromInt sh))
                    val cutP = ceilRat (Rational.- (Rational.+ (Rational.* (Rational.fromInt df, nu),
                                                                Rational.fromInt relDigits),
                                                    Rational.* (Rational.fromInt i, nu)))
                  in
                    if Padic.isZero cOut orelse Padic.valuation cOut >= cutP then
                      Padic.zero (qp, cutP)
                    else
                      let val need = cutP - Padic.valuation cOut
                      in if Padic.relPrec cOut <= need then cOut else Padic.changePrec (qp, cOut, need) end
                  end)
            in
              (raw, mult)
            end
        in
          {unit = unit, factors = List.map unscaleFactor facsY}
        end
    end

  fun roots (r : ring, f : elt) : Padic.t list =
    let
      val {factors, ...} = factor (r, f)
      val qp = #qp r
    in
      List.mapPartial (fn (fp, _) =>
        if Vector.length fp = 2 then
          SOME (Padic.neg (qp, Padic.divF (qp, Vector.sub (fp, 0), Vector.sub (fp, 1))))
        else NONE) factors
    end

  (* ---- Formatting and RingCtx adapter ---- *)

  fun toString (r : ring, f : elt) : string =
    let
      val qp = #qp r
      val cs = #coeffs f
      val len = Vector.length cs
      fun collect (i, acc) =
        if i >= len then List.rev acc
        else
          let val ci = Vector.sub (cs, i)
          in
            if Padic.isZero ci then collect (i + 1, acc)
            else
              let
                val cStr = "(" ^ Padic.toString (qp, ci) ^ ")"
                val term =
                  if i = 0 then cStr
                  else if i = 1 then cStr ^ "*x"
                  else cStr ^ "*x^" ^ Int.toString i
              in
                collect (i + 1, term :: acc)
              end
          end
      val terms = collect (0, [])
      val oTerm = "O(I_" ^ Rational.toString (#absPrec f) ^ ")"
    in
      String.concatWith " + " (terms @ [oTerm])
    end

  fun ringCtx (r : ring) : elt RingCtx.ring_ctx =
    let
      val dp = #defPrec r
      val qp = #qp r
      fun cmpElt (a : elt, b : elt) : order =
        case Rational.compare (#absPrec a, #absPrec b) of
          EQUAL =>
            let
              val ca = #coeffs a
              val cb = #coeffs b
            in
              case Int.compare (Vector.length ca, Vector.length cb) of
                EQUAL =>
                  let
                    fun go i =
                      if i >= Vector.length ca then EQUAL
                      else
                        let
                          val va = Vector.sub (ca, i)
                          val vb = Vector.sub (cb, i)
                        in
                          case Int.compare (Padic.valuation va, Padic.valuation vb) of
                            EQUAL => go (i + 1)
                          | ord => ord
                        end
                  in
                    go 0
                  end
              | ord => ord
            end
        | ord => ord
    in
      {
        name = "S^(" ^ Rational.toString (#slope r) ^ ")(Q_" ^ IntInf.toString (#p r) ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = zero (r, Rational.fromInt dp),
        one = one r,
        isZero = isZero,
        equal = fn (a, b) => isZero (sub (r, a, b)),
        compare = cmpElt,
        toString = fn x => toString (r, x),
        add = fn (a, b) => add (r, a, b),
        sub = fn (a, b) => sub (r, a, b),
        neg = fn a => neg (r, a),
        mul = fn (a, b) => mul (r, a, b),
        fromInt = fn n => const (r, Padic.fromInt (qp, n, dp)),
        invOpt = fn a => if isUnit (r, a) then SOME (inv (r, a)) else NONE
      }
    end
end
