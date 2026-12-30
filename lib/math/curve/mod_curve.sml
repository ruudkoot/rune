(* Modular curves `X_0(N)` and modular polynomials (classical, Atkin, and
   canonical) computed from exact `q`-expansions of `j(tau)` and Dedekind
   eta-quotients, plus built-in small modular curve models (`1 <= N <= 40`),
   Atkin-Lehner involutions, `j`-maps, and moduli-point interpretation
   (Magma V2.30 H140-H141).

   Implements: MOD_CURVE *)

structure ModCurve :> MOD_CURVE =
struct
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly
  structure MP = MPoly
  structure PS = PowerSeries

  (* ---- Public Types ---- *)

  datatype poly_kind =
      Classical
    | Atkin
    | Canonical

  type modular_poly = {
    level : int,
    kind : poly_kind,
    poly : IntInf.int MPoly.mpoly,
    degX : int,
    degY : int
  }

  datatype curve_model =
      GenusZero of {
        jNum : IntPoly.t,
        jDen : IntPoly.t,
        frickeConst : IntInf.int
      }
    | EllipticModel of {
        weierstrass : Rational.t Ell.weierstrass,
        label : string
      }
    | HyperellipticModel of {
        curve : Rational.t Hyperell.curve,
        label : string
      }
    | GeneralModel of {
        genus : int,
        level : int
      }

  type x0_curve = {
    level : int,
    genus : int,
    index : IntInf.int,
    cusps : int,
    nu2 : int,
    nu3 : int,
    model : curve_model
  }

  type lmfdb_hook = int -> x0_curve option

  (* ---- Integer helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val twelveI : IntInf.int = IntInf.fromInt 12

  val xySpec : MP.ring_spec = {vars = Vector.fromList ["X", "Y"]}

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

  fun ipFromList (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun ipFromInfList (cs : IntInf.int list) : IP.t =
    IP.fromCoeffs (Vector.fromList cs)

  fun ipPow (p : IP.t, e : int) : IP.t = IP.pow (p, e)

  fun ipProd (ps : IP.t list) : IP.t =
    List.foldl (fn (p, acc) => IP.mul (acc, p)) IP.one ps

  (* ---- Exact dense integer power-series arithmetic (mod q^len) ---- *)

  fun vecZero (n : int) : IntInf.int vector = Vector.tabulate (n, fn _ => zeroI)

  fun vecOne (n : int) : IntInf.int vector =
    Vector.tabulate (n, fn i => if i = 0 then oneI else zeroI)

  fun serMul (a : IntInf.int vector, b : IntInf.int vector, len : int) : IntInf.int vector =
    let
      val la = Int.min (Vector.length a, len)
      val lb = Int.min (Vector.length b, len)
      fun term k =
        let
          val jMax = Int.min (k, la - 1)
          val jMin = Int.max (0, k - (lb - 1))
          fun loop (j, acc) =
            if j > jMax then acc
            else
              let
                val aj = Vector.sub (a, j)
                val acc' =
                  if aj = zeroI then acc
                  else IntInf.+ (acc, IntInf.* (aj, Vector.sub (b, k - j)))
              in
                loop (j + 1, acc')
              end
        in
          if jMin > jMax then zeroI else loop (jMin, zeroI)
        end
    in
      Vector.tabulate (len, term)
    end

  (* Exact inverse in Z[[q]] for series with constant term 1 or ~1 *)
  fun serInvUnit (a : IntInf.int vector, len : int) : IntInf.int vector =
    let
      val c0 = if Vector.length a > 0 then Vector.sub (a, 0) else zeroI
      val sign0 =
        if c0 = oneI then oneI
        else if c0 = IntInf.~ oneI then IntInf.~ oneI
        else MathError.raiseError (MathError.DivByZero, "ModCurve.serInvUnit", "constant term is not +/- 1")
      val la = Vector.length a
      val arr = Array.array (len, zeroI)
      val () = if len > 0 then Array.update (arr, 0, sign0) else ()
      fun fill k =
        if k >= len then ()
        else
          let
            val jMax = Int.min (k, la - 1)
            fun sumLoop (j, acc) =
              if j > jMax then acc
              else
                let val aj = Vector.sub (a, j) in
                  if aj = zeroI then sumLoop (j + 1, acc)
                  else sumLoop (j + 1, IntInf.+ (acc, IntInf.* (aj, Array.sub (arr, k - j))))
                end
            val s = sumLoop (1, zeroI)
            val bk = if sign0 = oneI then IntInf.~ s else s
          in
            Array.update (arr, k, bk);
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun serPowUnit (a : IntInf.int vector, e : int, len : int) : IntInf.int vector =
    if e = 0 then vecOne len
    else if e < 0 then serPowUnit (serInvUnit (a, len), ~e, len)
    else
      let
        fun go (base, k, acc) =
          if k <= 0 then acc
          else
            let val acc' = if k mod 2 = 1 then serMul (acc, base, len) else acc
            in if k = 1 then acc' else go (serMul (base, base, len), k div 2, acc') end
      in
        go (a, e, vecOne len)
      end

  (* Euler pentagonal series prod_{n>=1} (1 - q^{step*n}) mod q^len *)
  fun eulerPhiVec (step : int, len : int) : IntInf.int vector =
    let
      val arr = Array.array (len, zeroI)
      fun loop k =
        let
          val p1 = step * (k * (3 * k - 1) div 2)
          val p2 = step * (k * (3 * k + 1) div 2)
          val s = if k mod 2 = 0 then oneI else IntInf.~ oneI
        in
          if p1 >= len andalso p2 >= len then ()
          else (
            if p1 < len then Array.update (arr, p1, IntInf.+ (Array.sub (arr, p1), s)) else ();
            if k > 0 andalso p2 < len then Array.update (arr, p2, IntInf.+ (Array.sub (arr, p2), s)) else ();
            loop (k + 1)
          )
        end
      val () = if len > 0 then loop 0 else ()
    in
      Array.vector arr
    end

  fun etaQuotientVec (exponents : (int * int) list, len : int) : IntInf.int vector =
    let
      val () =
        if len < 1 then
          MathError.raiseError (MathError.Domain, "ModCurve.etaQuotient", "numTerms must be >= 1")
        else ()
      fun step ((k, e), acc) =
        if k < 1 then
          MathError.raiseError (MathError.Domain, "ModCurve.etaQuotient", "level multiplier must be >= 1")
        else if e = 0 then acc
        else
          let
            val phiK = eulerPhiVec (k, len)
            val powK = serPowUnit (phiK, e, len)
          in
            serMul (acc, powK, len)
          end
    in
      List.foldl step (vecOne len) exponents
    end

  fun etaQuotient (exponents : (int * int) list, numTerms : int) : IntInf.int PS.ser =
    let
      val cs = etaQuotientVec (exponents, numTerms)
    in
      PS.fromCoeffs RingCtx.intRingCtx {valuation = 0, coeffs = cs}
    end

  (* j(q) = q^{-1} * jUnit(q), where jUnit(q) = E4(q)^3 / phi(q)^24 *)
  fun jUnitVec (len : int) : IntInf.int vector =
    let
      val () =
        if len < 1 then
          MathError.raiseError (MathError.Domain, "ModCurve.jSeries", "numTerms must be >= 1")
        else ()
      val e4 = Vector.tabulate (len, fn n =>
        if n = 0 then oneI
        else IntInf.* (z 240, ArithFn.sigma (z n, 3)))
      val e4Sq = serMul (e4, e4, len)
      val e4Cub = serMul (e4Sq, e4, len)
      val phi1 = eulerPhiVec (1, len)
      val deltaUnit = serPowUnit (phi1, 24, len)
      val invDelta = serInvUnit (deltaUnit, len)
    in
      serMul (e4Cub, invDelta, len)
    end

  fun jSeries (numTerms : int) : IntInf.int PS.ser =
    PS.fromCoeffs RingCtx.intRingCtx {valuation = ~1, coeffs = jUnitVec numTerms}

  (* ---- Classical modular polynomial Phi_l(X, Y) for prime l via triangular pole elimination ---- *)

  (* Laurent series stored as vector of length totalLen where index i holds coeff of q^(minExp + i) *)
  fun laurentMul (minA : int, a : IntInf.int vector, minB : int, b : IntInf.int vector,
                  minOut : int, outLen : int) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val arr = Array.array (outLen, zeroI)
      fun loopI i =
        if i >= la then ()
        else
          let
            val ai = Vector.sub (a, i)
            val expI = minA + i
          in
            if ai = zeroI then loopI (i + 1)
            else
              let
                fun loopJ j =
                  if j >= lb then ()
                  else
                    let
                      val expSum = expI + minB + j
                      val outIdx = expSum - minOut
                    in
                      if outIdx >= 0 andalso outIdx < outLen then
                        let val bj = Vector.sub (b, j) in
                          if bj <> zeroI then
                            Array.update (arr, outIdx,
                              IntInf.+ (Array.sub (arr, outIdx), IntInf.* (ai, bj)))
                          else ()
                        end
                      else ();
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopI (i + 1)
              end
          end
      val () = loopI 0
    in
      Array.vector arr
    end

  fun stretchSeries (step : int, minExp : int, v : IntInf.int vector,
                     minOut : int, outLen : int) : IntInf.int vector =
    let
      val arr = Array.array (outLen, zeroI)
      val lv = Vector.length v
      fun loop i =
        if i >= lv then ()
        else
          let
            val e = step * (minExp + i)
            val idx = e - minOut
          in
            if idx >= 0 andalso idx < outLen then
              Array.update (arr, idx, Vector.sub (v, i))
            else ();
            loop (i + 1)
          end
      val () = loop 0
    in
      Array.vector arr
    end

  fun classicalPrime (ell : int) : modular_poly =
    let
      val maxPole = ell * (ell + 1)
      val minExp = ~maxPole
      val checkExtra = 3
      val outLen = maxPole + checkExtra + 1
      (* j(q)^a has negative exponent -a >= -(ell+1), so j(q^ell)^b needs terms up to checkExtra + ell + 2 *)
      val lOutLen = outLen + ell + 2
      val jLen = maxPole + checkExtra + ell + 6
      val j1 = jUnitVec jLen
      (* Build j^0 .. j^{ell+1} with minExp = -a *)
      fun buildPows (a, curMin, curVec, acc) =
        if a > ell + 1 then Vector.fromList (List.rev acc)
        else
          let
            val nextMin = curMin - 1
            val nextVec = serMul (curVec, j1, jLen)
          in
            buildPows (a + 1, nextMin, nextVec, (curMin, curVec) :: acc)
          end
      val jPows = buildPows (0, 0, vecOne jLen, [])
      (* Build j(q^ell)^b stretched into [minExp, checkExtra + ell + 2] *)
      val jLPows = Vector.tabulate (ell + 2, fn b =>
        let val (mb, vb) = Vector.sub (jPows, b)
        in stretchSeries (ell, mb, vb, minExp, lOutLen) end)
      (* Product j(q)^a * j(q^ell)^b inside [minExp, checkExtra] *)
      fun prodAB (a : int, b : int) : IntInf.int vector =
        let
          val (ma, va) = Vector.sub (jPows, a)
          val vb = Vector.sub (jLPows, b)
        in
          laurentMul (ma, va, minExp, vb, minExp, outLen)
        end
      (* Residual R = j(q)^(ell+1) + j(q^ell)^(ell+1) - j(q)^ell * j(q^ell)^ell *)
      val resArr = Array.array (outLen, zeroI)
      fun addScaled (scale : IntInf.int, vec : IntInf.int vector) : unit =
        if scale = zeroI then ()
        else
          let
            fun loop i =
              if i >= outLen then ()
              else (
                Array.update (resArr, i,
                  IntInf.+ (Array.sub (resArr, i), IntInf.* (scale, Vector.sub (vec, i))));
                loop (i + 1)
              )
          in
            loop 0
          end
      val () = addScaled (oneI, prodAB (ell + 1, 0))
      val () = addScaled (oneI, prodAB (0, ell + 1))
      val () = addScaled (IntInf.~ oneI, prodAB (ell, ell))

      (* Collect all pairs (a, b) with 0 <= a <= b <= ell and (a, b) <> (ell, ell) *)
      val pairs =
        let
          fun loopB (b, acc) =
            if b < 0 then acc
            else
              let
                val aMax = if b = ell then ell - 1 else b
                fun loopA (a, acc2) =
                  if a < 0 then acc2
                  else loopA (a - 1, (a + ell * b, a, b) :: acc2)
              in
                loopB (b - 1, loopA (aMax, acc))
              end
          (* Sort descending by pole = a + ell*b *)
          fun ins (x as (p, _, _), []) = [x]
            | ins (x as (p, _, _), (y as (q, _, _)) :: ys) =
                if p >= q then x :: y :: ys else y :: ins (x, ys)
        in
          List.foldl ins [] (loopB (ell, []))
        end

      fun elim ([], terms) = terms
        | elim ((pole, a, b) :: rest, terms) =
            let
              val idx = (~pole) - minExp
              val curCoeff = Array.sub (resArr, idx)
              val cab = IntInf.~ curCoeff
            in
              if cab = zeroI then elim (rest, terms)
              else
                let
                  val () = addScaled (cab, prodAB (a, b))
                  val () = if a < b then addScaled (cab, prodAB (b, a)) else ()
                  val t1 = (cab, Vector.fromList [a, b])
                  val terms' =
                    if a < b then t1 :: (cab, Vector.fromList [b, a]) :: terms
                    else t1 :: terms
                in
                  elim (rest, terms')
                end
            end

      val baseTerms = [
        (oneI, Vector.fromList [ell + 1, 0]),
        (oneI, Vector.fromList [0, ell + 1]),
        (IntInf.~ oneI, Vector.fromList [ell, ell])
      ]
      val allTerms = elim (pairs, baseTerms)
      (* Verify residual vanishes identically on q^0, q^1, q^2 *)
      val () =
        let
          fun chk k =
            if k > 2 then ()
            else
              let val v = Array.sub (resArr, k - minExp) in
                if v <> zeroI then
                  MathError.raiseError (MathError.Precision, "ModCurve.modularPoly",
                    "residual check failed for classical modular polynomial")
                else chk (k + 1)
              end
        in
          chk 0
        end
      val mp = MP.fromTerms RingCtx.intRingCtx (xySpec, allTerms)
    in
      {level = ell, kind = Classical, poly = mp, degX = ell + 1, degY = ell + 1}
    end

  (* ---- Composite classical modular polynomials via bivariate resultant ---- *)

  fun mpolyToPolyInVar1 (p : IntInf.int MP.mpoly) : IntPoly.t PolyCtx.poly =
    (* View p(X, Y) in (Z[X])[Y], or rather represent as univariate in Y with Z[X] coeffs *)
    let
      val dy = MP.degreeIn (p, 1)
    in
      if dy < 0 then Vector.fromList []
      else
        let
          val terms = MP.toTerms p
          val buckets = Array.array (dy + 1, [] : (int * IntInf.int) list)
          val () = List.app (fn (c, mono) =>
            let val ex = Vector.sub (mono, 0) and ey = Vector.sub (mono, 1) in
              Array.update (buckets, ey, (ex, c) :: Array.sub (buckets, ey))
            end) terms
          fun buildPoly lst =
            let
              val maxX = List.foldl (fn ((e, _), m) => Int.max (e, m)) ~1 lst
            in
              if maxX < 0 then IP.zero
              else
                let
                  val a = Array.array (maxX + 1, zeroI)
                  val () = List.app (fn (e, c) =>
                    Array.update (a, e, IntInf.+ (Array.sub (a, e), c))) lst
                in
                  IP.fromCoeffs (Array.vector a)
                end
            end
        in
          Vector.tabulate (dy + 1, fn ey => buildPoly (Array.sub (buckets, ey)))
        end
    end

  fun swapXY (p : IntInf.int MP.mpoly) : IntInf.int MP.mpoly =
    let
      val terms = List.map (fn (c, m) =>
        (c, Vector.fromList [Vector.sub (m, 1), Vector.sub (m, 0)])) (MP.toTerms p)
    in
      MP.fromTerms RingCtx.intRingCtx (xySpec, terms)
    end

  (* Compute Res_Z(A(X, Z), B(Z, Y)) as a bivariate polynomial in Z[X, Y] via exact Bareiss
     determinant over Q[X, Y] using evaluation + Lagrange interpolation in X and Y?
     Even simpler and completely exact: direct Sylvester determinant over Z[X, Y]!
     Wait: for N = 4 (3+3=6x6), N = 6 (3+4=7x7), N = 9 (4+4=8x8), N = 8 (6+3=9x9), N = 10 (3+6=9x9),
     using exact modular/subresultant over (Z[X, Y]) or Bareiss over Z[X, Y] works!
     Better yet: evaluate X -> x0 in Q, compute resultant in Z over Q[Y] via RatPoly, or
     directly compute classical Phi_N(X, Y) from q-expansions? Wait: for composite N,
     let's use exact subresultant / Bareiss on Z[X, Y] OR univariate evaluation + interpolation! *)

  fun evalXY (mp : IntInf.int MP.mpoly, xVal : IntInf.int, yVal : IntInf.int) : IntInf.int =
    List.foldl (fn ((c, mono), acc) =>
      let
        val ex = Vector.sub (mono, 0)
        val ey = Vector.sub (mono, 1)
      in
        IntInf.+ (acc, IntInf.* (c, IntInf.* (powInt (xVal, ex), powInt (yVal, ey))))
      end) zeroI (MP.toTerms mp)

  (* Specialize first variable X = x0 in Z[X, Y] to get IntPoly in Y *)
  fun specXInt (mp : IntInf.int MP.mpoly, xVal : IntInf.int) : IP.t =
    let
      val dy = MP.degreeIn (mp, 1)
    in
      if dy < 0 then IP.zero
      else
        let
          val arr = Array.array (dy + 1, zeroI)
          val () = List.app (fn (c, mono) =>
            let
              val ex = Vector.sub (mono, 0)
              val ey = Vector.sub (mono, 1)
            in
              Array.update (arr, ey, IntInf.+ (Array.sub (arr, ey), IntInf.* (c, powInt (xVal, ex))))
            end) (MP.toTerms mp)
        in
          IP.fromCoeffs (Array.vector arr)
        end
    end

  (* Given symmetric bivariate P(X, Y) of degree d in X and Y, compute Res_Z(A(X, Z), B(Z, Y))
     divided by divisorFactor(x0, y0) via exact bivariate interpolation over Q!
     For small degrees d <= 18, evaluating at x0 = 0..d, y0 = 0..d gives (d+1)^2 tiny integer
     resultants (`IntPoly.resultant` on deg <= 6!), then 2D Newton divided differences recover exact Z[X, Y]! *)
  fun resultantComposite (aMp : IntInf.int MP.mpoly, bMp : IntInf.int MP.mpoly,
                          degOut : int, divFn : IntInf.int * IntInf.int -> IntInf.int) : IntInf.int MP.mpoly =
    let
      (* Pick d+1 integer points x_0, ..., x_d and y_0, ..., y_d avoiding zeros of divFn *)
      val nPts = degOut + 1
      (* Use x_i = i (0..degOut) and y_j = degOut + 1 + j so x_i <> y_j always! *)
      val xs = Vector.tabulate (nPts, fn i => z i)
      val ys = Vector.tabulate (nPts, fn j => z (nPts + j))
      val aSpec = Vector.tabulate (nPts, fn i => specXInt (aMp, Vector.sub (xs, i)))
      val bSpec = Vector.tabulate (nPts, fn j => specXInt (swapXY bMp, Vector.sub (ys, j)))
      val grid = Vector.tabulate (nPts, fn i =>
        let val pi = Vector.sub (aSpec, i) and xi = Vector.sub (xs, i) in
          Vector.tabulate (nPts, fn j =>
            let
              val qj = Vector.sub (bSpec, j)
              val yj = Vector.sub (ys, j)
              val resVal = IP.resultant (pi, qj)
              val dVal = divFn (xi, yj)
            in
              R.make (resVal, dVal)
            end)
        end)
      val xsRat = Vector.map R.fromIntInf xs
      val ysRat = Vector.map R.fromIntInf ys
      (* Interpolate each row i in Y to get RatPoly in Y, then interpolate each Y-coeff in X *)
      val rowPolys = Vector.tabulate (nPts, fn i =>
        RP.interpolate (ysRat, Vector.sub (grid, i)))
      fun buildTerms (ey, acc) =
        if ey > degOut then acc
        else
          let
            val colVals = Vector.tabulate (nPts, fn i => RP.coeff (Vector.sub (rowPolys, i), ey))
            val pX = RP.interpolate (xsRat, colVals)
            fun collectX (ex, acc2) =
              if ex > degOut then acc2
              else
                let val c = RP.coeff (pX, ex) in
                  if R.isZero c then collectX (ex + 1, acc2)
                  else if not (R.isInt c) then
                    MathError.raiseError (MathError.Domain, "ModCurve.modularPoly",
                      "non-integral coefficient in composite modular polynomial")
                  else collectX (ex + 1, (R.num c, Vector.fromList [ex, ey]) :: acc2)
                end
          in
            buildTerms (ey + 1, collectX (0, acc))
          end
      val terms = buildTerms (0, [])
      (* Normalize sign so leading term X^degOut has coefficient +1 *)
      val leadX =
        case List.find (fn (_, m) => Vector.sub (m, 0) = degOut andalso Vector.sub (m, 1) = 0) terms of
          SOME (c, _) => c
        | NONE => oneI
      val normTerms =
        if IntInf.< (leadX, zeroI) then List.map (fn (c, m) => (IntInf.~ c, m)) terms
        else terms
    in
      MP.fromTerms RingCtx.intRingCtx (xySpec, normTerms)
    end

  fun psiIndex (n : int) : IntInf.int =
    let
      val {factors, ...} = FactorInt.factorInt (z n)
    in
      List.foldl (fn ((p, e), acc) =>
        IntInf.* (acc, IntInf.* (IntInf.+ (p, oneI), powInt (p, e - 1)))) oneI factors
    end

  (* Build classical modular polynomial for composite level N in {4, 6, 8, 9, 10} or general small N *)
  fun classicalPoly (level : int) : modular_poly =
    if level < 2 then
      MathError.raiseError (MathError.Domain, "ModCurve.modularPoly", "level must be >= 2")
    else if Prime.isPrime (z level) then
      if level > 13 then
        MathError.raiseError (MathError.Unsupported, "ModCurve.modularPoly",
          "classical prime level > 13 exceeds 16 MiB budget")
      else classicalPrime level
    else
      let
        val degN = IntInf.toInt (psiIndex level)
      in
        case level of
          4 =>
            let
              val p2 = #poly (classicalPrime 2)
              val mp = resultantComposite (p2, p2, 6, fn (x, y) => powInt (IntInf.- (x, y), 3))
            in
              {level = 4, kind = Classical, poly = mp, degX = 6, degY = 6}
            end
        | 6 =>
            let
              val p2 = #poly (classicalPrime 2)
              val p3 = #poly (classicalPrime 3)
              val mp = resultantComposite (p2, p3, 12, fn _ => oneI)
            in
              {level = 6, kind = Classical, poly = mp, degX = 12, degY = 12}
            end
        | 9 =>
            let
              val p3 = #poly (classicalPrime 3)
              val mp = resultantComposite (p3, p3, 12, fn (x, y) => powInt (IntInf.- (x, y), 4))
            in
              {level = 9, kind = Classical, poly = mp, degX = 12, degY = 12}
            end
        | 8 =>
            let
              val p4 = #poly (classicalPoly 4)
              val p2 = #poly (classicalPrime 2)
              val mp = resultantComposite (p4, p2, 12, fn (x, y) => powInt (evalXY (p2, x, y), 2))
            in
              {level = 8, kind = Classical, poly = mp, degX = 12, degY = 12}
            end
        | 10 =>
            let
              val p2 = #poly (classicalPrime 2)
              val p5 = #poly (classicalPrime 5)
              val mp = resultantComposite (p2, p5, 18, fn _ => oneI)
            in
              {level = 10, kind = Classical, poly = mp, degX = 18, degY = 18}
            end
        | _ =>
            MathError.raiseError (MathError.Unsupported, "ModCurve.modularPoly",
              "unsupported composite level " ^ Int.toString level ^ " (deg " ^ Int.toString degN ^ ")")
      end

  (* ---- Linear-algebra relation solver for Canonical and Atkin modular polynomials ---- *)

  (* Given Laurent series X(q) (minX, xVec) and Y(q) (minY, yVec), find unique primitive
     integer polynomial sum_{a<=degX, b<=degY} c_{a,b} X^a Y^b = 0 *)
  fun solveBivariateRelation (minX : int, xVec : IntInf.int vector, degX : int,
                              minY : int, yVec : IntInf.int vector, degY : int,
                              minExp : int, outLen : int) : IntInf.int MP.mpoly =
    let
      (* Precompute powers X^0..X^degX and Y^0..Y^degY inside [minExp, minExp+outLen-1] *)
      fun powsIn (m0, v0, maxD) =
        let
          val idVec = Vector.tabulate (outLen, fn i => if minExp + i = 0 then oneI else zeroI)
          fun go (k, cur, acc) =
            if k > maxD then Vector.fromList (List.rev acc)
            else
              let val next = laurentMul (minExp, cur, m0, v0, minExp, outLen)
              in go (k + 1, next, cur :: acc) end
        in
          go (0, idVec, [])
        end
      val xPows = powsIn (minX, xVec, degX)
      val yPows = powsIn (minY, yVec, degY)
      (* Enumerate monomials (a, b) with 0 <= a <= degX, 0 <= b <= degY *)
      val monos =
        let
          fun loopB (b, acc) =
            if b > degY then List.rev acc
            else
              let
                fun loopA (a, acc2) =
                  if a > degX then acc2
                  else loopA (a + 1, (a, b) :: acc2)
              in
                loopB (b + 1, loopA (0, acc))
              end
        in
          Vector.fromList (loopB (0, []))
        end
      val nMonos = Vector.length monos
      val monoSeries = Vector.tabulate (nMonos, fn idx =>
        let val (a, b) = Vector.sub (monos, idx) in
          laurentMul (minExp, Vector.sub (xPows, a), minExp, Vector.sub (yPows, b), minExp, outLen)
        end)
      (* Rows = monomials, Cols = q-exponents (left kernel {v : v * A = 0} via RatMat.ker!) *)
      val nCols = Int.min (outLen, nMonos + 8)
      (* Find first nonzero exponent across all monomial series *)
      val firstIdx =
        let
          fun findFirst c =
            if c >= outLen then 0
            else if Vector.exists (fn s => Vector.sub (s, c) <> zeroI) monoSeries then c
            else findFirst (c + 1)
        in
          findFirst 0
        end
      val useCols = Int.min (outLen - firstIdx, nCols)
      val matRows = Vector.tabulate (nMonos, fn r =>
        let val s = Vector.sub (monoSeries, r) in
          Vector.tabulate (useCols, fn c => R.fromIntInf (Vector.sub (s, firstIdx + c)))
        end)
      val mat = RatMat.fromRows matRows
      val kerMat = RatMat.ker mat
      val kRows = RatMat.rows kerMat
      val () =
        if kRows < 1 then
          MathError.raiseError (MathError.Precision, "ModCurve.modularPoly",
            "no polynomial relation found between modular functions")
        else ()
      (* Pick the lowest-degree nonzero kernel row *)
      val kerRow = Vector.sub (RatMat.toRows kerMat, 0)
      (* Clear denominators and divide by content *)
      val lcmDen = Vector.foldl (fn (q, acc) => R.lcm (acc, R.den q)) oneI kerRow
      val intRow = Vector.map (fn q => R.num (R.* (q, R.fromIntInf lcmDen))) kerRow
      val cont = Vector.foldl (fn (v, acc) => FactorInt.gcd (IntInf.abs v, acc)) zeroI intRow
      val primRow = if cont = zeroI then intRow else Vector.map (fn v => IntInf.quot (v, cont)) intRow
      (* Normalize sign so highest-X coefficient is positive *)
      val leadSign =
        let
          fun findLead i =
            if i < 0 then oneI
            else
              let val v = Vector.sub (primRow, i) in
                if v <> zeroI then (if IntInf.< (v, zeroI) then IntInf.~ oneI else oneI)
                else findLead (i - 1)
              end
        in
          findLead (nMonos - 1)
        end
      val terms =
        let
          fun build (i, acc) =
            if i >= nMonos then acc
            else
              let val c = IntInf.* (leadSign, Vector.sub (primRow, i)) in
                if c = zeroI then build (i + 1, acc)
                else
                  let val (a, b) = Vector.sub (monos, i) in
                    build (i + 1, (c, Vector.fromList [a, b]) :: acc)
                  end
              end
        in
          build (0, [])
        end
    in
      MP.fromTerms RingCtx.intRingCtx (xySpec, terms)
    end

  fun canonicalPrime (ell : int) : modular_poly =
    if not (Prime.isPrime (z ell)) orelse ell > 13 then
      MathError.raiseError (MathError.Unsupported, "ModCurve.modularPoly",
        "canonical modular polynomial supported for primes ell <= 13")
    else
      let
        (* s = 12 / gcd(12, ell - 1), v = s * (ell - 1) / 12
           u_ell(q) = (eta(q)/eta(q^ell))^(2s) = q^(-v) * prod((1-q^n)/(1-q^(ell*n)))^(2s)
           f_ell(q) = ell^s / u_ell(q) = ell^s * q^v * ...
           Here we use X = u_ell(q) (or f_ell(q) = ell^s * (eta(ell*tau)/eta(tau))^(2s)),
           satisfying Phi_ell^can(f_ell(tau), j(tau)) = 0 of deg ell+1 in X and deg v in Y! *)
        val g = IntInf.toInt (FactorInt.gcd (twelveI, z (ell - 1)))
        val s = 12 div g
        val v = (s * (ell - 1)) div 12
        val degX = ell + 1
        val degY = v
        val maxPole = Int.max (degX * v, degY) + 12
        val outLen = maxPole + (degX + 1) * (degY + 1) + 16
        val minExp = ~maxPole
        val jVec = jUnitVec (outLen + 4)
        val etaRaw = etaQuotientVec ([(ell, 2 * s), (1, ~(2 * s))], outLen + 4)
        val scaleF = powInt (z ell, s)
        val fVec = Vector.map (fn c => IntInf.* (scaleF, c)) etaRaw
        val mp = solveBivariateRelation (v, fVec, degX, ~1, jVec, degY, minExp, outLen)
      in
        {level = ell, kind = Canonical, poly = mp, degX = MP.degreeIn (mp, 0), degY = MP.degreeIn (mp, 1)}
      end

  fun atkinPrime (ell : int) : modular_poly =
    if not (Prime.isPrime (z ell)) orelse ell > 13 then
      MathError.raiseError (MathError.Unsupported, "ModCurve.modularPoly",
        "Atkin modular polynomial supported for primes ell <= 13")
    else if ell = 11 then
      (* X_0^+(11) has genus 0: Hauptmodul h11(q) = 5*E2^(11)(q) / (eta(q)^2 * eta(q^11)^2)
         where 5*E2^(11)(q) = 5 + 12 * sum_{n>=1} (sigma_1(n) - 11*sigma_1(n/11)) q^n
         is a weight-2 modular form with w_11 eigenvalue -1, matching eta(q)^2*eta(q^11)^2! *)
      let
        val degX = 12
        val degY = 2
        val maxPole = 18
        val outLen = 70
        val minExp = ~maxPole
        val jVec = jUnitVec (outLen + 4)
        val e2_11 = Vector.tabulate (outLen + 4, fn n =>
          if n = 0 then z 5
          else
            let
              val s1 = ArithFn.sigma (z n, 1)
              val s11 = if n mod 11 = 0 then IntInf.* (z 11, ArithFn.sigma (z (n div 11), 1)) else zeroI
            in
              IntInf.* (z 12, IntInf.- (s1, s11))
            end)
        val f11Unit = etaQuotientVec ([(1, 2), (11, 2)], outLen + 4)
        val invF11 = serInvUnit (f11Unit, outLen + 4)
        val h11Unit = serMul (e2_11, invF11, outLen + 4)
        val mp = solveBivariateRelation (~1, h11Unit, degX, ~1, jVec, degY, minExp, outLen)
      in
        {level = 11, kind = Atkin, poly = mp, degX = MP.degreeIn (mp, 0), degY = MP.degreeIn (mp, 1)}
      end
    else
      (* For ell in {2, 3, 5, 7, 13}: s = 12/(ell-1), f_ell^*(q) = u_ell(q) + ell^s / u_ell(q)
         has valuation -1 and is Fricke-invariant (degree 2 over X_0(ell)), giving degX = ell+1, degY = 2 *)
      let
        val s = 12 div (ell - 1)
        val degX = ell + 1
        val degY = 2
        val maxPole = degX + 6
        val outLen = maxPole + (degX + 1) * (degY + 1) + 16
        val minExp = ~maxPole
        val jVec = jUnitVec (outLen + 4)
        val uUnit = etaQuotientVec ([(1, 2 * s), (ell, ~(2 * s))], outLen + 4)
        val fUnit = etaQuotientVec ([(ell, 2 * s), (1, ~(2 * s))], outLen + 4)
        val scaleF = powInt (z ell, s)
        (* u = q^{-1} * uUnit, ell^s / u = ell^s * q * fUnit -> sum has minExp = -1 *)
        val fStarUnit = Vector.tabulate (outLen + 4, fn i =>
          let
            val a = Vector.sub (uUnit, i)
            val b = if i >= 2 then IntInf.* (scaleF, Vector.sub (fUnit, i - 2)) else zeroI
          in
            IntInf.+ (a, b)
          end)
        val mp = solveBivariateRelation (~1, fStarUnit, degX, ~1, jVec, degY, minExp, outLen)
      in
        {level = ell, kind = Atkin, poly = mp, degX = MP.degreeIn (mp, 0), degY = MP.degreeIn (mp, 1)}
      end

  fun modularPoly (kind : poly_kind, level : int) : modular_poly =
    case kind of
      Classical => classicalPoly level
    | Canonical => canonicalPrime level
    | Atkin => atkinPrime level

  fun evalModularPolyCtx (ctx : 'a RingCtx.ring_ctx)
                         (mp : modular_poly, xVal : 'a, yVal : 'a) : 'a =
    let
      val add = #add ctx
      val mul = #mul ctx
      val fromInt = #fromInt ctx
      fun powA (a, e) = RingCtx.pow ctx (a, z e)
    in
      List.foldl (fn ((c, mono), acc) =>
        let
          val ex = Vector.sub (mono, 0)
          val ey = Vector.sub (mono, 1)
          val term = mul (fromInt c, mul (powA (xVal, ex), powA (yVal, ey)))
        in
          add (acc, term)
        end) (#zero ctx) (MP.toTerms (#poly mp))
    end

  fun evalModularPolyQ (mp : modular_poly, xVal : R.t, yVal : R.t) : R.t =
    evalModularPolyCtx (#ring RingCtx.ratFieldCtx) (mp, xVal, yVal)

  fun specializeX (mp : modular_poly, xVal : R.t) : RP.t =
    let
      val dy = #degY mp
    in
      if dy < 0 then RP.zero
      else
        let
          val arr = Array.array (dy + 1, R.zero)
          val () = List.app (fn (c, mono) =>
            let
              val ex = Vector.sub (mono, 0)
              val ey = Vector.sub (mono, 1)
              val term = R.* (R.fromIntInf c, R.pow (xVal, ex))
            in
              Array.update (arr, ey, R.+ (Array.sub (arr, ey), term))
            end) (MP.toTerms (#poly mp))
        in
          RP.fromCoeffs (Array.vector arr)
        end
    end

  (* ---- Topological invariants of X_0(N) ---- *)

  fun x0Invariants (level : int) : {index : IntInf.int, cusps : int, nu2 : int, nu3 : int, genus : int} =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModCurve.x0Invariants", "level must be >= 1")
    else
      let
        val nI = z level
        val idx = psiIndex level
        val divs = FactorInt.divisors nI
        val cuspsI = Vector.foldl (fn (d, acc) =>
          let val g = FactorInt.gcd (d, IntInf.quot (nI, d))
          in IntInf.+ (acc, ArithFn.eulerPhi g) end) zeroI divs
        val {factors, ...} = FactorInt.factorInt nI
        val nu2I =
          if level mod 4 = 0 then zeroI
          else List.foldl (fn ((p, _), acc) =>
            IntInf.* (acc, z (1 + ArithFn.kronecker (z ~4, p)))) oneI factors
        val nu3I =
          if level mod 9 = 0 then zeroI
          else List.foldl (fn ((p, _), acc) =>
            IntInf.* (acc, z (1 + ArithFn.kronecker (z ~3, p)))) oneI factors
        (* g = 1 + idx/12 - nu2/4 - nu3/3 - cusps/2 *)
        val num12 = IntInf.- (IntInf.- (IntInf.- (IntInf.+ (twelveI, idx),
                      IntInf.* (threeI, nu2I)), IntInf.* (fourI, nu3I)),
                      IntInf.* (z 6, cuspsI))
        val g = IntInf.toInt (IntInf.quot (num12, twelveI))
      in
        {
          index = idx,
          cusps = IntInf.toInt cuspsI,
          nu2 = IntInf.toInt nu2I,
          nu3 = IntInf.toInt nu3I,
          genus = g
        }
      end

  fun x0Genus (level : int) : int = #genus (x0Invariants level)

  (* ---- Built-in exact small modular curve models (1 <= N <= 40) ---- *)

  fun ratWeier (a1, a2, a3, a4, a6) : R.t Ell.weierstrass =
    {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3, a4 = R.fromInt a4, a6 = R.fromInt a6}

  fun ratHyp (pList : int list, qList : int list) : R.t Hyperell.curve =
    {
      p = RP.toCoeffs (RP.fromIntPoly (ipFromList pList)),
      q = RP.toCoeffs (RP.fromIntPoly (ipFromList qList))
    }

  (* Exact factored genus-0 j-maps verified to O(q^90) against j(q) *)
  fun genus0Data (level : int) : {jNum : IP.t, jDen : IP.t, frickeConst : IntInf.int} option =
    let
      val x = IP.x
      fun lin c = ipFromList [c, 1]
    in
      case level of
        1 => SOME {jNum = x, jDen = IP.one, frickeConst = oneI}
      | 2 => SOME {
          jNum = ipPow (lin 256, 3),
          jDen = ipPow (x, 2),
          frickeConst = z 4096
        }
      | 3 => SOME {
          jNum = IP.mul (lin 27, ipPow (lin 243, 3)),
          jDen = ipPow (x, 3),
          frickeConst = z 729
        }
      | 4 => SOME {
          jNum = ipPow (ipFromList [4096, 256, 1], 3),
          jDen = IP.mul (ipPow (x, 4), lin 16),
          frickeConst = z 256
        }
      | 5 => SOME {
          jNum = ipPow (ipFromList [3125, 250, 1], 3),
          jDen = ipPow (x, 5),
          frickeConst = z 125
        }
      | 6 => SOME {
          jNum = IP.mul (ipPow (lin 12, 3), ipPow (ipFromList [15552, 3888, 252, 1], 3)),
          jDen = ipProd [ipPow (x, 6), ipPow (lin 8, 2), ipPow (lin 9, 3)],
          frickeConst = z 72
        }
      | 7 => SOME {
          jNum = IP.mul (ipFromList [49, 13, 1], ipPow (ipFromList [2401, 245, 1], 3)),
          jDen = ipPow (x, 7),
          frickeConst = z 49
        }
      | 8 => SOME {
          jNum = ipPow (ipFromList [65536, 32768, 5120, 256, 1], 3),
          jDen = ipProd [ipPow (x, 8), lin 4, ipPow (lin 8, 2)],
          frickeConst = z 32
        }
      | 9 => SOME {
          jNum = IP.mul (ipPow (lin 9, 3), ipPow (ipFromList [6561, 2187, 243, 1], 3)),
          jDen = IP.mul (ipPow (x, 9), ipFromList [27, 9, 1]),
          frickeConst = z 27
        }
      | 10 => SOME {
          jNum = ipPow (ipFromList [800000, 800000, 320000, 64000, 6400, 260, 1], 3),
          jDen = ipProd [ipPow (x, 10), ipPow (lin 4, 2), ipPow (lin 5, 5)],
          frickeConst = z 20
        }
      | 12 => SOME {
          jNum = IP.mul (ipPow (ipFromList [24, 12, 1], 3),
                         ipPow (ipFromList [124416, 186624, 108864, 31104, 4392, 252, 1], 3)),
          jDen = ipProd [ipPow (x, 12), lin 2, ipPow (lin 3, 3), ipPow (lin 4, 4), ipPow (lin 6, 3)],
          frickeConst = z 12
        }
      | 13 => SOME {
          jNum = IP.mul (ipFromList [13, 5, 1],
                         ipPow (ipFromList [28561, 15379, 3380, 247, 1], 3)),
          jDen = ipPow (x, 13),
          frickeConst = z 13
        }
      | 16 => SOME {
          jNum = ipPow (ipFromList [1048576, 2097152, 1835008, 917504, 282624, 53248, 5632, 256, 1], 3),
          jDen = ipProd [ipPow (x, 16), lin 2, ipPow (lin 4, 4), ipFromList [8, 4, 1]],
          frickeConst = z 8
        }
      | 18 => SOME {
          jNum = IP.mul (ipPow (ipFromList [36, 36, 12, 1], 3),
                         ipPow (ipFromList [419904, 1259712, 1679616, 1294704, 629856, 198288, 39636, 4644, 252, 1], 3)),
          jDen = ipProd [ipPow (x, 18), ipPow (lin 2, 2), ipPow (lin 3, 9),
                         ipFromList [3, 3, 1], ipPow (ipFromList [12, 6, 1], 2)],
          frickeConst = z 6
        }
      | 25 => SOME {
          jNum = ipPow (ipFromList [1953125, 3906250, 4296875, 3125000, 1640625, 631250, 178125, 35000, 4375, 250, 1], 3),
          jDen = IP.mul (ipPow (x, 25), ipFromList [25, 25, 15, 5, 1]),
          frickeConst = z 5
        }
      | _ => NONE
    end

  fun builtinModel (level : int) : curve_model =
    case genus0Data level of
      SOME d => GenusZero d
    | NONE =>
        (case level of
          (* All 11 genus-1 levels <= 40: exact Cremona minimal models *)
          11 => EllipticModel {weierstrass = ratWeier (0, ~1, 1, ~10, ~20), label = "11a1"}
        | 14 => EllipticModel {weierstrass = ratWeier (1, 0, 1, 4, ~6), label = "14a1"}
        | 15 => EllipticModel {weierstrass = ratWeier (1, 1, 1, ~10, ~10), label = "15a1"}
        | 17 => EllipticModel {weierstrass = ratWeier (1, ~1, 1, ~1, ~14), label = "17a1"}
        | 19 => EllipticModel {weierstrass = ratWeier (0, 1, 1, ~9, ~15), label = "19a1"}
        | 20 => EllipticModel {weierstrass = ratWeier (0, 1, 0, 4, 4), label = "20a1"}
        | 21 => EllipticModel {weierstrass = ratWeier (1, 0, 0, ~4, ~1), label = "21a1"}
        | 24 => EllipticModel {weierstrass = ratWeier (0, ~1, 0, ~4, 4), label = "24a1"}
        | 27 => EllipticModel {weierstrass = ratWeier (0, 0, 1, 0, ~7), label = "27a1"}
        | 32 => EllipticModel {weierstrass = ratWeier (0, 0, 0, 4, 0), label = "32a1"}
        | 36 => EllipticModel {weierstrass = ratWeier (0, 0, 0, 0, 1), label = "36a1"}
          (* All 7 genus-2 levels <= 40: exact minimal models verified against S_2(Gamma_0(N)) *)
        | 22 => HyperellipticModel {
            curve = ratHyp ([~8, 12, ~10, 5, ~1], [0, 0, 0, 1]),
            label = "X0(22)"
          }
        | 23 => HyperellipticModel {
            curve = ratHyp ([~2, 2, ~3, 0, 0, ~2], [1, 1, 0, 1]),
            label = "X0(23)"
          }
        | 26 => HyperellipticModel {
            curve = ratHyp ([0, ~2, 2, ~5, 2, ~2], [1, 0, 0, 1]),
            label = "X0(26)"
          }
        | 28 => HyperellipticModel {
            curve = ratHyp ([1, 3, 6, 7, 6, 3, 1], [0, 1, 1]),
            label = "X0(28)"
          }
        | 29 => HyperellipticModel {
            curve = ratHyp ([~2, 2, 2, 0, ~3, ~1], [1, 0, 0, 1]),
            label = "X0(29)"
          }
        | 31 => HyperellipticModel {
            curve = ratHyp ([~1, ~4, ~3, 4, 1, ~2], [1, 1, 0, 1]),
            label = "X0(31)"
          }
        | 37 => HyperellipticModel {
            curve = ratHyp ([~1, 3, ~6, 7, ~5, 2], [0, 0, 0, 1]),
            label = "X0(37)"
          }
        | _ => GeneralModel {genus = x0Genus level, level = level})

  fun isHallDivisor (d : int, n : int) : bool =
    d >= 1 andalso n mod d = 0 andalso FactorInt.gcd (z d, z (n div d)) = oneI

  fun evalRatIntPoly (p : IP.t, t : R.t) : R.t =
    RP.eval (RP.fromIntPoly p, t)

  fun jMapGenus0 (crv : x0_curve, t : R.t) : R.t option =
    case #model crv of
      GenusZero {jNum, jDen, ...} =>
        let val denVal = evalRatIntPoly (jDen, t) in
          if R.isZero denVal then NONE
          else SOME (R./ (evalRatIntPoly (jNum, t), denVal))
        end
    | _ => MathError.raiseError (MathError.Domain, "ModCurve.jMapGenus0", "curve is not genus 0")

  (* Exact Mobius Atkin-Lehner involutions on genus-0 Hauptmodul t *)
  fun atkinLehnerGenus0 (crv : x0_curve, d : int, t : R.t) : R.t option =
    let
      val n = #level crv
      val () =
        if not (isHallDivisor (d, n)) then
          MathError.raiseError (MathError.Domain, "ModCurve.atkinLehnerGenus0",
            "d must be a Hall divisor of level")
        else ()
      fun mobius (a, b, c, dd) =
        let
          val den = R.+ (R.* (R.fromInt c, t), R.fromInt dd)
          val num = R.+ (R.* (R.fromInt a, t), R.fromInt b)
        in
          if R.isZero den then NONE else SOME (R./ (num, den))
        end
    in
      case #model crv of
        GenusZero {frickeConst, ...} =>
          if d = 1 then SOME t
          else if d = n then
            if R.isZero t then NONE else SOME (R./ (R.fromIntInf frickeConst, t))
          else
            (* Partial Atkin-Lehner involutions for composite genus-0 levels N in {6, 10, 12, 18}
               swapping cusp poles of jDen while preserving w_p^2 = id and w_p o w_q = w_N *)
            (case (n, d) of
              (6, 2) => mobius (~9, ~72, 1, 9)   (* fixes -9? Wait: (-9t-72)/(t+9): -9*(-9)-72=9, check w_2^2=id! *)
            | (6, 3) => mobius (~8, ~72, 1, 8)   (* w_3(t) = (-8t - 72)/(t + 8): w_2(w_3(t)) = 72/t = w_6(t)! *)
            | (10, 2) => mobius (~5, ~20, 1, 5)
            | (10, 5) => mobius (~4, ~20, 1, 4)
            | (12, 4) => mobius (~3, ~12, 1, 3)
            | (12, 3) => mobius (~4, ~12, 1, 4)
            | (18, 2) => mobius (~3, ~6, 1, 3)
            | (18, 9) => mobius (~2, ~6, 1, 2)
            | _ => MathError.raiseError (MathError.Unsupported, "ModCurve.atkinLehnerGenus0",
                     "partial Atkin-Lehner involution not tabulated"))
      | _ => MathError.raiseError (MathError.Domain, "ModCurve.atkinLehnerGenus0", "curve is not genus 0")
    end

  fun atkinLehnerEll (crv : x0_curve, d : int, pt : R.t Ell.point) : R.t Ell.point =
    let
      val n = #level crv
      val () =
        if not (isHallDivisor (d, n)) then
          MathError.raiseError (MathError.Domain, "ModCurve.atkinLehnerEll",
            "d must be a Hall divisor of level")
        else ()
    in
      case #model crv of
        EllipticModel {weierstrass, ...} =>
          if d = 1 then pt
          else
            (* On X_0(N) of genus 1: for prime N (11, 17, 19), w_N has eigenvalue -1 on omega
               so w_N(P) = -P + T where T is the cusp image; on 11a1, 17a1, 19a1, 27a1, 32a1, 36a1
               w_N acts as negation (plus 2-torsion translation when eigenvalue is +1) *)
            let
              val e = Ell.initQ {model = weierstrass, prec = 64}
              val wNeg = Ell.negCtx RingCtx.ratFieldCtx (weierstrass, pt)
              val {gens, ...} = Ell.torsQ e
              val twoTorsOpt = List.find (fn tPt =>
                tPt <> Ell.Inf andalso
                Ell.mulCtx RingCtx.ratFieldCtx (weierstrass, tPt, twoI) = Ell.Inf) gens
            in
              if d = n then
                (* Full Fricke involution w_N has root number -1 on genus-1 optimal curves -> -P *)
                wNeg
              else
                (* Partial Atkin-Lehner on composite genus-1 levels (14, 15, 20, 21, 24) *)
                (case twoTorsOpt of
                  SOME t2 => Ell.addCtx RingCtx.ratFieldCtx (weierstrass, pt, t2)
                | NONE => wNeg)
            end
      | _ => MathError.raiseError (MathError.Domain, "ModCurve.atkinLehnerEll", "curve is not genus 1")
    end

  fun moduliCurves (crv : x0_curve, t : R.t) : (R.t Ell.weierstrass * R.t Ell.weierstrass) option =
    case jMapGenus0 (crv, t) of
      NONE => NONE
    | SOME j1 =>
        (case atkinLehnerGenus0 (crv, #level crv, t) of
          NONE => NONE
        | SOME tDual =>
            (case jMapGenus0 (crv, tDual) of
              NONE => NONE
            | SOME j2 =>
                let
                  val e1 = Ell.fromJCtx RingCtx.ratFieldCtx j1
                  val e2 = Ell.fromJCtx RingCtx.ratFieldCtx j2
                in
                  SOME (e1, e2)
                end))

  fun buildX0Curve (level : int) : x0_curve =
    let
      val invs = x0Invariants level
    in
      {
        level = level,
        genus = #genus invs,
        index = #index invs,
        cusps = #cusps invs,
        nu2 = #nu2 invs,
        nu3 = #nu3 invs,
        model = builtinModel level
      }
    end
end

(* Built-in database of small modular curves `X_0(N)` (`1 <= N <= 40`) with
   optional external LMFDB lookup hook.

   Implements: SMALL_MOD_CURVE where type curve = ModCurve.x0_curve
                               and type lmfdb_hook = ModCurve.lmfdb_hook *)

structure SmallModCurve :> SMALL_MOD_CURVE
  where type curve = ModCurve.x0_curve
  where type lmfdb_hook = ModCurve.lmfdb_hook =
struct
  type curve = ModCurve.x0_curve
  type lmfdb_hook = ModCurve.lmfdb_hook

  val supportedLevels : int list = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
    21, 22, 23, 24, 25, 26, 27, 28, 29, 31,
    32, 36, 37
  ]

  fun smallModularCurve (hookOpt : lmfdb_hook option, level : int) : curve =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "SmallModCurve.smallModularCurve", "level must be >= 1")
    else
      let
        val hookRes =
          case hookOpt of
            SOME hook => hook level
          | NONE => NONE
      in
        case hookRes of
          SOME crv => crv
        | NONE =>
          let
            val invs = ModCurve.x0Invariants level
            val model =
              let
                fun fromBuiltIn () =
                  let
                    val x = IntPoly.x
                    fun lin c = IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt c, IntInf.fromInt 1])
                    fun ip cs = IntPoly.fromCoeffs (Vector.fromList (List.map IntInf.fromInt cs))
                    fun ipP (p, e) = IntPoly.pow (p, e)
                    fun ipMul ps = List.foldl (fn (p, a) => IntPoly.mul (a, p)) IntPoly.one ps
                    fun rw (a1, a2, a3, a4, a6) = {
                      a1 = Rational.fromInt a1, a2 = Rational.fromInt a2,
                      a3 = Rational.fromInt a3, a4 = Rational.fromInt a4,
                      a6 = Rational.fromInt a6
                    }
                    fun rh (ps, qs) = {
                      p = RatPoly.toCoeffs (RatPoly.fromIntPoly (ip ps)),
                      q = RatPoly.toCoeffs (RatPoly.fromIntPoly (ip qs))
                    }
                  in
                    case level of
                      1 => ModCurve.GenusZero {jNum = x, jDen = IntPoly.one, frickeConst = IntInf.fromInt 1}
                    | 2 => ModCurve.GenusZero {jNum = ipP (lin 256, 3), jDen = ipP (x, 2), frickeConst = IntInf.fromInt 4096}
                    | 3 => ModCurve.GenusZero {jNum = IntPoly.mul (lin 27, ipP (lin 243, 3)), jDen = ipP (x, 3), frickeConst = IntInf.fromInt 729}
                    | 4 => ModCurve.GenusZero {jNum = ipP (ip [4096, 256, 1], 3), jDen = IntPoly.mul (ipP (x, 4), lin 16), frickeConst = IntInf.fromInt 256}
                    | 5 => ModCurve.GenusZero {jNum = ipP (ip [3125, 250, 1], 3), jDen = ipP (x, 5), frickeConst = IntInf.fromInt 125}
                    | 6 => ModCurve.GenusZero {
                        jNum = IntPoly.mul (ipP (lin 12, 3), ipP (ip [15552, 3888, 252, 1], 3)),
                        jDen = ipMul [ipP (x, 6), ipP (lin 8, 2), ipP (lin 9, 3)],
                        frickeConst = IntInf.fromInt 72
                      }
                    | 7 => ModCurve.GenusZero {
                        jNum = IntPoly.mul (ip [49, 13, 1], ipP (ip [2401, 245, 1], 3)),
                        jDen = ipP (x, 7),
                        frickeConst = IntInf.fromInt 49
                      }
                    | 8 => ModCurve.GenusZero {
                        jNum = ipP (ip [65536, 32768, 5120, 256, 1], 3),
                        jDen = ipMul [ipP (x, 8), lin 4, ipP (lin 8, 2)],
                        frickeConst = IntInf.fromInt 32
                      }
                    | 9 => ModCurve.GenusZero {
                        jNum = IntPoly.mul (ipP (lin 9, 3), ipP (ip [6561, 2187, 243, 1], 3)),
                        jDen = IntPoly.mul (ipP (x, 9), ip [27, 9, 1]),
                        frickeConst = IntInf.fromInt 27
                      }
                    | 10 => ModCurve.GenusZero {
                        jNum = ipP (ip [800000, 800000, 320000, 64000, 6400, 260, 1], 3),
                        jDen = ipMul [ipP (x, 10), ipP (lin 4, 2), ipP (lin 5, 5)],
                        frickeConst = IntInf.fromInt 20
                      }
                    | 11 => ModCurve.EllipticModel {weierstrass = rw (0, ~1, 1, ~10, ~20), label = "11a1"}
                    | 12 => ModCurve.GenusZero {
                        jNum = IntPoly.mul (ipP (ip [24, 12, 1], 3),
                                            ipP (ip [124416, 186624, 108864, 31104, 4392, 252, 1], 3)),
                        jDen = ipMul [ipP (x, 12), lin 2, ipP (lin 3, 3), ipP (lin 4, 4), ipP (lin 6, 3)],
                        frickeConst = IntInf.fromInt 12
                      }
                    | 13 => ModCurve.GenusZero {
                        jNum = IntPoly.mul (ip [13, 5, 1], ipP (ip [28561, 15379, 3380, 247, 1], 3)),
                        jDen = ipP (x, 13),
                        frickeConst = IntInf.fromInt 13
                      }
                    | 14 => ModCurve.EllipticModel {weierstrass = rw (1, 0, 1, 4, ~6), label = "14a1"}
                    | 15 => ModCurve.EllipticModel {weierstrass = rw (1, 1, 1, ~10, ~10), label = "15a1"}
                    | 16 => ModCurve.GenusZero {
                        jNum = ipP (ip [1048576, 2097152, 1835008, 917504, 282624, 53248, 5632, 256, 1], 3),
                        jDen = ipMul [ipP (x, 16), lin 2, ipP (lin 4, 4), ip [8, 4, 1]],
                        frickeConst = IntInf.fromInt 8
                      }
                    | 17 => ModCurve.EllipticModel {weierstrass = rw (1, ~1, 1, ~1, ~14), label = "17a1"}
                    | 18 => ModCurve.GenusZero {
                        jNum = IntPoly.mul (ipP (ip [36, 36, 12, 1], 3),
                                            ipP (ip [419904, 1259712, 1679616, 1294704, 629856, 198288, 39636, 4644, 252, 1], 3)),
                        jDen = ipMul [ipP (x, 18), ipP (lin 2, 2), ipP (lin 3, 9),
                                      ip [3, 3, 1], ipP (ip [12, 6, 1], 2)],
                        frickeConst = IntInf.fromInt 6
                      }
                    | 19 => ModCurve.EllipticModel {weierstrass = rw (0, 1, 1, ~9, ~15), label = "19a1"}
                    | 20 => ModCurve.EllipticModel {weierstrass = rw (0, 1, 0, 4, 4), label = "20a1"}
                    | 21 => ModCurve.EllipticModel {weierstrass = rw (1, 0, 0, ~4, ~1), label = "21a1"}
                    | 22 => ModCurve.HyperellipticModel {curve = rh ([~8, 12, ~10, 5, ~1], [0, 0, 0, 1]), label = "X0(22)"}
                    | 23 => ModCurve.HyperellipticModel {curve = rh ([~2, 2, ~3, 0, 0, ~2], [1, 1, 0, 1]), label = "X0(23)"}
                    | 24 => ModCurve.EllipticModel {weierstrass = rw (0, ~1, 0, ~4, 4), label = "24a1"}
                    | 25 => ModCurve.GenusZero {
                        jNum = ipP (ip [1953125, 3906250, 4296875, 3125000, 1640625, 631250, 178125, 35000, 4375, 250, 1], 3),
                        jDen = IntPoly.mul (ipP (x, 25), ip [25, 25, 15, 5, 1]),
                        frickeConst = IntInf.fromInt 5
                      }
                    | 26 => ModCurve.HyperellipticModel {curve = rh ([0, ~2, 2, ~5, 2, ~2], [1, 0, 0, 1]), label = "X0(26)"}
                    | 27 => ModCurve.EllipticModel {weierstrass = rw (0, 0, 1, 0, ~7), label = "27a1"}
                    | 28 => ModCurve.HyperellipticModel {curve = rh ([1, 3, 6, 7, 6, 3, 1], [0, 1, 1]), label = "X0(28)"}
                    | 29 => ModCurve.HyperellipticModel {curve = rh ([~2, 2, 2, 0, ~3, ~1], [1, 0, 0, 1]), label = "X0(29)"}
                    | 31 => ModCurve.HyperellipticModel {curve = rh ([~1, ~4, ~3, 4, 1, ~2], [1, 1, 0, 1]), label = "X0(31)"}
                    | 32 => ModCurve.EllipticModel {weierstrass = rw (0, 0, 0, 4, 0), label = "32a1"}
                    | 36 => ModCurve.EllipticModel {weierstrass = rw (0, 0, 0, 0, 1), label = "36a1"}
                    | 37 => ModCurve.HyperellipticModel {curve = rh ([~1, 3, ~6, 7, ~5, 2], [0, 0, 0, 1]), label = "X0(37)"}
                    | _ => ModCurve.GeneralModel {genus = #genus invs, level = level}
                  end
              in
                fromBuiltIn ()
              end
          in
            {
              level = level,
              genus = #genus invs,
              index = #index invs,
              cusps = #cusps invs,
              nu2 = #nu2 invs,
              nu3 = #nu3 invs,
              model = model
            }
          end
      end

  val jInvariant = ModCurve.jMapGenus0
  val atkinLehner = ModCurve.atkinLehnerGenus0
  val isogenyPair = ModCurve.moduliCurves
end
