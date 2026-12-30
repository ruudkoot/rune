(* Exact univariate polynomial factorization over `Z[x]`, `Q[x]`, rational
   function fields `K(t)[x]`, local rings `(Z/p^k Z)[x]`, algebraic extensions
   `Q(alpha)[x]`, and `AlgClosure`, plus root bounds, Sturm counting, VCA real
   root isolation, and certified complex roots.

   Implements: POLY_FACTOR *)

structure PolyFactor :> POLY_FACTOR =
struct
  type prime_power_factorization = {
    pVal : int,
    unitPoly : IntPoly.t,
    factors : (IntPoly.t * int) list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Core Z[x] and Q[x] factorization and roots (delegated to internal module) ---- *)

  val factorIntPoly = PolyUniFactorInternal.factorIntPoly
  val factorRatPoly = PolyUniFactorInternal.factorRatPoly
  val isIrreducibleInt = PolyUniFactorInternal.isIrreducibleInt
  val isIrreducibleRat = PolyUniFactorInternal.isIrreducibleRat
  val rootsBound = PolyUniFactorInternal.rootsBound
  val sturmCount = PolyUniFactorInternal.sturmCount
  val rootsReal = PolyUniFactorInternal.rootsReal
  val rootsComplex = PolyUniFactorInternal.rootsComplex
  val rootsComplexBall = PolyUniFactorInternal.rootsComplexBall

  (* ---- Factorization over rational function fields K(t)[x] ---- *)

  fun factorRatFuncCore (fctx : 'a RingCtx.field_ctx)
        (factorBivar : 'a MPoly.mpoly -> 'a * ('a MPoly.mpoly * int) list)
        (p0 : 'a RatFunc.rfrac PolyCtx.poly)
        : 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list =
    let
      val r = #ring fctx
      val ktCtx = RatFunc.fieldCtx fctx
      val ktR = #ring ktCtx
      val p = PolyCtx.normalize ktR p0
      val d = PolyCtx.degree p
    in
      if d < 0 then
        MathError.raiseError (MathError.Domain, "PolyFactor.factorRatFunc",
          "cannot factor zero polynomial over K(t)")
      else
        let
          val lc = Vector.sub (p, d)
        in
          if d = 0 then (lc, [])
          else
            let
              val oneP = Vector.fromList [#one r]
              (* Clear denominators in K[t] via LCM *)
              val denLcm =
                Vector.foldl (fn (rf, acc) => PolyCtx.lcm fctx (acc, RatFunc.denominator rf)) oneP p
              val cleared : 'a PolyCtx.poly vector =
                Vector.map (fn rf =>
                  let
                    val num = RatFunc.numerator rf
                    val den = RatFunc.denominator rf
                    val q = Option.valOf (PolyCtx.exactDiv fctx (denLcm, den))
                  in
                    PolyCtx.mul r (num, q)
                  end) p
              (* Divide out Gauss content in K[t] *)
              val contT =
                Vector.foldl (fn (cPoly, g) => PolyCtx.gcd fctx (g, cPoly)) (Vector.fromList []) cleared
              val primT : 'a PolyCtx.poly vector =
                Vector.map (fn cPoly =>
                  if Vector.length cPoly = 0 then cPoly
                  else Option.valOf (PolyCtx.exactDiv fctx (cPoly, contT))) cleared
              (* Build bivariate polynomial in K[x, t] *)
              val spXT : MPoly.ring_spec = {vars = Vector.fromList ["x", "t"]}
              val terms =
                Vector.foldli (fn (dx, cPoly, acc) =>
                  Vector.foldli (fn (dt, coeff, a2) =>
                    if #isZero r coeff then a2
                    else (coeff, Vector.fromList [dx, dt]) :: a2) acc cPoly) [] primT
              val bivPoly = MPoly.fromTerms r (spXT, terms)
              val (_, bivFacs) = factorBivar bivPoly
              (* Convert factors with deg_x > 0 back to monic polynomials in K(t)[x] *)
              fun bivarToRatFuncPoly (g : 'a MPoly.mpoly) : 'a RatFunc.rfrac PolyCtx.poly option =
                let
                  val dxMax = MPoly.degreeIn (g, 0)
                in
                  if dxMax <= 0 then NONE
                  else
                    let
                      val buckets = Array.array (dxMax + 1, [])
                      val () =
                        List.app (fn (c, mn) =>
                          let
                            val dx = Vector.sub (mn, 0)
                            val dt = Vector.sub (mn, 1)
                          in
                            Array.update (buckets, dx, (dt, c) :: Array.sub (buckets, dx))
                          end) (MPoly.toTerms g)
                      fun bucketToPoly idx =
                        let
                          val entries = Array.sub (buckets, idx)
                        in
                          if null entries then Vector.fromList []
                          else
                            let
                              val dtMax = List.foldl (fn ((dt, _), mx) => Int.max (mx, dt)) 0 entries
                              val arr = Array.array (dtMax + 1, #zero r)
                              val () = List.app (fn (dt, c) =>
                                Array.update (arr, dt, #add r (Array.sub (arr, dt), c))) entries
                            in
                              PolyCtx.normalize r (Array.vector arr)
                            end
                        end
                      val rfVec =
                        Vector.tabulate (dxMax + 1, fn i =>
                          RatFunc.make fctx (bucketToPoly i, oneP))
                    in
                      SOME (PolyCtx.makeMonic ktCtx rfVec)
                    end
                end
              val rfFacs =
                List.mapPartial (fn (g, mult) =>
                  case bivarToRatFuncPoly g of
                    NONE => NONE
                  | SOME fKt => SOME (fKt, mult)) bivFacs
            in
              (lc, rfFacs)
            end
        end
    end

  fun factorRatFuncQ (p : Rational.t RatFunc.rfrac PolyCtx.poly)
        : Rational.t RatFunc.rfrac * (Rational.t RatFunc.rfrac PolyCtx.poly * int) list =
    factorRatFuncCore RingCtx.ratFieldCtx MPoly.factorRat p

  fun factorRatFuncFiniteField (ffctx : 'a RingCtx.finite_field_ctx)
        (p : 'a RatFunc.rfrac PolyCtx.poly)
        : 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list =
    factorRatFuncCore (#field ffctx) (MPoly.factorFiniteField ffctx) p

  fun factorRatFuncField (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (p : 'a RatFunc.rfrac PolyCtx.poly)
        : 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list =
    factorRatFuncCore fctx (MPoly.factorField fctx factorUni) p

  (* ---- Factorization over local rings (Z/p^k Z)[x] ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then (r0, s0, t0)
        else
          let val (q, r2) = IntInf.quotRem (r0, r1) in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val (g, u0, v0) = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      (g, u, v)
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val (g, u, _) = extGcdInf (IntInf.mod (a, m), m)
    in
      if g = oneI then IntInf.mod (u, m)
      else MathError.raiseError (MathError.DivByZero, "PolyFactor.invMod", "non-invertible mod m")
    end

  fun modPoly (p : IntPoly.t, m : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.map (fn c => IntInf.mod (c, m)) (IntPoly.toCoeffs p))

  fun modMulPoly (a : IntPoly.t, b : IntPoly.t, m : IntInf.int) : IntPoly.t =
    modPoly (IntPoly.mul (a, b), m)

  fun modScalePoly (c : IntInf.int, a : IntPoly.t, m : IntInf.int) : IntPoly.t =
    modPoly (IntPoly.scale (IntInf.mod (c, m), a), m)

  fun modPowPoly (a : IntPoly.t, e : int, m : IntInf.int) : IntPoly.t =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let val acc' = if k mod 2 = 1 then modMulPoly (acc, base, m) else acc in
            if k = 1 then acc' else go (modMulPoly (base, base, m), k div 2, acc')
          end
    in
      go (modPoly (a, m), e, IntPoly.one)
    end

  fun makeMonicMod (h : IntPoly.t, m : IntInf.int) : IntPoly.t =
    let val hm = modPoly (h, m) in
      if IntPoly.isZero hm then hm
      else
        let val lc = IntPoly.lead hm in
          if lc = oneI then hm else modScalePoly (invMod (lc, m), hm, m)
        end
    end

  fun modDivRemMonic (a0 : IntPoly.t, b0 : IntPoly.t, m : IntInf.int) : IntPoly.t * IntPoly.t =
    let
      val a = modPoly (a0, m)
      val b = modPoly (b0, m)
      val da = IntPoly.degree a
      val db = IntPoly.degree b
    in
      if da < db then (IntPoly.zero, a)
      else
        let
          val rArr = Array.tabulate (da + 1, fn i => IntPoly.coeff (a, i))
          val qArr = Array.array (da - db + 1, zeroI)
          fun step k =
            if k < db then ()
            else
              let val ck = IntInf.mod (Array.sub (rArr, k), m) in
                if ck = zeroI then step (k - 1)
                else
                  let
                    val sh = k - db
                    val () = Array.update (qArr, sh, ck)
                    fun subL j =
                      if j > db then ()
                      else
                        (Array.update (rArr, sh + j,
                           IntInf.mod (IntInf.- (Array.sub (rArr, sh + j),
                             IntInf.* (ck, IntPoly.coeff (b, j))), m));
                         subL (j + 1))
                  in
                    subL 0;
                    step (k - 1)
                  end
              end
          val () = step da
        in
          (IntPoly.fromCoeffs (Array.vector qArr),
           IntPoly.fromCoeffs (Vector.tabulate (db, fn i => Array.sub (rArr, i))))
        end
    end

  (* Test if monic H(x) mod p^k is an exact e-th power G(x)^e mod p^k when p does not divide e *)
  fun exactMonicRootMod (h : IntPoly.t, e : int, p : IntInf.int, m : IntInf.int) : IntPoly.t option =
    let
      val dh = IntPoly.degree h
    in
      if e <= 1 orelse dh mod e <> 0 orelse IntInf.rem (IntInf.fromInt e, p) = zeroI then NONE
      else
        let
          val dg = dh div e
          val invE = invMod (IntInf.fromInt e, m)
          (* Work on reversed polynomials so Hrev(0) = 1, Grev(0) = 1 *)
          val hRev = Vector.tabulate (dh + 1, fn i => IntPoly.coeff (h, dh - i))
          val gRev = Array.array (dg + 1, zeroI)
          val () = Array.update (gRev, 0, oneI)
          (* Compute gRev[1..dg] from Hrev'(x)*Grev(x) = e * Grev'(x)*Hrev(x) mod x^{dg+1} *)
          fun solveCoef j =
            if j > dg then ()
            else
              let
                (* Coefficient of x^{j-1} in Hrev'*Grev - e*Grev'*Hrev = 0:
                   sum_{i=1}^{j} i * h_i * g_{j-i} = e * sum_{i=1}^{j} i * g_i * h_{j-i}
                   Isolate g_j (from i = j on RHS, since h_0 = 1):
                   e * j * g_j = sum_{i=1}^{j} i * h_i * g_{j-i} - e * sum_{i=1}^{j-1} i * g_i * h_{j-i} *)
                val lhs =
                  let
                    fun sumL (i, acc) =
                      if i > j then acc
                      else
                        let val term = IntInf.* (IntInf.fromInt i,
                                         IntInf.* (Vector.sub (hRev, i), Array.sub (gRev, j - i))) in
                          sumL (i + 1, IntInf.mod (IntInf.+ (acc, term), m))
                        end
                  in
                    sumL (1, zeroI)
                  end
                val rhsPart =
                  let
                    fun sumR (i, acc) =
                      if i >= j then acc
                      else
                        let val term = IntInf.* (IntInf.fromInt (e * i),
                                         IntInf.* (Array.sub (gRev, i), Vector.sub (hRev, j - i))) in
                          sumR (i + 1, IntInf.mod (IntInf.+ (acc, term), m))
                        end
                  in
                    sumR (1, zeroI)
                  end
                val diff = IntInf.mod (IntInf.- (lhs, rhsPart), m)
                val denom = IntInf.fromInt (e * j)
              in
                if IntInf.rem (IntInf.fromInt j, p) = zeroI then
                  (* Fallback direct power check if p | j *)
                  let
                    val curG = IntPoly.fromCoeffs (Vector.tabulate (j, fn i => Array.sub (gRev, i)))
                    val powCur = modPowPoly (curG, e, m)
                    val remJ = IntInf.mod (IntInf.- (Vector.sub (hRev, j), IntPoly.coeff (powCur, j)), m)
                  in
                    Array.update (gRev, j, IntInf.mod (IntInf.* (remJ, invE), m));
                    solveCoef (j + 1)
                  end
                else
                  let
                    val gj = IntInf.mod (IntInf.* (diff, invMod (denom, m)), m)
                  in
                    Array.update (gRev, j, gj);
                    solveCoef (j + 1)
                  end
              end
          val () = solveCoef 1
          val gCand = IntPoly.fromCoeffs (Vector.tabulate (dg + 1, fn i => Array.sub (gRev, dg - i)))
        in
          if modPowPoly (gCand, e, m) = modPoly (h, m) then SOME gCand else NONE
        end
    end

  fun factorModPrimePower {prime : IntInf.int, exp : int, poly : IntPoly.t}
        : prime_power_factorization =
    if IntInf.< (prime, twoI) orelse not (Prime.isPrime prime) then
      MathError.raiseError (MathError.NotPrime, "PolyFactor.factorModPrimePower", "modulus is not prime")
    else if exp < 1 then
      MathError.raiseError (MathError.Domain, "PolyFactor.factorModPrimePower", "exponent must be >= 1")
    else
      let
        val mFull = powInf (prime, exp)
        val f0 = modPoly (poly, mFull)
      in
        if IntPoly.isZero f0 then
          MathError.raiseError (MathError.Domain, "PolyFactor.factorModPrimePower",
            "polynomial vanishes modulo prime^exp")
        else
          let
            (* Strip p-adic content p^v dividing all coefficients of f0 *)
            fun stripP (curF, v) =
              if v >= exp then (curF, v)
              else
                let
                  val allDiv =
                    Vector.foldl (fn (c, ok) => ok andalso IntInf.rem (c, prime) = zeroI)
                      true (IntPoly.toCoeffs curF)
                in
                  if allDiv then
                    let
                      val nextF = IntPoly.fromCoeffs
                        (Vector.map (fn c => IntInf.quot (c, prime)) (IntPoly.toCoeffs curF))
                    in
                      stripP (nextF, v + 1)
                    end
                  else (curF, v)
                end
            val (f1Raw, pVal) = stripP (f0, 0)
            val k1 = exp - pVal
            val m1 = powInf (prime, k1)
            val f1 = modPoly (f1Raw, m1)
            val fBar = modPoly (f1, prime)
            val d0 = IntPoly.degree fBar
            val cBar = IntPoly.lead fBar
            val invCBar = invMod (cBar, prime)
            val mBar = modScalePoly (invCBar, fBar, prime)

            (* Weierstrass preparation: f1 = u * m (mod p^k1) with m monic of deg d0, u == cBar (mod p) *)
            fun weierstrass (t, uCur, mCur, pPow) =
              if t >= k1 then (modPoly (uCur, m1), modPoly (mCur, m1))
              else
                let
                  val pNext = IntInf.* (pPow, prime)
                  val diff = IntPoly.sub (f1, IntPoly.mul (uCur, mCur))
                  val ePoly = IntPoly.fromCoeffs
                    (Vector.map (fn c => IntInf.mod (IntInf.div (c, pPow), prime)) (IntPoly.toCoeffs diff))
                  val (qBar, rBar) = modDivRemMonic (ePoly, mBar, prime)
                  val rScaled = modScalePoly (invCBar, rBar, prime)
                  val uNext = modPoly (IntPoly.add (uCur, IntPoly.scale (pPow, qBar)), pNext)
                  val mNext = modPoly (IntPoly.add (mCur, IntPoly.scale (pPow, rScaled)), pNext)
                in
                  weierstrass (t + 1, uNext, mNext, pNext)
                end
            val (unitPoly, monicPart) = weierstrass (1, IntPoly.const cBar, mBar, prime)
          in
            if d0 = 0 then
              {pVal = pVal, unitPoly = unitPoly, factors = []}
            else
              let
                val (_, modFacs) = PolyCtx.factorModPrime (prime, mBar)
                val primaryBars = List.map (fn (g, e) => modPowPoly (g, e, prime)) modFacs
                val liftedPrimaries =
                  if List.length primaryBars = 1 then [monicPart]
                  else
                    List.map (fn h => makeMonicMod (h, m1))
                      (IntPoly.henselLift
                        {poly = monicPart, factors = primaryBars, prime = prime, liftExp = k1})
                fun refinePairs ([], [], acc) = List.rev acc
                  | refinePairs (h :: hs, (_, e) :: ms, acc) =
                      if e = 1 then refinePairs (hs, ms, (h, 1) :: acc)
                      else
                        (case exactMonicRootMod (h, e, prime, m1) of
                           SOME gRoot => refinePairs (hs, ms, (gRoot, e) :: acc)
                         | NONE => refinePairs (hs, ms, (h, 1) :: acc))
                  | refinePairs (_, _, acc) = List.rev acc
              in
                {
                  pVal = pVal,
                  unitPoly = unitPoly,
                  factors = refinePairs (liftedPrimaries, modFacs, [])
                }
              end
          end
      end

  (* ---- Factorization over Q(alpha)[x] (Trager) ---- *)

  fun factorAlgExtQ (minPoly : RatPoly.t, p : Rational.t PolyCtx.poly PolyCtx.poly)
        : Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly PolyCtx.poly * int) list =
    if not (isIrreducibleRat minPoly) then
      MathError.raiseError (MathError.NotIrreducible, "PolyFactor.factorAlgExtQ",
        "minimal polynomial must be irreducible over Q")
    else
      let
        val mCoeffs = RatPoly.toCoeffs (RatPoly.makeMonic minPoly)
        val extF = PolyCtx.algExtFieldCtx RingCtx.ratFieldCtx (mCoeffs, "alpha")
        val extR = #ring extF
        val pNorm = PolyCtx.normalize extR p
        val sp : MPoly.ring_spec = {vars = Vector.fromList ["x"]}
        val terms =
          Vector.foldli (fn (i, c, acc) =>
            if #isZero extR c then acc else (c, Vector.fromList [i]) :: acc) [] pNorm
        val mp = MPoly.fromTerms extR (sp, terms)
        val (lc, facs) = MPoly.factorAlgExtQ minPoly mp
        fun mpToUni (g : Rational.t PolyCtx.poly MPoly.mpoly) : Rational.t PolyCtx.poly PolyCtx.poly =
          let
            val dg = MPoly.degreeIn (g, 0)
            val arr = Array.array (dg + 1, #zero extR)
            val () = List.app (fn (c, mn) => Array.update (arr, Vector.sub (mn, 0), c)) (MPoly.toTerms g)
          in
            PolyCtx.makeMonic extF (PolyCtx.normalize extR (Array.vector arr))
          end
      in
        (lc, List.map (fn (g, e) => (mpToUni g, e)) facs)
      end

  (* ---- Factorization and splitting over AlgClosure ---- *)

  fun factorAlgClosure (ac0 : 'k AlgClosure.closure, p : 'k AlgClosure.elt PolyCtx.poly)
        : 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt PolyCtx.poly * int) list) =
    let
      val len = Vector.length p
      fun findTop (ac, i) =
        if i < 0 then (ac, ~1)
        else
          let val (ac', z) = AlgClosure.isZero (ac, Vector.sub (p, i)) in
            if z then findTop (ac', i - 1) else (ac', i)
          end
      val (ac1, top) = findTop (ac0, len - 1)
    in
      if top < 0 then
        MathError.raiseError (MathError.Domain, "PolyFactor.factorAlgClosure",
          "cannot factor zero polynomial over AlgClosure")
      else
        let
          val lc = Vector.sub (p, top)
        in
          if top = 0 then (ac1, (lc, []))
          else
            let
              val trimmed = Vector.tabulate (top + 1, fn i => Vector.sub (p, i))
              val (ac2, rootMults) = AlgClosure.roots (ac1, trimmed)
              val oneA = AlgClosure.one ac2
              val linFacs =
                List.map (fn (rt, mult) =>
                  (Vector.fromList [AlgClosure.neg (ac2, rt), oneA], mult)) rootMults
            in
              (ac2, (lc, linFacs))
            end
        end
    end

  fun splitAlgClosure (ac0 : 'k AlgClosure.closure, p : 'k PolyCtx.poly)
        : 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt * int) list) =
    let
      val baseR = #ring (AlgClosure.baseField ac0)
      val pNorm = PolyCtx.normalize baseR p
      val d = PolyCtx.degree pNorm
    in
      if d < 0 then
        MathError.raiseError (MathError.Domain, "PolyFactor.splitAlgClosure",
          "cannot split zero polynomial over AlgClosure")
      else
        let
          val lc = AlgClosure.fromBase (ac0, Vector.sub (pNorm, d))
        in
          if d = 0 then (ac0, (lc, []))
          else
            let
              val lifted = Vector.map (fn c => AlgClosure.fromBase (ac0, c)) pNorm
              val (ac1, rootMults) = AlgClosure.roots (ac0, lifted)
            in
              (ac1, (lc, rootMults))
            end
        end
    end
end
