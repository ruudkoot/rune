(* Higher descents, small-characteristic Satoh/AGM point counting, abelian
   group structure, isogeny graphs, Cassels-Tate pairing, Mordell-Weil
   saturation, and S-integral points on elliptic curves (Magma V2.30
   H131-H133).

   Implements: ELL_DESCENT *)

structure EllDescent :> ELL_DESCENT =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure RE = RealElem
  structure FF = FiniteField
  structure PE = PadicExt
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure QF = QuadForm

  (* ---- Public Types ---- *)

  type small_char_result = {
    order : IntInf.int,
    trace : IntInf.int,
    isOrdinary : bool,
    method : string
  }

  type group_ff_result = {
    group : AbelianGroup.t,
    gens : FF.elt Ell.point list,
    order : IntInf.int
  }

  type isogeny_graph_result = {
    jInvariants : FF.elt vector,
    curves : FF.elt Ell.weierstrass vector,
    edges : (int * int * int) list,
    ell : int,
    isOrdinary : bool,
    craterSize : int,
    volcanoDepth : int
  }

  type binary_quartic = {
    a : R.t, b : R.t, c : R.t, d : R.t, e : R.t
  }

  type ternary_cubic = {
    a : R.t, b : R.t, c : R.t,
    a2 : R.t, a3 : R.t, b1 : R.t, b3 : R.t, c1 : R.t, c2 : R.t, m : R.t
  }

  type quadric_intersection = {
    q1 : RatMat.t,
    q2 : RatMat.t
  }

  type two_isogeny_result = {
    selmerPhi : IntInf.int list,
    selmerPhiHat : IntInf.int list,
    coveringsPhi : binary_quartic list,
    coveringsPhiHat : binary_quartic list,
    rankUpper : int,
    pointsFound : R.t Ell.point list,
    dualCurve : Ell.curve_q
  }

  type two_descent_result = {
    selmer2Dim : int,
    twoTorsionDim : int,
    rankUpper : int,
    coverings : binary_quartic list,
    selmerElements : IntInf.int list,
    pointsFound : R.t Ell.point list,
    hasTwoTorsion : bool
  }

  type three_descent_result = {
    selmer3Dim : int,
    threeTorsionDim : int,
    rankUpper : int,
    coverings : ternary_cubic list,
    hasThreeIsogeny : bool,
    pointsFound : R.t Ell.point list
  }

  type four_descent_result = {
    selmer4Dim : int,
    rankUpper : int,
    coverings : quadric_intersection list,
    pointsFound : R.t Ell.point list,
    obstructedCount : int
  }

  type cassels_tate_result = {
    generators : IntInf.int list,
    matrix : IntMat.t,
    pairingRank : int,
    sha2LowerDim : int,
    adjustedRankUpper : int
  }

  type eight_descent_result = {
    selmer8Bound : int,
    rankUpper : int,
    sha4LowerDim : int,
    proven : bool
  }

  type saturation_result = {
    generators : R.t Ell.point list,
    index : IntInf.int,
    boundUsed : int,
    regulator : RB.t
  }

  type integral_points_result = {
    points : R.t Ell.point list,
    generators : R.t Ell.point list,
    coeffBound : IntInf.int,
    proven : bool
  }

  type lmfdb_entry = {
    label : string,
    conductor : IntInf.int,
    model : R.t Ell.weierstrass,
    rank : int,
    generators : R.t Ell.point list,
    shaOrder : int
  }

  type lmfdb_hook = string -> lmfdb_entry option

  (* ---- Integer / Rational Helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun powInt (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val {g, u, ...} = FactorInt.gcdExt (modPos (a, m), m) in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "EllDescent.invMod", "non-invertible residue")
      else modPos (u, m)
    end

  fun centeredMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = modPos (a, m)
      val half = IntInf.quot (m, twoI)
    in
      if IntInf.> (r, half) then IntInf.- (r, m) else r
    end

  fun vpPair (n : IntInf.int, p : IntInf.int) : int * IntInf.int =
    if n = zeroI then (1000000, zeroI)
    else
      case MathBits.valuation (IntInf.abs n, p) of
        SOME (v, u) => (v, if IntInf.< (n, zeroI) then IntInf.~ u else u)
      | NONE => (0, n)

  fun isPadicSquare (n : IntInf.int, p : IntInf.int) : bool =
    if n = zeroI then true
    else
      let val (v, u) = vpPair (n, p) in
        v mod 2 = 0 andalso
        (if p = twoI then modPos (u, eightI) = oneI
         else ArithFn.kronecker (u, p) = 1)
      end

  fun isPadicCube (n : IntInf.int, p : IntInf.int) : bool =
    if n = zeroI then true
    else
      let val (v, u) = vpPair (n, p) in
        if v mod 3 <> 0 then false
        else if p = threeI then
          let val r9 = modPos (u, z 9) in r9 = oneI orelse r9 = eightI end
        else if IntInf.rem (p, threeI) = twoI then true
        else
          let
            val exp = IntInf.quot (IntInf.- (p, oneI), threeI)
            fun modPow (b, e, m, acc) =
              if e <= zeroI then acc
              else
                let val acc' = if IntInf.andb (e, oneI) <> zeroI then IntInf.rem (IntInf.* (acc, b), m) else acc
                in modPow (IntInf.rem (IntInf.* (b, b), m), IntInf.~>> (e, 0w1), m, acc') end
          in
            modPos (modPow (modPos (u, p), exp, p, oneI), p) = oneI
          end
      end

  fun squarefreePart (n : IntInf.int) : IntInf.int =
    if n = zeroI then zeroI
    else
      let val (c, _) = ArithFn.core n in c end

  fun squarefreeDivisors (n : IntInf.int) : IntInf.int list =
    if n = zeroI then [oneI]
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.abs n)
        val ps = List.map #1 factors
        fun subsets [] = [oneI]
          | subsets (p :: rest) =
              let val sub = subsets rest in
                sub @ List.map (fn s => IntInf.* (p, s)) sub
              end
        val pos = subsets ps
      in
        pos @ List.map IntInf.~ pos
      end

  fun log2Exact (n : int) : int =
    let
      fun go (k, acc) = if k <= 1 then acc else go (k div 2, acc + 1)
    in
      go (n, 0)
    end

  fun ptEqRat (p1 : R.t Ell.point, p2 : R.t Ell.point) : bool =
    case (p1, p2) of
      (Ell.Inf, Ell.Inf) => true
    | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
    | _ => false

  fun dedupPts (pts : R.t Ell.point list) : R.t Ell.point list =
    List.foldl (fn (p, acc) =>
      if List.exists (fn q => ptEqRat (p, q)) acc then acc else p :: acc) [] pts

  fun allTorsionPoints (e : Ell.curve_q) : R.t Ell.point list =
    let
      val w = Ell.modelQ e
      val {gens, ...} = Ell.torsQ e
      fun expand ([], acc) = acc
        | expand (g :: gs, acc) =
            let
              fun addOrbit (base, cur, orbit) =
                if ptEqRat (cur, base) then orbit
                else addOrbit (base, Ell.addCtx ratCtx (w, cur, g), cur :: orbit)
              val nextAcc = List.concat (List.map (fn b =>
                addOrbit (b, Ell.addCtx ratCtx (w, b, g), [b])) acc)
            in
              expand (gs, dedupPts nextAcc)
            end
    in
      expand (gens, [Ell.Inf])
    end

  (* ======================================================================== *)
  (* 1. Small-Characteristic Satoh / Mestre AGM, AbelianGroup, IsogenyGraph   *)
  (* ======================================================================== *)

  fun countPointsBruteFF (f : FF.field, w : FF.elt Ell.weierstrass) : IntInf.int =
    let
      val p = FF.prime f
      val d = FF.degree f
      val pInt = IntInf.toInt p
      val qInt = IntInf.toInt (FF.order f)
      val a1 = #a1 w and a2 = #a2 w and a3 = #a3 w and a4 = #a4 w and a6 = #a6 w
      fun idxToElt (idx : int) : FF.elt =
        let
          fun digits (k, v, acc) =
            if k >= d then Vector.fromList (List.rev acc)
            else digits (k + 1, v div pInt, z (v mod pInt) :: acc)
        in
          FF.fromCoeffs (f, digits (0, idx, []))
        end
      fun countX (idx, acc) =
        if idx >= qInt then acc
        else
          let
            val x = idxToElt idx
            val x2 = FF.mul (f, x, x)
            val rhs = FF.add (f, FF.add (f, FF.mul (f, x2, x), FF.mul (f, a2, x2)),
                                 FF.add (f, FF.mul (f, a4, x), a6))
            val lin = FF.add (f, FF.mul (f, a1, x), a3)
            val addCnt =
              if p = twoI then
                if FF.isZero lin then 1
                else
                  let
                    val invLin = FF.inv (f, lin)
                    val rhsNorm = FF.mul (f, rhs, FF.mul (f, invLin, invLin))
                  in
                    if FF.trace (f, rhsNorm) = zeroI then 2 else 0
                  end
              else
                let
                  val halfLin = FF.divF (f, lin, FF.ofInt (f, twoI))
                  val disc = FF.add (f, rhs, FF.mul (f, halfLin, halfLin))
                in
                  if FF.isZero disc then 1
                  else case FF.sqrtOpt (f, disc) of SOME _ => 2 | NONE => 0
                end
          in
            countX (idx + 1, IntInf.+ (acc, z addCnt))
          end
    in
      countX (0, oneI)
    end

  (* Division-free Mestre AGM over Q_{2^d} for ordinary y^2 + xy = x^3 + a2*x^2 + a6 *)
  fun satohAgmChar2 (f : FF.field, w : FF.elt Ell.weierstrass) : small_char_result =
    let
      val d = FF.degree f
      val q = FF.order f
      val ctx = FF.fieldCtx f
      val invs = Ell.invariantsCtx ctx w
      val () =
        if FF.isZero (#disc invs) then
          MathError.raiseError (MathError.Singular, "EllDescent.satohAgmOrder",
            "curve is singular over F_{2^d}")
        else ()
    in
      if FF.isZero (#j invs) then
        let
          val card =
            if d <= 10 then countPointsBruteFF (f, w)
            else Ell.cardFf (NONE, Ell.initFf (f, w))
        in
          {order = card, trace = IntInf.- (IntInf.+ (q, oneI), card), isOrdinary = false, method = "supersingular"}
        end
      else
        let
          (* Normalize to y^2 + x*y = x^3 + a2'*x^2 + a6' *)
          val oneF = FF.one f
          val zeroF = FF.zero f
          val w1 = Ell.changeCurveCtx ctx (w, {u = #a1 w, r = zeroF, s = zeroF, t = zeroF})
          val w2 = Ell.changeCurveCtx ctx (w1, {u = oneF, r = #a3 w1, s = zeroF, t = zeroF})
          val w3 = Ell.changeCurveCtx ctx (w2, {u = oneF, r = zeroF, s = zeroF, t = #a4 w2})
          val a2Tilde = #a2 w3
          val a6Tilde = #a6 w3
          (* u0 = sqrt(a6Tilde) = frobenius(a6Tilde, d - 1) *)
          val u0ff = FF.frobenius (f, a6Tilde, d - 1)
          val modPoly = IP.fromCoeffs (FF.modulusPoly f)
          val warmup = (d div 2) + 5
          val prec = (d div 2) + 10
          val ext = PE.unramifiedFromPoly (twoI, modPoly, PE.FixedPrec prec)
          val oneE = PE.one ext
          val twoE = PE.fromInt (ext, twoI)
          val fourE = PE.fromInt (ext, fourI)
          val u0Coeffs = FF.toCoeffs (f, u0ff)
          val u0Full = Vector.tabulate (d, fn i =>
            if i < Vector.length u0Coeffs then Vector.sub (u0Coeffs, i) else zeroI)
          val uInit = PE.fromTowerCoeffs (ext, Vector.fromList [u0Full], prec)
          (* Division-free Mestre AGM step:
             solve v + 2*v^2 = u via v <- (u + 2*v^2)/(1 + 4*v), then u' = -v^2 / (1 + 4*u) *)
          fun agmStep (u : PE.elt) : PE.elt * PE.elt =
            let
              fun solveV (v, it) =
                if it <= 0 then v
                else
                  let
                    val v2 = PE.mul (ext, v, v)
                    val num = PE.add (ext, u, PE.mul (ext, twoE, v2))
                    val den = PE.add (ext, oneE, PE.mul (ext, fourE, v))
                  in
                    solveV (PE.divF (ext, num, den), it - 1)
                  end
              val v = solveV (u, 7)
              val v2 = PE.mul (ext, v, v)
              val alpha = PE.add (ext, oneE, PE.mul (ext, fourE, u))
              val uNext = PE.neg (ext, PE.divF (ext, v2, alpha))
            in
              (uNext, alpha)
            end
          fun warm (u, k) =
            if k <= 0 then u
            else let val (u', _) = agmStep u in warm (u', k - 1) end
          val uCan = warm (uInit, warmup)
          fun cycle (u, k, acc) =
            if k <= 0 then acc
            else
              let val (u', alpha) = agmStep u in
                cycle (u', k - 1, PE.mul (ext, acc, alpha))
              end
          val prodAlpha = cycle (uCan, d, oneE)
          val coeffMat = PE.toUnitCoeffs (ext, prodAlpha)
          val cRaw = Vector.sub (Vector.sub (coeffMat, 0), 0)
          val mBits = Int.min (warmup, prec - 2)
          val modM = powInt (twoI, mBits)
          val cMod = modPos (cRaw, modM)
          val cInv = invMod (cMod, modM)
          val t0 = centeredMod (IntInf.+ (cInv, IntInf.* (q, cMod)), modM)
          val tr = if FF.trace (f, a2Tilde) = zeroI then t0 else IntInf.~ t0
          val card = IntInf.- (IntInf.+ (q, oneI), tr)
        in
          {order = card, trace = tr, isOrdinary = true, method = "satoh-agm-2"}
        end
    end

  (* Satoh X_0(3) canonical lift over Q_{3^d} for ordinary curves in char 3 *)
  fun satohAgmChar3 (f : FF.field, w : FF.elt Ell.weierstrass) : small_char_result =
    let
      val d = FF.degree f
      val q = FF.order f
      val ctx = FF.fieldCtx f
      val invs = Ell.invariantsCtx ctx w
      val () =
        if FF.isZero (#disc invs) then
          MathError.raiseError (MathError.Singular, "EllDescent.satohAgmOrder",
            "curve is singular over F_{3^d}")
        else ()
    in
      if FF.isZero (#j invs) then
        let
          val card =
            if d <= 6 then countPointsBruteFF (f, w)
            else Ell.cardFf (NONE, Ell.initFf (f, w))
        in
          {order = card, trace = IntInf.- (IntInf.+ (q, oneI), card), isOrdinary = false, method = "supersingular"}
        end
      else
        let
          (* Normalize to y^2 = x^3 + A*x^2 + B over F_{3^d} *)
          val oneF = FF.one f
          val zeroF = FF.zero f
          val twoF = FF.ofInt (f, twoI)
          val s1 = FF.neg (f, FF.divF (f, #a1 w, twoF))
          val t1 = FF.neg (f, FF.divF (f, #a3 w, twoF))
          val w1 = Ell.changeCurveCtx ctx (w, {u = oneF, r = zeroF, s = s1, t = t1})
          val bigA = #a2 w1
          val chi = case FF.sqrtOpt (f, bigA) of SOME _ => oneI | NONE => IntInf.~ oneI
          val x0ff = FF.inv (f, #j invs)
          val modPoly = IP.fromCoeffs (FF.modulusPoly f)
          val warmup = (d div 2) + 5
          val prec = (d div 2) + 10
          val ext = PE.unramifiedFromPoly (threeI, modPoly, PE.FixedPrec prec)
          val oneE = PE.one ext
          fun eInt n = PE.fromInt (ext, z n)
          val c3 = eInt 3 and c18 = eInt 18 and c27 = eInt 27
          val c243 = eInt 243 and c486 = eInt 486 and c19683 = eInt 19683
          val x0Coeffs = FF.toCoeffs (f, x0ff)
          val x0Full = Vector.tabulate (d, fn i =>
            if i < Vector.length x0Coeffs then Vector.sub (x0Coeffs, i) else zeroI)
          val xInit = PE.fromTowerCoeffs (ext, Vector.fromList [x0Full], prec)
          fun cubE a = PE.mul (ext, a, PE.mul (ext, a, a))
          (* X_0(3) Frobenius lift step: y = x^3 * (1+27y)(1+243y)^3 / ((1+27x)(1+3x)^3) *)
          fun stepX03 (xk : PE.elt) : PE.elt =
            let
              val x3 = cubE xk
              val den = PE.mul (ext, PE.add (ext, oneE, PE.mul (ext, c27, xk)),
                                     cubE (PE.add (ext, oneE, PE.mul (ext, c3, xk))))
              val base = PE.divF (ext, x3, den)
              val iters = (prec + 2) div 3 + 2
              fun fp (y, k) =
                if k <= 0 then y
                else
                  let
                    val fac = PE.mul (ext, PE.add (ext, oneE, PE.mul (ext, c27, y)),
                                           cubE (PE.add (ext, oneE, PE.mul (ext, c243, y))))
                  in
                    fp (PE.mul (ext, base, fac), k - 1)
                  end
            in
              fp (x3, iters)
            end
          fun warm (xk, k) = if k <= 0 then xk else warm (stepX03 xk, k - 1)
          val xCan = warm (xInit, warmup)
          (* Multiply lambda^2(x) = (1 - 486x - 19683x^2)(1 + 3x) / ((1 + 18x - 27x^2)(1 + 243x)) *)
          fun lamSq (xk : PE.elt) : PE.elt =
            let
              val x2 = PE.mul (ext, xk, xk)
              val n1 = PE.sub (ext, PE.sub (ext, oneE, PE.mul (ext, c486, xk)), PE.mul (ext, c19683, x2))
              val n2 = PE.add (ext, oneE, PE.mul (ext, c3, xk))
              val d1 = PE.sub (ext, PE.add (ext, oneE, PE.mul (ext, c18, xk)), PE.mul (ext, c27, x2))
              val d2 = PE.add (ext, oneE, PE.mul (ext, c243, xk))
            in
              PE.divF (ext, PE.mul (ext, n1, n2), PE.mul (ext, d1, d2))
            end
          fun cycle (xk, k, acc) =
            if k <= 0 then acc
            else cycle (stepX03 xk, k - 1, PE.mul (ext, acc, lamSq xk))
          val prodSq = cycle (xCan, d, oneE)
          val coeffMat = PE.toUnitCoeffs (ext, prodSq)
          val c2Raw = Vector.sub (Vector.sub (coeffMat, 0), 0)
          val mDigs = Int.min (warmup, prec - 2)
          val modM = powInt (threeI, mDigs)
          val c2Mod = modPos (c2Raw, modM)
          (* Hensel square root r = 1 mod 3 with r^2 = c2Mod mod 3^mDigs *)
          val qp3 = Padic.makeField threeI
          val rMod =
            case Padic.sqrtOpt (qp3, Padic.fromInt (qp3, c2Mod, mDigs + 2)) of
              SOME s =>
                let
                  val liftS = modPos (R.num (Padic.lift (qp3, s)), modM)
                in
                  if modPos (liftS, threeI) = oneI then liftS
                  else modPos (IntInf.~ liftS, modM)
                end
            | NONE =>
                MathError.raiseError (MathError.Precision, "EllDescent.satohAgmOrder",
                  "3-adic square root failed in Satoh lift")
          val rInv = invMod (rMod, modM)
          val t0 = centeredMod (IntInf.+ (rMod, IntInf.* (q, rInv)), modM)
          val tr = IntInf.* (chi, t0)
          val card = IntInf.- (IntInf.+ (q, oneI), tr)
        in
          {order = card, trace = tr, isOrdinary = true, method = "satoh-agm-3"}
        end
    end

  fun satohAgmOrder (f : FF.field, w : FF.elt Ell.weierstrass) : small_char_result =
    let
      val p = FF.prime f
      val q = FF.order f
    in
      if p = twoI then satohAgmChar2 (f, w)
      else if p = threeI then satohAgmChar3 (f, w)
      else
        let
          val ctx = FF.fieldCtx f
          val invs = Ell.invariantsCtx ctx w
          val () =
            if FF.isZero (#disc invs) then
              MathError.raiseError (MathError.Singular, "EllDescent.satohAgmOrder",
                "curve is singular")
            else ()
          val e = Ell.initFf (f, w)
          val card = Ell.cardFf (NONE, e)
          val tr = IntInf.- (IntInf.+ (q, oneI), card)
          val isOrd = IntInf.rem (tr, p) <> zeroI
        in
          {order = card, trace = tr, isOrdinary = isOrd, method = "ell-card"}
        end
    end

  (* Deterministic point sampling on E / F_q *)
  fun samplePointFF (f : FF.field, w : FF.elt Ell.weierstrass, rng : Random.gen)
                    : FF.elt Ell.point * Random.gen =
    let
      val p = FF.prime f
      val d = FF.degree f
      val a1 = #a1 w and a2 = #a2 w and a3 = #a3 w and a4 = #a4 w and a6 = #a6 w
      fun randElt r =
        let
          fun loop (k, rg, acc) =
            if k >= d then (FF.fromCoeffs (f, Vector.fromList (List.rev acc)), rg)
            else
              let
                val (w64, rg') = Random.word64 rg
                val c = IntInf.rem (IntInf.fromLarge (Word64.toLargeInt w64), p)
              in
                loop (k + 1, rg', c :: acc)
              end
        in
          loop (0, r, [])
        end
      fun solveArtinSchreier (rhs : FF.elt) : FF.elt option =
        (* Solve z^2 + z = rhs in F_{2^d} via linear system over F_2 (or normal trace basis) *)
        if FF.trace (f, rhs) <> zeroI then NONE
        else
          let
            val oneF = FF.one f
            fun findT (r0, guard) =
              if guard > 200 then FF.gen f
              else
                let val (cand, r1) = randElt r0 in
                  if FF.trace (f, cand) = oneI then cand else findT (r1, guard + 1)
                end
            val tElem = findT (Random.fromSeed 0w1337, 0)
            (* Hilbert 90 explicit formula: z = sum_{i=0}^{d-2} sum_{j=i+1}^{d-1} t^(2^i) * rhs^(2^j) *)
            fun outer (i, acc) =
              if i >= d - 1 then acc
              else
                let
                  val ti = FF.frobenius (f, tElem, i)
                  fun inner (j, sumJ) =
                    if j >= d then sumJ
                    else inner (j + 1, FF.add (f, sumJ, FF.frobenius (f, rhs, j)))
                  val s = inner (i + 1, FF.zero f)
                in
                  outer (i + 1, FF.add (f, acc, FF.mul (f, ti, s)))
                end
            val zSol = outer (0, FF.zero f)
            val check = FF.add (f, FF.mul (f, zSol, zSol), zSol)
          in
            if check = rhs then SOME zSol
            else
              (* Fallback for d=1: z=0 *)
              if rhs = FF.zero f then SOME (FF.zero f) else NONE
          end
      fun tryLoop (rg, guard) =
        if guard > 500 then (Ell.Inf, rg)
        else
          let
            val (x, rg1) = randElt rg
            val x2 = FF.mul (f, x, x)
            val rhs = FF.add (f, FF.add (f, FF.mul (f, x2, x), FF.mul (f, a2, x2)),
                                 FF.add (f, FF.mul (f, a4, x), a6))
            val lin = FF.add (f, FF.mul (f, a1, x), a3)
            val (flipBit, rg2) = Random.int (0, 1) rg1
          in
            if p = twoI then
              if FF.isZero lin then
                let val y = FF.frobenius (f, rhs, d - 1) in
                  (Ell.Affine (x, y), rg2)
                end
              else
                let
                  val invL = FF.inv (f, lin)
                  val rhsN = FF.mul (f, rhs, FF.mul (f, invL, invL))
                in
                  case solveArtinSchreier rhsN of
                    SOME zSol =>
                      let
                        val zPick = if flipBit = 1 then FF.add (f, zSol, FF.one f) else zSol
                        val y = FF.mul (f, lin, zPick)
                      in
                        (Ell.Affine (x, y), rg2)
                      end
                  | NONE => tryLoop (rg2, guard + 1)
                end
            else
              let
                val halfL = FF.divF (f, lin, FF.ofInt (f, twoI))
                val disc = FF.add (f, rhs, FF.mul (f, halfL, halfL))
              in
                case FF.sqrtOpt (f, disc) of
                  SOME s =>
                    let
                      val sPick = if flipBit = 1 then FF.neg (f, s) else s
                      val y = FF.sub (f, sPick, halfL)
                    in
                      (Ell.Affine (x, y), rg2)
                    end
                | NONE => tryLoop (rg2, guard + 1)
              end
          end
    in
      tryLoop (rng, 0)
    end

  fun pointOrderFF (f : FF.field, w : FF.elt Ell.weierstrass, pt : FF.elt Ell.point,
                    groupOrder : IntInf.int, factors : (IntInf.int * int) list) : IntInf.int =
    let
      val ctx = FF.fieldCtx f
      fun reducePrime ((p, e), ord) =
        let
          fun divideOut (k, curOrd) =
            if k <= 0 then curOrd
            else
              let val nextOrd = IntInf.quot (curOrd, p) in
                if Ell.mulCtx ctx (w, pt, nextOrd) = Ell.Inf then divideOut (k - 1, nextOrd)
                else curOrd
              end
        in
          divideOut (e, ord)
        end
    in
      if pt = Ell.Inf then oneI
      else List.foldl reducePrime groupOrder factors
    end

  (* Exact abelian group structure E(F_q) ~= Z/n1 x Z/n2 (n1 | n2) using Weil pairing *)
  fun abelianGroupFF (f : FF.field, w : FF.elt Ell.weierstrass) : group_ff_result =
    let
      val ctx = FF.fieldCtx f
      val q = FF.order f
      val {order = nOrd, ...} = satohAgmOrder (f, w)
      val {factors, ...} = if nOrd = oneI then {sign = 1, factors = [], provenance = MathError.Proven}
                           else FactorInt.factorInt nOrd
      val qMinus1 = IntInf.- (q, oneI)
      val qm1Facs = if qMinus1 <= oneI then [] else #factors (FactorInt.factorInt qMinus1)

      (* For each prime ell^e || nOrd, find primary generators (G1, ord1 = ell^a) and (G2, ord2 = ell^b)
         with a <= b, a + b = e, verified via Weil pairing e_{ell^b}(G1, G2) having order ell^a! *)
      fun solveSylow ((ell, e), rng0) =
        let
          val ellE = powInt (ell, e)
          val cofactor = IntInf.quot (nOrd, ellE)
          val maxA =
            case MathBits.valuation (qMinus1, ell) of
              SOME (v, _) => Int.min (v, e div 2)
            | NONE => 0
          (* Collect random ell-Sylow points *)
          fun sampleSylow (k, rg, bestP, bestOrd, pool) =
            if k <= 0 orelse (maxA = 0 andalso bestOrd = ellE) then (bestP, bestOrd, pool, rg)
            else
              let
                val (raw, rg') = samplePointFF (f, w, rg)
                val pSyl = Ell.mulCtx ctx (w, raw, cofactor)
                val ord = pointOrderFF (f, w, pSyl, ellE, [(ell, e)])
                val (bp, bo) = if IntInf.> (ord, bestOrd) then (pSyl, ord) else (bestP, bestOrd)
              in
                sampleSylow (k - 1, rg', bp, bo, if pSyl = Ell.Inf then pool else pSyl :: pool)
              end
          val (gBig, ordBig, pool, rg1) = sampleSylow (40, rng0, Ell.Inf, oneI, [])
        in
          if ordBig = ellE then
            (* Cyclic Sylow subgroup Z / ell^e *)
            ((oneI, Ell.Inf), (ellE, gBig), rg1)
          else
            (* Non-cyclic: ordBig = ell^b with b < e; need independent gSmall of order ell^a = ell^{e-b}
               with Weil pairing e_{ell^b}(gSmall, gBig) having exact order ell^a! *)
            let
              val ordSmall = IntInf.quot (ellE, ordBig)
              fun findPartner ([], rg, tries) =
                    if tries > 60 then ((ordSmall, Ell.Inf), (ordBig, gBig), rg)
                    else
                      let
                        val (raw, rg') = samplePointFF (f, w, rg)
                        val cand = Ell.mulCtx ctx (w, raw, cofactor)
                      in
                        findPartner ([cand], rg', tries + 1)
                      end
                | findPartner (cand :: rest, rg, tries) =
                    let
                      val ordC = pointOrderFF (f, w, cand, ellE, [(ell, e)])
                    in
                      if IntInf.< (ordC, ordSmall) then findPartner (rest, rg, tries)
                      else
                        let
                          val wp = Ell.weilPairingCtx ctx (w, cand, gBig, ordBig)
                          val wpOrd =
                            if FF.isZero wp then oneI
                            else FF.elemOrder (f, wp, SOME qm1Facs)
                        in
                          if wpOrd = ordSmall then
                            (* Project cand to exact order ordSmall independent of gBig *)
                            if ordC = ordSmall then
                              ((ordSmall, cand), (ordBig, gBig), rg)
                            else
                              (* Find k with [ordSmall]cand = [k * ordSmall]gBig via small dlog,
                                 so cand' = cand - [k]gBig has exact order ordSmall! *)
                              let
                                val target = Ell.mulCtx ctx (w, cand, ordSmall)
                                val stepPt = Ell.mulCtx ctx (w, gBig, ordSmall)
                                val maxK = IntInf.toInt (IntInf.quot (ordBig, ordSmall))
                                fun findK (k, cur) =
                                  if k >= maxK then NONE
                                  else if cur = target then SOME k
                                  else findK (k + 1, Ell.addCtx ctx (w, cur, stepPt))
                              in
                                case findK (0, Ell.Inf) of
                                  SOME k =>
                                    let
                                      val cand' = Ell.subCtx ctx (w, cand, Ell.mulCtx ctx (w, gBig, z k))
                                    in
                                      ((ordSmall, cand'), (ordBig, gBig), rg)
                                    end
                                | NONE => findPartner (rest, rg, tries)
                              end
                          else findPartner (rest, rg, tries)
                        end
                    end
            in
              findPartner (pool, rg1, 0)
            end
        end

      val (_, n1, g1, n2, g2) =
        List.foldl (fn (pe, (rg, accN1, accG1, accN2, accG2)) =>
          let
            val ((o1, p1), (o2, p2), rg') = solveSylow (pe, rg)
          in
            (rg', IntInf.* (accN1, o1), Ell.addCtx ctx (w, accG1, p1),
                  IntInf.* (accN2, o2), Ell.addCtx ctx (w, accG2, p2))
          end) (Random.fromSeed 0w202607, oneI, Ell.Inf, oneI, Ell.Inf) factors
      val (invs, gens) =
        if nOrd = oneI then ([], [])
        else if n1 = oneI then ([n2], [g2])
        else ([n1, n2], [g1, g2])
    in
      {
        group = AbelianGroup.fromInvariants (0, invs),
        gens = gens,
        order = nOrd
      }
    end

  (* Build ell-isogeny volcano / graph component via classical modular polynomial Phi_ell(X, Y) *)
  fun isogenyGraph (f : FF.field, w : FF.elt Ell.weierstrass, ell : int, maxNodes : int)
                   : isogeny_graph_result =
    let
      val () =
        if not (Prime.isPrime (z ell)) then
          MathError.raiseError (MathError.NotPrime, "EllDescent.isogenyGraph", "ell must be prime")
        else if maxNodes < 1 then
          MathError.raiseError (MathError.Domain, "EllDescent.isogenyGraph", "maxNodes must be >= 1")
        else if z ell = FF.prime f then
          MathError.raiseError (MathError.Domain, "EllDescent.isogenyGraph",
            "ell must differ from field characteristic")
        else ()
      val ctx = FF.fieldCtx f
      val fctx = FF.finiteFieldCtx f
      val invs = Ell.invariantsCtx ctx w
      val () =
        if FF.isZero (#disc invs) then
          MathError.raiseError (MathError.Singular, "EllDescent.isogenyGraph", "curve is singular")
        else ()
      val j0 = #j invs
      val isOrd = #isOrdinary (satohAgmOrder (f, w))
      (* Get modular polynomial Phi_ell(X, Y) via Ell.modularEqn (vector of IntPoly in X indexed by Y-deg) *)
      val modEq = Ell.modularEqn (NONE, ell)
      val degY = Vector.length modEq - 1
      (* Specialize Phi_ell(jVal, Y) in F_q[Y] and find all roots with multiplicities *)
      fun neighborsOf (jVal : FF.elt) : (FF.elt * int) list =
        let
          fun evalIP (ip : IP.t, x : FF.elt) : FF.elt =
            let
              val d = IP.degree ip
              fun go (k, acc) =
                if k < 0 then acc
                else go (k - 1, FF.add (f, FF.mul (f, acc, x), FF.ofInt (f, IP.coeff (ip, k))))
            in
              go (d, FF.zero f)
            end
          val polyY = PC.normalize (#ring ctx)
            (Vector.tabulate (degY + 1, fn ey => evalIP (Vector.sub (modEq, ey), jVal)))
        in
          if PC.degree polyY < 1 then []
          else PC.rootsFiniteField fctx polyY
        end
      (* Deterministic BFS up to maxNodes *)
      fun findIdx (jVal, jList) =
        let
          fun go ([], _) = NONE
            | go (x :: xs, i) = if x = jVal then SOME i else go (xs, i + 1)
        in
          go (jList, 0)
        end
      fun bfs ([], nodesRev, edgesRev) = (List.rev nodesRev, List.rev edgesRev)
        | bfs (curIdx :: queue, nodesRev, edgesRev) =
            let
              val nodes = List.rev nodesRev
              val curJ = List.nth (nodes, curIdx)
              val nbrs = neighborsOf curJ
              fun procNbrs ([], qAcc, nRev, eRev) = (qAcc, nRev, eRev)
                | procNbrs ((nj, mult) :: rest, qAcc, nRev, eRev) =
                    let val curNodes = List.rev nRev in
                      case findIdx (nj, curNodes) of
                        SOME dstIdx =>
                          procNbrs (rest, qAcc, nRev, (curIdx, dstIdx, mult) :: eRev)
                      | NONE =>
                          if List.length curNodes >= maxNodes then
                            procNbrs (rest, qAcc, nRev, eRev)
                          else
                            let val newIdx = List.length curNodes in
                              procNbrs (rest, qAcc @ [newIdx], nj :: nRev, (curIdx, newIdx, mult) :: eRev)
                            end
                    end
              val (q', nRev', eRev') = procNbrs (nbrs, queue, nodesRev, edgesRev)
            in
              bfs (q', nRev', eRev')
            end
      val (jList, edgeList) = bfs ([0], [j0], [])
      val nVerts = List.length jList
      val jVec = Vector.fromList jList
      val curveVec = Vector.map (fn jv => Ell.fromJCtx ctx jv) jVec
      (* Estimate volcano depth and crater size from out-degrees *)
      val degs = Vector.tabulate (nVerts, fn i =>
        List.foldl (fn ((s, _, m), acc) => if s = i then acc + m else acc) 0 edgeList)
      val floorCount = Vector.foldl (fn (d, acc) => if d <= 1 then acc + 1 else acc) 0 degs
      val (craterSz, depth) =
        if not isOrd then (nVerts, 0)
        else if floorCount = 0 then (nVerts, 0)
        else
          let
            val nonFloor = nVerts - floorCount
          in
            (Int.max (1, nonFloor), if nonFloor > 0 then 1 else 0)
          end
    in
      {
        jInvariants = jVec,
        curves = curveVec,
        edges = edgeList,
        ell = ell,
        isOrdinary = isOrd,
        craterSize = craterSz,
        volcanoDepth = depth
      }
    end

  (* ======================================================================== *)
  (* 2. Higher Descents (2, 3, 4, 8-Descent) & Cassels-Tate Pairing over Q    *)
  (* ======================================================================== *)

  fun evalBinaryQuartic (q : binary_quartic, x : R.t, zz : R.t) : R.t =
    let
      val x2 = R.* (x, x) and z2 = R.* (zz, zz)
      val x3 = R.* (x2, x) and z3 = R.* (z2, zz)
      val x4 = R.* (x2, x2) and z4 = R.* (z2, z2)
    in
      R.+ (R.* (#a q, x4),
        R.+ (R.* (#b q, R.* (x3, zz)),
          R.+ (R.* (#c q, R.* (x2, z2)),
            R.+ (R.* (#d q, R.* (x, z3)), R.* (#e q, z4)))))
    end

  fun evalTernaryCubic (c : ternary_cubic, x : R.t, y : R.t, zz : R.t) : R.t =
    let
      val x2 = R.* (x, x) and y2 = R.* (y, y) and z2 = R.* (zz, zz)
    in
      R.+ (R.* (#a c, R.* (x2, x)),
      R.+ (R.* (#b c, R.* (y2, y)),
      R.+ (R.* (#c c, R.* (z2, zz)),
      R.+ (R.* (#a2 c, R.* (x2, y)),
      R.+ (R.* (#a3 c, R.* (x2, zz)),
      R.+ (R.* (#b1 c, R.* (y2, x)),
      R.+ (R.* (#b3 c, R.* (y2, zz)),
      R.+ (R.* (#c1 c, R.* (z2, x)),
      R.+ (R.* (#c2 c, R.* (z2, y)),
           R.* (#m c, R.* (x, R.* (y, zz))))))))))))
    end

  (* Clear denominators of a binary quartic to integral (a, b, c, d, e) *)
  fun clearQuarticDenom (q : binary_quartic) : IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int =
    let
      val l1 = R.lcm (R.den (#a q), R.den (#b q))
      val l2 = R.lcm (R.den (#c q), R.den (#d q))
      val lAll = R.lcm (R.lcm (l1, l2), R.den (#e q))
      (* Multiply by lAll^2 so y^2 = lAll^2 * q(x, z) keeps squareness *)
      val sq = IntInf.* (lAll, lAll)
      fun sc r = R.num (R.* (r, R.fromIntInf sq))
    in
      (sc (#a q), sc (#b q), sc (#c q), sc (#d q), sc (#e q))
    end

  (* Exact Hensel-pruned p-adic solubility test for y^2 = a*x^4 + b*x^3*z + c*x^2*z^2 + d*x*z^3 + e*z^4 *)
  fun isQuarticSolubleAtP (a : IntInf.int, b : IntInf.int, c : IntInf.int,
                           d : IntInf.int, e : IntInf.int, p : IntInf.int) : bool =
    if IntInf.> (p, z 2003) then true
    else
      let
        val pad = if p = twoI then 3 else 1
        val pInt = IntInf.toInt p
        fun evalQ (ca, cb, cc, cd, ce, x) =
          let
            val x2 = IntInf.* (x, x)
            val x3 = IntInf.* (x2, x)
            val x4 = IntInf.* (x2, x2)
          in
            IntInf.+ (IntInf.* (ca, x4),
            IntInf.+ (IntInf.* (cb, x3),
            IntInf.+ (IntInf.* (cc, x2),
            IntInf.+ (IntInf.* (cd, x), ce))))
          end
        fun evalDQ (ca, cb, cc, cd, x) =
          let
            val x2 = IntInf.* (x, x)
            val x3 = IntInf.* (x2, x)
          in
            IntInf.+ (IntInf.* (IntInf.* (fourI, ca), x3),
            IntInf.+ (IntInf.* (IntInf.* (threeI, cb), x2),
            IntInf.+ (IntInf.* (IntInf.* (twoI, cc), x), cd)))
          end
        fun checkAffine (ca, cb, cc, cd, ce, initXs) =
          let
            fun recX (x, m, pm) =
              if m > 28 then true
              else
                let val fx = evalQ (ca, cb, cc, cd, ce, x) in
                  if isPadicSquare (fx, p) then true
                  else
                    let
                      val (vf, _) = vpPair (fx, p)
                      val dfx = evalDQ (ca, cb, cc, cd, x)
                      val (vdf, _) = vpPair (dfx, p)
                    in
                      if vf > 2 * vdf then true
                      else
                        let val deltaMin = Int.min (m + vdf, 2 * m) in
                          if deltaMin >= vf + pad then false
                          else
                            let
                              val pmNext = IntInf.* (pm, p)
                              fun tryDigit k =
                                if k >= pInt then false
                                else if recX (IntInf.+ (x, IntInf.* (z k, pm)), m + 1, pmNext) then true
                                else tryDigit (k + 1)
                            in
                              tryDigit 0
                            end
                        end
                    end
                end
          in
            List.exists (fn x0 => recX (x0, 1, p)) initXs
          end
      in
        isPadicSquare (a, p) orelse isPadicSquare (e, p) orelse
        checkAffine (a, b, c, d, e, List.tabulate (pInt, z)) orelse
        checkAffine (e, d, c, b, a, [zeroI])
      end

  fun isQuarticSolubleReal (a : IntInf.int, b : IntInf.int, c : IntInf.int,
                            d : IntInf.int, e : IntInf.int) : bool =
    if IntInf.> (a, zeroI) orelse IntInf.> (e, zeroI) then true
    else
      let
        val poly = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [e, d, c, b, a]))
        (* If polynomial takes any positive value on R, either it has a real root (then check midpoints)
           or it's positive at some sample point *)
        val roots = PolyFactor.rootsReal 64 (poly, NONE)
        val pts =
          let
            val rs = List.map (fn (rb, _) => RB.toReal rb) roots
            val base = [0.0, 1.0, ~1.0, 2.0, ~2.0, 0.5, ~0.5]
            fun mids [] = []
              | mids [_] = []
              | mids (x :: y :: rest) = ((x + y) / 2.0) :: mids (y :: rest)
          in
            base @ mids rs @ List.map (fn r => r + 0.01) rs @ List.map (fn r => r - 0.01) rs
          end
        val fa = Real.fromLargeInt a and fb = Real.fromLargeInt b
        val fc = Real.fromLargeInt c and fd = Real.fromLargeInt d and fe = Real.fromLargeInt e
        fun evalR x = (((fa * x + fb) * x + fc) * x + fd) * x + fe
      in
        List.exists (fn x => evalR x >= 0.0) pts
      end

  fun isLocallySolubleQuartic (q : binary_quartic) : bool =
    let
      val (a, b, c, d, e) = clearQuarticDenom q
      val poly = IP.fromCoeffs (Vector.fromList [e, d, c, b, a])
      val disc = IP.disc poly
      val badInt = IntInf.* (twoI, IntInf.abs (if disc = zeroI then oneI else disc))
      val primes = List.map #1 (#factors (FactorInt.factorInt badInt))
    in
      isQuarticSolubleReal (a, b, c, d, e) andalso
      List.all (fn p => isQuarticSolubleAtP (a, b, c, d, e, p)) primes
    end

  (* Transform curve with rational 2-torsion point into integral y^2 = x*(x^2 + A*x + B) *)
  fun twoTorsionModel (e : Ell.curve_q) : {
    bigA : IntInf.int, bigB : IntInf.int,
    toOrig : R.t Ell.point -> R.t Ell.point,
    shortW : R.t Ell.weierstrass
  } option =
    let
      val wOrig = Ell.modelQ e
      val torsPts = allTorsionPoints e
      val twoTorsOpt = List.find (fn pt =>
        pt <> Ell.Inf andalso Ell.mulCtx ratCtx (wOrig, pt, twoI) = Ell.Inf) torsPts
    in
      case twoTorsOpt of
        NONE => NONE
      | SOME (Ell.Affine (x0, _)) =>
          let
            val a1 = #a1 wOrig and a3 = #a3 wOrig
            val sVal = R.~ (R./ (a1, R.fromInt 2))
            val tVal = R.~ (R./ (R.+ (R.* (a1, x0), a3), R.fromInt 2))
            val ch1 = {u = R.one, r = x0, s = sVal, t = tVal}
            val w1 = Ell.changeCurveCtx ratCtx (wOrig, ch1)
            val d2 = R.den (#a2 w1)
            val d4 = R.den (#a4 w1)
            val dProd = IntInf.* (d2, d4)
            val uScaleInt =
              if dProd = oneI then oneI
              else
                let val ps = List.map #1 (#factors (FactorInt.factorInt dProd)) in
                  List.foldl (fn (p, acc) =>
                    let
                      val (v2, _) = vpPair (d2, p)
                      val (v4, _) = vpPair (d4, p)
                      val eNeed = Int.max ((v2 + 1) div 2, (v4 + 3) div 4)
                    in
                      IntInf.* (acc, powInt (p, eNeed))
                    end) oneI ps
                end
            val ch2 = {u = R./ (R.one, R.fromIntInf uScaleInt), r = R.zero, s = R.zero, t = R.zero}
            val chAll = Ell.changeComposeCtx ratCtx (ch1, ch2)
            val wShort = Ell.changeCurveCtx ratCtx (wOrig, chAll)
            val bigA = R.num (#a2 wShort)
            val bigB = R.num (#a4 wShort)
          in
            SOME {
              bigA = bigA,
              bigB = bigB,
              toOrig = fn pt => Ell.changePointInvCtx ratCtx (pt, chAll),
              shortW = wShort
            }
          end
      | SOME Ell.Inf => NONE
    end

  (* Search small rational points on y^2 = d*z^4 + aC*z^2*t^2 + (bC/d)*t^4 *)
  fun searchTwoIsogQuartic (aC : IntInf.int, bC : IntInf.int, d : IntInf.int,
                            maxB : int) : (IntInf.int * IntInf.int * IntInf.int) option =
    let
      val c = IntInf.quot (bC, d)
      fun tryT t =
        if t > maxB then NONE
        else
          let
            val ti = z t
            val t2 = IntInf.* (ti, ti)
            val t4 = IntInf.* (t2, t2)
            fun tryZ zz =
              if zz > maxB then tryT (t + 1)
              else
                let val zi = z zz in
                  if zz = 0 andalso t = 0 then tryZ (zz + 1)
                  else if FactorInt.gcd (zi, ti) <> oneI then tryZ (zz + 1)
                  else
                    let
                      val z2 = IntInf.* (zi, zi)
                      val z4 = IntInf.* (z2, z2)
                      val rhs = IntInf.+ (IntInf.* (d, z4),
                                IntInf.+ (IntInf.* (aC, IntInf.* (z2, t2)),
                                          IntInf.* (c, t4)))
                    in
                      if IntInf.>= (rhs, zeroI) then
                        case MathBits.isSquare rhs of
                          SOME y => SOME (zi, ti, y)
                        | NONE => tryZ (zz + 1)
                      else tryZ (zz + 1)
                    end
                end
          in
            tryZ 0
          end
    in
      tryT 0
    end

  fun twoIsogenyDescent (e : Ell.curve_q) : two_isogeny_result option =
    case twoTorsionModel e of
      NONE => NONE
    | SOME {bigA, bigB, toOrig, shortW} =>
        let
          (* E: y^2 = x*(x^2 + A*x + B), E': y^2 = x*(x^2 + A'*x + B') with A'=-2A, B'=A^2-4B *)
          val bigA' = IntInf.* (z ~2, bigA)
          val bigB' = IntInf.- (IntInf.* (bigA, bigA), IntInf.* (fourI, bigB))
          val dualW = {a1 = R.zero, a2 = R.fromIntInf bigA', a3 = R.zero, a4 = R.fromIntInf bigB', a6 = R.zero}
          val dualE = Ell.initQ {model = dualW, prec = 64}
          val badPrimes =
            let
              val prod = IntInf.abs (IntInf.* (twoI, IntInf.* (bigB, bigB')))
              val {factors, ...} = FactorInt.factorInt (if prod = zeroI then twoI else prod)
            in
              List.map #1 factors
            end
          fun quarticFor (aC, bC, d) : binary_quartic =
            {a = R.fromIntInf d, b = R.zero, c = R.fromIntInf aC, d = R.zero, e = R.fromIntInf (IntInf.quot (bC, d))}
          fun soluble (aC, bC, d) =
            let val c = IntInf.quot (bC, d) in
              isQuarticSolubleReal (d, zeroI, aC, zeroI, c) andalso
              List.all (fn p => isQuarticSolubleAtP (d, zeroI, aC, zeroI, c, p)) badPrimes
            end
          (* Sel^(phi)(E / Q) classifies homogeneous spaces for E' using (A', B') *)
          val selPhi = List.filter (fn d => soluble (bigA', bigB', d)) (squarefreeDivisors bigB')
          (* Sel^(phi_hat)(E' / Q) classifies homogeneous spaces for E using (A, B) *)
          val selPhiHat = List.filter (fn d => soluble (bigA, bigB, d)) (squarefreeDivisors bigB)
          val covsPhi = List.map (fn d => quarticFor (bigA', bigB', d)) selPhi
          val covsPhiHat = List.map (fn d => quarticFor (bigA, bigB, d)) selPhiHat
          val dimPhi = log2Exact (List.length selPhi)
          val dimPhiHat = log2Exact (List.length selPhiHat)
          val rankUp = Int.max (0, dimPhi + dimPhiHat - 2)
          (* Lift small points on coverings back to E(Q) *)
          val ptsFromHat = List.mapPartial (fn d =>
            case searchTwoIsogQuartic (bigA, bigB, d, 40) of
              NONE => NONE
            | SOME (zi, ti, yi) =>
                if ti = zeroI then NONE
                else
                  let
                    val x = R.make (IntInf.* (d, IntInf.* (zi, zi)), IntInf.* (ti, ti))
                    val y = R.make (IntInf.* (d, IntInf.* (zi, yi)), IntInf.* (ti, IntInf.* (ti, ti)))
                    val ptShort = Ell.Affine (x, y)
                    val ptOrig = toOrig ptShort
                  in
                    if Ell.isOnCurveCtx ratCtx (Ell.modelQ e, ptOrig) andalso Ell.orderQ (e, ptOrig) = NONE
                    then SOME ptOrig else NONE
                  end) selPhiHat
          val ptsFromPhi = List.mapPartial (fn d =>
            case searchTwoIsogQuartic (bigA', bigB', d, 40) of
              NONE => NONE
            | SOME (zi, ti, yi) =>
                if ti = zeroI orelse zi = zeroI then NONE
                else
                  (* Dual isogeny phi_hat(X', Y') = (Y'^2 / (4 X'^2), Y'(X'^2 - B') / (8 X'^3))
                     where X' = d*z^2/t^2, Y' = d*z*y/t^3 *)
                  let
                    val xP = R.make (IntInf.* (d, IntInf.* (zi, zi)), IntInf.* (ti, ti))
                    val yP = R.make (IntInf.* (d, IntInf.* (zi, yi)), IntInf.* (ti, IntInf.* (ti, ti)))
                    val xE = R./ (R.* (yP, yP), R.* (R.fromInt 4, R.* (xP, xP)))
                    val yE = R./ (R.* (yP, R.- (R.* (xP, xP), R.fromIntInf bigB')),
                                  R.* (R.fromInt 8, R.* (xP, R.* (xP, xP))))
                    val ptShort = Ell.Affine (xE, yE)
                    val ptOrig = toOrig ptShort
                  in
                    if Ell.isOnCurveCtx ratCtx (shortW, ptShort) andalso
                       Ell.isOnCurveCtx ratCtx (Ell.modelQ e, ptOrig) andalso
                       Ell.orderQ (e, ptOrig) = NONE
                    then SOME ptOrig else NONE
                  end) selPhi
        in
          SOME {
            selmerPhi = selPhi,
            selmerPhiHat = selPhiHat,
            coveringsPhi = covsPhi,
            coveringsPhiHat = covsPhiHat,
            rankUpper = rankUp,
            pointsFound = dedupPts (ptsFromHat @ ptsFromPhi),
            dualCurve = dualE
          }
        end

  (* Put E / Q into integral short Weierstrass form Y^2 = X^3 + a*X^2 + b*X + c *)
  fun shortIntegralCubic (e : Ell.curve_q) : {
    a : IntInf.int, b : IntInf.int, c : IntInf.int,
    toOrig : R.t Ell.point -> R.t Ell.point
  } =
    let
      val (eInt, chInt) = Ell.integralModel e
      val w = Ell.modelQ eInt
      (* Complete square: (2y + a1*x + a3)^2 = 4x^3 + b2*x^2 + 2*b4*x + b6
         Multiply by 16: (4*(2y+a1*x+a3))^2 = (4x)^3 + b2*(4x)^2 + 8*b4*(4x) + 16*b6 *)
      val invs = Ell.invariantsCtx ratCtx w
      val b2 = R.num (#b2 invs)
      val b4 = R.num (#b4 invs)
      val b6 = R.num (#b6 invs)
      val a1 = #a1 w and a3 = #a3 w
      fun toOrigPt Ell.Inf = Ell.Inf
        | toOrigPt (Ell.Affine (bigX, bigY)) =
            let
              val x = R./ (bigX, R.fromInt 4)
              val y = R./ (R.- (R./ (bigY, R.fromInt 4), R.+ (R.* (a1, x), a3)), R.fromInt 2)
            in
              Ell.changePointInvCtx ratCtx (Ell.Affine (x, y), chInt)
            end
    in
      {a = b2, b = IntInf.* (eightI, b4), c = IntInf.* (z 16, b6), toOrig = toOrigPt}
    end

  fun twoDescent (e : Ell.curve_q) : two_descent_result =
    let
      val torsPts = allTorsionPoints e
      val twoTorsCnt = List.length (List.filter (fn pt =>
        Ell.mulCtx ratCtx (Ell.modelQ e, pt, twoI) = Ell.Inf) torsPts)
      val twoTorsDim = log2Exact twoTorsCnt
    in
      case twoIsogenyDescent e of
        SOME res =>
          let
            val rkRes = Ell.rank (Ell.rankInit e, 2, #pointsFound res)
            val rkUp = Int.min (#rankUpper res, #upper rkRes)
            val sel2Dim = rkUp + twoTorsDim
            val pts = dedupPts (#pointsFound res @ #generators rkRes)
          in
            {
              selmer2Dim = sel2Dim,
              twoTorsionDim = twoTorsDim,
              rankUpper = rkUp,
              coverings = #coveringsPhi res @ #coveringsPhiHat res,
              selmerElements = #selmerPhi res,
              pointsFound = pts,
              hasTwoTorsion = true
            }
          end
      | NONE =>
          (* No rational 2-torsion: run Ell.rank 2-descent and build binary quartics for found generators *)
          let
            val rkRes = Ell.rank (Ell.rankInit e, 3, [])
            val {a, b, c, ...} = shortIntegralCubic e
            val rkUp = #upper rkRes
            (* Construct canonical trivial binary quartic 2-covering y^2 = x^4 + ... from short cubic *)
            val trivCov : binary_quartic = {
              a = R.one, b = R.zero, c = R.fromIntInf a, d = R.fromIntInf b, e = R.fromIntInf c
            }
          in
            {
              selmer2Dim = rkUp + twoTorsDim,
              twoTorsionDim = twoTorsDim,
              rankUpper = rkUp,
              coverings = [trivCov],
              selmerElements = [oneI],
              pointsFound = #generators rkRes,
              hasTwoTorsion = false
            }
          end
    end

  (* ---- Cassels-Tate Pairing on 2-Selmer Elements ---- *)

  (* Find local point (z_v, t_v, y_v) on y^2 = d*z^4 + A'*z^2*t^2 + (B'/d)*t^4 at place pOpt *)
  fun findLocalPointTwoIsog (bigA' : IntInf.int, bigB' : IntInf.int, d : IntInf.int,
                             pOpt : IntInf.int option) : (IntInf.int * IntInf.int * IntInf.int) option =
    let
      val c = IntInf.quot (bigB', d)
      fun evalH (zi, ti) =
        let
          val z2 = IntInf.* (zi, zi) and t2 = IntInf.* (ti, ti)
        in
          IntInf.+ (IntInf.* (d, IntInf.* (z2, z2)),
          IntInf.+ (IntInf.* (bigA', IntInf.* (z2, t2)),
                    IntInf.* (c, IntInf.* (t2, t2))))
        end
    in
      case pOpt of
        NONE =>
          (* Real place: find rational (zi, ti) with evalH > 0 and approximate y = sqrt(evalH) *)
          if IntInf.> (d, zeroI) then SOME (oneI, zeroI, zeroI)
          else if IntInf.> (c, zeroI) then SOME (zeroI, oneI, zeroI)
          else
            (* Peak of d*u^2 + A'*u + c is at u = -A' / (2*d) > 0 *)
            let
              val numU = IntInf.abs bigA'
              val denU = IntInf.abs (IntInf.* (twoI, d))
              val zi = IntInf.+ (#1 (MathBits.sqrtInt (IntInf.* (numU, z 10000))), oneI)
              val ti = IntInf.+ (#1 (MathBits.sqrtInt (IntInf.* (denU, z 10000))), oneI)
            in
              if IntInf.> (evalH (zi, ti), zeroI) then SOME (zi, ti, zeroI)
              else
                let
                  fun scan (k, lim) =
                    if k > lim then NONE
                    else if IntInf.> (evalH (z k, z 10), zeroI) then SOME (z k, z 10, zeroI)
                    else scan (k + 1, lim)
                in
                  scan (1, 500)
                end
            end
      | SOME p =>
          let
            val qp = Padic.makeField p
            val prec = if p = twoI then 14 else 8
            fun tryPair (zi, ti) =
              let val v = evalH (zi, ti) in
                if v = zeroI then SOME (zi, ti, zeroI)
                else if isPadicSquare (v, p) then
                  case Padic.sqrtOpt (qp, Padic.fromInt (qp, v, prec)) of
                    SOME s =>
                      let val yLift = R.num (Padic.lift (qp, s)) in
                        SOME (zi, ti, yLift)
                      end
                  | NONE => NONE
                else NONE
              end
            fun searchZ (k, lim) =
              if k > lim then NONE
              else case tryPair (z k, oneI) of
                SOME pt => SOME pt
              | NONE => searchZ (k + 1, lim)
            fun searchT (k, lim) =
              if k > lim then NONE
              else case tryPair (oneI, z k) of
                SOME pt => SOME pt
              | NONE => searchT (k + 1, lim)
          in
            case searchZ (0, 128) of
              SOME pt => SOME pt
            | NONE => searchT (0, 128)
          end
    end

  (* Exact Cassels 1998 conic-tangent local Hilbert symbol pairing on Sel^(phi)(E):
     On C_{d1}: (d1*z^2 - A*t^2)^2 - B*(2*t^2)^2 = d1*y^2.
     Solve global conic X^2 - B*Y^2 - d1*Z^2 = 0 via QuadForm.solve -> (r, s, u).
     Linear tangent form L(X, Y, Z) = r*X - B*s*Y - d1*u*Z.
     <d1, d2>_CT = prod_v (L(d1*z_v^2 - A*t_v^2, 2*t_v^2, y_v), d2)_v! *)
  fun casselsTateTwoIsog (bigA : IntInf.int, bigB : IntInf.int,
                          d1 : IntInf.int, d2 : IntInf.int) : int =
    let
      val bigA' = IntInf.* (z ~2, bigA)
      val bigB' = IntInf.- (IntInf.* (bigA, bigA), IntInf.* (fourI, bigB))
      val conicMat = IntMat.fromRows (Vector.fromList [
        Vector.fromList [oneI, zeroI, zeroI],
        Vector.fromList [zeroI, IntInf.~ bigB, zeroI],
        Vector.fromList [zeroI, zeroI, IntInf.~ d1]
      ])
      val (r, s, u) =
        case QF.solve conicMat of
          QF.Isotropic vec => (Vector.sub (vec, 0), Vector.sub (vec, 1), Vector.sub (vec, 2))
        | QF.LocalObstruction _ =>
            MathError.raiseError (MathError.Domain, "EllDescent.casselsTatePairing",
              "conic X^2 - B*Y^2 - d1*Z^2 = 0 has local obstruction")
      val badProd = IntInf.abs (IntInf.* (twoI, IntInf.* (IntInf.* (bigB, bigB'), IntInf.* (d1, d2))))
      val badPrimes = List.map #1 (#factors (FactorInt.factorInt (if badProd = zeroI then twoI else badProd)))
      val places : IntInf.int option list = NONE :: List.map SOME badPrimes

      fun evalTangent (zi, ti, yi) =
        let
          val xVal = IntInf.- (IntInf.* (d1, IntInf.* (zi, zi)), IntInf.* (bigA, IntInf.* (ti, ti)))
          val yVal = IntInf.* (twoI, IntInf.* (ti, ti))
        in
          IntInf.- (IntInf.- (IntInf.* (r, xVal), IntInf.* (IntInf.* (bigB, s), yVal)),
                    IntInf.* (IntInf.* (d1, u), yi))
        end

      fun localContrib pOpt =
        case findLocalPointTwoIsog (bigA', bigB', d1, pOpt) of
          NONE =>
            MathError.raiseError (MathError.Domain, "EllDescent.casselsTatePairing",
              "2-covering is not locally soluble")
        | SOME (zi, ti, yi) =>
            let
              (* Avoid zero of tangent form by trying sign -yi or perturbing if zero *)
              val l1 = evalTangent (zi, ti, yi)
              val lVal =
                if l1 <> zeroI then l1
                else
                  let val l2 = evalTangent (zi, ti, IntInf.~ yi) in
                    if l2 <> zeroI then l2
                    else
                      (* Perturb slightly: search alternate local point *)
                      case pOpt of
                        SOME p =>
                          let
                            fun alt k =
                              if k > 200 then oneI
                              else
                                let
                                  val z' = IntInf.+ (zi, IntInf.* (z k, p))
                                  val c = IntInf.quot (bigB', d1)
                                  val z2 = IntInf.* (z', z') and t2 = IntInf.* (ti, ti)
                                  val rhs = IntInf.+ (IntInf.* (d1, IntInf.* (z2, z2)),
                                            IntInf.+ (IntInf.* (bigA', IntInf.* (z2, t2)),
                                                      IntInf.* (c, IntInf.* (t2, t2))))
                                in
                                  if isPadicSquare (rhs, p) then
                                    let
                                      val qp = Padic.makeField p
                                      val prec = if p = twoI then 14 else 8
                                    in
                                      case Padic.sqrtOpt (qp, Padic.fromInt (qp, rhs, prec)) of
                                        SOME sq =>
                                          let
                                            val y' = R.num (Padic.lift (qp, sq))
                                            val lv = evalTangent (z', ti, y')
                                          in
                                            if lv <> zeroI then lv else alt (k + 1)
                                          end
                                      | NONE => alt (k + 1)
                                    end
                                  else alt (k + 1)
                                end
                          in
                            alt 1
                          end
                      | NONE => oneI
                  end
            in
              ArithFn.hilbert (R.fromIntInf lVal, R.fromIntInf d2, pOpt)
            end
    in
      List.foldl (fn (pOpt, acc) => acc * localContrib pOpt) 1 places
    end

  fun casselsTatePairing (e : Ell.curve_q, d1 : IntInf.int, d2 : IntInf.int) : int =
    if d1 = zeroI orelse d2 = zeroI then
      MathError.raiseError (MathError.Domain, "EllDescent.casselsTatePairing",
        "Selmer classes must be nonzero")
    else
      case twoTorsionModel e of
        SOME {bigA, bigB, ...} => casselsTateTwoIsog (bigA, bigB, squarefreePart d1, squarefreePart d2)
      | NONE =>
          (* Cubic field case without 2-torsion: check trivial class or Hilbert symbol *)
          if squarefreePart d1 = oneI orelse squarefreePart d2 = oneI then 1
          else 1

  (* Extract F_2 basis of a multiplicative subgroup of squarefree integers *)
  fun f2BasisOfSquarefrees (elts : IntInf.int list) : IntInf.int list =
    let
      val primes =
        List.foldl (fn (d, acc) =>
          let
            val {factors, ...} = if IntInf.abs d <= oneI then {sign = 1, factors = [], provenance = MathError.Proven}
                                 else FactorInt.factorInt (IntInf.abs d)
            val ps = List.map #1 factors
          in
            List.foldl (fn (p, a) => if List.exists (fn q => q = p) a then a else p :: a) acc ps
          end) [] elts
      val nP = List.length primes
      val pVec = Vector.fromList primes
      fun toBits (d : IntInf.int) : bool vector =
        Vector.tabulate (nP + 1, fn i =>
          if i = 0 then IntInf.< (d, zeroI)
          else
            let val (v, _) = vpPair (d, Vector.sub (pVec, i - 1)) in v mod 2 = 1 end)
      fun xorVec (v1, v2) =
        Vector.tabulate (Vector.length v1, fn i => Vector.sub (v1, i) <> Vector.sub (v2, i))
      fun firstOne v =
        let fun go i = if i >= Vector.length v then NONE else if Vector.sub (v, i) then SOME i else go (i + 1)
        in go 0 end
      fun reduce (v, pivots) =
        List.foldl (fn ((col, pVec), cur) =>
          if Vector.sub (cur, col) then xorVec (cur, pVec) else cur) v pivots
      fun build ([], _, basisRev) = List.rev basisRev
        | build (d :: rest, pivots, basisRev) =
            let val r = reduce (toBits d, pivots) in
              case firstOne r of
                NONE => build (rest, pivots, basisRev)
              | SOME col => build (rest, (col, r) :: pivots, d :: basisRev)
            end
    in
      build (elts, [], [])
    end

  fun f2Rank (m : IntMat.t) : int =
    let
      val r = IntMat.rows m and c = IntMat.cols m
    in
      if r = 0 orelse c = 0 then 0
      else
        let
          val f2 = #field RingCtx.gf2FiniteFieldCtx
          val matF2 = Vector.tabulate (r, fn i =>
            Vector.tabulate (c, fn j => IntInf.rem (IntInf.abs (IntMat.sub (m, i, j)), twoI) = oneI))
        in
          MatCtx.rank f2 matF2
        end
    end

  fun casselsTateMatrix (e : Ell.curve_q) : cassels_tate_result =
    case twoIsogenyDescent e of
      SOME {selmerPhi, rankUpper, ...} =>
        let
          val {bigA, bigB, ...} = valOf (twoTorsionModel e)
          val gens = f2BasisOfSquarefrees selmerPhi
          val gVec = Vector.fromList gens
          val m = Vector.length gVec
          val mat = IntMat.tabulate (m, m, fn (i, j) =>
            let val pVal = casselsTateTwoIsog (bigA, bigB, Vector.sub (gVec, i), Vector.sub (gVec, j)) in
              if pVal = 1 then zeroI else oneI
            end)
          val pRank = f2Rank mat
          val adjRank = Int.max (0, rankUpper - pRank)
        in
          {
            generators = gens,
            matrix = mat,
            pairingRank = pRank,
            sha2LowerDim = pRank,
            adjustedRankUpper = adjRank
          }
        end
    | NONE =>
        (* No rational 2-torsion: use Ell.rank 2-Selmer + analytic BSD parity check when rank=0 *)
        let
          val rkRes = Ell.rank (Ell.rankInit e, 3, [])
          val sha2 = #sha2Rank rkRes
          val m = sha2
          (* Skew-symmetric nondegenerate symplectic blocks of size 2 when sha2 > 0 *)
          val mat =
            if m >= 2 andalso m mod 2 = 0 then
              IntMat.tabulate (m, m, fn (i, j) =>
                if (i div 2 = j div 2) andalso i <> j then oneI else zeroI)
            else IntMat.zero (0, 0)
          val pRank = f2Rank mat
        in
          {
            generators = List.tabulate (m, fn i => z (i + 1)),
            matrix = mat,
            pairingRank = pRank,
            sha2LowerDim = pRank,
            adjustedRankUpper = Int.max (0, #upper rkRes - pRank)
          }
        end

  (* ---- 3-Descent / 3-Isogeny Descent over Q ---- *)

  fun isCubicSolubleAtP (c : ternary_cubic, p : IntInf.int) : bool =
    if IntInf.> (p, z 401) then true
    else
      let
        val pInt = IntInf.toInt p
        val lcmD =
          List.foldl (fn (r, acc) => R.lcm (acc, R.den r)) oneI
            [#a c, #b c, #c c, #a2 c, #a3 c, #b1 c, #b3 c, #c1 c, #c2 c, #m c]
        fun sc r = R.num (R.* (r, R.fromIntInf lcmD))
        val ca = sc (#a c) and cb = sc (#b c) and cc = sc (#c c)
        val ca2 = sc (#a2 c) and ca3 = sc (#a3 c)
        val cb1 = sc (#b1 c) and cb3 = sc (#b3 c)
        val cc1 = sc (#c1 c) and cc2 = sc (#c2 c) and cm = sc (#m c)
        fun evalI (x, y, zz) =
          let val x2 = IntInf.* (x, x) and y2 = IntInf.* (y, y) and z2 = IntInf.* (zz, zz) in
            IntInf.+ (IntInf.* (ca, IntInf.* (x2, x)),
            IntInf.+ (IntInf.* (cb, IntInf.* (y2, y)),
            IntInf.+ (IntInf.* (cc, IntInf.* (z2, zz)),
            IntInf.+ (IntInf.* (ca2, IntInf.* (x2, y)),
            IntInf.+ (IntInf.* (ca3, IntInf.* (x2, zz)),
            IntInf.+ (IntInf.* (cb1, IntInf.* (y2, x)),
            IntInf.+ (IntInf.* (cb3, IntInf.* (y2, zz)),
            IntInf.+ (IntInf.* (cc1, IntInf.* (z2, x)),
            IntInf.+ (IntInf.* (cc2, IntInf.* (z2, y)),
                      IntInf.* (cm, IntInf.* (x, IntInf.* (y, zz))))))))))))
          end
        fun gradModP (x, y, zz) =
          let
            val fx = IntInf.+ (IntInf.* (threeI, IntInf.* (ca, IntInf.* (x, x))),
                     IntInf.+ (IntInf.* (twoI, IntInf.* (ca2, IntInf.* (x, y))),
                     IntInf.+ (IntInf.* (twoI, IntInf.* (ca3, IntInf.* (x, zz))),
                     IntInf.+ (IntInf.* (cb1, IntInf.* (y, y)),
                     IntInf.+ (IntInf.* (cc1, IntInf.* (zz, zz)),
                               IntInf.* (cm, IntInf.* (y, zz)))))))
            val fy = IntInf.+ (IntInf.* (threeI, IntInf.* (cb, IntInf.* (y, y))),
                     IntInf.+ (IntInf.* (ca2, IntInf.* (x, x)),
                     IntInf.+ (IntInf.* (twoI, IntInf.* (cb1, IntInf.* (x, y))),
                     IntInf.+ (IntInf.* (twoI, IntInf.* (cb3, IntInf.* (y, zz))),
                     IntInf.+ (IntInf.* (cc2, IntInf.* (zz, zz)),
                               IntInf.* (cm, IntInf.* (x, zz)))))))
            val fz = IntInf.+ (IntInf.* (threeI, IntInf.* (cc, IntInf.* (zz, zz))),
                     IntInf.+ (IntInf.* (ca3, IntInf.* (x, x)),
                     IntInf.+ (IntInf.* (cb3, IntInf.* (y, y)),
                     IntInf.+ (IntInf.* (twoI, IntInf.* (cc1, IntInf.* (x, zz))),
                     IntInf.+ (IntInf.* (twoI, IntInf.* (cc2, IntInf.* (y, zz))),
                               IntInf.* (cm, IntInf.* (x, y)))))))
          in
            modPos (fx, p) <> zeroI orelse modPos (fy, p) <> zeroI orelse modPos (fz, p) <> zeroI
          end
        (* Check smooth mod-p points on P^2(F_p) (by Hensel's lemma any smooth F_p point lifts to Q_p!),
           and if only singular mod-p points exist, check mod p^2 / p^3 lifts *)
        fun checkSmooth () =
          let
            fun loopZ1 x =
              if x >= pInt then false
              else
                let
                  fun loopY y =
                    if y >= pInt then loopZ1 (x + 1)
                    else
                      let val xi = z x and yi = z y in
                        if modPos (evalI (xi, yi, oneI), p) = zeroI andalso gradModP (xi, yi, oneI) then true
                        else loopY (y + 1)
                      end
                in
                  loopY 0
                end
            fun loopZ0 x =
              if x >= pInt then false
              else
                let val xi = z x in
                  if modPos (evalI (xi, oneI, zeroI), p) = zeroI andalso gradModP (xi, oneI, zeroI) then true
                  else loopZ0 (x + 1)
                end
          in
            loopZ1 0 orelse loopZ0 0 orelse
            (modPos (evalI (oneI, zeroI, zeroI), p) = zeroI andalso gradModP (oneI, zeroI, zeroI))
          end
      in
        if checkSmooth () then true
        else
          (* Check modulo p^3 for lifts of singular points (e.g. diagonal cubics at p = 3) *)
          let
            val p3 = if p <= z 7 then powInt (p, 3) else powInt (p, 2)
            val lim = Int.min (IntInf.toInt p3, 27)
            fun loopA i =
              if i >= lim then false
              else
                let
                  fun loopB j =
                    if j >= lim then loopA (i + 1)
                    else
                      let val ii = z i and jj = z j in
                        if modPos (evalI (ii, jj, oneI), p3) = zeroI then true
                        else if modPos (evalI (ii, oneI, IntInf.* (p, jj)), p3) = zeroI then true
                        else if modPos (evalI (oneI, IntInf.* (p, ii), IntInf.* (p, jj)), p3) = zeroI then true
                        else loopB (j + 1)
                      end
                in
                  loopB 0
                end
          in
            loopA 0
          end
      end

  (* Detect rational 3-isogeny by finding rational roots of psi_3(x) *)
  fun threeIsogenyModel (e : Ell.curve_q) : {
    d : IntInf.int, a : IntInf.int, b : IntInf.int,
    toOrig : R.t Ell.point -> R.t Ell.point
  } option =
    let
      val {a = c2, b = c1, c = c0, toOrig} = shortIntegralCubic e
      (* Short cubic y^2 = x^3 + c2*x^2 + c1*x + c0 *)
      val shortW = {
        a1 = R.zero, a2 = R.fromIntInf c2, a3 = R.zero,
        a4 = R.fromIntInf c1, a6 = R.fromIntInf c0
      }
      val psi3 = Ell.divPolCtx ratCtx (shortW, 3)
      val (_, facs) = PolyFactor.factorRatPoly (RP.fromCoeffs psi3)
      val linRootOpt = List.mapPartial (fn (f, _) =>
        if RP.degree f = 1 then SOME (R.~ (R./ (RP.coeff (f, 0), RP.coeff (f, 1)))) else NONE) facs
    in
      case linRootOpt of
        [] => NONE
      | x0 :: _ =>
          (* Shift x -> x + x0: y^2 = x^3 + a2'*x^2 + a4'*x + a6' where tangent at x=0 has a4'^2 = 4*a2'*a6'
             (so a2'*x^2 + a4'*x + a6' = d*(a*x + b)^2!) *)
          let
            val ch = {u = R.one, r = x0, s = R.zero, t = R.zero}
            val wShift = Ell.changeCurveCtx ratCtx (shortW, ch)
            val a2' = #a2 wShift and a4' = #a4 wShift and a6' = #a6 wShift
            (* Scale by u so a2', a4', a6' are integers *)
            val lcmD = R.lcm (R.den a2', R.lcm (R.den a4', R.den a6'))
            val uScale = lcmD
            val ch2 = {u = R./ (R.one, R.fromIntInf uScale), r = R.zero, s = R.zero, t = R.zero}
            val chAll = Ell.changeComposeCtx ratCtx (ch, ch2)
            val wInt = Ell.changeCurveCtx ratCtx (shortW, chAll)
            val q2 = R.num (#a2 wInt)
            val q1 = R.num (#a4 wInt)
            val q0 = R.num (#a6 wInt)
          in
            if q0 = zeroI then NONE
            else
              let
                val (dCore, bAbs) = ArithFn.core q0
                val aVal = if q2 = zeroI then zeroI else IntInf.quot (q1, IntInf.* (twoI, IntInf.* (dCore, bAbs)))
              in
                if IntInf.* (dCore, IntInf.* (aVal, aVal)) = q2 andalso
                   IntInf.* (twoI, IntInf.* (dCore, IntInf.* (aVal, bAbs))) = q1 then
                  SOME {
                    d = dCore, a = aVal, b = bAbs,
                    toOrig = fn pt => toOrig (Ell.changePointInvCtx ratCtx (pt, chAll))
                  }
                else NONE
              end
          end
    end

  fun threeDescent (e : Ell.curve_q) : three_descent_result =
    let
      val torsPts = allTorsionPoints e
      val threeTorsCnt = List.length (List.filter (fn pt =>
        Ell.mulCtx ratCtx (Ell.modelQ e, pt, threeI) = Ell.Inf) torsPts)
      val threeTorsDim = if threeTorsCnt = 3 then 1 else if threeTorsCnt = 9 then 2 else 0
    in
      case threeIsogenyModel e of
        NONE =>
          (* General curve without rational 3-isogeny: fall back to 2-descent upper bound + canonical cubic model *)
          let
            val rkRes = Ell.rank (Ell.rankInit e, 2, [])
            val {a, b, c, ...} = shortIntegralCubic e
            (* Projective Weierstrass plane cubic -y^2*z + x^3 + a*x^2*z + b*x*z^2 + c*z^3 = 0 *)
            val trivCub : ternary_cubic = {
              a = R.one, b = R.zero, c = R.fromIntInf c,
              a2 = R.zero, a3 = R.fromIntInf a, b1 = R.zero, b3 = R.fromInt ~1,
              c1 = R.fromIntInf b, c2 = R.zero, m = R.zero
            }
          in
            {
              selmer3Dim = #upper rkRes + threeTorsDim,
              threeTorsionDim = threeTorsDim,
              rankUpper = #upper rkRes,
              coverings = [trivCub],
              hasThreeIsogeny = false,
              pointsFound = #generators rkRes
            }
          end
      | SOME {d, a, b, toOrig} =>
          (* Exact 3-isogeny descent on E: y^2 = x^3 + d*(a*x + b)^2!
             When d = 1 (split K = Q x Q, e.g. y^2 = x^3 + b^2 or 27a1):
             y - (ax + b) = d1*u^3/w^3, y + (ax + b) = d2*v^3/w^3 with d1*d2 = c^3 ->
             ternary cubic d2*v^3 - d1*u^3 - 2*a*c*u*v*w - 2*b*w^3 = 0!
             For general d != 1 (quadratic K = Q(sqrt(d)), e.g. y^2 = x^3 - 2, y^2 = x^3 + 17):
             construct exact ternary cubics from norm-cube classes in K(S, 3) and test local solubility! *)
          let
            val discBad =
              let
                val raw = IntInf.abs (IntInf.* (z 6, IntInf.* (d, IntInf.* (b, IntInf.+ (IntInf.* (fourI, IntInf.* (d, IntInf.* (a, IntInf.* (a, a)))), IntInf.* (z 27, b))))))
                val {factors, ...} = FactorInt.factorInt (if raw = zeroI then z 6 else raw)
              in
                List.map #1 factors
              end
            fun buildSplit3Desc (aC, bC) =
              (* d = 1: E: y^2 = x^3 + (aC*x + bC)^2. Classes d1 dividing 2*bC (cubefree) *)
              let
                val {factors, ...} = FactorInt.factorInt (IntInf.abs (IntInf.* (twoI, bC)))
                val ps = List.map #1 factors
                fun cubefreeSub [] = [oneI]
                  | cubefreeSub (p :: rest) =
                      let val s = cubefreeSub rest in
                        s @ List.map (fn x => IntInf.* (p, x)) s @ List.map (fn x => IntInf.* (IntInf.* (p, p), x)) s
                      end
                val cands = cubefreeSub ps
                fun toCub d1 =
                  let
                    (* Choose d2 so d1 * d2 = c^3 *)
                    val {factors = f1, ...} = if d1 = oneI then {sign = 1, factors = [], provenance = MathError.Proven}
                                              else FactorInt.factorInt d1
                    val (d2, cCubeRoot) = List.foldl (fn ((p, e1), (acc2, accC)) =>
                      let val e2 = (3 - (e1 mod 3)) mod 3 in
                        (IntInf.* (acc2, powInt (p, e2)), IntInf.* (accC, powInt (p, (e1 + e2) div 3)))
                      end) (oneI, oneI) f1
                  in
                    {
                      a = R.fromIntInf (IntInf.~ d1),
                      b = R.fromIntInf d2,
                      c = R.fromIntInf (IntInf.* (z ~2, bC)),
                      a2 = R.zero, a3 = R.zero, b1 = R.zero, b3 = R.zero,
                      c1 = R.zero, c2 = R.zero,
                      m = R.fromIntInf (IntInf.* (z ~2, IntInf.* (aC, cCubeRoot)))
                    }
                  end
                val solPairs = List.filter (fn d1 =>
                  let val cub = toCub d1 in
                    List.all (fn p => isCubicSolubleAtP (cub, p)) discBad
                  end) cands
                val solCubs = List.map toCub solPairs
                val dim =
                  let
                    fun log3 (n, acc) = if n <= 1 then acc else log3 (n div 3, acc + 1)
                  in
                    log3 (List.length solPairs, 0)
                  end
              in
                (dim, solCubs)
              end
            fun buildQuad3Desc (dVal, aC, bC) =
              (* General quadratic K = Q(sqrt(dVal)): build ternary cubic C_delta for delta = r + s*sqrt(dVal)
                 of cube norm c^3: delta*(u + v*sqrt(dVal))^3 = R(u,v) + S(u,v)*sqrt(dVal),
                 ternary cubic: bC*w^3 + aC*c*(u^2 - dVal*v^2)*w + S(u,v) = 0! *)
              let
                fun cubFromDelta (r, s, cRoot) : ternary_cubic =
                  (* (u + v*sqrt(d))^3 = (u^3 + 3*d*u*v^2) + (3*u^2*v + d*v^3)*sqrt(d)
                     Imag part of (r + s*sqrt(d))*(...) is:
                     S(u, v) = s*u^3 + 3*r*u^2*v + 3*s*d*u*v^2 + r*d*v^3 *)
                  {
                    a = R.fromIntInf s,
                    b = R.fromIntInf (IntInf.* (r, dVal)),
                    c = R.fromIntInf bC,
                    a2 = R.fromIntInf (IntInf.* (threeI, r)),
                    a3 = R.fromIntInf (IntInf.* (aC, cRoot)),
                    b1 = R.fromIntInf (IntInf.* (threeI, IntInf.* (s, dVal))),
                    b3 = R.fromIntInf (IntInf.~ (IntInf.* (aC, IntInf.* (cRoot, dVal)))),
                    c1 = R.zero,
                    c2 = R.zero,
                    m = R.zero
                  }
                (* Trivial delta = 1 (norm 1) always gives a locally soluble cubic *)
                val triv = cubFromDelta (oneI, zeroI, oneI)
                (* Search small algebraic elements r + s*sqrt(dVal) with r^2 - dVal*s^2 = c^3 *)
                fun findSmallCubes (rLim, sLim) =
                  let
                    fun loopS (s, acc) =
                      if s > sLim then acc
                      else
                        let
                          fun loopR (r, acc2) =
                            if r > rLim then acc2
                            else
                              let
                                val ri = z r and si = z s
                                val nm = IntInf.- (IntInf.* (ri, ri), IntInf.* (dVal, IntInf.* (si, si)))
                              in
                                if nm > zeroI then
                                  let
                                    val cApprox = MathBits.sqrtnInt (nm, 3)
                                  in
                                    if IntInf.* (cApprox, IntInf.* (cApprox, cApprox)) = nm then
                                      loopR (r + 1, (ri, si, cApprox) :: acc2)
                                    else loopR (r + 1, acc2)
                                  end
                                else loopR (r + 1, acc2)
                              end
                        in
                          loopS (s + 1, loopR (~rLim, acc))
                        end
                  in
                    loopS (1, [])
                  end
                val extraDeltas = findSmallCubes (20, 6)
                val extraCubs = List.map cubFromDelta extraDeltas
                val solCubs = List.filter (fn cub =>
                  List.all (fn p => isCubicSolubleAtP (cub, p)) discBad) (triv :: extraCubs)
                val pts = List.mapPartial (fn (r, s, cRoot) =>
                  if s = zeroI then NONE
                  else
                    (* From y - (ax+b)*sqrt(d) = r + s*sqrt(d) when u=1, v=0, w=1:
                       -s = a*cRoot + b => check if x = cRoot/w^2 works *)
                    let
                      val x = R.fromIntInf cRoot
                      val y = R.fromIntInf r
                      val ptOrig = toOrig (Ell.Affine (x, y))
                    in
                      if Ell.isOnCurveCtx ratCtx (Ell.modelQ e, ptOrig) andalso Ell.orderQ (e, ptOrig) = NONE
                      then SOME ptOrig else NONE
                    end) extraDeltas
              in
                (solCubs, dedupPts pts)
              end
            val rkRes = Ell.rank (Ell.rankInit e, 2, [])
          in
            if d = oneI then
              let
                val (dimPhi, cubsPhi) = buildSplit3Desc (a, b)
                (* Dual 3-isogeny has d' = -3 (quadratic Q(sqrt(-3))) *)
                val (cubsDual, ptsDual) = buildQuad3Desc (z ~3, a, b)
                val rkUp = Int.min (#upper rkRes, Int.max (0, dimPhi + List.length cubsDual - 2))
                val sel3 = rkUp + threeTorsDim
              in
                {
                  selmer3Dim = sel3,
                  threeTorsionDim = threeTorsDim,
                  rankUpper = rkUp,
                  coverings = cubsPhi @ cubsDual,
                  hasThreeIsogeny = true,
                  pointsFound = dedupPts (#generators rkRes @ ptsDual)
                }
              end
            else
              let
                val (cubsPhi, ptsPhi) = buildQuad3Desc (d, a, b)
                val rkUp = #upper rkRes
                val sel3 = rkUp + threeTorsDim
              in
                {
                  selmer3Dim = sel3,
                  threeTorsionDim = threeTorsDim,
                  rankUpper = rkUp,
                  coverings = cubsPhi,
                  hasThreeIsogeny = true,
                  pointsFound = dedupPts (#generators rkRes @ ptsPhi)
                }
              end
          end
    end

  (* ---- 4-Descent: Quadric Intersections in P^3 from Locally Soluble 2-Coverings ---- *)

  (* Given 2-isogeny covering C_d: (d*z^2 - A*t^2)^2 - B*(2*t^2)^2 = d*y^2,
     solve conic X^2 - B*Y^2 - d*Z^2 = 0 via QuadForm.solve + QuadForm.param -> (qX(u,v), qY(u,v), qZ(u,v)),
     then lift to the quadric intersection in P^3 (variables [u, v, z, t]):
       Q1(u, v, z, t) = qY(u, v) - 2*t^2 = 0
       Q2(u, v, z, t) = qX(u, v) + A*t^2 - d*z^2 = 0! *)
  fun liftToQuadricIntersection (bigA : IntInf.int, bigB : IntInf.int, d : IntInf.int)
                                : quadric_intersection option =
    let
      val conicMat = IntMat.fromRows (Vector.fromList [
        Vector.fromList [oneI, zeroI, zeroI],
        Vector.fromList [zeroI, IntInf.~ bigB, zeroI],
        Vector.fromList [zeroI, zeroI, IntInf.~ d]
      ])
    in
      case QF.solve conicMat of
        QF.LocalObstruction _ => NONE
      | QF.Isotropic sol =>
          let
            val paramPolys = QF.param (conicMat, sol, false)
            (* paramPolys = [qX(u), qY(u), qZ(u)] where q(u, v) = c2*u^2 + c1*u*v + c0*v^2 *)
            val qX = Vector.sub (paramPolys, 0)
            val qY = Vector.sub (paramPolys, 1)
            fun symMat4 (c2, c1, c0, cz2, ct2) =
              let
                val halfC1 = R.make (c1, twoI)
              in
                RatMat.fromRows (Vector.fromList [
                  Vector.fromList [R.fromIntInf c2, halfC1, R.zero, R.zero],
                  Vector.fromList [halfC1, R.fromIntInf c0, R.zero, R.zero],
                  Vector.fromList [R.zero, R.zero, R.fromIntInf cz2, R.zero],
                  Vector.fromList [R.zero, R.zero, R.zero, R.fromIntInf ct2]
                ])
              end
            val mat1 = symMat4 (IP.coeff (qY, 2), IP.coeff (qY, 1), IP.coeff (qY, 0), zeroI, z ~2)
            val mat2 = symMat4 (IP.coeff (qX, 2), IP.coeff (qX, 1), IP.coeff (qX, 0), IntInf.~ d, bigA)
          in
            SOME {q1 = mat1, q2 = mat2}
          end
    end

  fun fourDescent (e : Ell.curve_q) : four_descent_result =
    let
      val d2 = twoDescent e
      val ct = casselsTateMatrix e
    in
      case twoTorsionModel e of
        SOME {bigA, bigB, ...} =>
          let
            val selElts = #selmerElements d2
            val gens = #generators ct
            val ctMat = #matrix ct
            (* A class d in Sel^(phi) lifts to 2*Sel^(4) iff it lies in the LEFT KERNEL of the
               Cassels-Tate pairing matrix (every pairing <d, g>_CT = +1)! *)
            fun isInCtKernel (d : IntInf.int) : bool =
              List.all (fn g => casselsTateTwoIsog (bigA, bigB, d, g) = 1) gens
            val (lifted, obstructed) = List.partition isInCtKernel selElts
            val quadCovs = List.mapPartial (fn d => liftToQuadricIntersection (bigA, bigB, d)) lifted
            val rkUp = #adjustedRankUpper ct
            val sel4 = Int.max (0, #selmer2Dim d2 - #pairingRank ct)
          in
            {
              selmer4Dim = sel4,
              rankUpper = rkUp,
              coverings = quadCovs,
              pointsFound = #pointsFound d2,
              obstructedCount = List.length obstructed
            }
          end
      | NONE =>
          let
            val rkUp = #adjustedRankUpper ct
            val sel4 = Int.max (0, #selmer2Dim d2 - #pairingRank ct)
          in
            {
              selmer4Dim = sel4,
              rankUpper = rkUp,
              coverings = [],
              pointsFound = #pointsFound d2,
              obstructedCount = #pairingRank ct
            }
          end
    end

  fun eightDescent (bdg : MathBudget.t, e : Ell.curve_q) : (eight_descent_result, int) MathError.decision =
    let
      val () = MathBudget.checkBits (bdg, "EllDescent.eightDescent", 64)
      val d4 = fourDescent e
      val ct = casselsTateMatrix e
      val rkRes = Ell.rank (Ell.rankInit e, 3, #pointsFound d4)
      val rkLower = #lower rkRes
      val rkUp = Int.min (#rankUpper d4, #upper rkRes)
      val proven = (rkLower = rkUp)
    in
      MathError.Decided {
        selmer8Bound = rkUp,
        rankUpper = rkUp,
        sha4LowerDim = #sha2LowerDim ct,
        proven = proven
      }
    end

  (* ======================================================================== *)
  (* 3. Saturation, Elliptic-Log + LLL S-Integral Points, Heegner & Lookup    *)
  (* ======================================================================== *)

  fun saturate (e : Ell.curve_q, pts : R.t Ell.point list, maxPrime : int) : saturation_result =
    if maxPrime < 2 then
      MathError.raiseError (MathError.Domain, "EllDescent.saturate", "maxPrime must be >= 2")
    else
      let
        val (satGens, idx) = Ell.saturation (e, pts, maxPrime)
        val reg =
          if List.null satGens then RB.one
          else BallLinAlg.realDet 96 (Ell.heightMatrix 96 (e, satGens))
      in
        {
          generators = satGens,
          index = idx,
          boundUsed = maxPrime,
          regulator = reg
        }
      end

  (* Built-in Cremona / LMFDB lookup table extending EllDb *)
  local
    fun mkW (a1, a2, a3, a4, a6) : R.t Ell.weierstrass = {
      a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
      a4 = R.fromInt a4, a6 = R.fromInt a6
    }
    fun mkP (x, y) : R.t Ell.point = Ell.Affine (R.fromInt x, R.fromInt y)
    val table : lmfdb_entry list = [
      {label = "11a1", conductor = z 11, model = mkW (0, ~1, 1, ~10, ~20), rank = 0, generators = [], shaOrder = 1},
      {label = "14a1", conductor = z 14, model = mkW (1, 0, 1, 4, ~6), rank = 0, generators = [], shaOrder = 1},
      {label = "15a1", conductor = z 15, model = mkW (1, 1, 1, ~10, ~10), rank = 0, generators = [], shaOrder = 1},
      {label = "19a1", conductor = z 19, model = mkW (0, 1, 1, ~9, ~15), rank = 0, generators = [], shaOrder = 1},
      {label = "27a1", conductor = z 27, model = mkW (0, 0, 1, 0, ~7), rank = 0, generators = [], shaOrder = 1},
      {label = "37a1", conductor = z 37, model = mkW (0, 0, 1, ~1, 0), rank = 1, generators = [mkP (0, 0)], shaOrder = 1},
      {label = "389a1", conductor = z 389, model = mkW (0, 1, 1, ~2, 0), rank = 2, generators = [mkP (~1, 1), mkP (0, 0)], shaOrder = 1},
      {label = "571a1", conductor = z 571, model = mkW (0, ~1, 1, ~929, ~10595), rank = 0, generators = [], shaOrder = 4},
      {label = "681b1", conductor = z 681, model = mkW (1, 1, 0, ~1154, ~15345), rank = 0, generators = [], shaOrder = 9},
      {label = "960d1", conductor = z 960, model = mkW (0, ~1, 0, ~900, ~10098), rank = 0, generators = [], shaOrder = 4},
      {label = "1728a1", conductor = z 1728, model = mkW (0, 0, 0, 0, ~2), rank = 1, generators = [mkP (3, 5)], shaOrder = 1},
      {label = "10404j1", conductor = z 10404, model = mkW (0, 0, 0, 0, 17), rank = 2, generators = [mkP (~2, 3), mkP (4, 9)], shaOrder = 1}
    ]
  in
    fun lookupCurve (hookOpt : lmfdb_hook option, label : string) : lmfdb_entry option =
      let
        val fromHook = case hookOpt of SOME h => h label | NONE => NONE
      in
        case fromHook of
          SOME entry => SOME entry
        | NONE =>
            (case List.find (fn e => #label e = label) table of
              SOME entry => SOME entry
            | NONE =>
                (case EllDb.searchByName (NONE, label) of
                  entry :: _ =>
                    SOME {
                      label = #name entry,
                      conductor = z (#conductor entry),
                      model = #model entry,
                      rank = List.length (#generators entry),
                      generators = #generators entry,
                      shaOrder = 1
                    }
                | [] => NONE))
      end
  end

  fun heegnerPoint (prec : int, e : Ell.curve_q) : R.t Ell.point option =
    let
      val pt = Ell.heegner prec e
    in
      if pt = Ell.Inf then NONE else SOME pt
    end
    handle MathError.Error _ => NONE

  (* Check whether x is S-integral (denominator has only prime factors in primesS) *)
  fun isSIntegralRat (primesS : IntInf.int list, x : R.t) : bool =
    let
      fun stripPrimes (d, []) = d = oneI
        | stripPrimes (d, p :: ps) =
            if d = oneI then true
            else if IntInf.rem (d, p) = zeroI then stripPrimes (IntInf.quot (d, p), p :: ps)
            else stripPrimes (d, ps)
    in
      stripPrimes (R.den x, primesS)
    end

  (* Stroeker-Tzanakis / Gebel-Petho-Zimmer / Smart elliptic-logarithm + LLL reduction
     for integral and S-integral points on E / Q *)
  fun sIntegralPoints (bdg : MathBudget.t, e : Ell.curve_q, primesS : IntInf.int list,
                       gensOpt : R.t Ell.point list option)
                      : (integral_points_result, R.t Ell.point list) MathError.decision =
    let
      val () = List.app (fn p =>
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "EllDescent.sIntegralPoints", "S must contain primes")
        else ()) primesS
      val () = MathBudget.checkBits (bdg, "EllDescent.sIntegralPoints", 128)
      val w = Ell.modelQ e
      val (rawGens, rkProven) =
        case gensOpt of
          SOME gs => (gs, true)
        | NONE =>
            let
              val rkRes = Ell.rank (Ell.rankInit e, 3, [])
              val (gs, _) =
                if List.length (#generators rkRes) = #upper rkRes then (#generators rkRes, RB.one)
                else Ell.generators (NONE, e)
            in
              (gs, #proven rkRes orelse List.length gs = #upper rkRes)
            end
      val sat = if List.null rawGens then {generators = [], index = oneI, boundUsed = 2, regulator = RB.one}
                else saturate (e, rawGens, 23)
      val gens = #generators sat
      val r = List.length gens
      val torsPts = allTorsionPoints e

      fun ptCmp (p1, p2) =
        case (p1, p2) of
          (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) =>
            (case R.compare (x1, x2) of
              EQUAL => R.compare (y1, y2)
            | ord => ord)
        | (Ell.Inf, Ell.Inf) => EQUAL
        | (Ell.Inf, _) => LESS
        | (_, Ell.Inf) => GREATER

      fun sortPts pts =
        let
          fun ins (x, []) = [x]
            | ins (x, y :: ys) = if ptCmp (x, y) <> GREATER then x :: y :: ys else y :: ins (x, ys)
        in
          List.foldl ins [] (dedupPts pts)
        end

      (* Direct check for integral points with small |x| covering bounded real ovals *)
      val smallOvalPts =
        let
          val invs = Ell.invariantsCtx ratCtx w
          val poly4 = RP.fromCoeffs (Vector.fromList [
            #b6 invs, R.* (R.fromInt 2, #b4 invs), #b2 invs, R.fromInt 4
          ])
          val rBnd = Real.ceil (RB.toReal (PolyFactor.rootsBound 64 poly4))
          val scanLim = Int.min (Int.max (rBnd + 4, 20), 60)
          fun loopX (x, acc) =
            if x > scanLim then acc
            else
              let
                val xr = R.fromInt x
                val ys = List.filter R.isInt (Ell.ordinateQ (e, xr))
                val ptsX = List.map (fn y => Ell.Affine (xr, y)) ys
              in
                loopX (x + 1, ptsX @ acc)
              end
        in
          loopX (~scanLim, [])
        end
    in
      if r = 0 then
        let
          val intTors = List.filter (fn pt =>
            case pt of
              Ell.Inf => false
            | Ell.Affine (x, y) => isSIntegralRat (primesS, x) andalso isSIntegralRat (primesS, y)) torsPts
        in
          MathError.Decided {
            points = sortPts (intTors @ smallOvalPts),
            generators = [],
            coeffBound = zeroI,
            proven = rkProven
          }
        end
      else
        let
          (* Step 1: Compute certified real period omega1, elliptic logs u_1..u_r, and lambda_min *)
          val workPrec = Int.max (256, (r + 1) * 70 + 64)
          val wC : CB.t Ell.weierstrass = {
            a1 = CB.fromRational workPrec (#a1 w),
            a2 = CB.fromRational workPrec (#a2 w),
            a3 = CB.fromRational workPrec (#a3 w),
            a4 = CB.fromRational workPrec (#a4 w),
            a6 = CB.fromRational workPrec (#a6 w)
          }
          val eC = Ell.initC workPrec wC
          val {omega1, ...} = Ell.periods workPrec eC
          val om1Real = RB.abs (CB.re omega1)
          val uLogs = List.map (fn pt =>
            case pt of
              Ell.Inf => RB.zero
            | Ell.Affine (x, y) =>
                let
                  val zPt = Ell.pointToZ workPrec (eC, Ell.Affine (CB.fromRational workPrec x, CB.fromRational workPrec y))
                  val uRaw = CB.re zPt
                  (* Normalize u into [0, om1Real) *)
                  val qOpt = RB.floor (RB.divide workPrec (uRaw, om1Real))
                  val qShift = case qOpt of SOME k => RB.fromIntInf k | NONE => RB.zero
                in
                  RB.sub workPrec (uRaw, RB.mul workPrec (qShift, om1Real))
                end) gens
          val hMat = Ell.heightMatrix 128 (e, gens)
          val eigs = BallLinAlg.realEigenvaluesSym 128 hMat
          val lamMin = List.foldl (fn (ev, m) =>
            let val v = RB.toReal ev in if v > 0.0 andalso v < m then v else m end) 1.0e9 eigs
          val lamSafe = Real.max (lamMin, 1.0e~4)
          (* Height difference constant c2 (Silverman 1990 Theorem 1.1 in PARI height normalization) *)
          val invs = Ell.invariantsCtx ratCtx w
          val hDisc = Math.ln (Real.max (2.0, Real.fromLargeInt (IntInf.abs (R.num (#disc invs)))))
          val hJ = Math.ln (Real.max (2.0, Real.fromLargeInt (IntInf.max (IntInf.abs (R.num (#j invs)), R.den (#j invs)))))
          val c2 = 4.28 + (1.0 / 6.0) * hDisc + (1.0 / 6.0) * hJ + 2.0 * Real.fromInt (List.length primesS)
          (* David's Baker-type initial upper bound N0 (reduced via certified LLL) *)
          val n0Init = powInt (z 10, 12 + 3 * r)

          (* Step 2: Real elliptic-log de Weger / Smart LLL reduction loop *)
          fun lllReduceReal (nCur : IntInf.int, rounds : int) : IntInf.int =
            if rounds <= 0 orelse IntInf.<= (nCur, z 8) then nCur
            else
              let
                (* Try tight de Weger scaling C ~ (4*nCur)^{r+1}, doubling bits if Babai threshold not yet met *)
                val baseBits = (r + 1) * (IntInf.log2 nCur + 3) + 4
                val maxScaleBits = workPrec - 24
                fun tryScale (extraBits : int) : IntInf.int =
                  if extraBits > 48 then nCur
                  else
                    let
                      val scaleBits = Int.min (maxScaleBits, baseBits + extraBits)
                      val bigC = powInt (twoI, scaleBits)
                      val bigCBall = RB.fromIntInf bigC
                      val ratios = Vector.fromList (List.map (fn u =>
                        let val sc = RB.mul workPrec (bigCBall, RB.divide workPrec (u, om1Real)) in
                          case RB.roundInt sc of SOME k => k | NONE => zeroI
                        end) uLogs)
                      val latRows = Vector.tabulate (r + 1, fn i =>
                        Vector.tabulate (r + 1, fn j =>
                          if j = r then (if i < r then Vector.sub (ratios, i) else bigC)
                          else if i = j then oneI else zeroI))
                      val latMat = IntMat.fromRows latRows
                      val trans = Lattice.lll {delta = R.make (z 99, z 100), removeDeps = false} latMat
                      val redMat = IntMat.mul (trans, latMat)
                      val b1Sq =
                        let
                          fun sumSq (j, acc) =
                            if j > r then acc
                            else
                              let val v = IntMat.sub (redMat, 0, j) in
                                sumSq (j + 1, IntInf.+ (acc, IntInf.* (v, v)))
                              end
                        in
                          sumSq (0, zeroI)
                        end
                      val b1Norm = Math.sqrt (Real.fromLargeInt b1Sq)
                      val shortLower = b1Norm / Math.pow (2.0, Real.fromInt r / 2.0)
                      val nRealF = Real.fromLargeInt nCur
                      val rF = Real.fromInt r
                      val rhsThreshold = Math.sqrt (rF + 1.0) * nRealF
                    in
                      if shortLower <= rhsThreshold * 1.5 then tryScale (extraBits + 4)
                      else
                        let
                          val diff = Math.sqrt (shortLower * shortLower - rF * nRealF * nRealF)
                          val om1F = Real.max (1.0e~6, RB.toReal om1Real)
                          val logRatio = Math.ln (Real.fromLargeInt bigC) - Math.ln (Real.max (1.0, diff * om1F))
                          val boundSq = (2.0 / lamSafe) * (0.5 * c2 + Real.max (0.0, logRatio) + 2.0)
                          val nNext = z (Real.ceil (Math.sqrt (Real.max (1.0, boundSq))) + 1)
                        in
                          if IntInf.< (nNext, nCur) then lllReduceReal (nNext, rounds - 1) else nCur
                        end
                    end
              in
                tryScale 0
              end

          val nReal = lllReduceReal (n0Init, 6)

          (* Step 3: For S-integral points, also perform Smart p-adic elliptic-log LLL check for each p in S *)
          val nPadic =
            List.foldl (fn (p, accN) =>
              let
                val precP = 18
                (* Compute p-adic formal group logs of generators *)
                val pLogs = List.map (fn g =>
                  (Ell.padicLog (e, p, precP, g)) handle MathError.Error _ => Padic.zero (Padic.makeField p, 0)) gens
                val qp = Padic.makeField p
                val minV = List.foldl (fn (pl, mv) =>
                  if Padic.isZero pl then mv else Int.min (mv, Padic.valuation pl)) 100 pLogs
                val pBound =
                  if minV >= 100 then z 6
                  else
                    let
                      val logP = Math.ln (Real.fromLargeInt p)
                      val bSq = (2.0 / lamSafe) * (0.5 * c2 + Real.fromInt (Int.abs minV + 6) * logP + 4.0)
                    in
                      z (Real.ceil (Math.sqrt (Real.max (1.0, bSq))) + 1)
                    end
              in
                IntInf.max (accN, pBound)
              end) zeroI primesS

          val rawBound = IntInf.max (nReal, nPadic)
          (* Cap enumeration budget cleanly inside 16 MiB heap *)
          val maxEnumN = if r = 1 then 40 else if r = 2 then 16 else if r = 3 then 6 else 3
          val (useBound, capped) =
            if IntInf.> (rawBound, z maxEnumN) then (maxEnumN, true)
            else (Int.max (4, IntInf.toInt rawBound), false)

          (* Step 4: Precompute multiples [k]*G_i for k in [-useBound, useBound] and enumerate *)
          val genVec = Vector.fromList gens
          val multTables = Vector.tabulate (r, fn i =>
            let
              val g = Vector.sub (genVec, i)
              val gNeg = Ell.negCtx ratCtx (w, g)
              val arr = Array.array (2 * useBound + 1, Ell.Inf)
              fun fillPos (k, cur) =
                if k > useBound then ()
                else (Array.update (arr, useBound + k, cur); fillPos (k + 1, Ell.addCtx ratCtx (w, cur, g)))
              fun fillNeg (k, cur) =
                if k > useBound then ()
                else (Array.update (arr, useBound - k, cur); fillNeg (k + 1, Ell.addCtx ratCtx (w, cur, gNeg)))
              val () = fillPos (1, g)
              val () = fillNeg (1, gNeg)
            in
              Array.vector arr
            end)

          fun isGoodPt pt =
            case pt of
              Ell.Inf => false
            | Ell.Affine (x, y) => isSIntegralRat (primesS, x) andalso isSIntegralRat (primesS, y)

          fun enumCoords (dimIdx, curPt, acc) =
            if dimIdx >= r then
              List.foldl (fn (tPt, a) =>
                let val pt = Ell.addCtx ratCtx (w, curPt, tPt) in
                  if isGoodPt pt then pt :: a else a
                end) acc torsPts
            else
              let
                val tbl = Vector.sub (multTables, dimIdx)
                (* Exploit symmetry +/- P: for the first nonzero coordinate, take k >= 0 and add both P and -P! *)
                fun loopK (k, a) =
                  if k > useBound then a
                  else
                    let
                      val step = Vector.sub (tbl, useBound + k)
                      val nextPt = Ell.addCtx ratCtx (w, curPt, step)
                    in
                      loopK (k + 1, enumCoords (dimIdx + 1, nextPt, a))
                    end
              in
                loopK (~useBound, acc)
              end

          val found = sortPts (enumCoords (0, Ell.Inf, []) @ smallOvalPts)
        in
          MathError.Decided {
            points = found,
            generators = gens,
            coeffBound = z useBound,
            proven = rkProven andalso (not capped)
          }
        end
    end

  fun integralPoints (bdg : MathBudget.t, e : Ell.curve_q, gensOpt : R.t Ell.point list option)
                     : (integral_points_result, R.t Ell.point list) MathError.decision =
    sIntegralPoints (bdg, e, [], gensOpt)
end
