(* Real and complex polynomial zero finders: overflow-safe closed forms for
   degrees 2-4 (Kahan discriminant guard and Descartes resolvent) and
   Cauchy/Newton-polygon scaled Aberth-Ehrlich simultaneous iteration with
   Laguerre composite-deflation fallback and compensated Horner polishing. *)

(* Implements: POLY_ROOTS *)
structure PolyRoots :> POLY_ROOTS =
struct
  type poly_opts = {
    maxIter : int,
    tol : real
  }

  type root_cert = {
    root : Complex.t,
    residual : real,
    backwardError : real
  }

  type roots_result = {
    roots : Complex.t vector,
    certificates : root_cert vector,
    maxBackwardError : real,
    iterations : int,
    converged : bool
  }

  val defaultPolyOpts : poly_opts = {
    maxIter = 500,
    tol = 1.0e~14
  }

  val epsMach = FloatConst.machineEps

  (* ---- Validation and scaling helpers ---- *)

  fun checkFiniteReal (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, whereName, "non-finite real value")

  fun checkFiniteC (whereName : string, z : Complex.t) : Complex.t =
    if Complex.isFinite z then z
    else MathError.raiseError (MathError.Domain, whereName, "non-finite complex value")

  fun checkOpts (whereName : string, {maxIter, tol} : poly_opts) : unit =
    if maxIter < 1 orelse not (Real.isFinite tol) orelse tol < 0.0 then
      MathError.raiseError (MathError.Domain, whereName, "invalid polynomial root options")
    else ()

  fun scalePow2 (x : real, k : int) : real =
    if Real.== (x, 0.0) then 0.0
    else
      let
        val {man, exp} = Real.toManExp x
      in
        Real.fromManExp {man = man, exp = exp + k}
      end

  fun scalePow2C (z : Complex.t, k : int) : Complex.t =
    Complex.rect (scalePow2 (#re z, k), scalePow2 (#im z, k))

  fun cbrtReal (x : real) : real =
    if Real.== (x, 0.0) then 0.0
    else if x > 0.0 then Math.exp (Math.ln x / 3.0)
    else ~(Math.exp (Math.ln (~x) / 3.0))

  (* ---- Error-free compensated complex Horner evaluation ---- *)

  (* Compensated Horner on real polynomial cs[0..n] at complex z (|z| <= 1). *)
  fun compHornerReal (cs : RealVector.vector, z : Complex.t) : Complex.t =
    let
      val n = RealVector.length cs - 1
      val zr = #re z
      val zi = #im z
      fun loop (k, sr, er, si, ei) =
        if k > n then
          Complex.rect (sr + er, si + ei)
        else
          let
            (* (sr + i*si) * (zr + i*zi) = (sr*zr - si*zi) + i*(sr*zi + si*zr) *)
            val (p1, e1) = DotAcc.twoProd (sr, zr)
            val (p2, e2) = DotAcc.twoProd (si, zi)
            val (p3, e3) = DotAcc.twoProd (sr, zi)
            val (p4, e4) = DotAcc.twoProd (si, zr)
            val (dr, edr) = DotAcc.twoSum (p1, ~p2)
            val (di, edi) = DotAcc.twoSum (p3, p4)
            val ck = RealVector.sub (cs, k)
            val (nr, enr) = DotAcc.twoSum (dr, ck)
            val er' = (er * zr - ei * zi) + e1 - e2 + edr + enr
            val ei' = (er * zi + ei * zr) + e3 + e4 + edi
          in
            loop (k + 1, nr, er', di, ei')
          end
    in
      loop (1, RealVector.sub (cs, 0), 0.0, 0.0, 0.0)
    end

  (* Compensated Horner on complex polynomial cs[0..n] at complex z (|z| <= 1). *)
  fun compHornerComplex (cs : Complex.t vector, z : Complex.t) : Complex.t =
    let
      val n = Vector.length cs - 1
      val zr = #re z
      val zi = #im z
      val c0 = Vector.sub (cs, 0)
      fun loop (k, sr, er, si, ei) =
        if k > n then
          Complex.rect (sr + er, si + ei)
        else
          let
            val (p1, e1) = DotAcc.twoProd (sr, zr)
            val (p2, e2) = DotAcc.twoProd (si, zi)
            val (p3, e3) = DotAcc.twoProd (sr, zi)
            val (p4, e4) = DotAcc.twoProd (si, zr)
            val (dr, edr) = DotAcc.twoSum (p1, ~p2)
            val (di, edi) = DotAcc.twoSum (p3, p4)
            val ck = Vector.sub (cs, k)
            val (nr, enr) = DotAcc.twoSum (dr, #re ck)
            val (ni, eni) = DotAcc.twoSum (di, #im ck)
            val er' = (er * zr - ei * zi) + e1 - e2 + edr + enr
            val ei' = (er * zi + ei * zr) + e3 + e4 + edi + eni
          in
            loop (k + 1, nr, er', ni, ei')
          end
    in
      loop (1, #re c0, 0.0, #im c0, 0.0)
    end

  (* ---- Evaluation and backward error certificates ---- *)

  fun evalReal (coeffs : RealVector.vector, z : Complex.t) : Complex.t =
    let
      val m = RealVector.length coeffs
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, "PolyRoots.evalReal", "empty coefficient vector")
        else if not (RealVector.all Real.isFinite coeffs) then
          MathError.raiseError (MathError.Domain, "PolyRoots.evalReal", "non-finite coefficient")
        else ()
      val _ = checkFiniteC ("PolyRoots.evalReal", z)
      fun loop (k, acc) =
        if k >= m then acc
        else
          let
            val p = Complex.mul (acc, z)
          in
            loop (k + 1, Complex.rect (#re p + RealVector.sub (coeffs, k), #im p))
          end
    in
      loop (1, Complex.fromReal (RealVector.sub (coeffs, 0)))
    end

  fun evalComplex (coeffs : Complex.t vector, z : Complex.t) : Complex.t =
    let
      val m = Vector.length coeffs
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, "PolyRoots.evalComplex", "empty coefficient vector")
        else if not (Vector.all Complex.isFinite coeffs) then
          MathError.raiseError (MathError.Domain, "PolyRoots.evalComplex", "non-finite coefficient")
        else ()
      val _ = checkFiniteC ("PolyRoots.evalComplex", z)
      fun loop (k, acc) =
        if k >= m then acc
        else loop (k + 1, Complex.add (Complex.mul (acc, z), Vector.sub (coeffs, k)))
    in
      loop (1, Vector.sub (coeffs, 0))
    end

  (* Overflow-safe relative backward error for real polynomial using reversal for |z| > 1. *)
  fun backwardErrorRealRaw (coeffs : RealVector.vector, z : Complex.t) : real * real =
    let
      val m = RealVector.length coeffs
      val r = Complex.abs z
      (* Find max coeff exponent to scale safely *)
      fun maxAbs (k, best) =
        if k >= m then best
        else maxAbs (k + 1, Real.max (best, Real.abs (RealVector.sub (coeffs, k))))
      val cMax = maxAbs (0, 0.0)
    in
      if Real.== (cMax, 0.0) then (0.0, 0.0)
      else
        let
          val {exp = eMax, ...} = Real.toManExp cMax
          val s = ~eMax
        in
          if r <= 1.0 then
            let
              fun loop (k, acc, bnd) =
                if k >= m then (acc, bnd)
                else
                  let
                    val ck = scalePow2 (RealVector.sub (coeffs, k), s)
                    val p = Complex.mul (acc, z)
                  in
                    loop (k + 1, Complex.rect (#re p + ck, #im p), bnd * r + Real.abs ck)
                  end
              val c0 = scalePow2 (RealVector.sub (coeffs, 0), s)
              val (pv, bnd) = loop (1, Complex.fromReal c0, Real.abs c0)
              val pAbs = Complex.abs pv
              val resOrig = scalePow2 (pAbs, eMax)
              val bErr = if Real.== (bnd, 0.0) then 0.0 else pAbs / bnd
            in
              (resOrig, bErr)
            end
          else
            let
              val u = Complex.divide (Complex.one, z)
              val ur = Complex.abs u
              fun loopRev (k, acc, bnd) =
                if k < 0 then (acc, bnd)
                else
                  let
                    val ck = scalePow2 (RealVector.sub (coeffs, k), s)
                    val p = Complex.mul (acc, u)
                  in
                    loopRev (k - 1, Complex.rect (#re p + ck, #im p), bnd * ur + Real.abs ck)
                  end
              val cn = scalePow2 (RealVector.sub (coeffs, m - 1), s)
              val (qv, bnd) = loopRev (m - 2, Complex.fromReal cn, Real.abs cn)
              val qAbs = Complex.abs qv
              val bErr = if Real.== (bnd, 0.0) then 0.0 else qAbs / bnd
              (* Residual |p(z)| = |q(u)| * |z|^(m-1) * 2^eMax *)
              val resOrig =
                if Real.== (qAbs, 0.0) then 0.0
                else
                  let
                    val logRes = Math.ln qAbs + Real.fromInt (m - 1) * Math.ln r + Real.fromInt eMax * FloatConst.ln2
                  in
                    if logRes > 709.0 then FloatConst.maxFinite
                    else if logRes < ~745.0 then 0.0
                    else Math.exp logRes
                  end
            in
              (resOrig, bErr)
            end
        end
    end

  fun backwardErrorComplexRaw (coeffs : Complex.t vector, z : Complex.t) : real * real =
    let
      val m = Vector.length coeffs
      val r = Complex.abs z
      fun maxAbs (k, best) =
        if k >= m then best
        else maxAbs (k + 1, Real.max (best, Complex.abs (Vector.sub (coeffs, k))))
      val cMax = maxAbs (0, 0.0)
    in
      if Real.== (cMax, 0.0) then (0.0, 0.0)
      else
        let
          val {exp = eMax, ...} = Real.toManExp cMax
          val s = ~eMax
        in
          if r <= 1.0 then
            let
              fun loop (k, acc, bnd) =
                if k >= m then (acc, bnd)
                else
                  let
                    val ck = scalePow2C (Vector.sub (coeffs, k), s)
                    val acc' = Complex.add (Complex.mul (acc, z), ck)
                  in
                    loop (k + 1, acc', bnd * r + Complex.abs ck)
                  end
              val c0 = scalePow2C (Vector.sub (coeffs, 0), s)
              val (pv, bnd) = loop (1, c0, Complex.abs c0)
              val pAbs = Complex.abs pv
              val resOrig = scalePow2 (pAbs, eMax)
              val bErr = if Real.== (bnd, 0.0) then 0.0 else pAbs / bnd
            in
              (resOrig, bErr)
            end
          else
            let
              val u = Complex.divide (Complex.one, z)
              val ur = Complex.abs u
              fun loopRev (k, acc, bnd) =
                if k < 0 then (acc, bnd)
                else
                  let
                    val ck = scalePow2C (Vector.sub (coeffs, k), s)
                    val acc' = Complex.add (Complex.mul (acc, u), ck)
                  in
                    loopRev (k - 1, acc', bnd * ur + Complex.abs ck)
                  end
              val cn = scalePow2C (Vector.sub (coeffs, m - 1), s)
              val (qv, bnd) = loopRev (m - 2, cn, Complex.abs cn)
              val qAbs = Complex.abs qv
              val bErr = if Real.== (bnd, 0.0) then 0.0 else qAbs / bnd
              val resOrig =
                if Real.== (qAbs, 0.0) then 0.0
                else
                  let
                    val logRes = Math.ln qAbs + Real.fromInt (m - 1) * Math.ln r + Real.fromInt eMax * FloatConst.ln2
                  in
                    if logRes > 709.0 then FloatConst.maxFinite
                    else if logRes < ~745.0 then 0.0
                    else Math.exp logRes
                  end
            in
              (resOrig, bErr)
            end
        end
    end

  fun backwardErrorReal (coeffs : RealVector.vector, z : Complex.t) : real =
    let
      val m = RealVector.length coeffs
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, "PolyRoots.backwardErrorReal", "empty coefficient vector")
        else if not (RealVector.all Real.isFinite coeffs) then
          MathError.raiseError (MathError.Domain, "PolyRoots.backwardErrorReal", "non-finite coefficient")
        else ()
      val _ = checkFiniteC ("PolyRoots.backwardErrorReal", z)
    in
      #2 (backwardErrorRealRaw (coeffs, z))
    end

  fun backwardErrorComplex (coeffs : Complex.t vector, z : Complex.t) : real =
    let
      val m = Vector.length coeffs
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, "PolyRoots.backwardErrorComplex", "empty coefficient vector")
        else if not (Vector.all Complex.isFinite coeffs) then
          MathError.raiseError (MathError.Domain, "PolyRoots.backwardErrorComplex", "non-finite coefficient")
        else ()
      val _ = checkFiniteC ("PolyRoots.backwardErrorComplex", z)
    in
      #2 (backwardErrorComplexRaw (coeffs, z))
    end

  (* ---- Horner with derivative and bound (direct + reversal) ---- *)

  (* Evaluates P(z), P'(z), B(z), and Newton step P(z)/P'(z) overflow-safely for complex polynomial. *)
  fun hornerStepComplex (cs : Complex.t vector, z : Complex.t) : {newton : Complex.t, bErr : real, hasDeriv : bool} =
    let
      val n = Vector.length cs - 1
      val r = Complex.abs z
    in
      if r <= 1.0 then
        let
          val c0 = Vector.sub (cs, 0)
          fun loop (k, p, dp, bnd) =
            if k > n then (p, dp, bnd)
            else
              let
                val ck = Vector.sub (cs, k)
                val dp' = Complex.add (Complex.mul (dp, z), p)
                val p' = Complex.add (Complex.mul (p, z), ck)
                val bnd' = bnd * r + Complex.abs ck
              in
                loop (k + 1, p', dp', bnd')
              end
          val (p, dp, bnd) = loop (1, c0, Complex.zero, Complex.abs c0)
          val bErr = if Real.== (bnd, 0.0) then 0.0 else Complex.abs p / bnd
          val dpAbs = Complex.abs dp
        in
          if Real.== (dpAbs, 0.0) orelse not (Real.isFinite dpAbs) then
            {newton = Complex.zero, bErr = bErr, hasDeriv = false}
          else
            {newton = Complex.divide (p, dp), bErr = bErr, hasDeriv = true}
        end
      else
        let
          val u = Complex.divide (Complex.one, z)
          val ur = Complex.abs u
          val cn = Vector.sub (cs, n)
          fun loopRev (k, q, dq, bnd) =
            if k < 0 then (q, dq, bnd)
            else
              let
                val ck = Vector.sub (cs, k)
                val dq' = Complex.add (Complex.mul (dq, u), q)
                val q' = Complex.add (Complex.mul (q, u), ck)
                val bnd' = bnd * ur + Complex.abs ck
              in
                loopRev (k - 1, q', dq', bnd')
              end
          val (q, dq, bnd) = loopRev (n - 1, cn, Complex.zero, Complex.abs cn)
          val bErr = if Real.== (bnd, 0.0) then 0.0 else Complex.abs q / bnd
          (* P(z)/P'(z) = z * Q(u) / (n * Q(u) - u * Q'(u)) *)
          val denom = Complex.sub (Complex.scale (Real.fromInt n, q), Complex.mul (u, dq))
          val dAbs = Complex.abs denom
        in
          if Real.== (dAbs, 0.0) orelse not (Real.isFinite dAbs) then
            {newton = Complex.zero, bErr = bErr, hasDeriv = false}
          else
            {newton = Complex.mul (z, Complex.divide (q, denom)), bErr = bErr, hasDeriv = true}
        end
    end

  (* Compensated Newton step on complex polynomial (reversal-safe). *)
  fun compNewtonComplex (cs : Complex.t vector, csRev : Complex.t vector, z : Complex.t) : {newton : Complex.t, bErr : real, hasDeriv : bool} =
    let
      val n = Vector.length cs - 1
      val r = Complex.abs z
    in
      if r <= 1.0 then
        let
          val p = compHornerComplex (cs, z)
          val c0 = Vector.sub (cs, 0)
          fun loop (k, pv, dp, bnd) =
            if k > n then (dp, bnd)
            else
              let
                val ck = Vector.sub (cs, k)
                val dp' = Complex.add (Complex.mul (dp, z), pv)
                val pv' = Complex.add (Complex.mul (pv, z), ck)
                val bnd' = bnd * r + Complex.abs ck
              in
                loop (k + 1, pv', dp', bnd')
              end
          val (dp, bnd) = loop (1, c0, Complex.zero, Complex.abs c0)
          val bErr = if Real.== (bnd, 0.0) then 0.0 else Complex.abs p / bnd
          val dpAbs = Complex.abs dp
        in
          if Real.== (dpAbs, 0.0) orelse not (Real.isFinite dpAbs) then
            {newton = Complex.zero, bErr = bErr, hasDeriv = false}
          else
            {newton = Complex.divide (p, dp), bErr = bErr, hasDeriv = true}
        end
      else
        let
          val u = Complex.divide (Complex.one, z)
          val ur = Complex.abs u
          val q = compHornerComplex (csRev, u)
          val cn = Vector.sub (csRev, 0)
          fun loopRev (k, qv, dq, bnd) =
            if k > n then (dq, bnd)
            else
              let
                val ck = Vector.sub (csRev, k)
                val dq' = Complex.add (Complex.mul (dq, u), qv)
                val qv' = Complex.add (Complex.mul (qv, u), ck)
                val bnd' = bnd * ur + Complex.abs ck
              in
                loopRev (k + 1, qv', dq', bnd')
              end
          val (dq, bnd) = loopRev (1, cn, Complex.zero, Complex.abs cn)
          val bErr = if Real.== (bnd, 0.0) then 0.0 else Complex.abs q / bnd
          val denom = Complex.sub (Complex.scale (Real.fromInt n, q), Complex.mul (u, dq))
          val dAbs = Complex.abs denom
        in
          if Real.== (dAbs, 0.0) orelse not (Real.isFinite dAbs) then
            {newton = Complex.zero, bErr = bErr, hasDeriv = false}
          else
            {newton = Complex.mul (z, Complex.divide (q, denom)), bErr = bErr, hasDeriv = true}
        end
    end

  (* ---- Closed-form overflow-safe quadratic, cubic, and quartic solvers ---- *)

  fun polishSmallReal (cs : RealVector.vector, roots : Complex.t array, sweeps : int) : unit =
    let
      val n = Array.length roots
      val ccs = Vector.tabulate (RealVector.length cs, fn k => Complex.fromReal (RealVector.sub (cs, k)))
      val ccsRev = Vector.tabulate (RealVector.length cs, fn k =>
        Complex.fromReal (RealVector.sub (cs, RealVector.length cs - 1 - k)))
      fun sweep iter =
        if iter >= sweeps then ()
        else
          let
            fun eachRoot i =
              if i >= n then ()
              else
                let
                  val zi = Array.sub (roots, i)
                  val {newton, bErr, hasDeriv} = compNewtonComplex (ccs, ccsRev, zi)
                in
                  if hasDeriv andalso bErr > 2.0 * epsMach then
                    let
                      fun repSum (j, acc) =
                        if j >= n then acc
                        else if j = i then repSum (j + 1, acc)
                        else
                          let
                            val diff = Complex.sub (zi, Array.sub (roots, j))
                          in
                            if Complex.abs diff <= 1.0e~300 then repSum (j + 1, acc)
                            else repSum (j + 1, Complex.add (acc, Complex.divide (Complex.one, diff)))
                          end
                      val s = repSum (0, Complex.zero)
                      val denom = Complex.sub (Complex.one, Complex.mul (newton, s))
                      val delta =
                        if Complex.abs denom > 1.0e~30 then Complex.divide (newton, denom)
                        else newton
                      val zNew = Complex.sub (zi, delta)
                    in
                      if Complex.isFinite zNew then
                        let
                          val {bErr = bErrNew, ...} = compNewtonComplex (ccs, ccsRev, zNew)
                        in
                          if bErrNew <= bErr orelse bErrNew <= 4.0 * epsMach then
                            Array.update (roots, i, zNew)
                          else ()
                        end
                      else ();
                      eachRoot (i + 1)
                    end
                  else
                    eachRoot (i + 1)
                end
          in
            eachRoot 0;
            sweep (iter + 1)
          end
    in
      sweep 0
    end

  fun solveQuadratic (a : real, b : real, c : real) : Complex.t * Complex.t =
    let
      val _ = checkFiniteReal ("PolyRoots.solveQuadratic", a)
      val _ = checkFiniteReal ("PolyRoots.solveQuadratic", b)
      val _ = checkFiniteReal ("PolyRoots.solveQuadratic", c)
      val () =
        if Real.== (a, 0.0) then
          MathError.raiseError (MathError.Domain, "PolyRoots.solveQuadratic", "leading coefficient a must be nonzero")
        else ()
      val maxC = Real.max (Real.abs a, Real.max (Real.abs b, Real.abs c))
      val {exp = eMax, ...} = Real.toManExp maxC
      val a' = scalePow2 (a, ~eMax)
      val b' = scalePow2 (b, ~eMax)
      val c' = scalePow2 (c, ~eMax)
    in
      if Real.== (c', 0.0) then
        (Complex.zero, Complex.fromReal (~b' / a'))
      else
        let
          (* Kahan compensated discriminant: b'^2 - 4*a'*c' *)
          val (bbHi, bbLo) = DotAcc.twoProd (b', b')
          val (acHi, acLo) = DotAcc.twoProd (4.0 * a', c')
          val (dHi, dLo) = DotAcc.twoSum (bbHi, ~acHi)
          val disc = dHi + (dLo + (bbLo - acLo))
        in
          if disc >= 0.0 then
            let
              val sd = Math.sqrt disc
              val q = ~0.5 * (b' + (if b' >= 0.0 then sd else ~sd))
            in
              if Real.== (q, 0.0) then
                (Complex.zero, Complex.zero)
              else
                (Complex.fromReal (q / a'), Complex.fromReal (c' / q))
            end
          else
            let
              val re = ~b' / (2.0 * a')
              val im = Math.sqrt (~disc) / (2.0 * a')
            in
              (Complex.rect (re, im), Complex.rect (re, ~im))
            end
        end
    end

  fun pow2ScaleMonicReal (coeffs : RealVector.vector) : int * RealVector.vector =
    let
      val n = RealVector.length coeffs - 1
      val a0 = RealVector.sub (coeffs, 0)
      val {man = m0, exp = e0} = Real.toManExp a0
      fun findShift (k, bestS) =
        if k > n then bestS
        else
          let
            val ak = RealVector.sub (coeffs, k)
          in
            if Real.== (ak, 0.0) then findShift (k + 1, bestS)
            else
              let
                val {exp = ek, ...} = Real.toManExp ak
                val ratio = Real.fromInt (ek - e0) / Real.fromInt k
                val sk = Real.ceil ratio
              in
                findShift (k + 1, Int.max (bestS, sk))
              end
          end
      val s = findShift (1, ~100000)
      val s' = if s = ~100000 then 0 else s
      val monic = RealVector.tabulate (n + 1, fn k =>
        if k = 0 then 1.0
        else
          let
            val ak = RealVector.sub (coeffs, k)
          in
            if Real.== (ak, 0.0) then 0.0
            else
              let
                val {man = mk, exp = ek} = Real.toManExp ak
                val newExp = ek - e0 - k * s'
              in
                if newExp < ~1074 then 0.0
                else Real.fromManExp {man = mk / m0, exp = newExp}
              end
          end)
    in
      (s', monic)
    end

  fun polishRealRootCubic (p : real, q : real, r : real, x0 : real) : real =
    let
      val cs = RealVector.fromList [1.0, p, q, r]
      fun loop (iter, x) =
        if iter >= 20 then x
        else
          let
            val fx = #re (compHornerReal (cs, Complex.fromReal x))
            val dfx = (3.0 * x + 2.0 * p) * x + q
            val d2fx = 6.0 * x + 2.0 * p
          in
            if Real.== (fx, 0.0) then x
            else if Real.abs dfx <= 1.0e~300 then x
            else
              let
                val denom = dfx * dfx - 0.5 * fx * d2fx
                val step =
                  if Real.abs denom > 0.1 * dfx * dfx then (fx * dfx) / denom
                  else fx / dfx
                val xNew = x - step
              in
                if not (Real.isFinite xNew) then x
                else if Real.abs step <= 2.0 * epsMach * Real.max (1.0, Real.abs xNew) then xNew
                else loop (iter + 1, xNew)
              end
          end
    in
      loop (0, x0)
    end

  fun solveCubic (a : real, b : real, c : real, d : real) : Complex.t * Complex.t * Complex.t =
    let
      val _ = checkFiniteReal ("PolyRoots.solveCubic", a)
      val _ = checkFiniteReal ("PolyRoots.solveCubic", b)
      val _ = checkFiniteReal ("PolyRoots.solveCubic", c)
      val _ = checkFiniteReal ("PolyRoots.solveCubic", d)
      val () =
        if Real.== (a, 0.0) then
          MathError.raiseError (MathError.Domain, "PolyRoots.solveCubic", "leading coefficient a must be nonzero")
        else ()
    in
      if Real.== (d, 0.0) then
        let val (r1, r2) = solveQuadratic (a, b, c)
        in (Complex.zero, r1, r2) end
      else
        let
          val (s, monic) = pow2ScaleMonicReal (RealVector.fromList [a, b, c, d])
          val p = RealVector.sub (monic, 1)
          val q = RealVector.sub (monic, 2)
          val r = RealVector.sub (monic, 3)
          (* Depressed cubic t^3 + u*t + v = 0, w = t - p/3 *)
          val p3 = p / 3.0
          val (ppHi, ppLo) = DotAcc.twoProd (p, p)
          val u = (q - ppHi / 3.0) - ppLo / 3.0
          val u3 = u / 3.0
          val v = ((2.0 * p * p * p - 9.0 * p * q) + 27.0 * r) / 27.0
          val v2 = 0.5 * v
          val (v2Hi, v2Lo) = DotAcc.twoProd (v2, v2)
          val u3sq = u3 * u3
          val (u3Hi, u3Lo) = DotAcc.twoProd (u3sq, u3)
          val (discHi, discLo) = DotAcc.twoSum (v2Hi, u3Hi)
          val disc = discHi + (discLo + v2Lo + u3Lo)
          val w1Init =
            if disc >= 0.0 then
              let
                val sd = Math.sqrt disc
                val aa =
                  if v2 >= 0.0 then ~(cbrtReal (v2 + sd))
                  else cbrtReal (~v2 + sd)
                val bb = if Real.== (aa, 0.0) then 0.0 else ~u3 / aa
              in
                (aa + bb) - p3
              end
            else if u3 >= 0.0 then
              ~p3
            else
              let
                val rad = Math.sqrt (~u3)
                val denom = rad * rad * rad
                val cosT = Real.max (~1.0, Real.min (1.0, ~v2 / denom))
                val theta = Math.acos cosT
                val twoPi3 = FloatConst.twoPi / 3.0
                val x0 = 2.0 * rad * Math.cos (theta / 3.0) - p3
                val x1 = 2.0 * rad * Math.cos ((theta + FloatConst.twoPi) / 3.0) - p3
                val x2 = 2.0 * rad * Math.cos ((theta + 2.0 * FloatConst.twoPi) / 3.0) - p3
                val ax0 = Real.abs x0
                val ax1 = Real.abs x1
                val ax2 = Real.abs x2
              in
                if ax0 >= ax1 andalso ax0 >= ax2 then x0
                else if ax1 >= ax2 then x1
                else x2
              end
          val w1 = polishRealRootCubic (p, q, r, w1Init)
          (* Choose backward-stable deflation (forward vs backward) *)
          val bFwd = p + w1
          val cFwd = q + w1 * bFwd
          val errFwd = Real.abs (r + w1 * cFwd)
          val (b1, c1) =
            if Real.abs w1 > 1.0 then
              let
                val cBwd = ~r / w1
                val bBwd = (cBwd - q) / w1
                val errBwd = Real.abs (bBwd - p - w1)
              in
                if errBwd < errFwd then (bBwd, cBwd) else (bFwd, cFwd)
              end
            else
              (bFwd, cFwd)
          val (w2, w3) = solveQuadratic (1.0, b1, c1)
          val arr = Array.fromList [Complex.fromReal w1, w2, w3]
          val () = polishSmallReal (monic, arr, 6)
          val z1 = scalePow2C (Array.sub (arr, 0), s)
          val z2 = scalePow2C (Array.sub (arr, 1), s)
          val z3 = scalePow2C (Array.sub (arr, 2), s)
        in
          (z1, z2, z3)
        end
    end

  fun solveQuartic (a : real, b : real, c : real, d : real, e : real) : Complex.t * Complex.t * Complex.t * Complex.t =
    let
      val _ = checkFiniteReal ("PolyRoots.solveQuartic", a)
      val _ = checkFiniteReal ("PolyRoots.solveQuartic", b)
      val _ = checkFiniteReal ("PolyRoots.solveQuartic", c)
      val _ = checkFiniteReal ("PolyRoots.solveQuartic", d)
      val _ = checkFiniteReal ("PolyRoots.solveQuartic", e)
      val () =
        if Real.== (a, 0.0) then
          MathError.raiseError (MathError.Domain, "PolyRoots.solveQuartic", "leading coefficient a must be nonzero")
        else ()
    in
      if Real.== (e, 0.0) then
        let val (r1, r2, r3) = solveCubic (a, b, c, d)
        in (Complex.zero, r1, r2, r3) end
      else
        let
          val (s, monic) = pow2ScaleMonicReal (RealVector.fromList [a, b, c, d, e])
          val p = RealVector.sub (monic, 1)
          val q = RealVector.sub (monic, 2)
          val r = RealVector.sub (monic, 3)
          val t0 = RealVector.sub (monic, 4)
          val p4 = 0.25 * p
          val p2 = p * p
          (* Depressed quartic y^4 + alpha*y^2 + beta*y + gamma = 0, w = y - p/4 *)
          val alpha = q - 0.375 * p2
          val beta = r - 0.5 * p * q + 0.125 * p2 * p
          val gamma = t0 - p4 * r + 0.0625 * p2 * q - (3.0 / 256.0) * p2 * p2
          val (y1, y2, y3, y4) =
            if Real.abs beta <= 1.0e~14 * (1.0 + Real.abs alpha + Real.abs gamma) then
              let
                val (u1, u2) = solveQuadratic (1.0, alpha, gamma)
                val s1 = Complex.sqrt u1
                val s2 = Complex.sqrt u2
              in
                (s1, Complex.neg s1, s2, Complex.neg s2)
              end
            else
              let
                (* Descartes resolvent: u^3 + 2*alpha*u^2 + (alpha^2 - 4*gamma)*u - beta^2 = 0 *)
                val (u1, u2, u3) = solveCubic (1.0, 2.0 * alpha, alpha * alpha - 4.0 * gamma, ~(beta * beta))
                fun pickPos (best, z) =
                  if Real.abs (#im z) <= 1.0e~9 * Real.max (1.0, Real.abs (#re z)) andalso #re z > best then
                    #re z
                  else best
                val uPos = pickPos (pickPos (pickPos (0.0, u1), u2), u3)
                val uVal =
                  if uPos > 0.0 then uPos
                  else Real.max (1.0e~15, Real.max (#re u1, Real.max (#re u2, #re u3)))
                val k = Math.sqrt uVal
                val s1 = 0.5 * (alpha + uVal)
                val s2 = 0.5 * beta / k
                val (mCoeff, nCoeff) =
                  if (s1 >= 0.0 andalso s2 >= 0.0) orelse (s1 < 0.0 andalso s2 < 0.0) then
                    let
                      val nn = s1 + s2
                      val mm = if Real.abs nn > 1.0e~15 then gamma / nn else s1 - s2
                    in (mm, nn) end
                  else
                    let
                      val mm = s1 - s2
                      val nn = if Real.abs mm > 1.0e~15 then gamma / mm else s1 + s2
                    in (mm, nn) end
                val (q1, q2) = solveQuadratic (1.0, k, mCoeff)
                val (q3, q4) = solveQuadratic (1.0, ~k, nCoeff)
              in
                (q1, q2, q3, q4)
              end
          val shift = Complex.fromReal (~p4)
          val arr = Array.fromList [
            Complex.add (y1, shift),
            Complex.add (y2, shift),
            Complex.add (y3, shift),
            Complex.add (y4, shift)
          ]
          val () = polishSmallReal (monic, arr, 10)
          val z1 = scalePow2C (Array.sub (arr, 0), s)
          val z2 = scalePow2C (Array.sub (arr, 1), s)
          val z3 = scalePow2C (Array.sub (arr, 2), s)
          val z4 = scalePow2C (Array.sub (arr, 3), s)
        in
          (z1, z2, z3, z4)
        end
    end

  (* ---- Bini Newton-polygon upper convex hull initialization ---- *)

  fun initAberthGuesses (cs : Complex.t vector) : Complex.t array =
    let
      val n = Vector.length cs - 1
      (* Points (k, ln |c_{n-k}|) for ascending k = 0..n with |c_{n-k}| > 0 *)
      fun collect (k, acc) =
        if k > n then List.rev acc
        else
          let val mag = Complex.abs (Vector.sub (cs, n - k))
          in
            if mag > 0.0 then collect (k + 1, (k, Math.ln mag) :: acc)
            else collect (k + 1, acc)
          end
      val pts = collect (0, [])
      (* Upper convex hull via Andrew monotone chain *)
      fun cross ((x1, y1), (x2, y2), (x3, y3)) =
        Real.fromInt (x2 - x1) * (y3 - y1) - (y2 - y1) * Real.fromInt (x3 - x1)
      fun addPt (p, hull) =
        case hull of
          p2 :: p1 :: rest =>
            if cross (p1, p2, p) >= 0.0 then addPt (p, p1 :: rest)
            else p :: hull
        | _ => p :: hull
      val hull = List.rev (List.foldl addPt [] pts)
      val guesses = Array.array (n, Complex.zero)
      val idxRef = ref 0
      fun placeEdges (edges, edgeNum) =
        case edges of
          (k1, y1) :: (k2, y2) :: rest =>
            let
              val deg = k2 - k1
              val logR = (y1 - y2) / Real.fromInt deg
              val r =
                if logR > 340.0 then 1.0e147
                else if logR < ~340.0 then 1.0e~147
                else Math.exp logR
              val phase0 = 0.1234567 + 0.7131 * Real.fromInt edgeNum
              fun place j =
                if j >= deg then ()
                else
                  let
                    val ang = phase0 + FloatConst.twoPi * Real.fromInt j / Real.fromInt deg
                    val idx = !idxRef
                  in
                    Array.update (guesses, idx, Complex.polar (r, ang));
                    idxRef := idx + 1;
                    place (j + 1)
                  end
            in
              place 0;
              placeEdges ((k2, y2) :: rest, edgeNum + 1)
            end
        | _ => ()
      val () = placeEdges (hull, 0)
    in
      guesses
    end

  (* ---- Laguerre composite-deflation fallback for stubborn roots ---- *)

  fun laguerreComposite (cs : Complex.t vector, roots : Complex.t array, targetIdx : int, maxSteps : int) : unit =
    let
      val n = Vector.length cs - 1
      fun evalP012 (z : Complex.t) =
        let
          val c0 = Vector.sub (cs, 0)
          fun loop (k, p, dp, d2p) =
            if k > n then (p, dp, Complex.scale (2.0, d2p))
            else
              let
                val ck = Vector.sub (cs, k)
                val d2p' = Complex.add (Complex.mul (d2p, z), dp)
                val dp' = Complex.add (Complex.mul (dp, z), p)
                val p' = Complex.add (Complex.mul (p, z), ck)
              in
                loop (k + 1, p', dp', d2p')
              end
        in
          loop (1, c0, Complex.zero, Complex.zero)
        end
      fun step (iter, z) =
        if iter >= maxSteps then Array.update (roots, targetIdx, z)
        else if Complex.abs z > 1.0e60 then Array.update (roots, targetIdx, z)
        else
          let
            val (p, dp, d2p) = evalP012 z
            val pAbs = Complex.abs p
          in
            if Real.== (pAbs, 0.0) orelse not (Real.isFinite pAbs) then
              Array.update (roots, targetIdx, z)
            else
              let
                val g0 = Complex.divide (dp, p)
                val h0 = Complex.sub (Complex.mul (g0, g0), Complex.divide (d2p, p))
                (* Maehly composite deflation over all other roots *)
                fun deflate (j, gAcc, hAcc) =
                  if j >= n then (gAcc, hAcc)
                  else if j = targetIdx then deflate (j + 1, gAcc, hAcc)
                  else
                    let
                      val diff = Complex.sub (z, Array.sub (roots, j))
                    in
                      if Complex.abs diff <= 1.0e~14 * Real.max (1.0, Complex.abs z) then
                        deflate (j + 1, gAcc, hAcc)
                      else
                        let
                          val inv = Complex.divide (Complex.one, diff)
                          val inv2 = Complex.mul (inv, inv)
                        in
                          deflate (j + 1, Complex.sub (gAcc, inv), Complex.sub (hAcc, inv2))
                        end
                    end
                val (g, h) = deflate (0, g0, h0)
                val fnReal = Real.fromInt n
                val disc = Complex.scale (fnReal - 1.0, Complex.sub (Complex.scale (fnReal, h), Complex.mul (g, g)))
                val sq = Complex.sqrt disc
                val d1 = Complex.add (g, sq)
                val d2 = Complex.sub (g, sq)
                val denom = if Complex.abs d1 >= Complex.abs d2 then d1 else d2
              in
                if Complex.abs denom <= 1.0e~300 then
                  Array.update (roots, targetIdx, z)
                else
                  let
                    val delta = Complex.divide (Complex.fromReal fnReal, denom)
                    val zNew = Complex.sub (z, delta)
                  in
                    if not (Complex.isFinite zNew) then
                      Array.update (roots, targetIdx, z)
                    else if Complex.abs delta <= 4.0 * epsMach * Real.max (1.0, Complex.abs zNew) then
                      Array.update (roots, targetIdx, zNew)
                    else
                      step (iter + 1, zNew)
                  end
              end
          end
    in
      step (0, Array.sub (roots, targetIdx))
    end

  (* ---- Core general-degree Aberth-Ehrlich + Laguerre + compensated polish ---- *)

  fun scaleComplexPoly (cs : Complex.t vector) : int * Complex.t vector =
    let
      val n = Vector.length cs - 1
      val m0 = Complex.abs (Vector.sub (cs, 0))
      val mn = Complex.abs (Vector.sub (cs, n))
      val {exp = e0, ...} = Real.toManExp m0
      val {exp = en, ...} = Real.toManExp mn
      val s = Real.round (Real.fromInt (en - e0) / Real.fromInt n)
      (* Compute max exponent after variable shift z = 2^s * w *)
      fun findMaxExp (k, best) =
        if k > n then best
        else
          let val mag = Complex.abs (Vector.sub (cs, k))
          in
            if Real.== (mag, 0.0) then findMaxExp (k + 1, best)
            else
              let
                val {exp = ek, ...} = Real.toManExp mag
                val shifted = ek + (n - k) * s
              in
                findMaxExp (k + 1, Int.max (best, shifted))
              end
          end
      val maxE = findMaxExp (0, ~1000000)
      val scaled = Vector.tabulate (n + 1, fn k =>
        let
          val ck = Vector.sub (cs, k)
          val shift = (n - k) * s - maxE
        in
          if shift < ~1074 then Complex.zero
          else scalePow2C (ck, shift)
        end)
    in
      (s, scaled)
    end

  fun solveComplexReduced (opts : poly_opts, cs : Complex.t vector, isRealPoly : bool) : Complex.t vector * int * bool =
    let
      val n = Vector.length cs - 1
      val {maxIter, tol} = opts
      val (varShift, scaled) = scaleComplexPoly cs
      val scaledRev = Vector.tabulate (n + 1, fn k => Vector.sub (scaled, n - k))
      val roots = initAberthGuesses scaled
      val doneArr = Array.array (n, false)
      val effTol = Real.max (tol, 8.0 * epsMach)
      (* Work-budget guard for extreme degree (e.g. degree-1000 bomb in 16 MiB) *)
      val effMaxIter =
        if n <= 200 then maxIter
        else Int.min (maxIter, Int.max (6, 2000000 div (n * n)))

      fun aberthSweeps (iter, limit, useComp) =
        if iter >= limit then (iter, false)
        else
          let
            val allConv = ref true
            fun eachRoot i =
              if i >= n then ()
              else if not useComp andalso Array.sub (doneArr, i) then
                eachRoot (i + 1)
              else
                let
                  val zi = Array.sub (roots, i)
                  val {newton, bErr, hasDeriv} =
                    if useComp then compNewtonComplex (scaled, scaledRev, zi)
                    else hornerStepComplex (scaled, zi)
                in
                  if not useComp andalso bErr <= effTol then
                    (Array.update (doneArr, i, true);
                     eachRoot (i + 1))
                  else
                    let
                      val _ = if not useComp then allConv := false else ()
                    in
                      if not hasDeriv then
                        (* Small deterministic perturbation to escape critical point *)
                        let
                          val ang = 0.37 * Real.fromInt (iter + 1) + 1.13 * Real.fromInt i
                          val epsP = 1.0e~7 * Real.max (1.0, Complex.abs zi)
                          val zPert = Complex.add (zi, Complex.polar (epsP, ang))
                        in
                          Array.update (roots, i, zPert);
                          eachRoot (i + 1)
                        end
                      else
                        let
                          fun repSum (j, acc) =
                            if j >= n then acc
                            else if j = i then repSum (j + 1, acc)
                            else
                              let
                                val diff = Complex.sub (zi, Array.sub (roots, j))
                                val dAbs = Complex.abs diff
                              in
                                if dAbs <= 1.0e~300 then repSum (j + 1, acc)
                                else repSum (j + 1, Complex.add (acc, Complex.divide (Complex.one, diff)))
                              end
                          val s = repSum (0, Complex.zero)
                          val denom = Complex.sub (Complex.one, Complex.mul (newton, s))
                          val delta =
                            if Complex.abs denom <= 1.0e~30 then newton
                            else Complex.divide (newton, denom)
                          val zNew = Complex.sub (zi, delta)
                        in
                          if Complex.isFinite zNew then
                            if useComp then
                              let
                                val {bErr = bNew, ...} = compNewtonComplex (scaled, scaledRev, zNew)
                              in
                                if bNew <= bErr then Array.update (roots, i, zNew) else ()
                              end
                            else
                              (Array.update (roots, i, zNew);
                               if Complex.abs delta <= 2.0 * epsMach * Real.max (1.0, Complex.abs zNew) then
                                 let val {bErr = bNew, ...} = hornerStepComplex (scaled, zNew)
                                 in if bNew <= effTol then Array.update (doneArr, i, true) else () end
                               else ())
                          else ();
                          eachRoot (i + 1)
                        end
                    end
                end
            val () = eachRoot 0
          in
            if not useComp andalso !allConv then (iter + 1, true)
            else aberthSweeps (iter + 1, limit, useComp)
          end

      val (iters1, conv1) = aberthSweeps (0, effMaxIter, false)

      (* Laguerre composite-deflation fallback if any roots remain unconverged and n <= 200 *)
      val (iters2, conv2) =
        if conv1 orelse n > 200 then (iters1, conv1)
        else
          let
            fun runLag i =
              if i >= n then ()
              else
                (if not (Array.sub (doneArr, i)) then
                   laguerreComposite (scaled, roots, i, 40)
                 else ();
                 runLag (i + 1))
            val () = runLag 0
            val () = Array.modify (fn _ => false) doneArr
            val (itExtra, c2) = aberthSweeps (0, Int.min (60, effMaxIter), false)
          in
            (iters1 + itExtra, c2)
          end

      (* Final compensated-Horner Aberth polish sweeps for moderate degrees *)
      val () =
        if n <= 128 then
          ignore (aberthSweeps (0, 6, true))
        else ()

      (* Rescale back z = 2^varShift * w *)
      val outArr = Array.tabulate (n, fn i => scalePow2C (Array.sub (roots, i), varShift))

      (* For real polynomials, snap clearly isolated near-real roots if real part matches or improves residual *)
      val () =
        if isRealPoly then
          let
            val realCoeffs = RealVector.tabulate (n + 1, fn k => #re (Vector.sub (cs, k)))
            fun snap i =
              if i >= n then ()
              else
                let
                  val z = Array.sub (outArr, i)
                  val re = #re z
                  val im = #im z
                in
                  if not (Real.== (im, 0.0)) andalso Real.abs im <= 1.0e~11 * Real.max (1.0, Real.abs re) then
                    let
                      val (_, bOrig) = backwardErrorRealRaw (realCoeffs, z)
                      val zReal = Complex.fromReal re
                      val (_, bReal) = backwardErrorRealRaw (realCoeffs, zReal)
                    in
                      if bReal <= Real.max (4.0 * bOrig, 32.0 * epsMach) then
                        Array.update (outArr, i, zReal)
                      else ()
                    end
                  else ();
                  snap (i + 1)
                end
          in
            snap 0
          end
        else ()

      (* Verify convergence criterion across all roots on scaled polynomial *)
      val finalConv =
        conv2 orelse
        let
          fun checkAll i =
            if i >= n then true
            else
              let
                val (_, bErr) = backwardErrorComplexRaw (cs, Array.sub (outArr, i))
              in
                bErr <= Real.max (tol, 1.0e~10) andalso checkAll (i + 1)
              end
        in
          checkAll 0
        end
    in
      (Array.vector outArr, iters2, finalConv)
    end

  (* Deterministic sort: ascending real part, then ascending imaginary part. *)
  fun sortRoots (rs : Complex.t vector) : Complex.t vector =
    let
      val n = Vector.length rs
      val arr = Array.tabulate (n, fn i => Vector.sub (rs, i))
      fun less (a : Complex.t, b : Complex.t) : bool =
        if Real.abs (#re a - #re b) > 1.0e~12 * Real.max (1.0, Real.max (Real.abs (#re a), Real.abs (#re b))) then
          #re a < #re b
        else if #re a < #re b andalso Real.== (#im a, #im b) then
          true
        else
          #im a < #im b
      fun insertionSort i =
        if i >= n then ()
        else
          let
            val key = Array.sub (arr, i)
            fun shift j =
              if j < 0 then Array.update (arr, 0, key)
              else
                let val aj = Array.sub (arr, j)
                in
                  if less (key, aj) then
                    (Array.update (arr, j + 1, aj); shift (j - 1))
                  else
                    Array.update (arr, j + 1, key)
                end
          in
            shift (i - 1);
            insertionSort (i + 1)
          end
      val () = insertionSort 1
    in
      Array.vector arr
    end

  (* ---- Public general root finders ---- *)

  fun rootsRealWith (opts : poly_opts) (coeffs : RealVector.vector) : roots_result =
    let
      val () = checkOpts ("PolyRoots.rootsRealWith", opts)
      val m = RealVector.length coeffs
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, "PolyRoots.rootsRealWith", "empty coefficient vector")
        else if not (RealVector.all Real.isFinite coeffs) then
          MathError.raiseError (MathError.Domain, "PolyRoots.rootsRealWith", "non-finite coefficient")
        else ()
      fun firstNonZero i =
        if i >= m then m
        else if Real.== (RealVector.sub (coeffs, i), 0.0) then firstNonZero (i + 1)
        else i
      val startIdx = firstNonZero 0
    in
      if startIdx >= m then
        MathError.raiseError (MathError.Domain, "PolyRoots.rootsRealWith", "identically zero polynomial")
      else if startIdx = m - 1 then
        {roots = Vector.fromList [],
         certificates = Vector.fromList [],
         maxBackwardError = 0.0,
         iterations = 0,
         converged = true}
      else
        let
          fun lastNonZero i =
            if i <= startIdx then startIdx
            else if Real.== (RealVector.sub (coeffs, i), 0.0) then lastNonZero (i - 1)
            else i
          val endIdx = lastNonZero (m - 1)
          val zeroMult = (m - 1) - endIdx
          val degRed = endIdx - startIdx
          val (redRoots, iters, conv) =
            if degRed = 0 then
              (Vector.fromList [], 0, true)
            else if degRed = 1 then
              let
                val a0 = RealVector.sub (coeffs, startIdx)
                val a1 = RealVector.sub (coeffs, startIdx + 1)
              in
                (Vector.fromList [Complex.fromReal (~a1 / a0)], 0, true)
              end
            else if degRed = 2 then
              let
                val (r1, r2) = solveQuadratic (
                  RealVector.sub (coeffs, startIdx),
                  RealVector.sub (coeffs, startIdx + 1),
                  RealVector.sub (coeffs, startIdx + 2))
              in
                (Vector.fromList [r1, r2], 0, true)
              end
            else if degRed = 3 then
              let
                val (r1, r2, r3) = solveCubic (
                  RealVector.sub (coeffs, startIdx),
                  RealVector.sub (coeffs, startIdx + 1),
                  RealVector.sub (coeffs, startIdx + 2),
                  RealVector.sub (coeffs, startIdx + 3))
              in
                (Vector.fromList [r1, r2, r3], 0, true)
              end
            else if degRed = 4 then
              let
                val (r1, r2, r3, r4) = solveQuartic (
                  RealVector.sub (coeffs, startIdx),
                  RealVector.sub (coeffs, startIdx + 1),
                  RealVector.sub (coeffs, startIdx + 2),
                  RealVector.sub (coeffs, startIdx + 3),
                  RealVector.sub (coeffs, startIdx + 4))
              in
                (Vector.fromList [r1, r2, r3, r4], 0, true)
              end
            else
              let
                val redC = Vector.tabulate (degRed + 1, fn k =>
                  Complex.fromReal (RealVector.sub (coeffs, startIdx + k)))
              in
                solveComplexReduced (opts, redC, true)
              end
          val totalDeg = degRed + zeroMult
          val allRootsUnsorted = Vector.tabulate (totalDeg, fn i =>
            if i < degRed then Vector.sub (redRoots, i) else Complex.zero)
          val allRoots = sortRoots allRootsUnsorted
          val trimmed = RealVector.tabulate (m - startIdx, fn k => RealVector.sub (coeffs, startIdx + k))
          val certs = Vector.tabulate (totalDeg, fn i =>
            let
              val z = Vector.sub (allRoots, i)
              val (res, bErr) = backwardErrorRealRaw (trimmed, z)
            in
              {root = z, residual = res, backwardError = bErr}
            end)
          val maxBErr = Vector.foldl (fn (c : root_cert, acc) => Real.max (acc, #backwardError c)) 0.0 certs
        in
          {roots = allRoots,
           certificates = certs,
           maxBackwardError = maxBErr,
           iterations = iters,
           converged = conv}
        end
    end

  fun rootsComplexWith (opts : poly_opts) (coeffs : Complex.t vector) : roots_result =
    let
      val () = checkOpts ("PolyRoots.rootsComplexWith", opts)
      val m = Vector.length coeffs
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, "PolyRoots.rootsComplexWith", "empty coefficient vector")
        else if not (Vector.all Complex.isFinite coeffs) then
          MathError.raiseError (MathError.Domain, "PolyRoots.rootsComplexWith", "non-finite coefficient")
        else ()
      fun isZeroC (z : Complex.t) = Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0)
      fun firstNonZero i =
        if i >= m then m
        else if isZeroC (Vector.sub (coeffs, i)) then firstNonZero (i + 1)
        else i
      val startIdx = firstNonZero 0
    in
      if startIdx >= m then
        MathError.raiseError (MathError.Domain, "PolyRoots.rootsComplexWith", "identically zero polynomial")
      else if startIdx = m - 1 then
        {roots = Vector.fromList [],
         certificates = Vector.fromList [],
         maxBackwardError = 0.0,
         iterations = 0,
         converged = true}
      else
        let
          fun lastNonZero i =
            if i <= startIdx then startIdx
            else if isZeroC (Vector.sub (coeffs, i)) then lastNonZero (i - 1)
            else i
          val endIdx = lastNonZero (m - 1)
          val zeroMult = (m - 1) - endIdx
          val degRed = endIdx - startIdx
          val (redRoots, iters, conv) =
            if degRed = 0 then
              (Vector.fromList [], 0, true)
            else if degRed = 1 then
              let
                val a0 = Vector.sub (coeffs, startIdx)
                val a1 = Vector.sub (coeffs, startIdx + 1)
              in
                (Vector.fromList [Complex.neg (Complex.divide (a1, a0))], 0, true)
              end
            else
              let
                val redC = Vector.tabulate (degRed + 1, fn k => Vector.sub (coeffs, startIdx + k))
              in
                solveComplexReduced (opts, redC, false)
              end
          val totalDeg = degRed + zeroMult
          val allRootsUnsorted = Vector.tabulate (totalDeg, fn i =>
            if i < degRed then Vector.sub (redRoots, i) else Complex.zero)
          val allRoots = sortRoots allRootsUnsorted
          val trimmed = Vector.tabulate (m - startIdx, fn k => Vector.sub (coeffs, startIdx + k))
          val certs = Vector.tabulate (totalDeg, fn i =>
            let
              val z = Vector.sub (allRoots, i)
              val (res, bErr) = backwardErrorComplexRaw (trimmed, z)
            in
              {root = z, residual = res, backwardError = bErr}
            end)
          val maxBErr = Vector.foldl (fn (c : root_cert, acc) => Real.max (acc, #backwardError c)) 0.0 certs
        in
          {roots = allRoots,
           certificates = certs,
           maxBackwardError = maxBErr,
           iterations = iters,
           converged = conv}
        end
    end

  fun rootsReal (coeffs : RealVector.vector) : Complex.t vector =
    #roots (rootsRealWith defaultPolyOpts coeffs)

  fun rootsComplex (coeffs : Complex.t vector) : Complex.t vector =
    #roots (rootsComplexWith defaultPolyOpts coeffs)
end
