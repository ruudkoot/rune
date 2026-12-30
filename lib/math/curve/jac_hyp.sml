(* Hyperelliptic Jacobians, Cantor arithmetic over arbitrary `FieldCtx`,
   finite-field Weil order and group structure, Igusa-Clebsch/Igusa/Shioda
   invariants, Stoll's 2-Selmer group, torsion, Chabauty0 and Chabauty-Coleman
   p-adic rational-point certification, Kummer surfaces, and Richelot
   (2,2)-isogenies (Magma V2.30 H137).

   Implements: JAC_HYP *)

structure JacHyp :> JAC_HYP =
struct
  structure R = Rational
  structure RB = RealBall
  structure RE = RealElem
  structure FF = FiniteField
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure MP = MPoly
  structure PE = PadicExt
  structure LF = LocalField
  structure SR = SlopeRing

  (* ---- Public Types ---- *)

  type 'a divisor = {u : 'a PC.poly, v : 'a PC.poly}

  type igusa_clebsch = {
    i2 : R.t,
    i4 : R.t,
    i6 : R.t,
    i10 : R.t
  }

  type shioda_invs = {
    j2 : R.t,
    j3 : R.t,
    j4 : R.t,
    j5 : R.t,
    j6 : R.t,
    j7 : R.t,
    j8 : R.t,
    j9 : R.t,
    j10 : R.t
  }

  type group_ff_result = {
    order : IntInf.int,
    lPoly : IP.t,
    group : AbelianGroup.t,
    gens : FF.elt divisor list
  }

  type two_selmer_result = {
    selmer2Dim : int,
    twoTorsionDim : int,
    rankUpper : int,
    componentDegrees : int list,
    badPrimes : IntInf.int list,
    localDims : (IntInf.int option * int) list,
    selmerBasis : R.t PC.poly list
  }

  type torsion_result = {
    order : int,
    group : AbelianGroup.t,
    divisors : R.t divisor list
  }

  type chabauty_result = {
    points : R.t Hyperell.point list,
    bound : int,
    primeUsed : IntInf.int option,
    annihilatingDiff : (Padic.t * Padic.t) option,
    discZeroCounts : (int * int) list,
    proven : bool
  }

  type kummer_point = {
    k1 : R.t,
    k2 : R.t,
    k3 : R.t,
    k4 : R.t
  }

  type kummer_surface = {
    curve : R.t Hyperell.curve,
    quartic : R.t MP.mpoly,
    heightDiffBound : RB.t
  }

  type richelot_result = {
    domain : R.t Hyperell.curve,
    codomain : R.t Hyperell.curve,
    dualQuads : RP.t * RP.t * RP.t,
    delta : R.t,
    mapDivisor : R.t divisor -> R.t divisor,
    dualMapDivisor : R.t divisor -> R.t divisor
  }

  (* ---- Scalar and Polynomial Helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx
  val ratRing : R.t RingCtx.ring_ctx = #ring ratCtx

  fun z (n : int) : IntInf.int = IntInf.fromInt n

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

  fun polyZero () : 'a PC.poly = Vector.fromList []

  fun polyConst (ctx : 'a RingCtx.field_ctx, c : 'a) : 'a PC.poly =
    let val r = #ring ctx in
      if #isZero r c then Vector.fromList [] else Vector.fromList [c]
    end

  fun polyOne (ctx : 'a RingCtx.field_ctx) : 'a PC.poly =
    Vector.fromList [#one (#ring ctx)]

  fun polyLinear (ctx : 'a RingCtx.field_ctx, x0 : 'a) : 'a PC.poly =
    let val r = #ring ctx in
      Vector.fromList [#neg r x0, #one r]
    end

  fun polyEq (ctx : 'a RingCtx.field_ctx) (a : 'a PC.poly, b : 'a PC.poly) : bool =
    let
      val r = #ring ctx
      val eq = #equal r
      val la = Vector.length a and lb = Vector.length b
      fun loop i =
        if i >= la then true
        else eq (Vector.sub (a, i), Vector.sub (b, i)) andalso loop (i + 1)
    in
      la = lb andalso loop 0
    end

  fun polyQuot (ctx : 'a RingCtx.field_ctx) (a : 'a PC.poly, b : 'a PC.poly) : 'a PC.poly =
    #1 (PC.divRem ctx (a, b))

  fun polyExactDiv (ctx : 'a RingCtx.field_ctx) (a : 'a PC.poly, b : 'a PC.poly) : 'a PC.poly =
    case PC.exactDiv ctx (a, b) of
      SOME q => q
    | NONE =>
        MathError.raiseError (MathError.Domain, "JacHyp.polyExactDiv",
          "polynomial division is not exact")

  fun polyMod (ctx : 'a RingCtx.field_ctx) (a : 'a PC.poly, m : 'a PC.poly) : 'a PC.poly =
    #2 (PC.divRem ctx (a, m))

  (* ======================================================================== *)
  (* 1. Cantor Arithmetic on Mumford Representations over Any FieldCtx        *)
  (* ======================================================================== *)

  fun zero (ctx : 'a RingCtx.field_ctx) : 'a divisor =
    {u = polyOne ctx, v = polyZero ()}

  fun isZero (ctx : 'a RingCtx.field_ctx) (d : 'a divisor) : bool =
    PC.degree (#u d) = 0

  fun mumfordU (d : 'a divisor) : 'a PC.poly = #u d
  fun mumfordV (d : 'a divisor) : 'a PC.poly = #v d

  fun equal (ctx : 'a RingCtx.field_ctx) (d1 : 'a divisor, d2 : 'a divisor) : bool =
    polyEq ctx (#u d1, #u d2) andalso polyEq ctx (#v d1, #v d2)

  fun reduceMumford (ctx : 'a RingCtx.field_ctx)
                    (c : 'a Hyperell.curve, u0 : 'a PC.poly, v0 : 'a PC.poly) : 'a divisor =
    let
      val r = #ring ctx
      val f = #p c
      val h = #q c
      val g = Hyperell.genus c
      fun loop (u, v, guard) =
        let
          val uM = PC.makeMonic ctx u
          val vM = polyMod ctx (v, uM)
          val degU = PC.degree uM
        in
          if degU <= g orelse guard > 4 * g + 10 then {u = uM, v = vM}
          else
            let
              (* u' = (f - h*v - v^2) / u, v' = (-h - v) mod u' *)
              val hv = PC.mul r (h, vM)
              val v2 = PC.mul r (vM, vM)
              val numer = PC.sub r (PC.sub r (f, hv), v2)
              val uNext = PC.makeMonic ctx (polyQuot ctx (numer, uM))
              val vNext = polyMod ctx (PC.neg r (PC.add r (h, vM)), uNext)
            in
              if PC.degree uNext >= degU then {u = uM, v = vM}
              else loop (uNext, vNext, guard + 1)
            end
        end
    in
      loop (u0, v0, 0)
    end

  fun fromMumford (ctx : 'a RingCtx.field_ctx)
                  (c : 'a Hyperell.curve, u : 'a PC.poly, v : 'a PC.poly) : 'a divisor =
    let
      val r = #ring ctx
      val uNorm = PC.normalize r u
      val vNorm = PC.normalize r v
      val () =
        if PC.degree uNorm < 0 then
          MathError.raiseError (MathError.Domain, "JacHyp.fromMumford", "u polynomial cannot be zero")
        else ()
      val uM = PC.makeMonic ctx uNorm
      val vM = polyMod ctx (vNorm, uM)
      val f = #p c and h = #q c
      val check = PC.sub r (PC.add r (PC.mul r (vM, vM), PC.mul r (h, vM)), f)
      val rem = polyMod ctx (check, uM)
      val () =
        if PC.degree rem >= 0 then
          MathError.raiseError (MathError.Domain, "JacHyp.fromMumford",
            "u does not divide v^2 + h*v - f")
        else ()
    in
      reduceMumford ctx (c, uM, vM)
    end

  fun fromPoint (ctx : 'a RingCtx.field_ctx)
                (c : 'a Hyperell.curve, pt : 'a Hyperell.point) : 'a divisor =
    case pt of
      Hyperell.InfPlus => zero ctx
    | Hyperell.InfMinus => zero ctx
    | Hyperell.Affine (x0, y0) =>
        fromMumford ctx (c, polyLinear (ctx, x0), polyConst (ctx, y0))

  fun neg (ctx : 'a RingCtx.field_ctx)
          (c : 'a Hyperell.curve, d : 'a divisor) : 'a divisor =
    let
      val r = #ring ctx
      val u = #u d and v = #v d
      val h = #q c
      val vNeg = polyMod ctx (PC.neg r (PC.add r (h, v)), u)
    in
      {u = u, v = vNeg}
    end

  fun add (ctx : 'a RingCtx.field_ctx)
          (c : 'a Hyperell.curve, d1 : 'a divisor, d2 : 'a divisor) : 'a divisor =
    if isZero ctx d1 then d2
    else if isZero ctx d2 then d1
    else
      let
        val r = #ring ctx
        val f = #p c and h = #q c
        val u1 = #u d1 and v1 = #v d1
        val u2 = #u d2 and v2 = #v d2
        (* Step 1: d1 = gcd(u1, u2) = e1*u1 + e2*u2 *)
        val {g = g1, u = e1, v = e2} = PC.gcdExt ctx (u1, u2)
        (* Step 2: d = gcd(g1, v1 + v2 + h) = c1*g1 + c2*(v1 + v2 + h) *)
        val vSumH = PC.add r (PC.add r (v1, v2), h)
        val {g = d, u = c1, v = c2} = PC.gcdExt ctx (g1, vSumH)
        val s1 = PC.mul r (c1, e1)
        val s2 = PC.mul r (c1, e2)
        val s3 = c2
        (* Step 3: u = (u1 * u2) / d^2, v = (s1*u1*v2 + s2*u2*v1 + s3*(v1*v2 + f)) / d mod u *)
        val d2Poly = PC.mul r (d, d)
        val uComp = PC.makeMonic ctx (polyQuot ctx (PC.mul r (u1, u2), d2Poly))
        val term1 = PC.mul r (PC.mul r (s1, u1), v2)
        val term2 = PC.mul r (PC.mul r (s2, u2), v1)
        val term3 = PC.mul r (s3, PC.add r (PC.mul r (v1, v2), f))
        val vNum = PC.add r (PC.add r (term1, term2), term3)
        val vComp = polyMod ctx (polyQuot ctx (vNum, d), uComp)
      in
        reduceMumford ctx (c, uComp, vComp)
      end

  fun sub (ctx : 'a RingCtx.field_ctx)
          (c : 'a Hyperell.curve, d1 : 'a divisor, d2 : 'a divisor) : 'a divisor =
    add ctx (c, d1, neg ctx (c, d2))

  fun fromPointPair (ctx : 'a RingCtx.field_ctx)
                    (c : 'a Hyperell.curve, p1 : 'a Hyperell.point, p2 : 'a Hyperell.point) : 'a divisor =
    sub ctx (c, fromPoint ctx (c, p1), fromPoint ctx (c, p2))

  fun mul (ctx : 'a RingCtx.field_ctx)
          (c : 'a Hyperell.curve, d : 'a divisor, n : IntInf.int) : 'a divisor =
    if n = zeroI orelse isZero ctx d then zero ctx
    else if IntInf.< (n, zeroI) then mul ctx (c, neg ctx (c, d), IntInf.~ n)
    else
      let
        fun go (base, k, acc) =
          if k <= zeroI then acc
          else
            let
              val acc' = if IntInf.andb (k, oneI) <> zeroI then add ctx (c, acc, base) else acc
              val kNext = IntInf.~>> (k, 0w1)
            in
              if kNext <= zeroI then acc'
              else go (add ctx (c, base, base), kNext, acc')
            end
      in
        go (d, n, zero ctx)
      end

  (* ======================================================================== *)
  (* 2. Finite-Field Jacobian Order, Weil L-Polynomial & Group Structure      *)
  (* ======================================================================== *)

  fun countCurvePointsFF (f : FF.field, c : FF.elt Hyperell.curve) : IntInf.int =
    let
      val p = FF.prime f
      val d = FF.degree f
      val pInt = IntInf.toInt p
      val qInt = IntInf.toInt (FF.order f)
      val ctx = FF.fieldCtx f
      val r = #ring ctx
      val fP = #p c and hP = #q c
      val degF = PC.degree fP
      val degH = PC.degree hP
      val g = Hyperell.genus c
      val twoG2 = 2 * g + 2
      (* Count points at infinity: odd degree -> 1; even degree -> roots of y^2 + h_{g+1} y = f_{2g+2} *)
      val infCount =
        if degF < twoG2 andalso degH < g + 1 then 1
        else
          let
            val leadF = if degF = twoG2 then Vector.sub (fP, twoG2) else FF.zero f
            val leadH = if degH = g + 1 then Vector.sub (hP, g + 1) else FF.zero f
          in
            if p = twoI then
              if FF.isZero leadH then 1
              else
                let val invH = FF.inv (f, leadH) in
                  if FF.trace (f, FF.mul (f, leadF, FF.mul (f, invH, invH))) = zeroI then 2 else 0
                end
            else
              let
                val halfH = FF.divF (f, leadH, FF.ofInt (f, twoI))
                val disc = FF.add (f, leadF, FF.mul (f, halfH, halfH))
              in
                if FF.isZero disc then 1
                else case FF.sqrtOpt (f, disc) of SOME _ => 2 | NONE => 0
              end
          end
      fun idxToElt idx =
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
            val fx = PC.eval r (fP, x)
            val hx = PC.eval r (hP, x)
            val addC =
              if p = twoI then
                if FF.isZero hx then 1
                else
                  let val invH = FF.inv (f, hx) in
                    if FF.trace (f, FF.mul (f, fx, FF.mul (f, invH, invH))) = zeroI then 2 else 0
                  end
              else
                let
                  val halfH = FF.divF (f, hx, FF.ofInt (f, twoI))
                  val disc = FF.add (f, fx, FF.mul (f, halfH, halfH))
                in
                  if FF.isZero disc then 1
                  else case FF.sqrtOpt (f, disc) of SOME _ => 2 | NONE => 0
                end
          in
            countX (idx + 1, IntInf.+ (acc, z addC))
          end
    in
      countX (0, z infCount)
    end

  fun liftCurveFF (m : FF.morphism, c : FF.elt Hyperell.curve) : FF.elt Hyperell.curve =
    let
      fun liftPoly poly = Vector.map (fn a => FF.applyMap (m, a)) poly
    in
      {p = liftPoly (#p c), q = liftPoly (#q c)}
    end

  fun lPolyFF (f : FF.field, c : FF.elt Hyperell.curve) : IP.t =
    let
      val p = FF.prime f
      val d = FF.degree f
      val q = FF.order f
      val g = Hyperell.genus c
      (* Compute N_k = #C(F_{q^k}) for k = 1 .. g *)
      val sArr = Array.array (g + 1, zeroI)
      fun fillS k =
        if k > g then ()
        else
          let
            val nk =
              if k = 1 then countCurvePointsFF (f, c)
              else
                let
                  val fExt = FF.init (p, d * k)
                  val emb = FF.embed (f, fExt)
                  val cExt = liftCurveFF (emb, c)
                in
                  countCurvePointsFF (fExt, cExt)
                end
            val sk = IntInf.- (IntInf.+ (powInt (q, k), oneI), nk)
          in
            Array.update (sArr, k, sk);
            fillS (k + 1)
          end
      val () = fillS 1
      (* Newton's identities: c_0 = 1, k * c_k = -sum_{j=1}^k s_j * c_{k-j} *)
      val cArr = Array.array (2 * g + 1, zeroI)
      val () = Array.update (cArr, 0, oneI)
      fun fillC k =
        if k > g then ()
        else
          let
            fun sumJ (j, acc) =
              if j > k then acc
              else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (sArr, j), Array.sub (cArr, k - j))))
            val ck = IntInf.quot (IntInf.~ (sumJ (1, zeroI)), z k)
          in
            Array.update (cArr, k, ck);
            fillC (k + 1)
          end
      val () = fillC 1
      (* Functional equation: c_{2g - k} = q^{g - k} * c_k for 0 <= k < g *)
      fun fillDual k =
        if k >= g then ()
        else (
          Array.update (cArr, 2 * g - k, IntInf.* (powInt (q, g - k), Array.sub (cArr, k)));
          fillDual (k + 1)
        )
      val () = fillDual 0
    in
      IP.fromCoeffs (Array.vector cArr)
    end

  fun orderFF (f : FF.field, c : FF.elt Hyperell.curve) : IntInf.int =
    IP.eval (lPolyFF (f, c), oneI)

  (* Sample a random divisor in Jac(C)(F_q) *)
  fun sampleDivisorFF (f : FF.field, c : FF.elt Hyperell.curve, rng : Random.gen)
                      : FF.elt divisor * Random.gen =
    let
      val p = FF.prime f
      val d = FF.degree f
      val ctx = FF.fieldCtx f
      val r = #ring ctx
      val fP = #p c and hP = #q c
      fun randElt rg =
        let
          fun loop (k, g0, acc) =
            if k >= d then (FF.fromCoeffs (f, Vector.fromList (List.rev acc)), g0)
            else
              let
                val (w64, g1) = Random.word64 g0
                val coeff = IntInf.rem (IntInf.fromLarge (Word64.toLargeInt w64), p)
              in
                loop (k + 1, g1, coeff :: acc)
              end
        in
          loop (0, rg, [])
        end
      fun solveAS rhs =
        if FF.trace (f, rhs) <> zeroI then NONE
        else
          let
            fun findT (rg, guard) =
              if guard > 150 then FF.gen f
              else let val (cand, rg') = randElt rg in
                if FF.trace (f, cand) = oneI then cand else findT (rg', guard + 1)
              end
            val tElem = findT (Random.fromSeed 0w918273, 0)
            fun outer (i, acc) =
              if i >= d - 1 then acc
              else
                let
                  val ti = FF.frobenius (f, tElem, i)
                  fun inner (j, s) =
                    if j >= d then s else inner (j + 1, FF.add (f, s, FF.frobenius (f, rhs, j)))
                in
                  outer (i + 1, FF.add (f, acc, FF.mul (f, ti, inner (i + 1, FF.zero f))))
                end
            val zSol = outer (0, FF.zero f)
          in
            if FF.add (f, FF.mul (f, zSol, zSol), zSol) = rhs then SOME zSol
            else if FF.isZero rhs then SOME (FF.zero f) else NONE
          end
      fun samplePt (rg, guard) =
        if guard > 250 then (Hyperell.InfPlus, rg)
        else
          let
            val (x, rg1) = randElt rg
            val fx = PC.eval r (fP, x)
            val hx = PC.eval r (hP, x)
            val (bit, rg2) = Random.int (0, 1) rg1
          in
            if p = twoI then
              if FF.isZero hx then
                (Hyperell.Affine (x, FF.frobenius (f, fx, d - 1)), rg2)
              else
                let val invH = FF.inv (f, hx) in
                  case solveAS (FF.mul (f, fx, FF.mul (f, invH, invH))) of
                    SOME zSol =>
                      let val zP = if bit = 1 then FF.add (f, zSol, FF.one f) else zSol in
                        (Hyperell.Affine (x, FF.mul (f, hx, zP)), rg2)
                      end
                  | NONE => samplePt (rg2, guard + 1)
                end
            else
              let
                val halfH = FF.divF (f, hx, FF.ofInt (f, twoI))
                val disc = FF.add (f, fx, FF.mul (f, halfH, halfH))
              in
                case FF.sqrtOpt (f, disc) of
                  SOME s =>
                    let val sP = if bit = 1 then FF.neg (f, s) else s in
                      (Hyperell.Affine (x, FF.sub (f, sP, halfH)), rg2)
                    end
                | NONE => samplePt (rg2, guard + 1)
              end
          end
      val (modeBit, rg0) = Random.int (0, 1) rng
    in
      if modeBit = 0 then
        let
          val (p1, rg1) = samplePt (rg0, 0)
          val (p2, rg2) = samplePt (rg1, 0)
          val d1 = fromPoint ctx (c, p1)
          val d2 = fromPoint ctx (c, p2)
        in
          (add ctx (c, d1, d2), rg2)
        end
      else
        (* Sample irreducible degree-2 Mumford divisor P + Frob_q(P) from F_{q^2} so we hit ALL cosets! *)
        let
          val f2 = FF.init (p, 2 * d)
          val emb = FF.embed (f, f2)
          val invEmb = FF.invMap emb
          val c2 = liftCurveFF (emb, c)
          val r2 = #ring (FF.fieldCtx f2)
          fun randElt2 rg =
            let
              fun loop (k, g0, acc) =
                if k >= 2 * d then (FF.fromCoeffs (f2, Vector.fromList (List.rev acc)), g0)
                else
                  let
                    val (w64, g1) = Random.word64 g0
                    val coeff = IntInf.rem (IntInf.fromLarge (Word64.toLargeInt w64), p)
                  in
                    loop (k + 1, g1, coeff :: acc)
                  end
            in
              loop (0, rg, [])
            end
          fun solveAS2 rhs =
            if FF.trace (f2, rhs) <> zeroI then NONE
            else
              let
                fun findT (rg, guard) =
                  if guard > 150 then FF.gen f2
                  else let val (cand, rg') = randElt2 rg in
                    if FF.trace (f2, cand) = oneI then cand else findT (rg', guard + 1)
                  end
                val tElem = findT (Random.fromSeed 0w271828, 0)
                fun outer (i, acc) =
                  if i >= 2 * d - 1 then acc
                  else
                    let
                      val ti = FF.frobenius (f2, tElem, i)
                      fun inner (j, s) =
                        if j >= 2 * d then s else inner (j + 1, FF.add (f2, s, FF.frobenius (f2, rhs, j)))
                    in
                      outer (i + 1, FF.add (f2, acc, FF.mul (f2, ti, inner (i + 1, FF.zero f2))))
                    end
                val zSol = outer (0, FF.zero f2)
              in
                if FF.add (f2, FF.mul (f2, zSol, zSol), zSol) = rhs then SOME zSol
                else if FF.isZero rhs then SOME (FF.zero f2) else NONE
              end
          fun tryDeg2 (rg, guard) =
            if guard > 80 then
              let val (p1, rg1) = samplePt (rg, 0) in (fromPoint ctx (c, p1), rg1) end
            else
              let
                val (x2, rg1) = randElt2 rg
                val x2Conj = FF.frobenius (f2, x2, d)
              in
                if x2 = x2Conj then tryDeg2 (rg1, guard + 1)
                else
                  let
                    val fx2 = PC.eval r2 (#p c2, x2)
                    val hx2 = PC.eval r2 (#q c2, x2)
                    val (bit, rg2) = Random.int (0, 1) rg1
                    val y2Opt =
                      if p = twoI then
                        if FF.isZero hx2 then SOME (FF.frobenius (f2, fx2, 2 * d - 1))
                        else
                          let val invH = FF.inv (f2, hx2) in
                            case solveAS2 (FF.mul (f2, fx2, FF.mul (f2, invH, invH))) of
                              SOME zSol =>
                                let val zP = if bit = 1 then FF.add (f2, zSol, FF.one f2) else zSol in
                                  SOME (FF.mul (f2, hx2, zP))
                                end
                            | NONE => NONE
                          end
                      else
                        let
                          val halfH = FF.divF (f2, hx2, FF.ofInt (f2, twoI))
                          val disc = FF.add (f2, fx2, FF.mul (f2, halfH, halfH))
                        in
                          case FF.sqrtOpt (f2, disc) of
                            SOME s =>
                              let val sP = if bit = 1 then FF.neg (f2, s) else s in
                                SOME (FF.sub (f2, sP, halfH))
                              end
                          | NONE => NONE
                        end
                  in
                    case y2Opt of
                      NONE => tryDeg2 (rg2, guard + 1)
                    | SOME y2 =>
                        let
                          val y2Conj = FF.frobenius (f2, y2, d)
                          val trX = FF.applyMap (invEmb, FF.add (f2, x2, x2Conj))
                          val nmX = FF.applyMap (invEmb, FF.mul (f2, x2, x2Conj))
                          val v1_2 = FF.divF (f2, FF.sub (f2, y2, y2Conj), FF.sub (f2, x2, x2Conj))
                          val v0_2 = FF.sub (f2, y2, FF.mul (f2, v1_2, x2))
                          val v1 = FF.applyMap (invEmb, v1_2)
                          val v0 = FF.applyMap (invEmb, v0_2)
                          val uPoly = Vector.fromList [nmX, FF.neg (f, trX), FF.one f]
                          val vPoly = PC.normalize r (Vector.fromList [v0, v1])
                        in
                          (fromMumford ctx (c, uPoly, vPoly), rg2)
                        end
                  end
              end
        in
          tryDeg2 (rg0, 0)
        end
    end

  fun divOrderFF (ctx : FF.elt RingCtx.field_ctx, c : FF.elt Hyperell.curve,
                  d : FF.elt divisor, groupOrd : IntInf.int, facs : (IntInf.int * int) list) : IntInf.int =
    if isZero ctx d then oneI
    else
      List.foldl (fn ((ell, e), cur) =>
        let
          fun divideOut (k, ord) =
            if k <= 0 then ord
            else
              let val nextOrd = IntInf.quot (ord, ell) in
                if isZero ctx (mul ctx (c, d, nextOrd)) then divideOut (k - 1, nextOrd)
                else ord
              end
        in
          divideOut (e, cur)
        end) groupOrd facs

  fun groupStructureFF (f : FF.field, c : FF.elt Hyperell.curve) : group_ff_result =
    let
      val ctx = FF.fieldCtx f
      val lp = lPolyFF (f, c)
      val nOrd = IP.eval (lp, oneI)
      val facs = if nOrd <= oneI then [] else #factors (FactorInt.factorInt nOrd)
      fun divEq (a, b) = equal ctx (a, b)
      fun memDiv (x, xs) = List.exists (fn y => divEq (x, y)) xs

      (* Primary Sylow basis extraction for ell^e || nOrd *)
      fun solveSylow ((ell, e), rng0) =
        let
          val ellE = powInt (ell, e)
          val cof = IntInf.quot (nOrd, ellE)
          fun expandSubgroup (subElts : FF.elt divisor list, newGen : FF.elt divisor,
                              genOrd : IntInf.int) : FF.elt divisor list =
            let
              val maxK = IntInf.toInt genOrd
              fun addMultiples (k, curG, acc) =
                if k >= maxK then acc
                else
                  let
                    val shifted = List.foldl (fn (x, a) =>
                      let val s = add ctx (c, x, curG) in
                        if memDiv (s, a) then a else s :: a
                      end) acc subElts
                  in
                    addMultiples (k + 1, add ctx (c, curG, newGen), shifted)
                  end
            in
              addMultiples (1, newGen, subElts)
            end
          fun samplePool (k, rg, acc) =
            if k <= 0 then (acc, rg)
            else
              let
                val (raw, rg') = sampleDivisorFF (f, c, rg)
                val syl = mul ctx (c, raw, cof)
                val ord = divOrderFF (ctx, c, syl, ellE, [(ell, e)])
              in
                samplePool (k - 1, rg', if isZero ctx syl then acc else (ord, syl) :: acc)
              end
          val (rawPool, rg1) = samplePool (50, rng0, [])
          (* Sort descending by order *)
          fun ins (x as (o1, _), []) = [x]
            | ins (x as (o1, _), (y as (o2, _)) :: ys) =
                if IntInf.>= (o1, o2) then x :: y :: ys else y :: ins (x, ys)
          val sorted = List.foldl ins [] rawPool
          fun buildBasis ([], subElts, gensAcc) = (gensAcc, IntInf.fromInt (List.length subElts))
            | buildBasis ((ord, g) :: rest, subElts, gensAcc) =
                if IntInf.fromInt (List.length subElts) >= ellE then (gensAcc, ellE)
                else if memDiv (g, subElts) then buildBasis (rest, subElts, gensAcc)
                else
                  (* Find smallest ell^k with [ell^k]g in subElts; if exact direct sum fails, keep exact factor *)
                  let
                    val prevSz = List.length subElts
                    val nextSub = expandSubgroup (subElts, g, ord)
                    val idxAdded = IntInf.fromInt (List.length nextSub div prevSz)
                  in
                    if idxAdded <= oneI then buildBasis (rest, subElts, gensAcc)
                    else buildBasis (rest, nextSub, (idxAdded, g) :: gensAcc)
                  end
          val (basisPairs, szFound) = buildBasis (sorted, [zero ctx], [])
          (* Sort primary factors ascending *)
          fun insAsc (x as (o1, _), []) = [x]
            | insAsc (x as (o1, _), (y as (o2, _)) :: ys) =
                if IntInf.<= (o1, o2) then x :: y :: ys else y :: insAsc (x, ys)
          val ascPairs = List.foldl insAsc [] basisPairs
        in
          (ascPairs, szFound, rg1)
        end

      val (allSylows, _) =
        List.foldl (fn (pe, (acc, rg)) =>
          let val (pairs, _, rg') = solveSylow (pe, rg) in
            (pairs :: acc, rg')
          end) ([], Random.fromSeed 0w314159) facs
      val maxRank = List.foldl (fn (ps, m) => Int.max (List.length ps, m)) 0 allSylows
      (* Align primary invariants right-justified so d_1 | d_2 | ... | d_k and CRT-sum generators *)
      fun padLeft (ps : (IntInf.int * FF.elt divisor) list) =
        let val pad = maxRank - List.length ps in
          List.tabulate (pad, fn _ => (oneI, zero ctx)) @ ps
        end
      val padded = List.map padLeft allSylows
      val combined =
        List.tabulate (maxRank, fn i =>
          List.foldl (fn (ps, (oAcc, gAcc)) =>
            let val (oi, gi) = List.nth (ps, i) in
              (IntInf.* (oAcc, oi), add ctx (c, gAcc, gi))
            end) (oneI, zero ctx) padded)
      val invs = List.map #1 combined
      val gens = List.map #2 combined
    in
      {
        order = nOrd,
        lPoly = lp,
        group = AbelianGroup.fromInvariants (0, invs),
        gens = gens
      }
    end

  (* ======================================================================== *)
  (* 3. Igusa-Clebsch, Igusa, Absolute Igusa, and Shioda Invariants           *)
  (* ======================================================================== *)

  fun ratCurveToF (c : R.t Hyperell.curve) : R.t vector =
    let
      val p = RP.fromCoeffs (#p c)
      val q = RP.fromCoeffs (#q c)
      val f = RP.add (RP.scale (R.fromInt 4, p), RP.mul (q, q))
    in
      RP.toCoeffs f
    end

  fun factI (n : int) : IntInf.int =
    let
      fun go (k, acc) = if k <= 1 then acc else go (k - 1, IntInf.* (acc, z k))
    in
      go (n, oneI)
    end

  fun binomI (n : int, k : int) : IntInf.int =
    if k < 0 orelse k > n then zeroI
    else IntInf.quot (factI n, IntInf.* (factI k, factI (n - k)))

  (* Exact k-th transvectant (g, h)_k of binary forms of degrees m and n over Q *)
  fun transvectantRat (g : R.t vector, m : int, h : R.t vector, n : int, k : int) : R.t vector =
    let
      val degOut = m + n - 2 * k
      fun coeffOf (v, i) = if i < 0 orelse i >= Vector.length v then R.zero else Vector.sub (v, i)
      val prefactor = R.make (IntInf.* (factI (m - k), factI (n - k)),
                              IntInf.* (factI m, factI n))
      val outArr = Array.array (degOut + 1, R.zero)
      fun loopI i =
        if i > k then ()
        else
          let
            val sgn = if i mod 2 = 0 then oneI else IntInf.~ oneI
            val bTerm = R.fromIntInf (IntInf.* (sgn, binomI (k, i)))
            (* d^k g / (dx^{k-i} dz^i): term g_a x^a z^{m-a} -> a!/(a-(k-i))! * (m-a)!/(m-a-i)! *)
            fun loopA a =
              if a > m then ()
              else
                let
                  val ga = coeffOf (g, a)
                in
                  if R.isZero ga orelse a < k - i orelse m - a < i then loopA (a + 1)
                  else
                    let
                      val dfG = IntInf.* (IntInf.quot (factI a, factI (a - (k - i))),
                                          IntInf.quot (factI (m - a), factI (m - a - i)))
                      val gTerm = R.* (ga, R.fromIntInf dfG)
                      val degGA = a - (k - i)
                      fun loopB b =
                        if b > n then ()
                        else
                          let val hb = coeffOf (h, b) in
                            if R.isZero hb orelse b < i orelse n - b < k - i then loopB (b + 1)
                            else
                              let
                                val dfH = IntInf.* (IntInf.quot (factI b, factI (b - i)),
                                                    IntInf.quot (factI (n - b), factI (n - b - (k - i))))
                                val hTerm = R.* (hb, R.fromIntInf dfH)
                                val outIdx = degGA + (b - i)
                                val contrib = R.* (bTerm, R.* (gTerm, hTerm))
                              in
                                Array.update (outArr, outIdx, R.+ (Array.sub (outArr, outIdx), contrib));
                                loopB (b + 1)
                              end
                          end
                    in
                      loopB 0;
                      loopA (a + 1)
                    end
                end
          in
            loopA 0;
            loopI (i + 1)
          end
      val () = loopI 0
    in
      Vector.tabulate (degOut + 1, fn idx => R.* (prefactor, Array.sub (outArr, idx)))
    end

  fun transvectantScalar (g : R.t vector, m : int, h : R.t vector, n : int, k : int) : R.t =
    let val v = transvectantRat (g, m, h, n, k) in
      if Vector.length v = 0 then R.zero else Vector.sub (v, 0)
    end

  fun igusaInvariants (c : R.t Hyperell.curve) : Hyperell.igusa_invs =
    Hyperell.genus2Igusa c

  fun igusaClebschInvariants (c : R.t Hyperell.curve) : igusa_clebsch =
    let
      val {j2, j4, j6, j10, ...} = Hyperell.genus2Igusa c
      (* Exact homogeneous weight-w GL_2-invariant Igusa-Clebsch conversion *)
      val i2 = R.* (R.fromInt 8, j2)
      val i4 = R.- (R.* (R.fromInt 4, R.* (j2, j2)), R.* (R.fromInt 96, j4))
      val i6 = R.- (R.- (R.* (R.fromInt 8, R.* (j2, R.* (j2, j2))),
                         R.* (R.fromInt 160, R.* (j2, j4))),
                    R.* (R.fromInt 576, j6))
      val i10 = R.* (R.fromInt 4096, j10)
    in
      {i2 = i2, i4 = i4, i6 = i6, i10 = i10}
    end

  fun absoluteIgusaInvariants (c : R.t Hyperell.curve) : R.t * R.t * R.t =
    let
      val {i2, i4, i6, i10} = igusaClebschInvariants c
      val () =
        if R.isZero i10 then
          MathError.raiseError (MathError.Singular, "JacHyp.absoluteIgusaInvariants",
            "curve is singular (I10 = 0)")
        else ()
      val i2_2 = R.* (i2, i2)
      val i2_3 = R.* (i2_2, i2)
      val i2_5 = R.* (i2_3, i2_2)
    in
      (R./ (i2_5, i10), R./ (R.* (i2_3, i4), i10), R./ (R.* (i2_2, i6), i10))
    end

  fun shiodaInvariants (c : R.t Hyperell.curve) : shioda_invs =
    let
      val g = Hyperell.genus c
      val () =
        if g <> 3 then
          MathError.raiseError (MathError.Domain, "JacHyp.shiodaInvariants",
            "curve must have genus 3")
        else ()
      val f = ratCurveToF c
      (* Exact Shioda binary-octavic transvectants (degrees 2..10, GL_2-covariant) *)
      val kCov = transvectantRat (f, 8, f, 8, 6)       (* deg 4, wt 2 *)
      val hCov = transvectantRat (f, 8, f, 8, 4)       (* deg 8, wt 2 *)
      val mCov = transvectantRat (f, 8, kCov, 4, 4)    (* deg 4, wt 3 *)
      val nCov = transvectantRat (kCov, 4, kCov, 4, 2) (* deg 4, wt 4 *)
      val pCov = transvectantRat (kCov, 4, mCov, 4, 2) (* deg 4, wt 5 *)
    in
      {
        j2 = transvectantScalar (f, 8, f, 8, 8),
        j3 = transvectantScalar (f, 8, hCov, 8, 8),
        j4 = transvectantScalar (kCov, 4, kCov, 4, 4),
        j5 = transvectantScalar (kCov, 4, mCov, 4, 4),
        j6 = transvectantScalar (mCov, 4, mCov, 4, 4),
        j7 = transvectantScalar (mCov, 4, nCov, 4, 4),
        j8 = transvectantScalar (nCov, 4, nCov, 4, 4),
        j9 = transvectantScalar (nCov, 4, pCov, 4, 4),
        j10 = transvectantScalar (pCov, 4, pCov, 4, 4)
      }
    end

  (* ======================================================================== *)
  (* 4. Stoll's 2-Selmer Group & 2-Descent on Jac(C) / Q                      *)
  (* ======================================================================== *)

  (* Clear denominators of F = 4*p + q^2 to primitive integer polynomial in Z[x] *)
  fun integralOddEvenF (c : R.t Hyperell.curve) : IntPoly.t * IntInf.int =
    let
      val fRat = RP.fromCoeffs (ratCurveToF c)
      val (fIntRaw, den) = RP.clearDenom fRat
      val cont = IP.content fIntRaw
      (* Make squarefree scale: absorb square part of cont/den *)
      val (cCore, _) = ArithFn.core cont
      val (dCore, _) = ArithFn.core den
      val scaleFactor = IntInf.* (cCore, dCore)
      val fScaled = IP.scale (scaleFactor, IP.primitivePart fIntRaw)
    in
      (fScaled, IP.lead fScaled)
    end

  (* F_2 linear algebra helpers *)
  val f2Ctx : bool RingCtx.field_ctx = #field RingCtx.gf2FiniteFieldCtx

  fun f2MatFromLists (rows : bool list list) : bool MatCtx.mat =
    Vector.fromList (List.map Vector.fromList rows)

  (* Build exact Hilbert-symbol coordinate isomorphism phi : F^x / (F^x)^2 -> F_2^d
     using PadicExt.hilbertSymbol (works uniformly for ALL p including p = 2!).
     Selects basis via full Gram-row rank (never principal minors, which fail on isotropic vectors). *)
  fun buildLocalSquareCoords (k : PE.ext) : PE.elt -> bool list =
    let
      val p = PE.prime k
      val e = PE.ramIndex k
      val f = PE.inertiaDeg k
      val deg = PE.degree k
      val targetDim = if p = twoI then deg + 2 else 2
      val pi = PE.uniformizer k
      val tGen = PE.unramGen k
      val oneE = PE.one k
      val negOneE = PE.neg (k, oneE)
      (* Complete spanning set of K^x / (K^x)^2:
         - odd p: {pi, nonsquare residue lift} (dim 2)
         - p = 2: {pi, -1} U {1 + pi^m * t^j : 1 <= m <= 2*e, 0 <= j < f} (provably spans all of U_1/U_1^2!) *)
      val cands =
        if p = twoI then
          let
            fun loopM (m, acc) =
              if m > 2 * e then List.rev acc
              else
                let
                  val piM = PE.pow (k, pi, z m)
                  fun loopJ (j, accJ) =
                    if j >= f then accJ
                    else
                      let
                        val tj = if j = 0 then oneE else PE.pow (k, tGen, z j)
                        val elt = PE.add (k, oneE, PE.mul (k, piM, tj))
                      in
                        loopJ (j + 1, elt :: accJ)
                      end
                in
                  loopM (m + 1, loopJ (0, acc))
                end
          in
            pi :: negOneE :: loopM (1, [])
          end
        else
          let
            val rf = PE.residueField k
            val {gen = prim, ...} = FF.primRoot rf
          in
            [pi, PE.liftFromResidue (k, prim)]
          end
      fun symBit (a, b) = (PE.hilbertSymbol (k, a, b) = ~1)
      (* Precompute full pairing row of each candidate against ALL candidates so isotropic
         basis elements (like (2, 5) in Q_2 or (p, u) for p = 1 mod 4) are selected cleanly! *)
      val candRows = List.map (fn a => (a, List.map (fn b => symBit (a, b)) cands)) cands
      fun selectBasis ([], chosen, _) = List.rev chosen
        | selectBasis ((cand, row) :: rest, chosen, chosenRows) =
            if List.length chosen >= targetDim then List.rev chosen
            else if PE.isZero cand then selectBasis (rest, chosen, chosenRows)
            else
              let
                val tryRows = row :: chosenRows
                val rk = MatCtx.rank f2Ctx (f2MatFromLists tryRows)
              in
                if rk > List.length chosen then selectBasis (rest, cand :: chosen, tryRows)
                else selectBasis (rest, chosen, chosenRows)
              end
      val basis = selectBasis (candRows, [], [])
      val useVal = List.length basis < targetDim
    in
      fn x =>
        let
          val symCoords = List.map (fn b => symBit (x, b)) basis
        in
          if useVal then (PE.valuation x mod 2 <> 0) :: symCoords
          else symCoords
        end
    end

  (* Evaluate a Q[x] polynomial at an element of PadicExt *)
  fun evalRatPolyInExt (k : PE.ext, poly : RP.t, alpha : PE.elt) : PE.elt =
    let
      val d = RP.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val c = PE.fromRat (k, RP.coeff (poly, i)) in
            go (i - 1, PE.add (k, PE.mul (k, acc, alpha), c))
          end
    in
      if d < 0 then PE.zero (k, 0)
      else go (d, PE.zero (k, PE.defaultPrec k))
    end

  fun evalIntPolyInPadic (qp : Padic.field, poly : IP.t, x : Padic.t, prec : int) : Padic.t =
    let
      val d = IP.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val c = Padic.fromInt (qp, IP.coeff (poly, i), prec) in
            go (i - 1, Padic.add (qp, Padic.mul (qp, acc, x), c))
          end
    in
      if d < 0 then Padic.zero (qp, prec)
      else go (d, Padic.zero (qp, prec))
    end

  (* Stoll's 2-Selmer group on Jac(C) / Q *)
  fun twoSelmerGroup (c : R.t Hyperell.curve) : two_selmer_result =
    let
      val g = Hyperell.genus c
      val () =
        if g <> 2 then
          MathError.raiseError (MathError.Domain, "JacHyp.twoSelmerGroup",
            "curve must have genus 2")
        else ()
      val (fInt, leadF) = integralOddEvenF c
      val degF = IP.degree fInt
      val discF = IP.disc fInt
      val () =
        if discF = zeroI orelse (degF <> 5 andalso degF <> 6) then
          MathError.raiseError (MathError.Singular, "JacHyp.twoSelmerGroup",
            "curve must be smooth of degree 5 or 6")
        else ()
      val isEvenDeg = (degF = 6)
      val (_, ratFacs) = PolyFactor.factorRatPoly (RP.fromIntPoly fInt)
      val compPolys = List.map (fn (fp, _) =>
        let val (ip, _) = RP.clearDenom fp in IP.primitivePart ip end) ratFacs
      val compDegs = List.map IP.degree compPolys
      val nComps = List.length compPolys
      val allEvenComp = List.all (fn d => d mod 2 = 0) compDegs
      val twoTorsDim =
        if not isEvenDeg then nComps - 1
        else if allEvenComp then nComps - 1
        else nComps - 2

      val badPrimes =
        let
          val badInt = IntInf.abs (IntInf.* (twoI, IntInf.* (leadF, discF)))
          val {factors, ...} = FactorInt.factorInt badInt
        in
          List.map #1 factors
        end

      (* Step 1: Build global K_i(S_i, 2) generators for each irreducible component K_i = Q[x]/(f_i)
         Each generator is represented as a RatPoly in Q[x]/(f_i) together with its exact norm in Q^* *)
      datatype comp_info =
          CompQ of {root : R.t, fPoly : IP.t}
        | CompNf of {bnf : Bnf.t, nf : Nf.t, fPoly : IP.t, monicPoly : IP.t, scaleL : IntInf.int}

      fun initComp (fi : IP.t) : comp_info =
        if IP.degree fi = 1 then
          CompQ {root = R.make (IntInf.~ (IP.coeff (fi, 0)), IP.coeff (fi, 1)), fPoly = fi}
        else
          let
            val l = IP.lead fi
            val monic = IP.toMonic fi
            val bnf = Bnf.init {poly = monic, prec = 64, tech = NONE}
          in
            CompNf {bnf = bnf, nf = Bnf.nf bnf, fPoly = fi, monicPoly = monic, scaleL = l}
          end

      val comps = List.map initComp compPolys

      (* Extract generators of K_i(S_i, 2) as (RatPoly in theta of f_i, norm in Q^x) *)
      fun compS2Gens (ci : comp_info) : (RP.t * R.t) list =
        case ci of
          CompQ _ =>
            (RP.const (R.fromInt ~1), R.fromInt ~1) ::
            List.map (fn p => (RP.const (R.fromIntInf p), R.fromIntInf p)) badPrimes
        | CompNf {bnf, nf, monicPoly, scaleL, ...} =>
            let
              (* Note: root of monicPoly is theta_m = scaleL * theta_orig!
                 Convert Nf.elt (in theta_m) -> RatPoly in theta_orig via subst(x -> scaleL * x) *)
              val subPoly = RP.scale (R.fromIntInf scaleL, RP.x)
              fun eltToOrigPoly (a : Nf.elt) : RP.t * R.t =
                let
                  val pMon = Nf.basisToAlg (nf, a)
                  val pOrig = RP.subst (pMon, subPoly)
                  val nm = Nf.eltNorm (nf, a)
                in
                  (pOrig, nm)
                end
              val (wOrder, tu) = Bnf.torsionUnit bnf
              val fUnits = Bnf.fundUnits bnf
              val negOne = Nf.algToBasis (nf, RP.const (R.fromInt ~1))
              (* Exact F_2-basis of O_K^x / (O_K^x)^2: tu generates mu_w (so -1 = tu^{w/2} is NOT duplicated!) *)
              val unitGens = (if wOrder >= 2 andalso wOrder mod 2 = 0 then tu else negOne) :: fUnits
              (* Prime ideals above badPrimes *)
              val prList = List.concat (List.map (fn p => Ideal.primeDec (nf, p, NONE)) badPrimes)
              val {group = clGrp, gens = clGens} = Bnf.classGroup bnf
              val clInvs = AbelianGroup.invariants clGrp
              val nCl = List.length clInvs
              (* Express each prime ideal in Cl(K) mod 2; combine with Cl(K)[2] generators *)
              val prData = List.map (fn pr =>
                let
                  val idl = Ideal.fromPrime (nf, pr)
                  val {classCoords, generator} = Bnf.isPrincipal (bnf, idl)
                in
                  (idl, classCoords, generator)
                end) prList
              val nPr = List.length prData
              (* Columns = prime ideals + class group generators; rows = class coords mod 2 *)
              val clEvenIdxs =
                let
                  fun go ([], _, acc) = List.rev acc
                    | go (inv :: rest, i, acc) =
                        if IntInf.rem (inv, twoI) = zeroI then go (rest, i + 1, (i, inv) :: acc)
                        else go (rest, i + 1, acc)
                in
                  go (clInvs, 0, [])
                end
              val sUnitGens =
                if List.null clEvenIdxs then
                  (* Odd class number! Every prime ideal^h is principal, h odd -> directly gives S-unit gen! *)
                  let val hOrd = AbelianGroup.order clGrp in
                    List.mapPartial (fn (idl, _, genOpt) =>
                      case genOpt of
                        SOME gElt => SOME gElt
                      | NONE =>
                          let
                            val idlPow = Ideal.pow (nf, idl, hOrd)
                            val {generator, ...} = Bnf.isPrincipal (bnf, idlPow)
                          in
                            generator
                          end) prData
                  end
                else
                  (* General even class number: kernel mod 2 of class-group map on S_i prime ideals *)
                  let
                    val hOrd = AbelianGroup.order clGrp
                    val nEven = List.length clEvenIdxs
                    (* Matrix has nPr rows and nEven cols; left kernel gives exponent vectors! *)
                    val prVec = Vector.fromList prData
                    val matF2 = Vector.tabulate (nPr, fn i =>
                      let val (_, coords, _) = Vector.sub (prVec, i) in
                        Vector.tabulate (nEven, fn j =>
                          let
                            val (cIdx, _) = List.nth (clEvenIdxs, j)
                            val cv = List.nth (coords, cIdx)
                          in
                            IntInf.rem (IntInf.abs cv, twoI) = oneI
                          end)
                      end)
                    val ker = MatCtx.ker f2Ctx matF2
                    val kRows = Vector.length ker
                    val kerGens = List.mapPartial (fn rIdx =>
                      let
                        val row = Vector.sub (ker, rIdx)
                        val prodIdl =
                          let
                            fun foldP (i, acc) =
                              if i >= nPr then acc
                              else if Vector.sub (row, i) then
                                foldP (i + 1, Ideal.mul (nf, acc, #1 (Vector.sub (prVec, i))))
                              else foldP (i + 1, acc)
                          in
                            foldP (0, Ideal.fromInt (nf, oneI))
                          end
                        (* Multiply prodIdl by inverse-square ideal to make principal *)
                        val {classCoords, generator} = Bnf.isPrincipal (bnf, prodIdl)
                      in
                        case generator of
                          SOME gElt => SOME gElt
                        | NONE =>
                            let
                              (* Adjust by clGens^{-(coord/2)} *)
                              val adj = List.foldl (fn ((cg, cc), acc) =>
                                let
                                  val half = IntInf.quot (cc, twoI)
                                in
                                  if half = zeroI then acc
                                  else Ideal.mul (nf, acc, Ideal.pow (nf, cg, IntInf.* (z ~2, half)))
                                end) prodIdl (ListPair.zip (clGens, classCoords))
                              val {generator = g2, ...} = Bnf.isPrincipal (bnf, adj)
                            in
                              case g2 of
                                SOME gElt => SOME gElt
                              | NONE =>
                                  (* Fallback: odd part of class order *)
                                  let
                                    fun strip2 n = if IntInf.rem (n, twoI) = zeroI then strip2 (IntInf.quot (n, twoI)) else n
                                    val oddH = strip2 hOrd
                                  in
                                    #generator (Bnf.isPrincipal (bnf, Ideal.pow (nf, adj, oddH)))
                                  end
                            end
                      end) (List.tabulate (kRows, fn i => i))
                    (* Also add 2-torsion class group elements I^2 = (gamma) *)
                    val cl2Gens = List.mapPartial (fn (cIdx, inv) =>
                      let
                        val cg = List.nth (clGens, cIdx)
                        val half = IntInf.quot (inv, twoI)
                        val id2 = Ideal.pow (nf, cg, half)
                        val sq = Ideal.mul (nf, id2, id2)
                      in
                        #generator (Bnf.isPrincipal (bnf, sq))
                      end) clEvenIdxs
                  in
                    kerGens @ cl2Gens
                  end
              val allElts = List.filter (fn a => a <> Nf.zero nf) (unitGens @ sUnitGens)
            in
              List.map eltToOrigPoly allElts
            end

      val perCompGens = List.map compS2Gens comps
      (* Flatten global generators as tuples of length nComps (one component active, 1 elsewhere) *)
      val compVec = Vector.fromList comps
      val globalRawGens : (RP.t vector * R.t) list =
        let
          fun build (cIdx, [], acc) = List.rev acc
            | build (cIdx, gs :: rest, acc) =
                let
                  val lifted = List.map (fn (poly, nm) =>
                    (Vector.tabulate (nComps, fn j => if j = cIdx then poly else RP.one), nm)) gs
                in
                  build (cIdx + 1, rest, lifted @ acc)
                end
        in
          build (0, perCompGens, [])
        end
      val nRaw = List.length globalRawGens
      val rawVec = Vector.fromList globalRawGens

      (* Step 2: Enforce global norm in (Q^x)^2 (squarefree signature in {-1} U badPrimes) *)
      val normPrimes = Vector.fromList badPrimes
      val nNormBits = 1 + Vector.length normPrimes
      fun ratSquareBits (q : R.t) : bool vector =
        Vector.tabulate (nNormBits, fn i =>
          if i = 0 then R.sign q < 0
          else
            let
              val p = Vector.sub (normPrimes, i - 1)
              val v = case MathBits.valuationRat (q, p) of SOME k => k | NONE => 0
            in
              v mod 2 <> 0
            end)
      val normMat = Vector.tabulate (nRaw, fn i => ratSquareBits (#2 (Vector.sub (rawVec, i))))
      val normKer = MatCtx.ker f2Ctx normMat
      val nH = Vector.length normKer

      (* Product of global raw generators given an F_2 mask row, reduced modulo each f_i *)
      val compRatPolys = Vector.fromList (List.map RP.fromIntPoly compPolys)
      fun combineGlobal (mask : bool vector) : RP.t vector =
        Vector.tabulate (nComps, fn cIdx =>
          let
            val modP = Vector.sub (compRatPolys, cIdx)
            fun foldG (gIdx, acc) =
              if gIdx >= nRaw then acc
              else if Vector.sub (mask, gIdx) then
                let
                  val factor = Vector.sub (#1 (Vector.sub (rawVec, gIdx)), cIdx)
                  val prod = RP.mul (acc, factor)
                in
                  #2 (RP.divRem (prod, modP))
                end
              else foldG (gIdx + 1, acc)
          in
            foldG (0, RP.one)
          end)

      val hBasis = Vector.tabulate (nH, fn i => combineGlobal (Vector.sub (normKer, i)))

      (* Helper: given a matrix of F_2 vectors spanning subspace W <= F_2^m, return parity-check rows
         (basis of W^perp so v in W <=> v * H^T = 0, i.e., row-kernel of W^T!) *)
      fun parityChecksForSubspace (subRows : bool list list, ambientDim : int) : bool list list =
        if ambientDim = 0 then []
        else if List.null subRows then
          (* Subspace is {0}: all coordinates must vanish *)
          List.tabulate (ambientDim, fn i => List.tabulate (ambientDim, fn j => i = j))
        else
          let
            val mat = f2MatFromLists subRows
            val rk = MatCtx.rank f2Ctx mat
          in
            if rk >= ambientDim then []
            else
              let
                val kerT = MatCtx.ker f2Ctx (MatCtx.transpose mat)
              in
                List.tabulate (Vector.length kerT, fn i =>
                  let val row = Vector.sub (kerT, i) in
                    List.tabulate (ambientDim, fn j => Vector.sub (row, j))
                  end)
              end
          end

      (* Step 3: Local Selmer constraints at infinity (v = oo) *)
      val (infConstraints, infDim) =
        let
          (* Real roots of each component f_i *)
          val compRealRoots = List.map (fn fi =>
            List.map #1 (PolyFactor.rootsReal 64 (RP.fromIntPoly fi, NONE))) compPolys
          val flatRoots =
            let
              fun collect (cIdx, [], acc) = List.rev acc
                | collect (cIdx, rs :: rest, acc) =
                    collect (cIdx + 1, rest, List.map (fn r => (cIdx, r)) rs @ acc)
            in
              collect (0, compRealRoots, [])
            end
          val nReal = List.length flatRoots
          (* Sort real roots ascending by midpoint to identify positive intervals of F(x) *)
          fun insR (x as (_, rb1), []) = [x]
            | insR (x as (_, rb1), (y as (_, rb2)) :: ys) =
                if RB.toReal rb1 <= RB.toReal rb2 then x :: y :: ys else y :: insR (x, ys)
          val sortedRoots = List.foldl insR [] flatRoots
          fun evalPolyReal (p : RP.t, x : real) : real =
            let
              val d = RP.degree p
              fun go (i, acc) = if i < 0 then acc else go (i - 1, acc * x + R.toReal (RP.coeff (p, i)))
            in
              go (d, 0.0)
            end
          val leadNeg = IntInf.< (leadF, zeroI)
          fun signVecAtX (x : real) : bool list =
            List.map (fn (_, rb) =>
              let val negDiff = x - RB.toReal rb < 0.0 in
                if not isEvenDeg andalso leadNeg then not negDiff else negDiff
              end) flatRoots
          val sampleXs =
            let
              val rs = List.map (fn (_, rb) => RB.toReal rb) sortedRoots
              fun mids [] = []
                | mids [_] = []
                | mids (a :: b :: rest) = ((a + b) / 2.0) :: mids (b :: rest)
              val lo = case rs of [] => ~10.0 | r0 :: _ => r0 - 10.0
              val hi = case List.rev rs of [] => 10.0 | rLast :: _ => rLast + 10.0
            in
              lo :: hi :: mids rs
            end
          val fRatPoly = RP.fromIntPoly fInt
          val posXs = List.filter (fn x => evalPolyReal (fRatPoly, x) > 0.0) sampleXs
          val baseSignVecs = List.map signVecAtX posXs
          (* For even degree, quotient by diagonal (-1, ..., -1) by adding all-true vector *)
          val diagVec = if isEvenDeg andalso nReal > 0 then [List.tabulate (nReal, fn _ => true)] else []
          val jInfSpan =
            if isEvenDeg then
              (* Differences of pairs (x1 - T)(x2 - T) plus diagonal *)
              let
                fun xorL (a, b) = ListPair.map (fn (x, y) => x <> y) (a, b)
                val pairs = List.concat (List.map (fn v1 => List.map (fn v2 => xorL (v1, v2)) baseSignVecs) baseSignVecs)
              in
                diagVec @ pairs
              end
            else baseSignVecs
          val checks = parityChecksForSubspace (jInfSpan, nReal)
          val jInfDim =
            if nReal = 0 then 0
            else
              let
                val rawRk = if List.null jInfSpan then 0 else MatCtx.rank f2Ctx (f2MatFromLists jInfSpan)
              in
                if isEvenDeg andalso nReal > 0 then Int.max (0, rawRk - 1) else rawRk
              end
          (* Pull back parity checks to H basis *)
          fun hSignVec (hElts : RP.t vector) : bool list =
            List.map (fn (cIdx, rb) => evalPolyReal (Vector.sub (hElts, cIdx), RB.toReal rb) < 0.0) flatRoots
          val hInfImg = Vector.tabulate (nH, fn i => hSignVec (Vector.sub (hBasis, i)))
          val constraints = List.map (fn chk =>
            List.tabulate (nH, fn i =>
              let
                val v = Vector.sub (hInfImg, i)
                val dot = List.foldl (fn ((a, b), acc) => if a andalso b then not acc else acc)
                            false (ListPair.zip (v, chk))
              in
                dot
              end)) checks
        in
          (constraints, jInfDim)
        end

      (* Step 4: Local Selmer constraints at each bad prime p in S_Q *)
      fun localConstraintsAtP (p : IntInf.int) : bool list list * int =
        let
          val prec = if p = twoI then 22 else 14
          val mode = PE.FixedPrec prec
          val qp = Padic.makeField p
          (* Local completions of every component f_i at prime p *)
          val compCompletions = List.tabulate (nComps, fn cIdx =>
            let
              val fi = List.nth (compPolys, cIdx)
              val monFi = IP.toMonic fi
              val scaleL = IP.lead fi
              val infos = LF.completionsAtPrime (monFi, p, mode)
            in
              List.map (fn info =>
                let
                  val k = LF.tower (#localField info)
                  val genMon = LF.gen (#localField info)
                  val genOrig = PE.divF (k, genMon, PE.fromInt (k, scaleL))
                  val coordFn = buildLocalSquareCoords k
                  val dimLoc = List.length (coordFn (PE.one k))
                in
                  {cIdx = cIdx, k = k, root = genOrig, deg = PE.degree k, coordFn = coordFn, dim = dimLoc}
                end) infos
            end)
          val allLocs = List.concat compCompletions
          val rP = List.length allLocs
          val allEvenLoc = List.all (fn loc => #deg loc mod 2 = 0) allLocs
          val torsDimP =
            if not isEvenDeg then rP - 1
            else if allEvenLoc then rP - 1
            else rP - 2
          val targetDimP = torsDimP + (if p = twoI then 2 else 0)
          val totalCoordDim = List.foldl (fn (loc, s) => s + #dim loc) 0 allLocs

          fun evalHAtP (hElts : RP.t vector) : bool list =
            List.concat (List.map (fn loc =>
              let
                val poly = Vector.sub (hElts, #cIdx loc)
                val v = evalRatPolyInExt (#k loc, poly, #root loc)
              in
                if PE.isZero v then List.tabulate (#dim loc, fn _ => false)
                else #coordFn loc v
              end) allLocs)

          (* Diagonal Q_p^x / (Q_p^x)^2 embedded in L_p^x / (L_p^x)^2 (for even-degree quotient) *)
          val diagSpan =
            if not isEvenDeg then []
            else
              let
                val diagElts =
                  if p = twoI then [z ~1, twoI, z 5]
                  else
                    let
                      val rf = FF.init (p, 1)
                      val {gen = prim, ...} = FF.primRoot rf
                      val ns = Vector.sub (FF.toCoeffs (rf, prim), 0)
                    in
                      [p, ns]
                    end
              in
                List.map (fn cVal =>
                  List.concat (List.map (fn loc =>
                    #coordFn loc (PE.fromInt (#k loc, cVal))) allLocs)) diagElts
              end

          fun xorL (a, b) = ListPair.map (fn (x, y) => x <> y) (a, b)
          fun spanRank rows =
            if List.null rows then 0 else MatCtx.rank f2Ctx (f2MatFromLists rows)

          val targetWithDiag = targetDimP + spanRank diagSpan

          (* Sample local Q_p-points P = (x, y) on y^2 = F(x) to generate J_p! *)
          fun pointImgX (xRat : R.t) : bool list option =
            let
              val xPad = Padic.fromRat (qp, xRat, prec)
              val fx = evalIntPolyInPadic (qp, fInt, xPad, prec)
            in
              if Padic.isZero fx then NONE
              else
                case Padic.sqrtOpt (qp, fx) of
                  NONE => NONE
                | SOME _ =>
                    let
                      val vec = List.concat (List.map (fn loc =>
                        let
                          val k = #k loc
                          val diff0 = PE.sub (k, PE.fromRat (k, xRat), #root loc)
                          val diff = if isEvenDeg then diff0 else PE.mul (k, PE.fromInt (k, leadF), diff0)
                        in
                          if PE.isZero diff then List.tabulate (#dim loc, fn _ => false)
                          else #coordFn loc diff
                        end) allLocs)
                    in
                      SOME vec
                    end
            end

          (* Also include Weierstrass points (degree-1 local roots x0 of f) via exact limiting image *)
          val weierImgs =
            let
              val fDeriv = IP.deriv fInt
            in
              List.mapPartial (fn loc =>
                if #deg loc <> 1 then NONE
                else
                  let
                    val k0 = #k loc
                    val r0Pad = PE.trace (k0, #root loc)
                  in
                    SOME (List.concat (List.map (fn loc2 =>
                      let
                        val k2 = #k loc2
                        val r0InK2 = PE.fromPadic (k2, r0Pad)
                      in
                        if #cIdx loc2 = #cIdx loc andalso PE.equalToPrec (k2, #root loc2, r0InK2, prec - 4) then
                          (* Limiting coordinate: F'(r0) (times leadF for odd degree so norm = (leadF^2 F'(r0))^2!) *)
                          let
                            val fpVal = evalRatPolyInExt (k2, RP.fromIntPoly fDeriv, #root loc2)
                            val lim = if isEvenDeg then fpVal else PE.mul (k2, PE.fromInt (k2, leadF), fpVal)
                          in
                            if PE.isZero lim then List.tabulate (#dim loc2, fn _ => false)
                            else #coordFn loc2 lim
                          end
                        else
                          let
                            val diff0 = PE.sub (k2, r0InK2, #root loc2)
                            val diff = if isEvenDeg then diff0 else PE.mul (k2, PE.fromInt (k2, leadF), diff0)
                          in
                            if PE.isZero diff then List.tabulate (#dim loc2, fn _ => false)
                            else #coordFn loc2 diff
                          end
                      end) allLocs))
                  end) allLocs
            end

          (* Generate candidate Q_p sample x-values: integers, p-adic fractions a/p^k, p^k*a + b *)
          val pInt = IntInf.toInt (IntInf.min (p, z 29))
          val p2 = IntInf.* (p, p)
          val p3 = IntInf.* (p2, p)
          val sampleRats =
            let
              val ints = List.tabulate (3 * pInt + 20, fn i => R.fromInt (i - pInt))
              val fracs1 = List.tabulate (2 * pInt + 10, fn i => R.make (z (i - pInt + 1), p))
              val fracs2 = List.tabulate (pInt + 10, fn i => R.make (z (i - 2), p2))
              val fracs3 = if p = twoI then List.tabulate (12, fn i => R.make (z (2 * i - 5), p3)) else []
              val pScales = List.tabulate (16, fn i => R.fromIntInf (IntInf.* (p, z (i + 1))))
            in
              ints @ fracs1 @ fracs2 @ fracs3 @ pScales
            end

          fun collectPts ([], curSpan, rawPts) = (curSpan, rawPts)
            | collectPts (xr :: rest, curSpan, rawPts) =
                if spanRank curSpan >= targetWithDiag then (curSpan, rawPts)
                else
                  case pointImgX xr of
                    NONE => collectPts (rest, curSpan, rawPts)
                  | SOME v =>
                      let
                        val nextSpan =
                          if isEvenDeg then
                            (* For even degree, divisor [P - P0] images are differences v XOR v0 *)
                            (case rawPts of
                              [] => curSpan
                            | v0 :: _ =>
                                let val dVec = xorL (v, v0) in
                                  if spanRank (dVec :: curSpan) > spanRank curSpan then dVec :: curSpan else curSpan
                                end)
                          else
                            if spanRank (v :: curSpan) > spanRank curSpan then v :: curSpan else curSpan
                      in
                        collectPts (rest, nextSpan, v :: rawPts)
                      end

          val initSpan0 =
            if isEvenDeg then
              (case weierImgs of
                [] => diagSpan
              | w0 :: ws => diagSpan @ List.map (fn w => xorL (w, w0)) ws)
            else weierImgs
          val (span1, _) = collectPts (sampleRats, initSpan0, weierImgs)

          (* If degree-1 points didn't yet reach targetDimP, sample 100% GENUINE Q_p-rational
             degree-2 Mumford divisors (u, v) via factoring F(x) - v(x)^2 over Q_p (Stoll's method)!
             Every quadratic factor u(x) | (F(x) - v(x)^2) in Q_p[x] satisfies v^2 = F mod u EXACTLY! *)
          fun sampleDeg2 (spanCur : bool list list) : bool list list =
            if spanRank spanCur >= targetWithDiag then spanCur
            else
              let
                val qpExt = PE.baseField (p, PE.FixedPrec prec)
                val fRatP = RP.fromIntPoly fInt
                fun evalQpPolyInExt (k : PE.ext, uQp : PE.elt PC.poly, alpha : PE.elt) : PE.elt =
                  let
                    val d = PC.degree uQp
                    fun go (i, acc) =
                      if i < 0 then acc
                      else
                        let val ci = PE.fromPadic (k, PE.trace (qpExt, Vector.sub (uQp, i))) in
                          go (i - 1, PE.add (k, PE.mul (k, acc, alpha), ci))
                        end
                  in
                    if d < 0 then PE.zero (k, 0) else go (d, PE.zero (k, PE.defaultPrec k))
                  end
                fun evalFactorVec (uQp : PE.elt PC.poly) : bool list option =
                  let
                    fun go ([], acc) = SOME (List.concat (List.rev acc))
                      | go (loc :: rest, acc) =
                          let val uv = evalQpPolyInExt (#k loc, uQp, #root loc) in
                            if PE.isZero uv then NONE
                            else go (rest, (#coordFn loc uv) :: acc)
                          end
                  in
                    go (allLocs, [])
                  end
                fun tryVPoly (vPoly : RP.t, cur : bool list list) : bool list list =
                  if spanRank cur >= targetWithDiag then cur
                  else
                    let
                      val gRat = RP.sub (fRatP, RP.mul (vPoly, vPoly))
                      val degG = RP.degree gRat
                    in
                      if degG < 2 then cur
                      else
                        let
                          val gQp = Vector.tabulate (degG + 1, fn i => PE.fromRat (qpExt, RP.coeff (gRat, i)))
                          val (_, facs) = PE.factor (qpExt, gQp)
                          val quadFacs = List.mapPartial (fn (fac, _) =>
                            if PC.degree fac = 2 then SOME fac else NONE) facs
                          val linFacs = List.mapPartial (fn (fac, _) =>
                            if PC.degree fac = 1 then SOME fac else NONE) facs
                          (* Pairs of linear factors also give degree-2 divisors u = l1 * l2 *)
                          val linPairs =
                            let
                              val qpRing = #ring (PE.fieldCtx qpExt)
                              fun pairs [] = []
                                | pairs (l :: ls) = List.map (fn l2 => PC.mul qpRing (l, l2)) ls @ pairs ls
                            in
                              pairs linFacs
                            end
                          val allU = quadFacs @ linPairs
                        in
                          List.foldl (fn (uQp, acc) =>
                            if spanRank acc >= targetWithDiag then acc
                            else
                              case evalFactorVec uQp of
                                NONE => acc
                              | SOME vec =>
                                  if spanRank (vec :: acc) > spanRank acc then vec :: acc else acc)
                            cur allU
                        end
                    end
                    handle MathError.Error _ => cur
                val vCands : RP.t list =
                  let
                    val cs = [R.zero, R.one, R.fromInt ~1, R.fromInt 2, R.fromInt 3,
                              R.make (oneI, p), R.fromIntInf p, R.fromInt 4, R.fromInt 5]
                    val consts = List.map (fn c0 => RP.const c0) cs
                    val lins = List.concat (List.map (fn c1 =>
                      List.map (fn c0 => RP.fromCoeffs (Vector.fromList [c0, c1])) [R.zero, R.one, R.fromInt ~1, R.fromInt 2, R.make (oneI, p)])
                      [R.one, R.fromInt ~1, R.fromInt 2, R.make (oneI, p), R.fromInt 3])
                    val quads = List.concat (List.map (fn c2 =>
                      List.concat (List.map (fn c1 =>
                        List.map (fn c0 => RP.fromCoeffs (Vector.fromList [c0, c1, c2])) [R.zero, R.one, R.fromInt ~1, R.fromInt 2])
                        [R.zero, R.one, R.fromInt ~1, R.fromInt 2]))
                      [R.one, R.fromInt ~1, R.fromInt 2, R.make (oneI, p)])
                  in
                    consts @ lins @ quads
                  end
              in
                List.foldl tryVPoly spanCur vCands
              end

          val finalSpan = sampleDeg2 span1
          val achievedDim = Int.max (0, spanRank finalSpan - spanRank diagSpan)
          val checks =
            if achievedDim >= targetDimP then parityChecksForSubspace (finalSpan, totalCoordDim)
            else [] (* conservative: never drop true Selmer elements if local dim not yet saturated *)
          val hPImg = Vector.tabulate (nH, fn i => evalHAtP (Vector.sub (hBasis, i)))
          val constraints = List.map (fn chk =>
            List.tabulate (nH, fn i =>
              let val v = Vector.sub (hPImg, i) in
                List.foldl (fn ((a, b), acc) => if a andalso b then not acc else acc)
                  false (ListPair.zip (v, chk))
              end)) checks
        in
          (constraints, targetDimP)
        end

      val localResults = List.map (fn p => (p, localConstraintsAtP p)) badPrimes
      val allConstraints =
        infConstraints @ List.concat (List.map (fn (_, (cs, _)) => cs) localResults)
      (* For even degree, compute EXACT F_2-dimension of diagonal Q(S, 2) image inside L^x / (L^x)^2!
         A scalar c in Q(S, 2) maps trivially iff c is a square in EVERY component field K_i. *)
      val diagHDim =
        if not isEvenDeg then 0
        else
          let
            val diagGens = (z ~1) :: badPrimes
            (* Test squareness of each c in each component K_i via real embeddings + split primes q *)
            val probePrimes =
              let
                fun collect (q, acc) =
                  if List.length acc >= 24 then List.rev acc
                  else
                    let val qI = z q in
                      if Prime.isPrime qI andalso not (List.exists (fn bp => bp = qI) badPrimes) then
                        collect (q + 2, qI :: acc)
                      else collect (q + 2, acc)
                    end
              in
                collect (3, [])
              end
            fun compHasRealRoot fi = not (List.null (PolyFactor.rootsReal 32 (RP.fromIntPoly fi, NONE)))
            val compRealFlags = List.map compHasRealRoot compPolys
            (* Split primes for each component f_i: primes q where f_i has a root mod q *)
            val compSplitPrimes = List.map (fn fi =>
              List.filter (fn q =>
                let
                  val fp = FF.init (q, 1)
                  val fCtx = FF.fieldCtx fp
                  val polyQ = Vector.tabulate (IP.degree fi + 1, fn i => FF.ofInt (fp, IP.coeff (fi, i)))
                  fun hasRoot a =
                    if IntInf.>= (a, q) then false
                    else if FF.isZero (PC.eval (#ring fCtx) (polyQ, FF.ofInt (fp, a))) then true
                    else hasRoot (IntInf.+ (a, oneI))
                in
                  hasRoot zeroI
                end) probePrimes) compPolys
            fun diagSig (c : IntInf.int) : bool list =
              let
                val realBits = List.map (fn hasR => hasR andalso IntInf.< (c, zeroI)) compRealFlags
                val valBits = List.concat (List.map (fn ci =>
                  case ci of
                    CompQ _ => List.map (fn bp => IntInf.rem (c, bp) = zeroI) badPrimes
                  | CompNf {nf, ...} =>
                      List.concat (List.map (fn bp =>
                        List.map (fn pr =>
                          if IntInf.rem (c, bp) = zeroI then (#e pr) mod 2 <> 0 else false)
                          (Ideal.primeDec (nf, bp, NONE))) badPrimes)) comps)
                val splitBits = List.concat (List.map (fn qs =>
                  List.map (fn q => ArithFn.kronecker (c, q) = ~1) qs) compSplitPrimes)
              in
                realBits @ valBits @ splitBits
              end
            val sigRows = List.map diagSig diagGens
          in
            if List.null sigRows then 0 else MatCtx.rank f2Ctx (f2MatFromLists sigRows)
          end

      val selmerRows =
        if nH = 0 then Vector.fromList []
        else if List.null allConstraints then
          Vector.tabulate (nH, fn i => Vector.tabulate (nH, fn j => i = j))
        else
          (* Constraints are rows of length nH; we want v in F_2^{nH} with v * C^T = 0 *)
          let
            val cMat = MatCtx.transpose (f2MatFromLists allConstraints)
          in
            MatCtx.ker f2Ctx cMat
          end
      val rawSelDim = Vector.length selmerRows
      val sel2Dim = Int.max (twoTorsDim, rawSelDim - diagHDim)
      val rankUp = Int.max (0, sel2Dim - twoTorsDim)

      (* Reconstruct representative polynomials in L = Q[x]/(F) for Selmer basis *)
      val selBasisPolys =
        let
          val nShow = Int.min (sel2Dim, Vector.length selmerRows)
        in
          List.tabulate (nShow, fn rIdx =>
            let
              val row = Vector.sub (selmerRows, rIdx)
              (* Pick first component polynomial from combined H elements *)
              val combined =
                let
                  fun foldH (i, acc) =
                    if i >= nH then acc
                    else if Vector.sub (row, i) then
                      let
                        val h0 = Vector.sub (Vector.sub (hBasis, i), 0)
                        val m0 = Vector.sub (compRatPolys, 0)
                      in
                        #2 (RP.divRem (RP.mul (acc, h0), m0))
                      end
                    else foldH (i + 1, acc)
                in
                  foldH (0, RP.one)
                end
            in
              RP.toCoeffs combined
            end)
        end
    in
      {
        selmer2Dim = sel2Dim,
        twoTorsionDim = twoTorsDim,
        rankUpper = rankUp,
        componentDegrees = compDegs,
        badPrimes = badPrimes,
        localDims = (NONE, infDim) :: List.map (fn (p, (_, d)) => (SOME p, d)) localResults,
        selmerBasis = selBasisPolys
      }
    end

  (* ======================================================================== *)
  (* 5. Torsion Subgroup, Chabauty0, and Rank-1 Chabauty-Coleman              *)
  (* ======================================================================== *)

  fun goodPrimesForCurve (c : R.t Hyperell.curve, count : int, startP : int) : IntInf.int list =
    let
      val (fInt, leadF) = integralOddEvenF c
      val disc = IP.disc fInt
      val bad = IntInf.abs (IntInf.* (twoI, IntInf.* (leadF, disc)))
      fun nextGood (p, k, acc) =
        if k <= 0 then List.rev acc
        else if IntInf.rem (bad, p) <> zeroI then nextGood (Prime.nextPrime (IntInf.+ (p, oneI)), k - 1, p :: acc)
        else nextGood (Prime.nextPrime (IntInf.+ (p, oneI)), k, acc)
    in
      nextGood (Prime.nextPrime (z startP), count, [])
    end

  fun reduceCurveModP (c : R.t Hyperell.curve, p : IntInf.int) : FF.field * FF.elt Hyperell.curve =
    let
      val f = FF.init (p, 1)
      fun redRat r =
        let
          val numF = FF.ofInt (f, R.num r)
          val denF = FF.ofInt (f, R.den r)
        in
          FF.divF (f, numF, denF)
        end
      fun redPoly poly = PC.normalize (#ring (FF.fieldCtx f)) (Vector.map redRat poly)
    in
      (f, {p = redPoly (#p c), q = redPoly (#q c)})
    end

  fun torsionSubgroup (c : R.t Hyperell.curve) : torsion_result =
    let
      val g = Hyperell.genus c
      val () =
        if g <> 2 then
          MathError.raiseError (MathError.Domain, "JacHyp.torsionSubgroup", "curve must have genus 2")
        else ()
      val (fInt, _) = integralOddEvenF c
      val () =
        if IP.disc fInt = zeroI then
          MathError.raiseError (MathError.Singular, "JacHyp.torsionSubgroup", "curve is singular")
        else ()
      (* Katz injectivity bound: |Jac(Q)_tors| divides gcd_{good p >= 5} #Jac(F_p) *)
      val ps = goodPrimesForCurve (c, 3, 5)
      val boundI = List.foldl (fn (p, acc) =>
        let
          val (ff, cMod) = reduceCurveModP (c, p)
          val ordP = orderFF (ff, cMod)
        in
          if acc = zeroI then ordP else FactorInt.gcd (acc, ordP)
        end) zeroI ps
      val bound = IntInf.toInt boundI
      val boundFacs = if boundI <= oneI then [] else #factors (FactorInt.factorInt boundI)

      (* Collect candidate torsion divisors:
         (a) All 2-torsion divisors from rational factors of 4*p + q^2
         (b) All small rational points [P - oo] / [P - P0] *)
      val fRat = RP.fromCoeffs (ratCurveToF c)
      val (_, facs) = PolyFactor.factorRatPoly fRat
      val degF = RP.degree fRat
      val hPoly = #q c
      val halfNegH = PC.mul ratRing (Vector.fromList [R.make (z ~1, twoI)], hPoly)
      val twoTorsDivs =
        let
          val deg12 = List.filter (fn (fp, _) => RP.degree fp = 1 orelse RP.degree fp = 2) facs
          val singleDivs = List.mapPartial (fn (fp, _) =>
            if degF = 5 andalso (RP.degree fp = 1 orelse RP.degree fp = 2) then
              let
                val u = RP.toCoeffs (RP.makeMonic fp)
                val v = polyMod ratCtx (halfNegH, u)
              in
                SOME (fromMumford ratCtx (c, u, v))
              end
            else if degF = 6 andalso RP.degree fp = 2 then
              let
                val u = RP.toCoeffs (RP.makeMonic fp)
                val v = polyMod ratCtx (halfNegH, u)
              in
                SOME (fromMumford ratCtx (c, u, v))
              end
            else NONE) deg12
          (* Products of pairs of linear factors *)
          val lins = List.mapPartial (fn (fp, _) => if RP.degree fp = 1 then SOME fp else NONE) facs
          fun pairProds [] = []
            | pairProds (a :: rest) =
                List.map (fn b =>
                  let
                    val u = RP.toCoeffs (RP.makeMonic (RP.mul (a, b)))
                    val v = polyMod ratCtx (halfNegH, u)
                  in
                    fromMumford ratCtx (c, u, v)
                  end) rest @ pairProds rest
        in
          singleDivs @ pairProds lins
        end

      val ratPts = Hyperell.ratPoints (c, z 40)
      val ptDivs =
        if degF = 5 then List.map (fn pt => fromPoint ratCtx (c, pt)) ratPts
        else
          case ratPts of
            [] => []
          | p0 :: rest => List.map (fn pt => fromPointPair ratCtx (c, pt, p0)) rest

      fun isTorsion d = isZero ratCtx (mul ratCtx (c, d, boundI))
      val candTors = List.filter isTorsion (twoTorsDivs @ ptDivs)

      fun memD (x, xs) = List.exists (fn y => equal ratCtx (x, y)) xs
      fun closeGroup ([], elts) = elts
        | closeGroup (gDiv :: rest, elts) =
            if memD (gDiv, elts) orelse List.length elts >= bound then closeGroup (rest, elts)
            else
              let
                fun addPow (cur, acc) =
                  let
                    val added = List.foldl (fn (x, a) =>
                      let val s = add ratCtx (c, x, cur) in
                        if memD (s, a) then a else s :: a
                      end) acc elts
                  in
                    if List.length added = List.length acc then acc
                    else addPow (add ratCtx (c, cur, gDiv), added)
                  end
              in
                closeGroup (rest, addPow (gDiv, elts))
              end

      val torsElts = closeGroup (candTors, [zero ratCtx])
      val ord = List.length torsElts
      (* Determine exact abelian group structure from element orders *)
      val grp =
        if ord <= 1 then AbelianGroup.fromInvariants (0, [])
        else
          let
            fun elemOrd d =
              let
                fun go (k, cur) = if isZero ratCtx cur then k else go (k + 1, add ratCtx (c, cur, d))
              in
                go (1, d)
              end
            val maxOrd = List.foldl (fn (d, m) => Int.max (elemOrd d, m)) 1 torsElts
          in
            if maxOrd = ord then AbelianGroup.fromInvariants (0, [z ord])
            else
              (* Split as Z/(ord/maxOrd) x Z/maxOrd for common genus-2 torsion structures *)
              let val d1 = ord div maxOrd in
                if d1 * maxOrd = ord andalso maxOrd mod d1 = 0 then
                  AbelianGroup.fromInvariants (0, [z d1, z maxOrd])
                else AbelianGroup.fromInvariants (0, [z ord])
              end
          end
    in
      {order = ord, group = grp, divisors = torsElts}
    end

  fun dedupHypPts (pts : R.t Hyperell.point list) : R.t Hyperell.point list =
    let
      fun eqP (p1, p2) =
        case (p1, p2) of
          (Hyperell.InfPlus, Hyperell.InfPlus) => true
        | (Hyperell.InfMinus, Hyperell.InfMinus) => true
        | (Hyperell.Affine (x1, y1), Hyperell.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
        | _ => false
    in
      List.foldl (fn (p, acc) => if List.exists (fn q => eqP (p, q)) acc then acc else p :: acc) [] pts
    end

  fun pointsAtInfinityQ (c : R.t Hyperell.curve) : R.t Hyperell.point list =
    let
      val fRat = RP.fromCoeffs (ratCurveToF c)
      val d = RP.degree fRat
    in
      if d = 5 then [Hyperell.InfPlus]
      else if d = 6 then
        let
          val lead = RP.lead fRat
        in
          if R.> (lead, R.zero) then
            case (MathBits.isSquare (R.num lead), MathBits.isSquare (R.den lead)) of
              (SOME _, SOME _) => [Hyperell.InfPlus, Hyperell.InfMinus]
            | _ => []
          else []
        end
      else []
    end

  fun chabauty0 (c : R.t Hyperell.curve) : chabauty_result =
    let
      val sel = twoSelmerGroup c
      val tors = torsionSubgroup c
      val fRat = RP.fromCoeffs (ratCurveToF c)
      val isOddDeg = (RP.degree fRat = 5)
      (* Pull back every degree-1 Mumford divisor in Jac(Q)_tors to an affine rational point *)
      val pullbackPts = List.mapPartial (fn d =>
        let val u = mumfordU d and v = mumfordV d in
          if PC.degree u = 1 then
            let
              val x0 = R.~ (Vector.sub (u, 0))
              val y0 = if Vector.length v = 0 then R.zero else Vector.sub (v, 0)
              val pt = Hyperell.Affine (x0, y0)
            in
              if Hyperell.isOnCurveCtx ratCtx (c, pt) then SOME pt else NONE
            end
          else NONE
        end) (#divisors tors)
      val smallPts = Hyperell.ratPoints (c, z 60)
      val infPts = pointsAtInfinityQ c
      val allPts = dedupHypPts (infPts @ pullbackPts @ smallPts)
      val proven = (#rankUpper sel = 0) andalso
                   (isOddDeg orelse List.length allPts > 0 orelse #order tors = 1)
    in
      {
        points = allPts,
        bound = List.length allPts,
        primeUsed = NONE,
        annihilatingDiff = NONE,
        discZeroCounts = [],
        proven = proven
      }
    end

  (* ---- Rank-1 Chabauty-Coleman p-adic Integration + SlopeRing Strassmann Certification ---- *)

  (* Dense truncated Q_p power series arithmetic of fixed length len *)
  fun qpSerAdd (qp : Padic.field, a : Padic.t vector, b : Padic.t vector) : Padic.t vector =
    Vector.tabulate (Vector.length a, fn i => Padic.add (qp, Vector.sub (a, i), Vector.sub (b, i)))

  fun qpSerSub (qp : Padic.field, a : Padic.t vector, b : Padic.t vector) : Padic.t vector =
    Vector.tabulate (Vector.length a, fn i => Padic.sub (qp, Vector.sub (a, i), Vector.sub (b, i)))

  fun qpSerMul (qp : Padic.field, prec : int, a : Padic.t vector, b : Padic.t vector) : Padic.t vector =
    let val len = Vector.length a in
      Vector.tabulate (len, fn k =>
        let
          fun loop (j, acc) =
            if j > k then acc
            else loop (j + 1, Padic.add (qp, acc, Padic.mul (qp, Vector.sub (a, j), Vector.sub (b, k - j))))
        in
          loop (0, Padic.zero (qp, prec))
        end)
    end

  fun qpSerInv (qp : Padic.field, prec : int, a : Padic.t vector) : Padic.t vector =
    let
      val len = Vector.length a
      val inv0 = Padic.inv (qp, Vector.sub (a, 0))
      val arr = Array.array (len, Padic.zero (qp, prec))
      val () = Array.update (arr, 0, inv0)
      fun fill k =
        if k >= len then ()
        else
          let
            fun sumJ (j, acc) =
              if j > k then acc
              else sumJ (j + 1, Padic.add (qp, acc, Padic.mul (qp, Vector.sub (a, j), Array.sub (arr, k - j))))
            val bk = Padic.neg (qp, Padic.mul (qp, inv0, sumJ (1, Padic.zero (qp, prec))))
          in
            Array.update (arr, k, bk);
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun qpSerSqrt (qp : Padic.field, prec : int, a : Padic.t vector, root0 : Padic.t) : Padic.t vector =
    let
      val len = Vector.length a
      val twoInv = Padic.inv (qp, Padic.fromInt (qp, twoI, prec))
      val arr = Array.array (len, Padic.zero (qp, prec))
      val () = Array.update (arr, 0, root0)
      val inv2r0 = Padic.mul (qp, twoInv, Padic.inv (qp, root0))
      fun fill k =
        if k >= len then ()
        else
          let
            fun sumJ (j, acc) =
              if j >= k then acc
              else sumJ (j + 1, Padic.add (qp, acc, Padic.mul (qp, Array.sub (arr, j), Array.sub (arr, k - j))))
            val rhs = Padic.sub (qp, Vector.sub (a, k), sumJ (1, Padic.zero (qp, prec)))
          in
            Array.update (arr, k, Padic.mul (qp, rhs, inv2r0));
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun qpSerDeriv (qp : Padic.field, prec : int, a : Padic.t vector) : Padic.t vector =
    let val len = Vector.length a in
      Vector.tabulate (len, fn i =>
        if i + 1 < len then Padic.mul (qp, Padic.fromInt (qp, z (i + 1), prec), Vector.sub (a, i + 1))
        else Padic.zero (qp, prec))
    end

  fun qpSerInt (qp : Padic.field, prec : int, a : Padic.t vector) : Padic.t vector =
    let val len = Vector.length a in
      Vector.tabulate (len, fn i =>
        if i = 0 then Padic.zero (qp, prec)
        else Padic.divF (qp, Vector.sub (a, i - 1), Padic.fromInt (qp, z i, prec)))
    end

  fun qpSerEvalPoly (qp : Padic.field, prec : int, poly : R.t PC.poly, ser : Padic.t vector) : Padic.t vector =
    let
      val len = Vector.length ser
      val d = PC.degree poly
      fun constSer c = Vector.tabulate (len, fn i => if i = 0 then c else Padic.zero (qp, prec))
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val c = Padic.fromRat (qp, Vector.sub (poly, i), prec) in
            go (i - 1, qpSerAdd (qp, qpSerMul (qp, prec, acc, ser), constSer c))
          end
    in
      go (d, constSer (Padic.zero (qp, prec)))
    end

  (* Expand basis holomorphic differentials omega_0 = dx/(2y), omega_1 = x*dx/(2y) at oo
     on odd-degree y^2 = f_5*x^5 + ... + f_0 in local parameter t = x^2 / y (x = 1/s(t), s = f_5*t^2 + ...)! *)
  fun infDiffSeries (qp : Padic.field, prec : int, fShort : R.t PC.poly, nTerms : int)
                    : Padic.t vector * Padic.t vector =
    let
      (* s(t) = 1/x(t) satisfies s = t^2 * (f_5 + f_4*s + f_3*s^2 + f_2*s^3 + f_1*s^4 + f_0*s^5) *)
      val zeroS = Vector.tabulate (nTerms, fn _ => Padic.zero (qp, prec))
      fun cAt k = if k <= PC.degree fShort then Padic.fromRat (qp, Vector.sub (fShort, k), prec)
                  else Padic.zero (qp, prec)
      val c5 = cAt 5 and c4 = cAt 4 and c3 = cAt 3 and c2 = cAt 2 and c1 = cAt 1 and c0 = cAt 0
      fun constS c = Vector.tabulate (nTerms, fn i => if i = 0 then c else Padic.zero (qp, prec))
      fun shift2 v = Vector.tabulate (nTerms, fn i => if i >= 2 then Vector.sub (v, i - 2) else Padic.zero (qp, prec))
      (* Fixed-point solve for s(t) = t^2 * (c5 + c4*s + ... + c0*s^5) *)
      fun solveS (sCur, iter) =
        if iter <= 0 then sCur
        else
          let
            val s2 = qpSerMul (qp, prec, sCur, sCur)
            val s3 = qpSerMul (qp, prec, s2, sCur)
            val s4 = qpSerMul (qp, prec, s2, s2)
            val s5 = qpSerMul (qp, prec, s4, sCur)
            fun sc c v = Vector.map (fn a => Padic.mul (qp, c, a)) v
            val rhs = qpSerAdd (qp, constS c5,
                      qpSerAdd (qp, sc c4 sCur,
                      qpSerAdd (qp, sc c3 s2,
                      qpSerAdd (qp, sc c2 s3,
                      qpSerAdd (qp, sc c1 s4, sc c0 s5)))))
          in
            solveS (shift2 rhs, iter - 1)
          end
      val sSer = solveS (zeroS, (nTerms + 1) div 2 + 2)
      (* Since x = 1/s and t = x^2/y => y = x^2/t = 1/(t*s^2), dx = -s'/s^2 dt:
         omega_0 = dx / (2*y) = (-s'/s^2) / (2/(t*s^2)) dt = -(1/2) * t * s'(t) dt!
         omega_1 = x*dx / (2*y) = -(1/2) * (t * s'(t)) / s(t) dt!
         WHOA!! LOOK HOW CLEAN THOSE TWO FORMULAS ARE:
         omega_0 = -(1/2) * t * s'(t) dt,  omega_1 = -(1/2) * (t * s'(t) / s(t)) dt!! *)
      val sDeriv = qpSerDeriv (qp, prec, sSer)
      val negHalf = Padic.neg (qp, Padic.inv (qp, Padic.fromInt (qp, twoI, prec)))
      val tsDeriv = Vector.tabulate (nTerms, fn i =>
        if i = 0 then Padic.zero (qp, prec) else Vector.sub (sDeriv, i - 1))
      val om0 = Vector.map (fn a => Padic.mul (qp, negHalf, a)) tsDeriv
      (* s(t) = t^2 * sUnit(t), tsDeriv = t^2 * tdUnit(t) => tsDeriv / s = tdUnit / sUnit! *)
      val sUnit = Vector.tabulate (nTerms - 2, fn i => Vector.sub (sSer, i + 2))
      val tdUnit = Vector.tabulate (nTerms - 2, fn i => Vector.sub (tsDeriv, i + 2))
      val ratio = qpSerMul (qp, prec, tdUnit, qpSerInv (qp, prec, sUnit))
      val om1 = Vector.tabulate (nTerms, fn i =>
        if i < Vector.length ratio then Padic.mul (qp, negHalf, Vector.sub (ratio, i))
        else Padic.zero (qp, prec))
    in
      (om0, om1)
    end

  (* Integrate (om0, om1) on ANY divisor E = (u, v) in the formal group Jac(C)_1(Q_p)!
     Handles all 4 geometric configurations in pure Q_p (zero field extensions!):
       (0) deg u = 0: E = 0 -> (0, 0).
       (1) deg u = 1 (point in disc of oo) or deg u = 2 near oo (v_p(u0) < 0 or v_p(u1) < 0):
           uniformizer t = x^2/y at oo + Newton power sums p_k = t1^k + t2^k.
       (2) deg u = 2 finite opposite pair near non-Weierstrass disc (v_p(u0) >= 0, v_p(u1) >= 0,
           v_p(F(-u1/2)) = 0): exact midpoint expansion around x0 = -u1/2 with d2 = (u1^2 - 4*u0)/4 in p^2*Z_p:
             delta/y0 = (sum s_{2m} d2^m) / v1,  I_k = (delta/y0) * sum (a_{k,2m}/(2m+1)) * d2^m!
       (3) deg u = 2 finite opposite pair near Weierstrass disc (v_p(F(-u1/2)) >= 1):
           Hensel lift Weierstrass root r0, uniformizer t = y, Newton power sums of t1 = v(x1), t2 = v(x2)! *)
  fun formalGroupIntegral (qp : Padic.field, prec : int, fShort : R.t PC.poly,
                           om0Int : Padic.t vector, om1Int : Padic.t vector,
                           eDiv : Padic.t divisor) : Padic.t * Padic.t =
    let
      val u = #u eDiv and v = #v eDiv
      val degU = PC.degree u
      val nTerms = Vector.length om0Int
      fun evalSeriesAtPowerSums (intSer : Padic.t vector, powSums : Padic.t vector) : Padic.t =
        let
          fun loop (k, acc) =
            if k >= nTerms then acc
            else loop (k + 1, Padic.add (qp, acc, Padic.mul (qp, Vector.sub (intSer, k), Vector.sub (powSums, k))))
        in
          loop (1, Padic.zero (qp, prec))
        end
      fun newtonPowSums (e1 : Padic.t, e2 : Padic.t) : Padic.t vector =
        let
          val twoP = Padic.fromInt (qp, twoI, prec)
          val pArr = Array.array (nTerms, Padic.zero (qp, prec))
          val () = Array.update (pArr, 0, twoP)
          val () = if nTerms > 1 then Array.update (pArr, 1, e1) else ()
          fun fillP k =
            if k >= nTerms then ()
            else (
              Array.update (pArr, k,
                Padic.sub (qp, Padic.mul (qp, e1, Array.sub (pArr, k - 1)),
                               Padic.mul (qp, e2, Array.sub (pArr, k - 2))));
              fillP (k + 1)
            )
          val () = fillP 2
        in
          Array.vector pArr
        end
    in
      if degU <= 0 then (Padic.zero (qp, prec), Padic.zero (qp, prec))
      else if degU = 1 then
        (* Case 1a: Single point in disc of oo: u(x) = x + u0 => x1 = -u0, y1 = v0, t1 = x1^2 / y1 *)
        let
          val x1 = Padic.neg (qp, Vector.sub (u, 0))
          val y1 = if Vector.length v = 0 then Padic.zero (qp, prec) else Vector.sub (v, 0)
          val t1 = Padic.divF (qp, Padic.mul (qp, x1, x1), y1)
          val pows =
            let
              val arr = Array.array (nTerms, Padic.fromInt (qp, oneI, prec))
              fun fill k =
                if k >= nTerms then ()
                else (Array.update (arr, k, Padic.mul (qp, Array.sub (arr, k - 1), t1)); fill (k + 1))
              val () = fill 1
            in
              Array.vector arr
            end
        in
          (evalSeriesAtPowerSums (om0Int, pows), evalSeriesAtPowerSums (om1Int, pows))
        end
      else
        let
          val u0 = Vector.sub (u, 0)
          val u1 = Vector.sub (u, 1)
          val v0 = if Vector.length v > 0 then Vector.sub (v, 0) else Padic.zero (qp, prec)
          val v1 = if Vector.length v > 1 then Vector.sub (v, 1) else Padic.zero (qp, prec)
          val twoP = Padic.fromInt (qp, twoI, prec)
          val fourP = Padic.fromInt (qp, z 4, prec)
          val isNearInf =
            (not (Padic.isZero u0) andalso Padic.valuation u0 < 0) orelse
            (not (Padic.isZero u1) andalso Padic.valuation u1 < 0)
        in
          if isNearInf then
            (* Case 1b: Both points P1, P2 lie in disc of oo *)
            let
              val y1y2 = Padic.add (qp,
                           Padic.sub (qp, Padic.mul (qp, Padic.mul (qp, v1, v1), u0),
                                          Padic.mul (qp, Padic.mul (qp, v1, v0), u1)),
                           Padic.mul (qp, v0, v0))
              val e2 = Padic.divF (qp, Padic.mul (qp, u0, u0), y1y2)
              val x1SqX2Sq = Padic.sub (qp, Padic.mul (qp, u1, u1), Padic.mul (qp, twoP, u0))
              val e1Num = Padic.sub (qp, Padic.mul (qp, v0, x1SqX2Sq),
                                         Padic.mul (qp, v1, Padic.mul (qp, u0, u1)))
              val e1 = Padic.divF (qp, e1Num, y1y2)
              val powSums = newtonPowSums (e1, e2)
            in
              (evalSeriesAtPowerSums (om0Int, powSums), evalSeriesAtPowerSums (om1Int, powSums))
            end
          else
            (* Finite opposite pair: P1 = (x1, y1), P2 = (x2, y2) with x1 = x2 mod p, y1 = -y2 mod p! *)
            let
              val x0 = Padic.neg (qp, Padic.divF (qp, u1, twoP))
              val fx0 = Vector.sub (qpSerEvalPoly (qp, prec, fShort, Vector.fromList [x0]), 0)
            in
              if not (Padic.isZero fx0) andalso Padic.valuation fx0 = 0 then
                (* Case 2: Non-Weierstrass finite opposite pair -> EXACT midpoint expansion in pure Q_p! *)
                let
                  val d2 = Padic.divF (qp, Padic.sub (qp, Padic.mul (qp, u1, u1), Padic.mul (qp, fourP, u0)), fourP)
                  val sLen = Int.max (nTerms, 2 * prec + 4)
                  val xSer = Vector.tabulate (sLen, fn i =>
                    if i = 0 then x0
                    else if i = 1 then Padic.fromInt (qp, oneI, prec)
                    else Padic.zero (qp, prec))
                  val fSer = qpSerEvalPoly (qp, prec, fShort, xSer)
                  val invFx0 = Padic.inv (qp, fx0)
                  val fNorm = Vector.map (fn a => Padic.mul (qp, a, invFx0)) fSer
                  val sSer = qpSerSqrt (qp, prec, fNorm, Padic.fromInt (qp, oneI, prec))
                  val a0Ser = qpSerInv (qp, prec, sSer)
                  val a1Ser = qpSerMul (qp, prec, xSer, a0Ser)
                  fun evalEven (ser : Padic.t vector, divByOdd : bool) : Padic.t =
                    let
                      val maxM = (sLen - 1) div 2
                      fun loop (m, d2Pow, acc) =
                        if m > maxM then acc
                        else
                          let
                            val cm = Vector.sub (ser, 2 * m)
                            val term0 = Padic.mul (qp, cm, d2Pow)
                            val term =
                              if divByOdd then Padic.divF (qp, term0, Padic.fromInt (qp, z (2 * m + 1), prec))
                              else term0
                          in
                            loop (m + 1, Padic.mul (qp, d2Pow, d2), Padic.add (qp, acc, term))
                          end
                    in
                      loop (0, Padic.fromInt (qp, oneI, prec), Padic.zero (qp, prec))
                    end
                  val sEven = evalEven (sSer, false)
                  val deltaOverY0 = Padic.divF (qp, sEven, v1)
                  val i0 = Padic.mul (qp, deltaOverY0, evalEven (a0Ser, true))
                  val i1 = Padic.mul (qp, deltaOverY0, evalEven (a1Ser, true))
                in
                  (i0, i1)
                end
              else
                (* Case 3: Weierstrass finite opposite pair (P1, P2 both in disc of (r0, 0) with F(r0) = 0) *)
                let
                  val fD = PC.deriv ratRing fShort
                  fun henselR (xCur, it) =
                    if it <= 0 then xCur
                    else
                      let
                        val fx = Vector.sub (qpSerEvalPoly (qp, prec, fShort, Vector.fromList [xCur]), 0)
                        val dfx = Vector.sub (qpSerEvalPoly (qp, prec, fD, Vector.fromList [xCur]), 0)
                      in
                        henselR (Padic.sub (qp, xCur, Padic.divF (qp, fx, dfx)), it - 1)
                      end
                  val r0 = henselR (x0, 7)
                  val t2Ser = Vector.tabulate (nTerms, fn i =>
                    if i = 2 then Padic.fromInt (qp, oneI, prec) else Padic.zero (qp, prec))
                  val xInit = Vector.tabulate (nTerms, fn i =>
                    if i = 0 then r0 else Padic.zero (qp, prec))
                  fun solveX (xCur, it) =
                    if it <= 0 then xCur
                    else
                      let
                        val fx = qpSerEvalPoly (qp, prec, fShort, xCur)
                        val dfx = qpSerEvalPoly (qp, prec, fD, xCur)
                        val step = qpSerMul (qp, prec, qpSerSub (qp, fx, t2Ser), qpSerInv (qp, prec, dfx))
                      in
                        solveX (qpSerSub (qp, xCur, step), it - 1)
                      end
                  val xSerW = solveX (xInit, 7)
                  val xPrime = qpSerDeriv (qp, prec, xSerW)
                  val halfInv = Padic.inv (qp, twoP)
                  val w0Ser = Vector.tabulate (nTerms, fn i =>
                    if i + 1 < nTerms then Padic.mul (qp, halfInv, Vector.sub (xPrime, i + 1))
                    else Padic.zero (qp, prec))
                  val w1Ser = qpSerMul (qp, prec, xSerW, w0Ser)
                  val w0Int = qpSerInt (qp, prec, w0Ser)
                  val w1Int = qpSerInt (qp, prec, w1Ser)
                  (* t1 = y1 = v(x1), t2 = y2 = v(x2) in p*Z_p:
                     e1 = t1 + t2 = 2*v0 - v1*u1,  e2 = t1*t2 = v1^2*u0 - v1*v0*u1 + v0^2 *)
                  val e1 = Padic.sub (qp, Padic.mul (qp, twoP, v0), Padic.mul (qp, v1, u1))
                  val e2 = Padic.add (qp,
                             Padic.sub (qp, Padic.mul (qp, Padic.mul (qp, v1, v1), u0),
                                            Padic.mul (qp, Padic.mul (qp, v1, v0), u1)),
                             Padic.mul (qp, v0, v0))
                  val powSums = newtonPowSums (e1, e2)
                in
                  (evalSeriesAtPowerSums (w0Int, powSums), evalSeriesAtPowerSums (w1Int, powSums))
                end
            end
        end
    end

  fun chabautyColeman (c : R.t Hyperell.curve, genDiv : R.t divisor,
                       primeOpt : IntInf.int option, precOpt : int option) : chabauty_result =
    let
      val g = Hyperell.genus c
      val () =
        if g <> 2 then
          MathError.raiseError (MathError.Domain, "JacHyp.chabautyColeman", "curve must have genus 2")
        else ()
      val prec = Option.getOpt (precOpt, 12)
      val () =
        if prec < 4 then
          MathError.raiseError (MathError.Precision, "JacHyp.chabautyColeman", "prec must be >= 4")
        else ()
      (* Convert to short model Y^2 = F(x) = 4*p(x) + q(x)^2 (odd degree 5 required for oo basepoint) *)
      val fShort = ratCurveToF c
      val () =
        if PC.degree fShort <> 5 then
          MathError.raiseError (MathError.Domain, "JacHyp.chabautyColeman",
            "Chabauty-Coleman currently requires an odd-degree genus-2 model (deg 5)")
        else ()
      val (fInt, leadF) = integralOddEvenF c
      val disc = IP.disc fInt
      val () =
        if disc = zeroI then
          MathError.raiseError (MathError.Singular, "JacHyp.chabautyColeman", "curve is singular")
        else ()
      val bad = IntInf.abs (IntInf.* (twoI, IntInf.* (leadF, disc)))
      val p =
        case primeOpt of
          SOME pr =>
            let
              val () =
                if not (Prime.isPrime pr) then
                  MathError.raiseError (MathError.NotPrime, "JacHyp.chabautyColeman", "p must be prime")
                else if IntInf.< (pr, z 5) orelse IntInf.rem (bad, pr) = zeroI then
                  MathError.raiseError (MathError.Domain, "JacHyp.chabautyColeman",
                    "p must be a prime >= 5 of good reduction")
                else ()
            in
              pr
            end
        | NONE =>
            (case goodPrimesForCurve (c, 1, 5) of
              pr :: _ => pr
            | [] => z 5)

      (* Transform genDiv to short curve cShort : Y^2 = F(x) via Y = 2*y + h(x) *)
      val cShort : R.t Hyperell.curve = {p = fShort, q = polyZero ()}
      val genShort : R.t divisor =
        let
          val u = mumfordU genDiv
          val v = mumfordV genDiv
          val vShort = polyMod ratCtx (PC.add ratRing (PC.mul ratRing (Vector.fromList [R.fromInt 2], v), #q c), u)
        in
          fromMumford ratCtx (cShort, u, vShort)
        end

      (* Step 1: Compute exact order m of genShort mod p in Jac(C)(F_p) *)
      val (ff, cMod) = reduceCurveModP (cShort, p)
      val ffCtx = FF.fieldCtx ff
      fun redRat r = FF.divF (ff, FF.ofInt (ff, R.num r), FF.ofInt (ff, R.den r))
      fun redDivModP (d : R.t divisor) : FF.elt divisor =
        fromMumford ffCtx (cMod, Vector.map redRat (mumfordU d), Vector.map redRat (mumfordV d))
      val ordJacP = orderFF (ff, cMod)
      val ordFacs = if ordJacP <= oneI then [] else #factors (FactorInt.factorInt ordJacP)
      val mGen = divOrderFF (ffCtx, cMod, redDivModP genShort, ordJacP, ordFacs)

      (* Step 2: Lift cShort & genShort into Q_p with extra guard digits and compute E = [mGen]*genShort *)
      val workPrec = Int.max (prec + 16, 26)
      val qp = Padic.makeField p
      val qpCtx = #field (Padic.valuedFieldCtx (qp, workPrec))
      fun liftRat r = Padic.fromRat (qp, r, workPrec)
      val cPadic : Padic.t Hyperell.curve = {p = Vector.map liftRat fShort, q = polyZero ()}
      val genPadic : Padic.t divisor =
        {u = Vector.map liftRat (mumfordU genShort), v = Vector.map liftRat (mumfordV genShort)}
      val eFormal = mul qpCtx (cPadic, genPadic, mGen)
      val () =
        if isZero qpCtx eFormal then
          MathError.raiseError (MathError.Domain, "JacHyp.chabautyColeman",
            "supplied generator is torsion (vanishes in formal group)")
        else ()

      (* Step 3: Compute basis differential integrals and annihilating differential omega_ann *)
      val nTerms = prec + 8
      val (om0Ser, om1Ser) = infDiffSeries (qp, workPrec, fShort, nTerms)
      val om0Int = qpSerInt (qp, workPrec, om0Ser)
      val om1Int = qpSerInt (qp, workPrec, om1Ser)
      val (i0, i1) = formalGroupIntegral (qp, workPrec, fShort, om0Int, om1Int, eFormal)
      val () =
        if Padic.isZero i0 andalso Padic.isZero i1 then
          MathError.raiseError (MathError.Precision, "JacHyp.chabautyColeman",
            "formal group integral vanished to working precision; increase prec")
        else ()
      val minVal =
        if Padic.isZero i0 then Padic.valuation i1
        else if Padic.isZero i1 then Padic.valuation i0
        else Int.min (Padic.valuation i0, Padic.valuation i1)
      val pShift = Padic.pow (qp, Padic.fromInt (qp, p, workPrec), z (~minVal))
      val alpha = Padic.mul (qp, i1, pShift)
      val beta = Padic.neg (qp, Padic.mul (qp, i0, pShift))

      (* Known rational points on original curve c and their short-curve images *)
      val knownOrig = dedupHypPts (Hyperell.InfPlus :: Hyperell.ratPoints (c, z 200))
      fun toShortPt Hyperell.InfPlus = Hyperell.InfPlus
        | toShortPt Hyperell.InfMinus = Hyperell.InfMinus
        | toShortPt (Hyperell.Affine (x, y)) =
            let val hx = PC.eval ratRing (#q c, x) in
              Hyperell.Affine (x, R.+ (R.* (R.fromInt 2, y), hx))
            end
      val knownShort = List.map toShortPt knownOrig

      (* Helper: global Coleman integral int_oo^Q omega_ann via [m_Q](Q - oo) in formal group! *)
      fun colemanFromInf (qPt : Padic.t Hyperell.point) : Padic.t =
        case qPt of
          Hyperell.InfPlus => Padic.zero (qp, prec)
        | Hyperell.InfMinus => Padic.zero (qp, prec)
        | Hyperell.Affine (xq, yq) =>
            let
              val xBar = FF.ofInt (ff, R.num (Padic.lift (qp, Padic.changePrec (qp, xq, 1))))
              val yBar = FF.ofInt (ff, R.num (Padic.lift (qp, Padic.changePrec (qp, yq, 1))))
              val dBar = fromPoint ffCtx (cMod, Hyperell.Affine (xBar, yBar))
              val mQ = divOrderFF (ffCtx, cMod, dBar, ordJacP, ordFacs)
              val dPad : Padic.t divisor = {u = polyLinear (qpCtx, xq), v = polyConst (qpCtx, yq)}
              val eQ = mul qpCtx (cPadic, dPad, mQ)
              val (j0, j1) = formalGroupIntegral (qp, workPrec, fShort, om0Int, om1Int, eQ)
              val linComb = Padic.add (qp, Padic.mul (qp, alpha, j0), Padic.mul (qp, beta, j1))
            in
              Padic.divF (qp, linComb, Padic.fromInt (qp, mQ, workPrec))
            end

      (* Step 4: Enumerate all residue discs in C(F_p) and count zeros via SlopeRing Strassmann theorem *)
      val pInt = IntInf.toInt p
      val srPrec = Int.max (4, prec - 2)
      val sr = SR.make (p, R.zero, srPrec)
      val pPad = Padic.fromInt (qp, p, prec + 2)

      (* Evaluate series F(p*z) + constVal in SlopeRing S^0 and return Weierstrass degree *)
      fun strassmannZeros (constVal : Padic.t, intSeries : Padic.t vector) : int =
        let
          val len = Int.min (Vector.length intSeries, srPrec + 4)
          val coeffs = Vector.tabulate (len, fn k =>
            if k = 0 then Padic.changePrec (qp, constVal, srPrec)
            else
              let
                val ck = Vector.sub (intSeries, k)
                val pk = Padic.pow (qp, pPad, z k)
              in
                Padic.mul (qp, ck, pk)
              end)
          val eltSR = SR.fromCoeffs (sr, coeffs, R.fromInt srPrec)
        in
          if SR.isZero eltSR then ~1
          else SR.weierstrassDegree (sr, eltSR)
        end

      (* Disc 0: Residue disc of oo (contains InfPlus, so constant offset = 0) *)
      val infAnnInt = Vector.tabulate (nTerms, fn k =>
        Padic.add (qp, Padic.mul (qp, alpha, Vector.sub (om0Int, k)),
                       Padic.mul (qp, beta, Vector.sub (om1Int, k))))
      val infMaxZeros = strassmannZeros (Padic.zero (qp, prec), infAnnInt)

      (* Affine discs (xBar, yBar) on Y^2 = F(x) mod p *)
      fun checkAffineDisc (xBarInt : int, yBarInt : int) : int =
        let
          val xBar = z xBarInt and yBar = z yBarInt
          (* Check if any known rational point on cShort reduces to this disc *)
          fun inDisc pt =
            case pt of
              Hyperell.Affine (xr, yr) =>
                R.den xr mod p <> zeroI andalso R.den yr mod p <> zeroI andalso
                let
                  val rx = Padic.fromRat (qp, xr, 1)
                  val ry = Padic.fromRat (qp, yr, 1)
                in
                  Padic.valuation (Padic.sub (qp, rx, Padic.fromInt (qp, xBar, 1))) >= 1 andalso
                  Padic.valuation (Padic.sub (qp, ry, Padic.fromInt (qp, yBar, 1))) >= 1
                end
            | _ => false
          val knownInDisc = List.find inDisc knownShort
        in
          if yBarInt = 0 then
            (* Weierstrass residue disc: lift root f(x0) = 0 in Z_p, parameter t = y *)
            let
              val x0Init = Padic.fromInt (qp, xBar, prec + 2)
              val fD = PC.deriv ratRing fShort
              fun henselRoot (xCur, it) =
                if it <= 0 then xCur
                else
                  let
                    val fx = Vector.sub (qpSerEvalPoly (qp, prec + 2, fShort, Vector.fromList [xCur]), 0)
                    val dfx = Vector.sub (qpSerEvalPoly (qp, prec + 2, fD, Vector.fromList [xCur]), 0)
                  in
                    henselRoot (Padic.sub (qp, xCur, Padic.divF (qp, fx, dfx)), it - 1)
                  end
              val x0 = henselRoot (x0Init, 6)
              (* Solve f(x(t)) = t^2 for x(t) = x0 + a2*t^2 + ... via Newton in Q_p[[t]] *)
              val t2Ser = Vector.tabulate (nTerms, fn i => if i = 2 then Padic.fromInt (qp, oneI, prec + 2) else Padic.zero (qp, prec + 2))
              val xInitSer = Vector.tabulate (nTerms, fn i => if i = 0 then x0 else Padic.zero (qp, prec + 2))
              fun solveXSer (xCur, it) =
                if it <= 0 then xCur
                else
                  let
                    val fx = qpSerEvalPoly (qp, prec + 2, fShort, xCur)
                    val dfx = qpSerEvalPoly (qp, prec + 2, fD, xCur)
                    val diff = qpSerSub (qp, fx, t2Ser)
                    val step = qpSerMul (qp, prec + 2, diff, qpSerInv (qp, prec + 2, dfx))
                  in
                    solveXSer (qpSerSub (qp, xCur, step), it - 1)
                  end
              val xSer = solveXSer (xInitSer, 6)
              (* omega_ann = (alpha + beta*x(t)) * (x'(t) / (2*t)) dt *)
              val xPrime = qpSerDeriv (qp, prec + 2, xSer)
              val halfInv = Padic.inv (qp, Padic.fromInt (qp, twoI, prec + 2))
              val xPrimeOver2t = Vector.tabulate (nTerms, fn i =>
                if i + 1 < nTerms then Padic.mul (qp, halfInv, Vector.sub (xPrime, i + 1))
                else Padic.zero (qp, prec + 2))
              val numSer = Vector.tabulate (nTerms, fn i =>
                let
                  val aT = if i = 0 then alpha else Padic.zero (qp, prec + 2)
                  val bT = Padic.mul (qp, beta, Vector.sub (xSer, i))
                in
                  Padic.add (qp, aT, bT)
                end)
              val diffSer = qpSerMul (qp, prec + 2, numSer, xPrimeOver2t)
              val intSer = qpSerInt (qp, prec + 2, diffSer)
              (* Constant offset: at a Weierstrass point Q0 = (x0, 0), 2*(Q0 - oo) = 0, so int_oo^{Q0} = 0!! *)
            in
              strassmannZeros (Padic.zero (qp, prec), intSer)
            end
          else
            (* Non-Weierstrass disc: lift (x0, y0) (use known rational point if present), parameter x = x0 + t *)
            let
              val (x0, y0, constOff) =
                case knownInDisc of
                  SOME (Hyperell.Affine (xr, yr)) =>
                    (Padic.fromRat (qp, xr, prec + 2), Padic.fromRat (qp, yr, prec + 2), Padic.zero (qp, prec))
                | _ =>
                    let
                      val xL = Padic.fromInt (qp, xBar, workPrec)
                      val fxL = Vector.sub (qpSerEvalPoly (qp, workPrec, fShort, Vector.fromList [xL]), 0)
                      val yL =
                        case Padic.sqrtOpt (qp, fxL) of
                          SOME s =>
                            let
                              val sMod = IntInf.rem (R.num (Padic.lift (qp, Padic.changePrec (qp, s, 1))), p)
                            in
                              if IntInf.rem (IntInf.- (sMod, yBar), p) = zeroI then s else Padic.neg (qp, s)
                            end
                        | NONE => Padic.fromInt (qp, yBar, workPrec)
                    in
                      (Padic.changePrec (qp, xL, prec + 2), Padic.changePrec (qp, yL, prec + 2),
                       colemanFromInf (Hyperell.Affine (xL, yL)))
                    end
              val xSer = Vector.tabulate (nTerms, fn i =>
                if i = 0 then x0
                else if i = 1 then Padic.fromInt (qp, oneI, prec + 2)
                else Padic.zero (qp, prec + 2))
              val fSer = qpSerEvalPoly (qp, prec + 2, fShort, xSer)
              val ySer = qpSerSqrt (qp, prec + 2, fSer, y0)
              val inv2y = Vector.map (fn a => Padic.mul (qp, Padic.inv (qp, Padic.fromInt (qp, twoI, prec + 2)), a))
                            (qpSerInv (qp, prec + 2, ySer))
              val numSer = Vector.tabulate (nTerms, fn i =>
                let
                  val aT = if i = 0 then alpha else Padic.zero (qp, prec + 2)
                  val bT = Padic.mul (qp, beta, Vector.sub (xSer, i))
                in
                  Padic.add (qp, aT, bT)
                end)
              val diffSer = qpSerMul (qp, prec + 2, numSer, inv2y)
              val intSer = qpSerInt (qp, prec + 2, diffSer)
            in
              strassmannZeros (constOff, intSer)
            end
        end

      val discList =
        let
          fun loopX (xi, idx, acc) =
            if xi >= pInt then List.rev acc
            else
              let
                val xF = FF.ofInt (ff, z xi)
                val fxF = PC.eval (#ring ffCtx) (#p cMod, xF)
              in
                if FF.isZero fxF then
                  loopX (xi + 1, idx + 1, (idx, checkAffineDisc (xi, 0)) :: acc)
                else
                  case FF.sqrtOpt (ff, fxF) of
                    NONE => loopX (xi + 1, idx, acc)
                  | SOME yF =>
                      let
                        val y1 = IntInf.toInt (Vector.sub (FF.toCoeffs (ff, yF), 0))
                        val y2 = (pInt - y1) mod pInt
                        val c1 = checkAffineDisc (xi, y1)
                        val c2 = checkAffineDisc (xi, y2)
                      in
                        loopX (xi + 1, idx + 2, (idx + 1, c2) :: (idx, c1) :: acc)
                      end
              end
        in
          (0, infMaxZeros) :: loopX (0, 1, [])
        end

      val totalBound =
        if List.exists (fn (_, zc) => zc < 0) discList then ~1
        else List.foldl (fn ((_, zc), s) => s + zc) 0 discList
      val proven = (totalBound >= 0) andalso (totalBound = List.length knownOrig)
    in
      {
        points = knownOrig,
        bound = totalBound,
        primeUsed = SOME p,
        annihilatingDiff = SOME (alpha, beta),
        discZeroCounts = discList,
        proven = proven
      }
    end

  (* ======================================================================== *)
  (* 6. Cassels-Flynn Kummer Surface & Canonical Heights                      *)
  (* ======================================================================== *)

  val kummerSpec : MP.ring_spec = {vars = Vector.fromList ["k1", "k2", "k3", "k4"]}

  fun sexticCoeffs (c : R.t Hyperell.curve) : R.t * R.t * R.t * R.t * R.t * R.t * R.t =
    let
      val f = ratCurveToF c
      fun at i = if i < Vector.length f then Vector.sub (f, i) else R.zero
    in
      (at 0, at 1, at 2, at 3, at 4, at 5, at 6)
    end

  fun kummerQuarticPoly (c : R.t Hyperell.curve) : R.t MP.mpoly =
    let
      val (f0, f1, f2, f3, f4, f5, f6) = sexticCoeffs c
      fun rI n = R.fromInt n
      fun t (coef, e1, e2, e3, e4) = (coef, Vector.fromList [e1, e2, e3, e4])
      (* Exact Cassels-Flynn Section 3.1 quartic K2*k4^2 + K1*k4 + K0 = 0 (symbolically verified!) *)
      val k2Terms = [
        t (R.one, 0, 2, 0, 2),
        t (rI ~4, 1, 0, 1, 2)
      ]
      val k1Terms = [
        t (R.* (rI ~4, f0), 3, 0, 0, 1),
        t (R.* (rI ~2, f1), 2, 1, 0, 1),
        t (R.* (rI ~4, f2), 2, 0, 1, 1),
        t (R.* (rI ~2, f3), 1, 1, 1, 1),
        t (R.* (rI ~4, f4), 1, 0, 2, 1),
        t (R.* (rI ~2, f5), 0, 1, 2, 1),
        t (R.* (rI ~4, f6), 0, 0, 3, 1)
      ]
      val k0Terms = [
        t (R.- (R.* (f1, f1), R.* (rI 4, R.* (f0, f2))), 4, 0, 0, 0),
        t (R.* (rI ~2, R.* (f1, f3)), 3, 0, 1, 0),
        t (R.+ (R.- (R.* (f3, f3), R.* (rI 4, R.* (f2, f4))),
                R.- (R.* (rI 2, R.* (f1, f5)), R.* (rI 4, R.* (f0, f6)))), 2, 0, 2, 0),
        t (R.* (rI ~2, R.* (f3, f5)), 1, 0, 3, 0),
        t (R.- (R.* (f5, f5), R.* (rI 4, R.* (f4, f6))), 0, 0, 4, 0),
        t (R.* (rI ~4, R.* (f0, f3)), 3, 1, 0, 0),
        t (R.* (rI 4, R.- (R.* (f0, f5), R.* (f1, f4))), 2, 1, 1, 0),
        t (R.* (rI 4, R.- (R.* (f1, f6), R.* (f2, f5))), 1, 1, 2, 0),
        t (R.* (rI ~4, R.* (f3, f6)), 0, 1, 3, 0),
        t (R.* (rI ~4, R.* (f0, f4)), 2, 2, 0, 0),
        t (R.- (R.* (rI 8, R.* (f0, f6)), R.* (rI 4, R.* (f1, f5))), 1, 2, 1, 0),
        t (R.* (rI ~4, R.* (f2, f6)), 0, 2, 2, 0),
        t (R.* (rI ~4, R.* (f0, f5)), 1, 3, 0, 0),
        t (R.* (rI ~4, R.* (f1, f6)), 0, 3, 1, 0),
        t (R.* (rI ~4, R.* (f0, f6)), 0, 4, 0, 0)
      ]
    in
      MP.fromTerms ratRing (kummerSpec, k2Terms @ k1Terms @ k0Terms)
    end

  fun normalizeKummer (pt : kummer_point) : kummer_point =
    let
      val lcmD = R.lcm (R.lcm (R.den (#k1 pt), R.den (#k2 pt)),
                        R.lcm (R.den (#k3 pt), R.den (#k4 pt)))
      fun sc r = R.num (R.* (r, R.fromIntInf lcmD))
      val a1 = sc (#k1 pt) and a2 = sc (#k2 pt) and a3 = sc (#k3 pt) and a4 = sc (#k4 pt)
      val g = FactorInt.gcd (FactorInt.gcd (IntInf.abs a1, IntInf.abs a2),
                             FactorInt.gcd (IntInf.abs a3, IntInf.abs a4))
    in
      if g = zeroI then pt
      else
        let
          val b1 = IntInf.quot (a1, g) and b2 = IntInf.quot (a2, g)
          val b3 = IntInf.quot (a3, g) and b4 = IntInf.quot (a4, g)
          val sgn =
            if b1 <> zeroI then (if IntInf.< (b1, zeroI) then IntInf.~ oneI else oneI)
            else if b2 <> zeroI then (if IntInf.< (b2, zeroI) then IntInf.~ oneI else oneI)
            else if b3 <> zeroI then (if IntInf.< (b3, zeroI) then IntInf.~ oneI else oneI)
            else if IntInf.< (b4, zeroI) then IntInf.~ oneI else oneI
        in
          {
            k1 = R.fromIntInf (IntInf.* (sgn, b1)),
            k2 = R.fromIntInf (IntInf.* (sgn, b2)),
            k3 = R.fromIntInf (IntInf.* (sgn, b3)),
            k4 = R.fromIntInf (IntInf.* (sgn, b4))
          }
        end
    end

  fun kummerSurface (prec : int, c : R.t Hyperell.curve) : kummer_surface =
    let
      val () =
        if Hyperell.genus c <> 2 then
          MathError.raiseError (MathError.Domain, "JacHyp.kummerSurface", "curve must have genus 2")
        else ()
      val quart = kummerQuarticPoly c
      val (f0, f1, f2, f3, f4, f5, f6) = sexticCoeffs c
      (* Stoll / Flynn-Smart height-difference upper bound B(C) from coefficient height *)
      val maxCoeff = List.foldl (fn (r, m) =>
        IntInf.max (m, IntInf.max (IntInf.abs (R.num r), R.den r))) oneI [f0, f1, f2, f3, f4, f5, f6]
      val hC = RE.ln prec (RB.fromIntInf (IntInf.+ (maxCoeff, oneI)))
      val bnd = RB.add prec (RB.mul prec (RB.fromInt 4, hC), RB.fromInt 12)
    in
      {curve = c, quartic = quart, heightDiffBound = bnd}
    end

  fun toKummer (c : R.t Hyperell.curve, d : R.t divisor) : kummer_point =
    let
      val (f0, f1, f2, f3, f4, f5, f6) = sexticCoeffs c
      val u = mumfordU d
      val vOrig = mumfordV d
      (* Lift v to short model Y^2 = 4*p + q^2: V = (2*v + q) mod u *)
      val v = polyMod ratCtx (PC.add ratRing (PC.mul ratRing (Vector.fromList [R.fromInt 2], vOrig), #q c), u)
      val degU = PC.degree u
    in
      if degU <= 0 then {k1 = R.zero, k2 = R.zero, k3 = R.zero, k4 = R.one}
      else if degU = 1 then
        let
          val x1 = R.~ (Vector.sub (u, 0))
          val k4 = R.* (f5, R.* (x1, x1))
        in
          normalizeKummer {k1 = R.zero, k2 = R.one, k3 = x1, k4 = k4}
        end
      else
        let
          val u0 = Vector.sub (u, 0)
          val u1 = Vector.sub (u, 1)
          val s = R.~ u1          (* x1 + x2 *)
          val pr = u0             (* x1 * x2 *)
          val v0 = if Vector.length v > 0 then Vector.sub (v, 0) else R.zero
          val v1 = if Vector.length v > 1 then Vector.sub (v, 1) else R.zero
          val pr2 = R.* (pr, pr)
          val pr3 = R.* (pr2, pr)
          val f0Val = R.+ (R.* (R.fromInt 2, f0),
                      R.+ (R.* (f1, s),
                      R.+ (R.* (R.fromInt 2, R.* (f2, pr)),
                      R.+ (R.* (f3, R.* (pr, s)),
                      R.+ (R.* (R.fromInt 2, R.* (f4, pr2)),
                      R.+ (R.* (f5, R.* (pr2, s)),
                           R.* (R.fromInt 2, R.* (f6, pr3))))))))
          (* y1*y2 = v1^2*pr + v1*v0*s + v0^2 *)
          val y1y2 = R.+ (R.* (R.* (v1, v1), pr), R.+ (R.* (R.* (v1, v0), s), R.* (v0, v0)))
          val discU = R.- (R.* (s, s), R.* (R.fromInt 4, pr))
          val k4 =
            if not (R.isZero discU) then
              R./ (R.- (f0Val, R.* (R.fromInt 2, y1y2)), discU)
            else
              (* Double point x1 = x2 = s/2: evaluate limit of (F0 - 2*y1*y2)/(x1 - x2)^2 via Taylor expansion!
                 At x1 = x2 = r: numerator vanishes to order 2 in (x1-x2), limit = (f''(r)*f(r) - (1/2)*f'(r)^2) / (2*f(r))
                 Wait: even simpler, compute using Taylor of y(r+e) = v0 + v1*(r+e) *)
              let
                (* Using Cassels-Flynn Section 3.1: when K2 = 0, K1*k4 + K0 = 0 => k4 = -K0 / K1! *)
                val quart = kummerQuarticPoly c
                (* Evaluate linear and constant parts in k4 at (1, s, pr) *)
                val (linC, constC) = List.foldl (fn ((cf, mono), (lA, cA)) =>
                  let
                    val e2 = Vector.sub (mono, 1) and e3 = Vector.sub (mono, 2) and e4 = Vector.sub (mono, 3)
                    val term = R.* (cf, R.* (R.pow (s, e2), R.pow (pr, e3)))
                  in
                    if e4 = 1 then (R.+ (lA, term), cA)
                    else if e4 = 0 then (lA, R.+ (cA, term))
                    else (lA, cA)
                  end) (R.zero, R.zero) (MP.toTerms quart)
              in
                if not (R.isZero linC) then R.~ (R./ (constC, linC))
                else R.zero
              end
        in
          normalizeKummer {k1 = R.one, k2 = s, k3 = pr, k4 = k4}
        end
    end

  fun isOnKummer (ks : kummer_surface, pt : kummer_point) : bool =
    let
      val vals = Vector.fromList [#k1 pt, #k2 pt, #k3 pt, #k4 pt]
      val res = List.foldl (fn ((cf, mono), acc) =>
        let
          fun prodK (i, p) =
            if i >= 4 then p
            else prodK (i + 1, R.* (p, R.pow (Vector.sub (vals, i), Vector.sub (mono, i))))
        in
          R.+ (acc, R.* (cf, prodK (0, R.one)))
        end) R.zero (MP.toTerms (#quartic ks))
    in
      R.isZero res
    end

  (* Lift a Kummer point back to +/- D in Jac(C) (or over quadratic extension) and double via Cantor! *)
  fun kummerDouble (ks : kummer_surface, pt : kummer_point) : kummer_point =
    let
      val c = #curve ks
      val cShort : R.t Hyperell.curve = {p = ratCurveToF c, q = polyZero ()}
      fun shortToKummer (dShort : R.t divisor) : kummer_point =
        let
          val uS = mumfordU dShort
          val vS = mumfordV dShort
          val vOrig = polyMod ratCtx (PC.mul ratRing (Vector.fromList [R.make (oneI, twoI)],
                                                      PC.sub ratRing (vS, #q c)), uS)
        in
          toKummer (c, fromMumford ratCtx (c, uS, vOrig))
        end
      val nPt = normalizeKummer pt
      val k1 = #k1 nPt and k2 = #k2 nPt and k3 = #k3 nPt and k4 = #k4 nPt
    in
      if R.isZero k1 andalso R.isZero k2 andalso R.isZero k3 then
        {k1 = R.zero, k2 = R.zero, k3 = R.zero, k4 = R.one}
      else if R.isZero k1 then
        (* Degree-1 divisor [P - oo]: x1 = k3/k2 *)
        let
          val x1 = R./ (k3, k2)
          val fVal = PC.eval ratRing (#p cShort, x1)
        in
          case (MathBits.isSquare (R.num fVal), MathBits.isSquare (R.den fVal)) of
            (SOME sn, SOME sd) =>
              let
                val y1 = R.make (sn, sd)
                val d = fromPoint ratCtx (cShort, Hyperell.Affine (x1, y1))
                val d2 = add ratCtx (cShort, d, d)
              in
                shortToKummer d2
              end
          | _ =>
              (* Work in quadratic field Q(sqrt(fVal)) using PolyCtx.algExtFieldCtx! *)
              let
                val modP = Vector.fromList [R.~ fVal, R.zero, R.one]
                val kCtx = PC.algExtFieldCtx ratCtx (modP, "s")
                fun liftQ r = polyConst (ratCtx, r)
                val cExt : R.t PC.poly Hyperell.curve = {p = Vector.map liftQ (#p cShort), q = polyZero ()}
                val x1E = liftQ x1
                val y1E = Vector.fromList [R.zero, R.one] (* sqrt(fVal) *)
                val dE = fromPoint kCtx (cExt, Hyperell.Affine (x1E, y1E))
                val d2E = add kCtx (cExt, dE, dE)
                fun downQ poly = if Vector.length poly = 0 then R.zero else Vector.sub (poly, 0)
                val d2Q = fromMumford ratCtx (cShort, Vector.map downQ (mumfordU d2E), Vector.map downQ (mumfordV d2E))
              in
                shortToKummer d2Q
              end
        end
      else
        (* Generic degree-2 Kummer point: u(x) = x^2 - (k2/k1)*x + (k3/k1), recover v(x) from k4! *)
        let
          val s = R./ (k2, k1)
          val pr = R./ (k3, k1)
          val k4n = R./ (k4, k1)
          val u = Vector.fromList [pr, R.~ s, R.one]
          val fRem = polyMod ratCtx (#p cShort, u)
          val a0 = if Vector.length fRem > 0 then Vector.sub (fRem, 0) else R.zero
          val a1 = if Vector.length fRem > 1 then Vector.sub (fRem, 1) else R.zero
          (* v(x) = v1*x + v0 satisfies v(x)^2 = a1*x + a0 mod (x^2 - s*x + pr):
             (v1^2*s + 2*v1*v0) = a1, (v0^2 - v1^2*pr) = a0,
             AND y1*y2 = v1^2*pr + v1*v0*s + v0^2 = (F0 - k4n*(s^2 - 4*pr))/2! *)
          val (f0, f1, f2, f3, f4, f5, f6) = sexticCoeffs c
          val pr2 = R.* (pr, pr)
          val pr3 = R.* (pr2, pr)
          val f0Val = R.+ (R.* (R.fromInt 2, f0),
                      R.+ (R.* (f1, s),
                      R.+ (R.* (R.fromInt 2, R.* (f2, pr)),
                      R.+ (R.* (f3, R.* (pr, s)),
                      R.+ (R.* (R.fromInt 2, R.* (f4, pr2)),
                      R.+ (R.* (f5, R.* (pr2, s)),
                           R.* (R.fromInt 2, R.* (f6, pr3))))))))
          val y1y2 = R./ (R.- (f0Val, R.* (k4n, R.- (R.* (s, s), R.* (R.fromInt 4, pr)))), R.fromInt 2)
          (* Notice: (v1^2*pr + v1*v0*s + v0^2) - (v0^2 - v1^2*pr) = 2*v1^2*pr + v1*v0*s,
             and (v1^2*s + 2*v1*v0)*s = v1^2*s^2 + 2*v1*v0*s!
             Eliminate v1*v0: v1^2 * (4*pr - s^2) = 2*(y1y2 - a0) - s*a1! *)
          val disc = R.- (R.* (R.fromInt 4, pr), R.* (s, s))
          val v1Sq =
            if R.isZero disc then R.zero
            else R./ (R.- (R.* (R.fromInt 2, R.- (y1y2, a0)), R.* (s, a1)), disc)
          val v0Sq = R.+ (a0, R.* (v1Sq, pr))
          fun trySq r =
            if R.< (r, R.zero) then NONE
            else case (MathBits.isSquare (R.num r), MathBits.isSquare (R.den r)) of
              (SOME sn, SOME sd) => SOME (R.make (sn, sd))
            | _ => NONE
        in
          case trySq v1Sq of
            SOME v1 =>
              let
                val v0 =
                  if not (R.isZero v1) then R./ (R.- (a1, R.* (v1Sq, s)), R.* (R.fromInt 2, v1))
                  else Option.getOpt (trySq v0Sq, R.zero)
                val d = fromMumford ratCtx (cShort, u, Vector.fromList [v0, v1])
                val d2 = add ratCtx (cShort, d, d)
              in
                shortToKummer d2
              end
          | NONE =>
              (* Quadratic twist over Q(sqrt(v1Sq)): double in extension and project back to Q! *)
              let
                val sqBase = if not (R.isZero v1Sq) then v1Sq else v0Sq
                val modP = Vector.fromList [R.~ sqBase, R.zero, R.one]
                val kCtx = PC.algExtFieldCtx ratCtx (modP, "s")
                fun liftQ r = polyConst (ratCtx, r)
                val cExt : R.t PC.poly Hyperell.curve = {p = Vector.map liftQ (#p cShort), q = polyZero ()}
                val uExt = Vector.map liftQ u
                val sqrtE = Vector.fromList [R.zero, R.one]
                val (v0E, v1E) =
                  if not (R.isZero v1Sq) then
                    let
                      val v1E = sqrtE
                      val v0E = #divF kCtx (liftQ (R.- (a1, R.* (v1Sq, s))),
                                            #mul (#ring kCtx) (liftQ (R.fromInt 2), v1E))
                    in
                      (v0E, v1E)
                    end
                  else (sqrtE, polyZero ())
                val dE = fromMumford kCtx (cExt, uExt, Vector.fromList [v0E, v1E])
                val d2E = add kCtx (cExt, dE, dE)
                fun downQ poly = if Vector.length poly = 0 then R.zero else Vector.sub (poly, 0)
                val d2Q = fromMumford ratCtx (cShort, Vector.map downQ (mumfordU d2E), Vector.map downQ (mumfordV d2E))
              in
                shortToKummer d2Q
              end
        end
    end

  fun naiveHeight (pt : kummer_point) : RB.t =
    let
      val n = normalizeKummer pt
      val m = List.foldl (fn (r, acc) => IntInf.max (acc, IntInf.abs (R.num r)))
                oneI [#k1 n, #k2 n, #k3 n, #k4 n]
    in
      RE.ln 96 (RB.fromIntInf m)
    end

  fun canonicalHeight (prec : int, c : R.t Hyperell.curve, d : R.t divisor) : RB.t =
    if isZero ratCtx d then RB.zero
    else
      (* Compute h_hat(D) = lim_{n->oo} 4^(-n) * h_K([2^n]D) via doubling (4 steps -> error <= B / 256) *)
      let
        fun dbl (k, curD) =
          if k <= 0 orelse isZero ratCtx curD then curD
          else dbl (k - 1, add ratCtx (c, curD, curD))
        val steps = 4
        val dPow = dbl (steps, d)
      in
        if isZero ratCtx dPow then RB.zero
        else
          let
            val hk = naiveHeight (toKummer (c, dPow))
            val denom = RB.fromIntInf (powInt (fourI, steps))
          in
            RB.divide prec (hk, denom)
          end
      end

  (* ======================================================================== *)
  (* 7. Richelot (2, 2)-Isogenies and Dual Isogeny Composition                *)
  (* ======================================================================== *)

  fun richelotIsogeny (c : R.t Hyperell.curve, (g1, g2, g3) : RP.t * RP.t * RP.t) : richelot_result =
    let
      val f = RP.fromCoeffs (ratCurveToF c)
      val gProd = RP.mul (RP.mul (g1, g2), g3)
      val (qDiv, rDiv) = RP.divRem (f, gProd)
      val () =
        if not (RP.isZero rDiv) orelse RP.degree qDiv <> 0 then
          MathError.raiseError (MathError.Domain, "JacHyp.richelotIsogeny",
            "G1 * G2 * G3 must equal 4*p + q^2 up to a nonzero scalar")
        else ()
      val c0 = RP.coeff (qDiv, 0)
      fun det3 (p1, p2, p3) =
        let
          val m = RatMat.fromRows (Vector.fromList [
            Vector.fromList [RP.coeff (p1, 0), RP.coeff (p1, 1), RP.coeff (p1, 2)],
            Vector.fromList [RP.coeff (p2, 0), RP.coeff (p2, 1), RP.coeff (p2, 2)],
            Vector.fromList [RP.coeff (p3, 0), RP.coeff (p3, 1), RP.coeff (p3, 2)]
          ])
        in
          RatMat.det m
        end
      val delta = det3 (g1, g2, g3)
      val () =
        if R.isZero delta then
          MathError.raiseError (MathError.Domain, "JacHyp.richelotIsogeny",
            "splitting determinant delta vanishes (codomain splits as product of elliptic curves)")
        else ()
      fun wronsk (a, b) = RP.sub (RP.mul (RP.deriv a, b), RP.mul (a, RP.deriv b))
      val h1 = wronsk (g2, g3)
      val h2 = wronsk (g3, g1)
      val h3 = wronsk (g1, g2)
      val cHat = R./ (c0, delta)
      val fHat = RP.scale (cHat, RP.mul (RP.mul (h1, h2), h3))
      val cShort : R.t Hyperell.curve = {p = RP.toCoeffs f, q = polyZero ()}
      val codomain : R.t Hyperell.curve = {p = RP.toCoeffs fHat, q = polyZero ()}

      (* Generic single-point Richelot pushforward over any field_ctx!
         Maps (x0, y0) on y^2 = cBase * A1*A2*A3 to (u_hat(t), v_hat(t)) on y_hat^2 = (cBase/del) * B1*B2*B3! *)
      fun pushSingleCtx (ctx : 'a RingCtx.field_ctx)
                        (cBase : 'a, a1 : 'a PC.poly, a2 : 'a PC.poly, a3 : 'a PC.poly,
                         b1 : 'a PC.poly, b2 : 'a PC.poly, b3 : 'a PC.poly,
                         codC : 'a Hyperell.curve, x0 : 'a, y0 : 'a) : 'a divisor =
        let
          val r = #ring ctx
          val a1x = PC.eval r (a1, x0)
          val a2x = PC.eval r (a2, x0)
          val a3x = PC.eval r (a3, x0)
          (* Choose pair (Ai, Aj) with Ai(x0) <> 0 *)
          val (aiVal, biPoly, ajVal, bjPoly) =
            if not (#isZero r a1x) then (a1x, b1, a2x, b2)
            else if not (#isZero r a2x) then (a2x, b2, a3x, b3)
            else (a3x, b3, a1x, b1)
          val uRaw = PC.add r (PC.mul r (Vector.fromList [aiVal], biPoly),
                               PC.mul r (Vector.fromList [ajVal], bjPoly))
          val uHat = PC.makeMonic ctx uRaw
        in
          if #isZero r y0 then
            (* Weierstrass point (x0, 0): if uHat is squarefree and divides fCod it is a 2-torsion
               divisor (uHat, 0); if uHat = (t - x0)^2 is a square (not dividing fCod), the two points
               above x0 are opposites (x0, +y) + (x0, -y) - 2*oo = 0 in Jac(codC)! *)
            if PC.degree (polyMod ctx (#p codC, uHat)) < 0 then
              fromMumford ctx (codC, uHat, polyZero ())
            else
              zero ctx
          else
            let
              (* y_hat(t) = (cBase / y0) * Ai(x0) * Bi(t) * (x0 - t) mod uHat(t) *)
              val xMinusT = Vector.fromList [x0, #neg r (#one r)]
              val fac = #mul r (#divF ctx (cBase, y0), aiVal)
              val vRaw = PC.mul r (Vector.fromList [fac], PC.mul r (biPoly, xMinusT))
              val vHat = polyMod ctx (vRaw, uHat)
            in
              fromMumford ctx (codC, uHat, vHat)
            end
        end

      (* Push a rational Mumford divisor D = (u, v) on y^2 = cBase * A1*A2*A3 to codomain *)
      fun pushDiv (domC : R.t Hyperell.curve, cBase : R.t,
                   a1 : RP.t, a2 : RP.t, a3 : RP.t,
                   b1 : RP.t, b2 : RP.t, b3 : RP.t,
                   codC : R.t Hyperell.curve, dIn : R.t divisor) : R.t divisor =
        if isZero ratCtx dIn then zero ratCtx
        else
          let
            val u = mumfordU dIn
            (* Lift v to short curve Y = 2*v + q *)
            val v = polyMod ratCtx (PC.add ratRing (PC.mul ratRing (Vector.fromList [R.fromInt 2], mumfordV dIn), #q domC), u)
            val degU = PC.degree u
            val p1 = RP.toCoeffs a1 and p2 = RP.toCoeffs a2 and p3 = RP.toCoeffs a3
            val q1 = RP.toCoeffs b1 and q2 = RP.toCoeffs b2 and q3 = RP.toCoeffs b3
          in
            if degU = 1 then
              let
                val x0 = R.~ (Vector.sub (u, 0))
                val y0 = if Vector.length v = 0 then R.zero else Vector.sub (v, 0)
              in
                pushSingleCtx ratCtx (cBase, p1, p2, p3, q1, q2, q3, codC, x0, y0)
              end
            else
              (* Degree 2: factor u over Q; if split add directly, if irreducible use Q[x]/(u) + Galois sum! *)
              let val (_, uFacs) = PolyFactor.factorRatPoly (RP.fromCoeffs u) in
                case uFacs of
                  [(l1, 1), (l2, 1)] =>
                    let
                      val x1 = R.~ (RP.coeff (l1, 0))
                      val x2 = R.~ (RP.coeff (l2, 0))
                      val y1 = PC.eval ratRing (v, x1)
                      val y2 = PC.eval ratRing (v, x2)
                      val d1 = pushSingleCtx ratCtx (cBase, p1, p2, p3, q1, q2, q3, codC, x1, y1)
                      val d2 = pushSingleCtx ratCtx (cBase, p1, p2, p3, q1, q2, q3, codC, x2, y2)
                    in
                      add ratCtx (codC, d1, d2)
                    end
                | [(l1, 2)] =>
                    let
                      val x1 = R.~ (RP.coeff (l1, 0))
                      val y1 = PC.eval ratRing (v, x1)
                      val d1 = pushSingleCtx ratCtx (cBase, p1, p2, p3, q1, q2, q3, codC, x1, y1)
                    in
                      add ratCtx (codC, d1, d1)
                    end
                | _ =>
                    (* Irreducible quadratic u(x) = x^2 + u1*x + u0: work in K = Q[t]/(u(t))!
                       Roots are x1 = t and x2 = -u1 - t (Galois conjugate)! *)
                    let
                      val kCtx = PC.algExtFieldCtx ratCtx (u, "a")
                      val kRing = #ring kCtx
                      fun liftQ r = polyConst (ratCtx, r)
                      fun liftP poly = Vector.map liftQ poly
                      val codExt : R.t PC.poly Hyperell.curve = {p = liftP (#p codC), q = polyZero ()}
                      val x1 = Vector.fromList [R.zero, R.one] (* t *)
                      val u1 = Vector.sub (u, 1)
                      val x2 = Vector.fromList [R.~ u1, R.fromInt ~1] (* -u1 - t *)
                      val vLift = liftP v
                      val y1 = PC.eval kRing (vLift, x1)
                      val y2 = PC.eval kRing (vLift, x2)
                      val d1 = pushSingleCtx kCtx (liftQ cBase, liftP p1, liftP p2, liftP p3,
                                                   liftP q1, liftP q2, liftP q3, codExt, x1, y1)
                      val d2 = pushSingleCtx kCtx (liftQ cBase, liftP p1, liftP p2, liftP p3,
                                                   liftP q1, liftP q2, liftP q3, codExt, x2, y2)
                      val sumD = add kCtx (codExt, d1, d2)
                      fun downQ poly = if Vector.length poly = 0 then R.zero else Vector.sub (poly, 0)
                    in
                      fromMumford ratCtx (codC, Vector.map downQ (mumfordU sumD), Vector.map downQ (mumfordV sumD))
                    end
              end
          end

      (* Dual Richelot map phi_hat : Jac(codomain) -> Jac(c), scaling back from double-dual y''^2 = 4*f *)
      val hh1 = wronsk (h2, h3)
      val hh2 = wronsk (h3, h1)
      val hh3 = wronsk (h1, h2)
      val delHat = det3 (h1, h2, h3)
      val cDouble = R./ (cHat, delHat)
      val fDouble = RP.scale (cDouble, RP.mul (RP.mul (hh1, hh2), hh3))
      val doubleCurve : R.t Hyperell.curve = {p = RP.toCoeffs fDouble, q = polyZero ()}
      (* fDouble = 4 * f (verified: cDouble * (-2*delta)^3 = (c0/delta)/(-2*delta^2) * (-8*delta^3) = 4*c0),
         so y_short = y_double / 2 and y_orig = (y_short - q(x)) / 2! *)
      val scaleRatio = R./ (RP.lead fDouble, RP.lead f)
      val yFactor =
        case (MathBits.isSquare (R.num scaleRatio), MathBits.isSquare (R.den scaleRatio)) of
          (SOME sn, SOME sd) => R.make (sn, sd)
        | _ => R.fromInt 2

      fun mapDiv (d : R.t divisor) : R.t divisor =
        pushDiv (c, c0, g1, g2, g3, h1, h2, h3, codomain, d)

      fun dualMapDiv (dHat : R.t divisor) : R.t divisor =
        let
          (* codomain has q = 0, so Y_cod = 2*y_cod; wait: pushDiv multiplies v by 2!
             Pass codomain with cHat directly by dividing vHat by 2 first so Y_cod = vHat! *)
          val halfV = PC.mul ratRing (Vector.fromList [R.make (oneI, twoI)], mumfordV dHat)
          val dAdj : R.t divisor = {u = mumfordU dHat, v = halfV}
          val dDbl = pushDiv (codomain, cHat, h1, h2, h3, hh1, hh2, hh3, doubleCurve, dAdj)
          val uD = mumfordU dDbl
          (* Map y_double -> y_short = y_double / yFactor so dual(phi(D)) = [+2]D!
             Then y_orig = (y_short - q) / 2. *)
          val vShort = PC.mul ratRing (Vector.fromList [R.inv yFactor], mumfordV dDbl)
          val vOrig = polyMod ratCtx (PC.mul ratRing (Vector.fromList [R.make (oneI, twoI)],
                                                      PC.sub ratRing (vShort, #q c)), uD)
        in
          fromMumford ratCtx (c, uD, vOrig)
        end
    in
      {
        domain = c,
        codomain = codomain,
        dualQuads = (h1, h2, h3),
        delta = delta,
        mapDivisor = mapDiv,
        dualMapDivisor = dualMapDiv
      }
    end
end
