(* Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &
   Greisen spherical projections, Paper III spectral axes, Paper IV time axes,
   Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and
   tie-point tangent-plane WCS fitting.

   Implements: WCS *)
structure Wcs :> WCS =
struct
  (* ---- Public Types ---- *)

  datatype projection =
      AZP | SZP | TAN | STG | SIN | ARC | ZPN | ZEA | AIR
    | CYP | CEA | CAR | MER
    | SFL | PAR | MOL | AIT
    | COP | COE | COD | COO
    | BON | PCO
    | TSC | CSC | QSC
    | HPX | XPH

  datatype spectral_type =
      SpecFreq | SpecWave | SpecAwav | SpecVrad | SpecVopt | SpecZopt | SpecVelo | SpecBeta

  type sip_distortion = {
    aOrder : int,
    bOrder : int,
    aCoeffs : (int * int * real) list,
    bCoeffs : (int * int * real) list,
    apOrder : int option,
    bpOrder : int option,
    apCoeffs : (int * int * real) list,
    bpCoeffs : (int * int * real) list
  }

  type tpv_distortion = {
    pv1 : (int * real) list,
    pv2 : (int * real) list
  }

  datatype distortion =
      NoDistortion
    | Sip of sip_distortion
    | Tpv of tpv_distortion
    | TabLookup of {
        extName : string,
        xGrid : real vector,
        yGrid : real vector,
        dxTable : real vector,
        dyTable : real vector
      }

  datatype origin = ZeroBased | FitsOneBased

  datatype header_val =
      HdrLogical of bool
    | HdrInt of IntInf.int
    | HdrReal of real
    | HdrString of string

  type header_card = string * header_val

  type tab_table = {
    columns : (string * real vector) list
  }

  (* ---- Constants & Error Helpers ---- *)

  val pi = AstroConst.pi
  val halfPi = 0.5 * pi
  val twoPi = AstroConst.twoPi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg
  val cLight = AstroConst.c

  fun fail (code, ctx, msg) =
    raise AstroError.Error {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun outOfRange (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)
  fun singularErr (ctx, msg) = fail (AstroError.SingularTransform, ctx, msg)
  fun convErr (ctx, msg) = fail (AstroError.ConvergenceFailure, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun unsuppErr (ctx, msg) = fail (AstroError.UnsupportedFeature, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun wrapPiRad r =
    if r >= ~pi andalso r < pi then
      if Real.== (r, 0.0) then 0.0 else r
    else
      let
        val x = Real.rem (r, twoPi)
        val w = if x >= pi then x - twoPi else if x < ~pi then x + twoPi else x
      in
        if Real.== (w, 0.0) then 0.0 else w
      end

  fun wrap2PiRad r =
    let
      val w = Real.rem (r, twoPi)
      val w' = if w < 0.0 then w + twoPi else w
    in
      if w' >= twoPi orelse Real.== (w', 0.0) then 0.0 else w'
    end

  fun hypot2 (a, b) =
    let
      val aa = Real.abs a
      val ab = Real.abs b
      val m = Real.max (aa, ab)
    in
      if Real.== (m, 0.0) then 0.0
      else
        let
          val ra = aa / m
          val rb = ab / m
        in
          m * Math.sqrt (ra * ra + rb * rb)
        end
    end

  fun sgnNonNeg x = if x < 0.0 then ~1.0 else 1.0

  (* ---- String Helpers (Pure ASCII) ---- *)

  fun trimAscii s =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      val i0 = lo 0
      fun hi i = if i > i0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val i1 = hi n
    in
      String.substring (s, i0, i1 - i0)
    end

  fun toUpper s = String.map Char.toUpper s

  fun startsWith (prefix, text) =
    let
      val np = String.size prefix
      val nt = String.size text
    in
      nt >= np andalso String.substring (text, 0, np) = prefix
    end

  fun endsWith (suffix, text) =
    let
      val ns = String.size suffix
      val nt = String.size text
    in
      nt >= ns andalso String.substring (text, nt - ns, ns) = suffix
    end

  fun validateAlt (ctx, alt : char option) : string =
    case alt of
      NONE => ""
    | SOME c =>
        if c >= #"A" andalso c <= #"Z" then String.str c
        else invalidArg (ctx, "alternating WCS suffix must be uppercase A..Z")

  (* ---- PV Lookup Helpers ---- *)

  fun pvGet (pvs : (int * real) list, m : int, default : real) : real =
    case List.find (fn (k, _) => k = m) pvs of
      SOME (_, v) => ensureFinite ("Wcs.pvGet", "PV", v)
    | NONE => default

  fun pvHas (pvs : (int * real) list, m : int) : bool =
    List.exists (fn (k, _) => k = m) pvs

  (* ---- Safeguarded 1D Solver ---- *)

  fun solveBracketed1D (ctx, f, df, aInit, bInit, tol, maxIter) =
    let
      val fa = f aInit
      val fb = f bInit
    in
      if Real.abs fa <= tol then aInit
      else if Real.abs fb <= tol then bInit
      else if (fa > 0.0 andalso fb > 0.0) orelse (fa < 0.0 andalso fb < 0.0) then
        singularErr (ctx, "root not bracketed in projection inverse")
      else
        let
          val (lo0, hi0, flo0, fhi0) =
            if fa < 0.0 then (aInit, bInit, fa, fb)
            else (bInit, aInit, fb, fa)
          fun loop (iter, lo, hi, flo, fhi, x) =
            if iter >= maxIter then x
            else
              let
                val fx = f x
              in
                if Real.abs fx <= tol orelse Real.abs (hi - lo) <= tol then x
                else
                  let
                    val (lo', hi', flo', fhi') =
                      if fx < 0.0 then (x, hi, fx, fhi)
                      else (lo, x, flo, fx)
                    val d = df x
                    val xNew =
                      if Real.isFinite d andalso Real.abs d > 1.0e~15 then
                        let
                          val cand = x - fx / d
                        in
                          if cand > Real.min (lo', hi') andalso cand < Real.max (lo', hi') then
                            cand
                          else
                            0.5 * (lo' + hi')
                        end
                      else
                        0.5 * (lo' + hi')
                  in
                    loop (iter + 1, lo', hi', flo', fhi', xNew)
                  end
              end
        in
          loop (0, lo0, hi0, flo0, fhi0, 0.5 * (lo0 + hi0))
        end
    end

  (* ---- Paper II: All 27 Spherical Projections ---- *)

  (* Quad-cube face projection helper *)
  fun xyzToQuadFace (phi, theta) : int * real * real =
    let
      val ct = Math.cos theta
      val l = ct * Math.cos phi
      val m = ct * Math.sin phi
      val n = Math.sin theta
      val al = Real.abs l
      val am = Real.abs m
      val an = Real.abs n
    in
      if an >= al andalso an >= am then
        if n >= 0.0 then (0, m / n, ~l / n)
        else (5, m / (~n), l / (~n))
      else if al >= am then
        if l >= 0.0 then (1, m / l, n / l)
        else (3, m / l, n / (~l))
      else
        if m >= 0.0 then (2, ~l / m, n / m)
        else (4, ~l / m, n / (~m))
    end

  fun quadFaceToPhiTheta (face : int, xi : real, eta : real) : real * real =
    let
      val invR = 1.0 / Math.sqrt (1.0 + xi * xi + eta * eta)
      val (l, m, n) =
        case face of
          0 => (~eta * invR, xi * invR, invR)
        | 1 => (invR, xi * invR, eta * invR)
        | 2 => (~xi * invR, invR, eta * invR)
        | 3 => (~invR, ~xi * invR, eta * invR)
        | 4 => (xi * invR, ~invR, eta * invR)
        | _ => (eta * invR, xi * invR, ~invR)
      val phi = Math.atan2 (m, l)
      val theta = Math.atan2 (n, hypot2 (l, m))
    in
      (phi, theta)
    end

  fun quadFaceCenter (face : int) : real * real =
    case face of
      0 => (0.0, 90.0)
    | 1 => (0.0, 0.0)
    | 2 => (90.0, 0.0)
    | 3 => (180.0, 0.0)
    | 4 => (270.0, 0.0)
    | _ => (0.0, ~90.0)

  fun degToQuadFace (xDeg : real, yDeg : real) : int * real * real =
    let
      val tol = 1.0e~10
      val (face, x0, y0) =
        if yDeg > 45.0 + tol then (0, 0.0, 90.0)
        else if yDeg < ~45.0 - tol then (5, 0.0, ~90.0)
        else if xDeg < 45.0 + tol then (1, 0.0, 0.0)
        else if xDeg < 135.0 + tol then (2, 90.0, 0.0)
        else if xDeg < 225.0 + tol then (3, 180.0, 0.0)
        else (4, 270.0, 0.0)
      val xf = (xDeg - x0) / 45.0
      val yf = (yDeg - y0) / 45.0
    in
      if Real.abs xf > 1.0 + tol orelse Real.abs yf > 1.0 + tol then
        singularErr ("Wcs.deprojectNative", "quad-cube coordinate outside face bounds")
      else
        (face, clamp (~1.0, 1.0, xf), clamp (~1.0, 1.0, yf))
    end

  (* CSC Chan & O'Neill (1975) constants and forward/inverse *)
  val cscGamma = 1.37484847732
  val cscGstar = ~0.13161671474
  val cscM = 0.004869491981
  val cscD0 = ~0.159596235474
  val cscD1 = ~0.0759196200467
  val cscC00 = 0.141189631152
  val cscC10 = 0.0809701286525
  val cscC01 = ~0.281528535557
  val cscC20 = ~0.178251207466
  val cscC11 = 0.15384112876
  val cscC02 = 0.106959469314

  fun cscHalf (xi : real, eta : real) : real =
    let
      val xx = xi * xi
      val yy = eta * eta
      val p = cscC00 + cscC10 * xx + cscC01 * yy + cscC20 * xx * xx + cscC11 * xx * yy + cscC02 * yy * yy
      val b = cscGstar + (cscM - cscGstar) * xx + (1.0 - yy) * p
    in
      xi * cscGamma
      + xi * xx * (1.0 - cscGamma)
      + xi * yy * (1.0 - xx) * b
      + xi * xx * (1.0 - xx) * (cscD0 + cscD1 * xx)
    end

  fun cscHalfDerivs (xi : real, eta : real) : real * real =
    let
      val xx = xi * xi
      val yy = eta * eta
      val p = cscC00 + cscC10 * xx + cscC01 * yy + cscC20 * xx * xx + cscC11 * xx * yy + cscC02 * yy * yy
      val dpDxx = cscC10 + 2.0 * cscC20 * xx + cscC11 * yy
      val dpDyy = cscC01 + cscC11 * xx + 2.0 * cscC02 * yy
      val b = cscGstar + (cscM - cscGstar) * xx + (1.0 - yy) * p
      val dbDxx = (cscM - cscGstar) + (1.0 - yy) * dpDxx
      val dbDyy = ~p + (1.0 - yy) * dpDyy
      val dFdxi =
        cscGamma
        + 3.0 * xx * (1.0 - cscGamma)
        + yy * ((1.0 - 3.0 * xx) * b + xi * (1.0 - xx) * 2.0 * xi * dbDxx)
        + (3.0 * xx - 5.0 * xx * xx) * (cscD0 + cscD1 * xx)
        + xi * xx * (1.0 - xx) * (2.0 * xi * cscD1)
      val dFdeta =
        xi * (1.0 - xx) * (2.0 * eta * (b + yy * dbDyy))
    in
      (dFdxi, dFdeta)
    end

  fun cscInvertFace (xfTarget : real, yfTarget : real) : real * real =
    let
      fun newton (iter, xi, eta) =
        let
          val fx = cscHalf (xi, eta) - xfTarget
          val fy = cscHalf (eta, xi) - yfTarget
        in
          if Real.abs fx <= 1.0e~14 andalso Real.abs fy <= 1.0e~14 then (xi, eta)
          else if iter >= 30 then
            convErr ("Wcs.deprojectNative", "CSC face Newton did not converge")
          else
            let
              val (j11, j12) = cscHalfDerivs (xi, eta)
              val (j22, j21) = cscHalfDerivs (eta, xi)
              val det = j11 * j22 - j12 * j21
            in
              if Real.abs det < 1.0e~14 then
                singularErr ("Wcs.deprojectNative", "singular CSC Jacobian")
              else
                let
                  val dxi = (fx * j22 - fy * j12) / det
                  val deta = (j11 * fy - j21 * fx) / det
                in
                  newton (iter + 1, clamp (~1.05, 1.05, xi - dxi), clamp (~1.05, 1.05, eta - deta))
                end
            end
        end
    in
      newton (0, xfTarget, yfTarget)
    end

  (* QSC exact forward and inverse on a face [-1, 1]^2 *)
  fun qscOctantFwd (xi : real, eta : real) : real * real =
    if Real.abs xi < 1.0e~15 then (0.0, 0.0)
    else
      let
        val r = eta / xi
        val omega = Math.atan r
        val d = 1.0 / Math.sqrt (1.0 + xi * xi + eta * eta)
        val denom = 1.0 - 1.0 / Math.sqrt (2.0 + r * r)
        val xf = sgnNonNeg xi * Math.sqrt (Real.max (0.0, (1.0 - d) / denom))
        val s = r / Math.sqrt (2.0 * (1.0 + r * r))
        val t = (12.0 / pi) * (omega - Math.asin (clamp (~1.0, 1.0, s)))
      in
        (xf, xf * t)
      end

  fun qscFaceFwd (xi : real, eta : real) : real * real =
    if Real.abs xi >= Real.abs eta then qscOctantFwd (xi, eta)
    else
      let val (y, x) = qscOctantFwd (eta, xi)
      in (x, y) end

  fun qscOctantInv (xf : real, yf : real) : real * real =
    if Real.abs xf < 1.0e~15 then (0.0, 0.0)
    else
      let
        val t = yf / xf
        val c = (pi / 12.0) * t
        val invSqrt2 = 1.0 / Math.sqrt 2.0
        val denomR = Math.cos c - invSqrt2
        val r = if Real.abs denomR < 1.0e~15 then 0.0 else Math.sin c / denomR
        val d = 1.0 - xf * xf * (1.0 - 1.0 / Math.sqrt (2.0 + r * r))
      in
        if d <= 0.0 then
          singularErr ("Wcs.deprojectNative", "QSC coordinate out of domain")
        else
          let
            val xiSq = Real.max (0.0, 1.0 / (d * d) - 1.0) / (1.0 + r * r)
            val xi = sgnNonNeg xf * Math.sqrt xiSq
          in
            (xi, r * xi)
          end
      end

  fun qscFaceInv (xf : real, yf : real) : real * real =
    if Real.abs xf >= Real.abs yf then qscOctantInv (xf, yf)
    else
      let val (eta, xi) = qscOctantInv (yf, xf)
      in (xi, eta) end

  (* HPX helper: forward (phi, theta) -> (xDeg, yDeg) and inverse *)
  fun hpxFwd (hVal : real, kVal : real) (phi : real, theta : real) : real * real =
    let
      val ctx = "Wcs.projectNative"
      val _ =
        if not (Real.isFinite hVal) orelse not (Real.isFinite kVal)
           orelse hVal < 1.0 orelse kVal < 1.0
           orelse hVal > 1.0e6 orelse kVal > 1.0e6 then
          singularErr (ctx, "HPX parameters H and K must be positive integers")
        else ()
      val h = Real.fromInt (Real.round hVal)
      val k = Real.fromInt (Real.round kVal)
      val _ =
        if Real.abs (h - hVal) > 1.0e~9 orelse Real.abs (k - kVal) > 1.0e~9 then
          singularErr (ctx, "HPX parameters H and K must be positive integers")
        else ()
      val phiW = wrapPiRad phi
      val st = Math.sin theta
      val zCrit = (k - 1.0) / k
      val halfW = 180.0 / h
    in
      if Real.abs st <= zCrit then
        (radToDeg * phiW, (90.0 * k / h) * st)
      else
        let
          val omega = Math.sqrt (Real.max (0.0, k * (1.0 - Real.abs st)))
          val phiDeg = radToDeg * phiW
          val cellW = 360.0 / h
          val idxRaw = Real.floor ((phiDeg + 180.0) / cellW)
          val idx = Int.max (0, Int.min (Real.round h - 1, idxRaw))
          val xc = ~180.0 + (2.0 * Real.fromInt idx + 1.0) * halfW
          val u = (phiDeg - xc) / halfW
          val x = xc + halfW * u * omega
          val y = sgnNonNeg st * halfW * (0.5 * (k + 1.0) - omega)
        in
          (x, y)
        end
    end

  fun hpxInv (hVal : real, kVal : real) (xDeg : real, yDeg : real) : real * real =
    let
      val ctx = "Wcs.deprojectNative"
      val _ =
        if not (Real.isFinite hVal) orelse not (Real.isFinite kVal)
           orelse hVal < 1.0 orelse kVal < 1.0
           orelse hVal > 1.0e6 orelse kVal > 1.0e6 then
          singularErr (ctx, "HPX parameters H and K must be positive integers")
        else ()
      val h = Real.fromInt (Real.round hVal)
      val k = Real.fromInt (Real.round kVal)
      val _ =
        if Real.abs (h - hVal) > 1.0e~9 orelse Real.abs (k - kVal) > 1.0e~9 then
          singularErr (ctx, "HPX parameters H and K must be positive integers")
        else ()
      val halfW = 180.0 / h
      val yLimEq = halfW * 0.5 * (k - 1.0)
      val yLimPol = halfW * 0.5 * (k + 1.0)
      val tol = 1.0e~10
    in
      if Real.abs xDeg > 180.0 + tol orelse Real.abs yDeg > yLimPol + tol then
        singularErr (ctx, "HPX coordinate outside projection boundary")
      else if Real.abs yDeg <= yLimEq then
        let
          val st = clamp (~1.0, 1.0, yDeg / (90.0 * k / h))
          val phi = clamp (~pi, pi, xDeg * degToRad)
        in
          (phi, Math.asin st)
        end
      else
        let
          val omega = clamp (0.0, 1.0, 0.5 * (k + 1.0) - Real.abs yDeg / halfW)
          val cellW = 360.0 / h
          val idxRaw = Real.floor ((xDeg + 180.0) / cellW)
          val idx = Int.max (0, Int.min (Real.round h - 1, idxRaw))
          val xc = ~180.0 + (2.0 * Real.fromInt idx + 1.0) * halfW
          val u =
            if omega < 1.0e~13 then
              if Real.abs (xDeg - xc) > 1.0e~9 then
                singularErr (ctx, "HPX polar apex coordinate outside facet")
              else 0.0
            else
              (xDeg - xc) / (halfW * omega)
        in
          if Real.abs u > 1.0 + 1.0e~9 then
            singularErr (ctx, "HPX coordinate in polar notch outside projection domain")
          else
            let
              val phi = clamp (~pi, pi, (xc + halfW * clamp (~1.0, 1.0, u)) * degToRad)
              val stAbs = clamp (0.0, 1.0, 1.0 - (omega * omega) / k)
              val theta = sgnNonNeg yDeg * Math.asin stAbs
            in
              (phi, theta)
            end
        end
    end

  fun projectNative (proj : projection, pvParams : (int * real) list) (phiRad : real, thetaRad : real) : real * real =
    let
      val ctx = "Wcs.projectNative"
      val _ = ensureFinite (ctx, "phiRad", phiRad)
      val _ = ensureFinite (ctx, "thetaRad", thetaRad)
      val _ =
        if Real.abs thetaRad > halfPi + 1.0e~11 then
          singularErr (ctx, "thetaRad outside [-pi/2, pi/2]")
        else ()
      val theta = clamp (~halfPi, halfPi, thetaRad)
      val phi = wrapPiRad phiRad
      val sTheta = Math.sin theta
      val cTheta = Math.cos theta
      val sPhi = Math.sin phi
      val cPhi = Math.cos phi
    in
      case proj of
        AZP =>
          let
            val mu = pvGet (pvParams, 1, 0.0)
            val gamma = pvGet (pvParams, 2, 0.0) * degToRad
            val cg = Math.cos gamma
            val tg = if Real.abs cg < 1.0e~12 then singularErr (ctx, "AZP gamma = +-90 deg is singular")
                     else Math.tan gamma
            val _ = if Real.abs (mu + 1.0) < 1.0e~12 then singularErr (ctx, "AZP mu = -1 is singular") else ()
            val d = mu + sTheta + cTheta * cPhi * tg
            val s = (mu + 1.0) / d
            val vis = (mu + 1.0) * (1.0 + mu * sTheta)
          in
            if Real.abs d < 1.0e~12 orelse s <= 0.0 orelse vis < ~1.0e~12 then
              singularErr (ctx, "AZP point outside visible projection domain")
            else
              (radToDeg * s * cTheta * sPhi, ~radToDeg * s * cTheta * cPhi / cg)
          end
      | SZP =>
          let
            val mu = pvGet (pvParams, 1, 0.0)
            val phiC = pvGet (pvParams, 2, 0.0) * degToRad
            val thetaC = pvGet (pvParams, 3, 90.0) * degToRad
            val xp = mu * Math.cos thetaC * Math.sin phiC
            val yp = ~mu * Math.cos thetaC * Math.cos phiC
            val zp = mu * Math.sin thetaC
            val dz = 1.0 + zp
            val _ = if Real.abs dz < 1.0e~12 then singularErr (ctx, "SZP 1 + zp = 0 is singular") else ()
            val xS = cTheta * sPhi
            val yS = ~cTheta * cPhi
            val zS = sTheta
            val denom = zS + zp
            val vis = dz * (1.0 + xp * xS + yp * yS + zp * zS)
          in
            if Real.abs denom < 1.0e~12 orelse dz * denom <= 0.0 orelse vis < ~1.0e~12 then
              singularErr (ctx, "SZP point outside visible projection domain")
            else
              let
                val x = (dz * xS + xp * (1.0 - zS)) / denom
                val y = (dz * yS + yp * (1.0 - zS)) / denom
              in
                (radToDeg * x, radToDeg * y)
              end
          end
      | TAN =>
          if sTheta <= 1.0e~13 then
            singularErr (ctx, "TAN requires theta > 0")
          else
            let val r = radToDeg * cTheta / sTheta
            in (r * sPhi, ~r * cPhi) end
      | STG =>
          let val d = 1.0 + sTheta
          in
            if d <= 1.0e~13 then singularErr (ctx, "STG singular at theta = -pi/2")
            else
              let val r = 2.0 * radToDeg * cTheta / d
              in (r * sPhi, ~r * cPhi) end
          end
      | SIN =>
          let
            val xi = pvGet (pvParams, 1, 0.0)
            val eta = pvGet (pvParams, 2, 0.0)
            val xS = cTheta * sPhi
            val yS = ~cTheta * cPhi
            val zS = sTheta
            val vis = xi * xS + eta * yS + zS
          in
            if vis < ~1.0e~11 then
              singularErr (ctx, "SIN point on far hemisphere")
            else
              (radToDeg * (xS + xi * (1.0 - zS)),
               radToDeg * (yS + eta * (1.0 - zS)))
          end
      | ARC =>
          let val r = radToDeg * (halfPi - theta)
          in (r * sPhi, ~r * cPhi) end
      | ZPN =>
          let
            val gamma = halfPi - theta
            fun maxIdx (k, best) =
              if k > 20 then best
              else if pvHas (pvParams, k) then maxIdx (k + 1, k)
              else maxIdx (k + 1, best)
            val degMax = maxIdx (0, ~1)
            val _ = if degMax < 1 then singularErr (ctx, "ZPN requires non-constant polynomial PV2_m") else ()
            fun horner i acc =
              if i < 0 then acc
              else horner (i - 1) (acc * gamma + pvGet (pvParams, i, 0.0))
            val r = radToDeg * horner degMax 0.0
          in
            if r < ~1.0e~10 then singularErr (ctx, "ZPN polynomial produced negative radius")
            else (r * sPhi, ~r * cPhi)
          end
      | ZEA =>
          let val r = 2.0 * radToDeg * Math.sin (0.5 * (halfPi - theta))
          in (r * sPhi, ~r * cPhi) end
      | AIR =>
          let
            val thetaB = pvGet (pvParams, 1, 90.0) * degToRad
            val _ = if thetaB <= ~halfPi + 1.0e~12 then singularErr (ctx, "AIR theta_b <= -90 deg invalid") else ()
            val zeta = 0.5 * (halfPi - theta)
            val zetaB = 0.5 * (halfPi - thetaB)
            val _ = if zeta >= halfPi - 1.0e~13 then singularErr (ctx, "AIR singular at theta = -pi/2") else ()
            val cAir =
              if Real.abs zetaB < 1.0e~2 then
                let val z2 = zetaB * zetaB
                in 0.5 - 0.25 * z2 + (z2 * z2 * z2) / 360.0 end
              else
                let val tz = Math.tan zetaB
                in ~(Math.ln (Math.cos zetaB)) / (tz * tz) end
            val rNorm =
              if zeta < 1.0e~2 then
                let val z2 = zeta * zeta
                in zeta * (1.0 - z2 * (1.0 / 6.0 + z2 * (1.0 / 30.0 + z2 / 140.0))) + 2.0 * cAir * Math.tan zeta end
              else
                let val tz = Math.tan zeta
                in ~2.0 * (Math.ln (Math.cos zeta) / tz - cAir * tz) end
            val r = radToDeg * rNorm
          in
            (r * sPhi, ~r * cPhi)
          end
      | CYP =>
          let
            val mu = pvGet (pvParams, 1, 1.0)
            val lam = pvGet (pvParams, 2, 1.0)
            val _ = if Real.abs (mu + lam) < 1.0e~12 orelse Real.abs lam < 1.0e~12 then
                      singularErr (ctx, "CYP invalid mu/lambda")
                    else ()
            val denom = mu + cTheta
            val _ = if Real.abs denom < 1.0e~12 then singularErr (ctx, "CYP singular at cos(theta) = -mu") else ()
          in
            (lam * radToDeg * phi, radToDeg * (mu + lam) * sTheta / denom)
          end
      | CEA =>
          let
            val lam = pvGet (pvParams, 1, 1.0)
            val _ = if lam <= 0.0 then singularErr (ctx, "CEA lambda must be > 0") else ()
          in
            (radToDeg * phi, radToDeg * sTheta / lam)
          end
      | CAR =>
          (radToDeg * phi, radToDeg * theta)
      | MER =>
          if Real.abs theta >= halfPi - 1.0e~13 then
            singularErr (ctx, "MER singular at poles")
          else
            (radToDeg * phi, radToDeg * Math.ln (Math.tan (0.25 * pi + 0.5 * theta)))
      | SFL =>
          (radToDeg * phi * cTheta, radToDeg * theta)
      | PAR =>
          (radToDeg * phi * (2.0 * Math.cos ((2.0 / 3.0) * theta) - 1.0),
           radToDeg * pi * Math.sin (theta / 3.0))
      | MOL =>
          if Real.abs theta >= halfPi - 1.0e~13 then
            (0.0, sgnNonNeg theta * Math.sqrt 2.0 * radToDeg)
          else
            let
              val rhs = pi * sTheta
              fun f g = 2.0 * g + Math.sin (2.0 * g) - rhs
              fun df g = 2.0 + 2.0 * Math.cos (2.0 * g)
              val gamma = solveBracketed1D (ctx, f, df, ~halfPi, halfPi, 1.0e~14, 40)
              val x = ((2.0 * Math.sqrt 2.0) / pi) * radToDeg * phi * Math.cos gamma
              val y = Math.sqrt 2.0 * radToDeg * Math.sin gamma
            in
              (x, y)
            end
      | AIT =>
          let
            val w = 0.5 * phi
            val d = Math.sqrt (0.5 * (1.0 + cTheta * Math.cos w))
          in
            (2.0 * radToDeg * cTheta * Math.sin w / d, radToDeg * sTheta / d)
          end
      | COP =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val ce = Math.cos eta
            val _ = if Real.abs ce < 1.0e~12 then singularErr (ctx, "COP cos(eta) = 0 invalid") else ()
            val cCone = Math.sin thetaA
          in
            if Real.abs cCone < 1.0e~12 then
              if cTheta <= 1.0e~13 then singularErr (ctx, "COP behind tangent cylinder")
              else (radToDeg * ce * phi, radToDeg * ce * Math.tan theta)
            else
              let
                val dTheta = theta - thetaA
              in
                if Math.cos dTheta <= 1.0e~13 then
                  singularErr (ctx, "COP point outside cone horizon")
                else
                  let
                    val y0 = radToDeg * ce / Math.tan thetaA
                    val rTheta = y0 - radToDeg * ce * Math.tan dTheta
                    val a = cCone * phi
                  in
                    (rTheta * Math.sin a, y0 - rTheta * Math.cos a)
                  end
              end
          end
      | COE =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val t1 = thetaA - eta
            val t2 = thetaA + eta
            val s1 = Math.sin t1
            val s2 = Math.sin t2
            val cCone = 0.5 * (s1 + s2)
          in
            if Real.abs cCone < 1.0e~12 then
              let val ct1 = Math.cos t1
              in
                if Real.abs ct1 < 1.0e~12 then singularErr (ctx, "COE degenerate parameters")
                else (radToDeg * ct1 * phi, radToDeg * sTheta / ct1)
              end
            else
              let
                val psi = 1.0 + s1 * s2
                val y0 = (radToDeg / cCone) * Math.sqrt (Real.max (0.0, psi - 2.0 * cCone * Math.sin thetaA))
                val rTheta = (radToDeg / cCone) * Math.sqrt (Real.max (0.0, psi - 2.0 * cCone * sTheta))
                val a = cCone * phi
              in
                (rTheta * Math.sin a, y0 - rTheta * Math.cos a)
              end
          end
      | COD =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val sa = Math.sin thetaA
          in
            if Real.abs sa < 1.0e~12 then
              (radToDeg * Math.cos eta * phi, radToDeg * theta)
            else
              let
                val (cCone, y0) =
                  if Real.abs eta < 1.0e~9 then
                    (sa, radToDeg / Math.tan thetaA)
                  else
                    let
                      val cc = sa * Math.sin eta / eta
                      val yy = radToDeg * (eta / Math.tan eta) / Math.tan thetaA
                    in
                      (cc, yy)
                    end
                val rTheta = y0 + radToDeg * (thetaA - theta)
                val a = cCone * phi
              in
                (rTheta * Math.sin a, y0 - rTheta * Math.cos a)
              end
          end
      | COO =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val t1 = thetaA - eta
            val t2 = thetaA + eta
            val c1 = Math.cos t1
            val c2 = Math.cos t2
            val z1 = Math.tan (0.5 * (halfPi - t1))
            val z2 = Math.tan (0.5 * (halfPi - t2))
            val _ = if c1 <= 1.0e~13 orelse c2 <= 1.0e~13 orelse z1 <= 1.0e~13 orelse z2 <= 1.0e~13 then
                      singularErr (ctx, "COO invalid standard parallels")
                    else ()
            val cCone =
              if Real.abs eta < 1.0e~9 then Math.sin thetaA
              else Math.ln (c2 / c1) / Math.ln (z2 / z1)
          in
            if Real.abs cCone < 1.0e~12 then
              if Real.abs theta >= halfPi - 1.0e~13 then singularErr (ctx, "COO singular at poles")
              else (radToDeg * phi, radToDeg * Math.ln (Math.tan (0.25 * pi + 0.5 * theta)))
            else
              let
                val _ =
                  if (cCone > 0.0 andalso theta <= ~halfPi + 1.0e~13)
                     orelse (cCone < 0.0 andalso theta >= halfPi - 1.0e~13) then
                    singularErr (ctx, "COO singular at opposite pole")
                  else ()
                val psi = radToDeg * c1 / (cCone * Math.pow (z1, cCone))
                val za = Math.tan (0.5 * (halfPi - thetaA))
                val y0 = psi * Math.pow (za, cCone)
                val rTheta =
                  if Real.abs (halfPi - theta) < 1.0e~13 andalso cCone > 0.0 then 0.0
                  else if Real.abs (halfPi + theta) < 1.0e~13 andalso cCone < 0.0 then 0.0
                  else psi * Math.pow (Math.tan (0.5 * (halfPi - theta)), cCone)
                val a = cCone * phi
              in
                (rTheta * Math.sin a, y0 - rTheta * Math.cos a)
              end
          end
      | BON =>
          let
            val theta1 = pvGet (pvParams, 1, 0.0) * degToRad
          in
            if Real.abs theta1 < 1.0e~12 then
              (radToDeg * phi * cTheta, radToDeg * theta)
            else
              let
                val y0 = radToDeg * (1.0 / Math.tan theta1 + theta1)
                val rTheta = y0 - radToDeg * theta
                val a =
                  if Real.abs rTheta < 1.0e~13 then 0.0
                  else (radToDeg * phi * cTheta) / rTheta
              in
                (rTheta * Math.sin a, y0 - rTheta * Math.cos a)
              end
          end
      | PCO =>
          if Real.abs theta < 1.0e~7 then
            let
              val a = phi * sTheta
              val x = radToDeg * phi * cTheta * (1.0 - a * a / 6.0)
              val y = radToDeg * (theta + 0.5 * phi * phi * sTheta * cTheta)
            in
              (x, y)
            end
          else
            let
              val a = phi * sTheta
              val cotT = cTheta / sTheta
            in
              (radToDeg * cotT * Math.sin a,
               radToDeg * (theta + cotT * (1.0 - Math.cos a)))
            end
      | TSC =>
          let
            val (face, xi, eta) = xyzToQuadFace (phi, theta)
            val (x0, y0) = quadFaceCenter face
          in
            (x0 + 45.0 * xi, y0 + 45.0 * eta)
          end
      | CSC =>
          let
            val (face, xi, eta) = xyzToQuadFace (phi, theta)
            val (x0, y0) = quadFaceCenter face
            val xf = cscHalf (xi, eta)
            val yf = cscHalf (eta, xi)
          in
            (x0 + 45.0 * xf, y0 + 45.0 * yf)
          end
      | QSC =>
          let
            val (face, xi, eta) = xyzToQuadFace (phi, theta)
            val (x0, y0) = quadFaceCenter face
            val (xf, yf) = qscFaceFwd (xi, eta)
          in
            (x0 + 45.0 * xf, y0 + 45.0 * yf)
          end
      | HPX =>
          let
            val h = pvGet (pvParams, 1, 4.0)
            val k = pvGet (pvParams, 2, 3.0)
          in
            hpxFwd (h, k) (phi, theta)
          end
      | XPH =>
          let
            val phi2 = wrap2PiRad phi
            val q =
              if phi2 < halfPi then 0
              else if phi2 < pi then 1
              else if phi2 < 1.5 * pi then 2
              else 3
            val phiCenter = (0.5 * Real.fromInt q + 0.25) * pi
            val dphi = phi2 - phiCenter
            val st = sTheta
            val (u, v) =
              if Real.abs st <= 2.0 / 3.0 then
                (radToDeg * dphi, 67.5 * st)
              else
                let
                  val omega = Math.sqrt (Real.max (0.0, 3.0 * (1.0 - Real.abs st)))
                  val uDeg = radToDeg * dphi * omega
                  val vDeg = sgnNonNeg st * 45.0 * (2.0 - omega)
                in
                  (uDeg, vDeg)
                end
            val d = 90.0 - v
            val invS2 = 1.0 / Math.sqrt 2.0
            val xLoc = (d + u) * invS2
            val yLoc = (d - u) * invS2
          in
            case q of
              0 => (xLoc, yLoc)
            | 1 => (yLoc, ~xLoc)
            | 2 => (~xLoc, ~yLoc)
            | _ => (~yLoc, xLoc)
          end
    end

  fun deprojectNative (proj : projection, pvParams : (int * real) list) (xDeg : real, yDeg : real) : real * real =
    let
      val ctx = "Wcs.deprojectNative"
      val _ = ensureFinite (ctx, "xDeg", xDeg)
      val _ = ensureFinite (ctx, "yDeg", yDeg)
      val u = xDeg * degToRad
      val v = yDeg * degToRad
    in
      case proj of
        AZP =>
          let
            val mu = pvGet (pvParams, 1, 0.0)
            val gamma = pvGet (pvParams, 2, 0.0) * degToRad
            val cg = Math.cos gamma
            val sg = Math.sin gamma
            val _ = if Real.abs cg < 1.0e~12 then singularErr (ctx, "AZP gamma = +-90 deg is singular") else ()
            val _ = if Real.abs (mu + 1.0) < 1.0e~12 then singularErr (ctx, "AZP mu = -1 is singular") else ()
            val yc = v * cg
            val r = hypot2 (u, yc)
            val bigB = (mu + 1.0) + v * sg
            val rb = hypot2 (r, bigB)
            val _ = if rb < 1.0e~14 then singularErr (ctx, "AZP indeterminate point") else ()
            val q = (r * mu) / rb
          in
            if Real.abs q > 1.0 + 1.0e~11 then
              singularErr (ctx, "AZP coordinate misses sphere")
            else
              let
                val chi = Math.asin (clamp (~1.0, 1.0, q))
                val psi = Math.atan2 (bigB, r)
                val t1 = wrapPiRad (psi - chi)
                val t2 = wrapPiRad (psi + chi - pi)
                val phiRaw = Math.atan2 (u, ~yc)
                val phi = if mu + 1.0 < 0.0 then wrapPiRad (phiRaw + pi) else phiRaw
                fun isValid t =
                  if Real.abs t > halfPi + 1.0e~10 then false
                  else
                    let
                      val tc = clamp (~halfPi, halfPi, t)
                      val tg = sg / cg
                      val d = mu + Math.sin tc + Math.cos tc * Math.cos phi * tg
                      val s = (mu + 1.0) / d
                      val vis = (mu + 1.0) * (1.0 + mu * Math.sin tc)
                    in
                      Real.abs d > 1.0e~12 andalso s > 0.0 andalso vis >= ~1.0e~10
                    end
                val theta =
                  if isValid t1 then clamp (~halfPi, halfPi, t1)
                  else if isValid t2 then clamp (~halfPi, halfPi, t2)
                  else singularErr (ctx, "AZP coordinate outside visible hemisphere")
              in
                (phi, theta)
              end
          end
      | SZP =>
          let
            val mu = pvGet (pvParams, 1, 0.0)
            val phiC = pvGet (pvParams, 2, 0.0) * degToRad
            val thetaC = pvGet (pvParams, 3, 90.0) * degToRad
            val xp = mu * Math.cos thetaC * Math.sin phiC
            val yp = ~mu * Math.cos thetaC * Math.cos phiC
            val zp = mu * Math.sin thetaC
            val dz = 1.0 + zp
            val _ = if Real.abs dz < 1.0e~12 then singularErr (ctx, "SZP 1 + zp = 0 is singular") else ()
            val dx = u + xp
            val dy = v + yp
            val a = dx * dx + dy * dy + dz * dz
            val b = ~(xp * dx + yp * dy + zp * dz)
            val c = xp * xp + yp * yp + zp * zp - 1.0
            val disc = b * b - a * c
          in
            if disc < ~1.0e~11 then
              singularErr (ctx, "SZP coordinate misses sphere")
            else
              let
                val sq = Math.sqrt (Real.max (0.0, disc))
                val tau = if dz > 0.0 then (~b + sq) / a else (~b - sq) / a
              in
                if tau <= 0.0 then
                  singularErr (ctx, "SZP coordinate on behind-camera branch")
                else
                  let
                    val xS = ~xp + tau * dx
                    val yS = ~yp + tau * dy
                    val zS = ~zp + tau * dz
                    val phi = Math.atan2 (xS, ~yS)
                    val theta = Math.atan2 (zS, hypot2 (xS, yS))
                  in
                    (phi, theta)
                  end
              end
          end
      | TAN =>
          let
            val r = hypot2 (xDeg, yDeg)
            val phi = Math.atan2 (xDeg, ~yDeg)
            val theta = Math.atan2 (radToDeg, r)
          in
            (phi, theta)
          end
      | STG =>
          let
            val r = hypot2 (xDeg, yDeg)
            val phi = Math.atan2 (xDeg, ~yDeg)
            val theta = halfPi - 2.0 * Math.atan2 (r, 2.0 * radToDeg)
          in
            (phi, theta)
          end
      | SIN =>
          let
            val xi = pvGet (pvParams, 1, 0.0)
            val eta = pvGet (pvParams, 2, 0.0)
            val a = xi * xi + eta * eta + 1.0
            val b = xi * (u - xi) + eta * (v - eta)
            val c = (u - xi) * (u - xi) + (v - eta) * (v - eta) - 1.0
            val disc = b * b - a * c
          in
            if disc < ~1.0e~11 then
              singularErr (ctx, "SIN coordinate outside projected disc")
            else
              let
                val zS = (~b + Math.sqrt (Real.max (0.0, disc))) / a
                val xS = u - xi * (1.0 - zS)
                val yS = v - eta * (1.0 - zS)
                val phi = Math.atan2 (xS, ~yS)
                val theta = Math.atan2 (zS, hypot2 (xS, yS))
              in
                (phi, theta)
              end
          end
      | ARC =>
          let
            val r = hypot2 (xDeg, yDeg)
          in
            if r > 180.0 + 1.0e~10 then
              singularErr (ctx, "ARC radius exceeds 180 deg")
            else
              (Math.atan2 (xDeg, ~yDeg), clamp (~halfPi, halfPi, halfPi - r * degToRad))
          end
      | ZPN =>
          let
            val rTarget = hypot2 (xDeg, yDeg) * degToRad
            fun maxIdx (k, best) =
              if k > 20 then best
              else if pvHas (pvParams, k) then maxIdx (k + 1, k)
              else maxIdx (k + 1, best)
            val degMax = maxIdx (0, ~1)
            val _ = if degMax < 1 then singularErr (ctx, "ZPN requires non-constant polynomial PV2_m") else ()
            fun evalP g =
              let
                fun loop i acc =
                  if i < 0 then acc
                  else loop (i - 1) (acc * g + pvGet (pvParams, i, 0.0))
              in loop degMax 0.0 end
            fun evalDp g =
              let
                fun loop i acc =
                  if i < 1 then acc
                  else loop (i - 1) (acc * g + Real.fromInt i * pvGet (pvParams, i, 0.0))
              in loop degMax 0.0 end
            fun f g = evalP g - rTarget
            val nSamples = 64
            fun findBracket i =
              if i >= nSamples then NONE
              else
                let
                  val g0 = (Real.fromInt i / Real.fromInt nSamples) * pi
                  val g1 = (Real.fromInt (i + 1) / Real.fromInt nSamples) * pi
                  val f0 = f g0
                  val f1 = f g1
                in
                  if Real.abs f0 <= 1.0e~13 then SOME (g0, g0)
                  else if (f0 < 0.0 andalso f1 >= 0.0) orelse (f0 > 0.0 andalso f1 <= 0.0) then
                    SOME (g0, g1)
                  else
                    findBracket (i + 1)
                end
          in
            case findBracket 0 of
              NONE => singularErr (ctx, "ZPN radius has no root in [0, pi]")
            | SOME (g0, g1) =>
                let
                  val gamma =
                    if Real.== (g0, g1) then g0
                    else solveBracketed1D (ctx, f, evalDp, g0, g1, 1.0e~14, 50)
                in
                  (Math.atan2 (xDeg, ~yDeg), clamp (~halfPi, halfPi, halfPi - gamma))
                end
          end
      | ZEA =>
          let
            val r = hypot2 (xDeg, yDeg)
            val s = r / (2.0 * radToDeg)
          in
            if s > 1.0 + 1.0e~11 then
              singularErr (ctx, "ZEA coordinate outside disc")
            else
              (Math.atan2 (xDeg, ~yDeg),
               halfPi - 2.0 * Math.asin (clamp (0.0, 1.0, s)))
          end
      | AIR =>
          let
            val thetaB = pvGet (pvParams, 1, 90.0) * degToRad
            val _ = if thetaB <= ~halfPi + 1.0e~12 then singularErr (ctx, "AIR theta_b <= -90 deg invalid") else ()
            val zetaB = 0.5 * (halfPi - thetaB)
            val cAir =
              if Real.abs zetaB < 1.0e~2 then
                let val z2 = zetaB * zetaB
                in 0.5 - 0.25 * z2 + (z2 * z2 * z2) / 360.0 end
              else let val tz = Math.tan zetaB in ~(Math.ln (Math.cos zetaB)) / (tz * tz) end
            val rTarget = hypot2 (xDeg, yDeg) * degToRad
            fun rAir z =
              if z < 1.0e~2 then
                let val z2 = z * z
                in z * (1.0 - z2 * (1.0 / 6.0 + z2 * (1.0 / 30.0 + z2 / 140.0))) + 2.0 * cAir * Math.tan z end
              else
                let val tz = Math.tan z
                in ~2.0 * (Math.ln (Math.cos z) / tz - cAir * tz) end
            fun drAir z =
              let val cz = Math.cos z in
                if z < 1.0e~2 then
                  let val z2 = z * z
                  in 1.0 - z2 * (0.5 + z2 * (1.0 / 6.0 + z2 / 20.0)) + 2.0 * cAir / (cz * cz) end
                else
                  let val sz = Math.sin z
                  in 2.0 * (1.0 + (Math.ln cz) / (sz * sz) + cAir / (cz * cz)) end
              end
            val zeta =
              if rTarget < 1.0e~15 then 0.0
              else
                let
                  fun findHi h =
                    if h >= halfPi - 1.0e~12 then halfPi - 1.0e~12
                    else if rAir h >= rTarget then h
                    else findHi (0.5 * (h + halfPi))
                  val zHi = findHi (Real.min (0.5 * rTarget + 0.1, halfPi - 1.0e~4))
                in
                  solveBracketed1D (ctx, fn z => rAir z - rTarget, drAir, 0.0, zHi, 1.0e~14, 60)
                end
          in
            (Math.atan2 (xDeg, ~yDeg), clamp (~halfPi, halfPi, halfPi - 2.0 * zeta))
          end
      | CYP =>
          let
            val mu = pvGet (pvParams, 1, 1.0)
            val lam = pvGet (pvParams, 2, 1.0)
            val _ = if Real.abs (mu + lam) < 1.0e~12 orelse Real.abs lam < 1.0e~12 then
                      singularErr (ctx, "CYP invalid mu/lambda")
                    else ()
            val phi = u / lam
          in
            if Real.abs phi > pi + 1.0e~10 then
              singularErr (ctx, "CYP longitude outside [-pi, pi]")
            else
              let
                val eta = v / (mu + lam)
                val q = (eta * mu) / Math.sqrt (1.0 + eta * eta)
              in
                if Real.abs q > 1.0 + 1.0e~11 then
                  singularErr (ctx, "CYP latitude out of domain")
                else
                  let
                    val psi = Math.atan2 (eta, 1.0)
                    val chi = Math.asin (clamp (~1.0, 1.0, q))
                    val t1 = wrapPiRad (psi + chi)
                    val t2 = wrapPiRad (psi + pi - chi)
                    fun valid t =
                      if Real.abs t > halfPi + 1.0e~10 then false
                      else
                        let
                          val tc = clamp (~halfPi, halfPi, t)
                          val d = mu + Math.cos tc
                        in
                          Real.abs d > 1.0e~12 andalso Real.abs (Math.sin tc / d - eta) < 1.0e~9
                        end
                    val theta =
                      if valid t1 then clamp (~halfPi, halfPi, t1)
                      else if valid t2 then clamp (~halfPi, halfPi, t2)
                      else singularErr (ctx, "CYP coordinate out of domain")
                  in
                    (wrapPiRad phi, theta)
                  end
              end
          end
      | CEA =>
          let
            val lam = pvGet (pvParams, 1, 1.0)
            val _ = if lam <= 0.0 then singularErr (ctx, "CEA lambda must be > 0") else ()
            val phi = u
            val s = v * lam
          in
            if Real.abs phi > pi + 1.0e~10 orelse Real.abs s > 1.0 + 1.0e~11 then
              singularErr (ctx, "CEA coordinate outside projection boundary")
            else
              (wrapPiRad phi, Math.asin (clamp (~1.0, 1.0, s)))
          end
      | CAR =>
          if Real.abs u > pi + 1.0e~10 orelse Real.abs v > halfPi + 1.0e~11 then
            singularErr (ctx, "CAR coordinate outside [-180, 180] x [-90, 90]")
          else
            (wrapPiRad u, clamp (~halfPi, halfPi, v))
      | MER =>
          if Real.abs u > pi + 1.0e~10 then
            singularErr (ctx, "MER longitude outside [-180, 180]")
          else
            let
              val e = Math.exp v
            in
              if not (Real.isFinite e) then
                singularErr (ctx, "MER y coordinate overflowed")
              else
                (wrapPiRad u, clamp (~halfPi, halfPi, 2.0 * Math.atan e - halfPi))
            end
      | SFL =>
          if Real.abs v > halfPi + 1.0e~11 then
            singularErr (ctx, "SFL latitude outside [-90, 90]")
          else
            let
              val theta = clamp (~halfPi, halfPi, v)
              val ct = Math.cos theta
              val phi =
                if ct < 1.0e~13 then
                  if Real.abs u > 1.0e~10 then singularErr (ctx, "SFL outside pole") else 0.0
                else
                  u / ct
            in
              if Real.abs phi > pi + 1.0e~10 then
                singularErr (ctx, "SFL coordinate outside sinusoidal globe")
              else
                (wrapPiRad phi, theta)
            end
      | PAR =>
          let val s = v / pi
          in
            if Real.abs s > 0.5 + 1.0e~11 then
              singularErr (ctx, "PAR coordinate outside parabolic boundary")
            else
              let
                val theta = 3.0 * Math.asin (clamp (~0.5, 0.5, s))
                val d = 2.0 * Math.cos ((2.0 / 3.0) * theta) - 1.0
                val phi =
                  if Real.abs d < 1.0e~13 then
                    if Real.abs u > 1.0e~10 then singularErr (ctx, "PAR outside pole") else 0.0
                  else
                    u / d
              in
                if Real.abs phi > pi + 1.0e~10 then
                  singularErr (ctx, "PAR coordinate outside parabolic globe")
                else
                  (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
              end
          end
      | MOL =>
          let val s = v / Math.sqrt 2.0
          in
            if Real.abs s > 1.0 + 1.0e~11 then
              singularErr (ctx, "MOL coordinate outside Mollweide ellipse")
            else
              let
                val gamma = Math.asin (clamp (~1.0, 1.0, s))
                val cg = Math.cos gamma
                val phi =
                  if cg < 1.0e~13 then
                    if Real.abs u > 1.0e~10 then singularErr (ctx, "MOL outside pole") else 0.0
                  else
                    u / (((2.0 * Math.sqrt 2.0) / pi) * cg)
              in
                if Real.abs phi > pi + 1.0e~10 then
                  singularErr (ctx, "MOL coordinate outside Mollweide ellipse")
                else
                  let
                    val st = clamp (~1.0, 1.0, (2.0 * gamma + Math.sin (2.0 * gamma)) / pi)
                  in
                    (wrapPiRad phi, Math.asin st)
                  end
              end
          end
      | AIT =>
          let
            val u4 = u / 4.0
            val v2 = v / 2.0
            val z2 = 1.0 - u4 * u4 - v2 * v2
          in
            if z2 < 0.5 - 1.0e~10 then
              singularErr (ctx, "AIT coordinate outside Aitoff ellipse")
            else
              let
                val z = Math.sqrt (Real.max (0.0, z2))
                val phi = 2.0 * Math.atan2 (0.5 * z * u, 2.0 * z2 - 1.0)
                val st = clamp (~1.0, 1.0, v * z)
              in
                (wrapPiRad phi, Math.asin st)
              end
          end
      | COP =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val ce = Math.cos eta
            val _ = if Real.abs ce < 1.0e~12 then singularErr (ctx, "COP cos(eta) = 0 invalid") else ()
            val cCone = Math.sin thetaA
          in
            if Real.abs cCone < 1.0e~12 then
              let val phi = u / ce
              in
                if Real.abs phi > pi + 1.0e~10 then singularErr (ctx, "COP longitude out of range")
                else (wrapPiRad phi, Math.atan (v / ce))
              end
            else
              let
                val y0 = radToDeg * ce / Math.tan thetaA
                val sgnC = sgnNonNeg cCone
                val r = sgnC * hypot2 (xDeg, y0 - yDeg)
                val theta = thetaA + Math.atan2 (y0 - r, radToDeg * ce)
                val phi =
                  if Real.abs r < 1.0e~12 then 0.0
                  else Math.atan2 (sgnC * xDeg, sgnC * (y0 - yDeg)) / cCone
              in
                if Real.abs phi > pi + 1.0e~10 orelse Real.abs theta > halfPi + 1.0e~10 then
                  singularErr (ctx, "COP coordinate out of domain")
                else
                  (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
              end
          end
      | COE =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val t1 = thetaA - eta
            val t2 = thetaA + eta
            val s1 = Math.sin t1
            val s2 = Math.sin t2
            val cCone = 0.5 * (s1 + s2)
          in
            if Real.abs cCone < 1.0e~12 then
              let
                val ct1 = Math.cos t1
                val phi = u / ct1
                val st = v * ct1
              in
                if Real.abs phi > pi + 1.0e~10 orelse Real.abs st > 1.0 + 1.0e~11 then
                  singularErr (ctx, "COE coordinate out of domain")
                else
                  (wrapPiRad phi, Math.asin (clamp (~1.0, 1.0, st)))
              end
            else
              let
                val psi = 1.0 + s1 * s2
                val y0 = (radToDeg / cCone) * Math.sqrt (Real.max (0.0, psi - 2.0 * cCone * Math.sin thetaA))
                val sgnC = sgnNonNeg cCone
                val r = sgnC * hypot2 (xDeg, y0 - yDeg)
                val w = (r * cCone / radToDeg)
                val st = (psi - w * w) / (2.0 * cCone)
                val phi =
                  if Real.abs r < 1.0e~12 then 0.0
                  else Math.atan2 (sgnC * xDeg, sgnC * (y0 - yDeg)) / cCone
              in
                if Real.abs phi > pi + 1.0e~10 orelse Real.abs st > 1.0 + 1.0e~11 then
                  singularErr (ctx, "COE coordinate out of domain")
                else
                  (wrapPiRad phi, Math.asin (clamp (~1.0, 1.0, st)))
              end
          end
      | COD =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val sa = Math.sin thetaA
          in
            if Real.abs sa < 1.0e~12 then
              let val phi = u / Math.cos eta
              in
                if Real.abs phi > pi + 1.0e~10 orelse Real.abs v > halfPi + 1.0e~11 then
                  singularErr (ctx, "COD coordinate out of domain")
                else
                  (wrapPiRad phi, clamp (~halfPi, halfPi, v))
              end
            else
              let
                val (cCone, y0) =
                  if Real.abs eta < 1.0e~9 then
                    (sa, radToDeg / Math.tan thetaA)
                  else
                    (sa * Math.sin eta / eta,
                     radToDeg * (eta / Math.tan eta) / Math.tan thetaA)
                val sgnC = sgnNonNeg cCone
                val r = sgnC * hypot2 (xDeg, y0 - yDeg)
                val theta = thetaA + (y0 - r) * degToRad
                val phi =
                  if Real.abs r < 1.0e~12 then 0.0
                  else Math.atan2 (sgnC * xDeg, sgnC * (y0 - yDeg)) / cCone
              in
                if Real.abs phi > pi + 1.0e~10 orelse Real.abs theta > halfPi + 1.0e~11 then
                  singularErr (ctx, "COD coordinate out of domain")
                else
                  (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
              end
          end
      | COO =>
          let
            val thetaA = pvGet (pvParams, 1, 0.0) * degToRad
            val eta = pvGet (pvParams, 2, 0.0) * degToRad
            val t1 = thetaA - eta
            val t2 = thetaA + eta
            val c1 = Math.cos t1
            val c2 = Math.cos t2
            val z1 = Math.tan (0.5 * (halfPi - t1))
            val z2 = Math.tan (0.5 * (halfPi - t2))
            val _ = if c1 <= 1.0e~13 orelse c2 <= 1.0e~13 orelse z1 <= 1.0e~13 orelse z2 <= 1.0e~13 then
                      singularErr (ctx, "COO invalid standard parallels")
                    else ()
            val cCone =
              if Real.abs eta < 1.0e~9 then Math.sin thetaA
              else Math.ln (c2 / c1) / Math.ln (z2 / z1)
          in
            if Real.abs cCone < 1.0e~12 then
              if Real.abs u > pi + 1.0e~10 then singularErr (ctx, "COO longitude out of range")
              else (wrapPiRad u, clamp (~halfPi, halfPi, 2.0 * Math.atan (Math.exp v) - halfPi))
            else
              let
                val psi = radToDeg * c1 / (cCone * Math.pow (z1, cCone))
                val za = Math.tan (0.5 * (halfPi - thetaA))
                val y0 = psi * Math.pow (za, cCone)
                val sgnC = sgnNonNeg cCone
                val r = sgnC * hypot2 (xDeg, y0 - yDeg)
                val phi =
                  if Real.abs r < 1.0e~12 then 0.0
                  else Math.atan2 (sgnC * xDeg, sgnC * (y0 - yDeg)) / cCone
                val theta =
                  if Real.abs r < 1.0e~13 then
                    if cCone > 0.0 then halfPi else ~halfPi
                  else
                    halfPi - 2.0 * Math.atan (Math.pow (r / psi, 1.0 / cCone))
              in
                if Real.abs phi > pi + 1.0e~10 then
                  singularErr (ctx, "COO longitude out of domain")
                else
                  (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
              end
          end
      | BON =>
          let
            val theta1 = pvGet (pvParams, 1, 0.0) * degToRad
          in
            if Real.abs theta1 < 1.0e~12 then
              deprojectNative (SFL, []) (xDeg, yDeg)
            else
              let
                val y0 = radToDeg * (1.0 / Math.tan theta1 + theta1)
                val sgnT = sgnNonNeg theta1
                val r = sgnT * hypot2 (xDeg, y0 - yDeg)
                val theta = (y0 - r) * degToRad
              in
                if Real.abs theta > halfPi + 1.0e~11 then
                  singularErr (ctx, "BON latitude out of domain")
                else
                  let
                    val tc = clamp (~halfPi, halfPi, theta)
                    val ct = Math.cos tc
                    val a = Math.atan2 (sgnT * xDeg, sgnT * (y0 - yDeg))
                    val phi =
                      if ct < 1.0e~13 then
                        if Real.abs r < 1.0e~9 then 0.0
                        else singularErr (ctx, "BON coordinate outside pole")
                      else
                        (r * a) / (radToDeg * ct)
                  in
                    if Real.abs phi > pi + 1.0e~10 then
                      singularErr (ctx, "BON coordinate outside domain")
                    else
                      (wrapPiRad phi, tc)
                  end
              end
          end
      | PCO =>
          if Real.abs v < 1.0e~13 then
            if Real.abs u > pi + 1.0e~10 then singularErr (ctx, "PCO longitude out of domain")
            else (wrapPiRad u, 0.0)
          else
            let
              val u2 = u * u
              fun f t =
                let val d = v - t
                in Math.sin t * (u2 + d * d) - 2.0 * Math.cos t * d end
              fun df t =
                let val d = v - t
                in Math.cos t * (u2 + d * d) - 2.0 * Math.sin t * d + 2.0 * Math.sin t * d + 2.0 * Math.cos t end
              val (tLo, tHi) =
                if v > 0.0 then (0.0, Real.min (v, halfPi))
                else (Real.max (v, ~halfPi), 0.0)
              val theta = solveBracketed1D (ctx, f, df, tLo, tHi, 1.0e~14, 60)
              val phi =
                if Real.abs theta < 1.0e~8 then u
                else
                  let
                    val st = Math.sin theta
                    val cotT = Math.cos theta / st
                    val sgnT = sgnNonNeg theta
                    val a = Math.atan2 (sgnT * u, sgnT * (cotT - (v - theta)))
                  in
                    a / st
                  end
            in
              if Real.abs phi > pi + 1.0e~10 then
                singularErr (ctx, "PCO coordinate outside polyconic globe")
              else
                (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
            end
      | TSC =>
          let
            val (face, xf, yf) = degToQuadFace (xDeg, yDeg)
            val (phi, theta) = quadFaceToPhiTheta (face, xf, yf)
          in
            (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
          end
      | CSC =>
          let
            val (face, xf, yf) = degToQuadFace (xDeg, yDeg)
            val (xi, eta) = cscInvertFace (xf, yf)
            val (phi, theta) = quadFaceToPhiTheta (face, xi, eta)
          in
            (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
          end
      | QSC =>
          let
            val (face, xf, yf) = degToQuadFace (xDeg, yDeg)
            val (xi, eta) = qscFaceInv (xf, yf)
            val (phi, theta) = quadFaceToPhiTheta (face, xi, eta)
          in
            (wrapPiRad phi, clamp (~halfPi, halfPi, theta))
          end
      | HPX =>
          let
            val h = pvGet (pvParams, 1, 4.0)
            val k = pvGet (pvParams, 2, 3.0)
          in
            hpxInv (h, k) (xDeg, yDeg)
          end
      | XPH =>
          let
            val q =
              if xDeg >= 0.0 andalso yDeg >= 0.0 then 0
              else if xDeg >= 0.0 andalso yDeg < 0.0 then 1
              else if xDeg < 0.0 andalso yDeg <= 0.0 then 2
              else 3
            val (xLoc, yLoc) =
              case q of
                0 => (xDeg, yDeg)
              | 1 => (~yDeg, xDeg)
              | 2 => (~xDeg, ~yDeg)
              | _ => (yDeg, ~xDeg)
            val invS2 = 1.0 / Math.sqrt 2.0
            val d = (xLoc + yLoc) * invS2
            val uDeg = (xLoc - yLoc) * invS2
            val vDeg = 90.0 - d
            val tol = 1.0e~10
          in
            if Real.abs uDeg > 45.0 + tol orelse Real.abs vDeg > 90.0 + tol then
              singularErr (ctx, "XPH coordinate outside butterfly wing")
            else
              let
                val phiCenter = (0.5 * Real.fromInt q + 0.25) * pi
                val (dphi, theta) =
                  if Real.abs vDeg <= 45.0 then
                    (uDeg * degToRad, Math.asin (clamp (~1.0, 1.0, vDeg / 67.5)))
                  else
                    let
                      val omega = clamp (0.0, 1.0, 2.0 - Real.abs vDeg / 45.0)
                      val uNorm =
                        if omega < 1.0e~13 then
                          if Real.abs uDeg > 1.0e~9 then
                            singularErr (ctx, "XPH coordinate outside polar butterfly tip")
                          else 0.0
                        else
                          uDeg / (45.0 * omega)
                    in
                      if Real.abs uNorm > 1.0 + 1.0e~9 then
                        singularErr (ctx, "XPH coordinate in notch outside butterfly")
                      else
                        let
                          val dp = 45.0 * clamp (~1.0, 1.0, uNorm) * degToRad
                          val st = sgnNonNeg vDeg * clamp (0.0, 1.0, 1.0 - (omega * omega) / 3.0)
                        in
                          (dp, Math.asin st)
                        end
                    end
              in
                (wrapPiRad (phiCenter + dphi), clamp (~halfPi, halfPi, theta))
              end
          end
    end

  (* ---- Paper II Native Spherical Euler Rotation ---- *)

  fun defaultNativeRef (proj : projection, pv2 : (int * real) list, pv1 : (int * real) list) : real * real =
    let
      val (phi0Def, theta0Def) =
        case proj of
          AZP => (0.0, halfPi)
        | SZP => (0.0, halfPi)
        | TAN => (0.0, halfPi)
        | STG => (0.0, halfPi)
        | SIN => (0.0, halfPi)
        | ARC => (0.0, halfPi)
        | ZPN => (0.0, halfPi)
        | ZEA => (0.0, halfPi)
        | AIR => (0.0, halfPi)
        | XPH => (0.0, halfPi)
        | COP => (0.0, pvGet (pv2, 1, 0.0) * degToRad)
        | COE => (0.0, pvGet (pv2, 1, 0.0) * degToRad)
        | COD => (0.0, pvGet (pv2, 1, 0.0) * degToRad)
        | COO => (0.0, pvGet (pv2, 1, 0.0) * degToRad)
        | _ => (0.0, 0.0)
      val phi0 = pvGet (pv1, 1, phi0Def * radToDeg) * degToRad
      val theta0 = pvGet (pv1, 2, theta0Def * radToDeg) * degToRad
    in
      (phi0, theta0)
    end

  type euler_pole = {
    alphaP : real,
    deltaP : real,
    phiP : real
  }

  fun computeEulerPole (alpha0 : real, delta0 : real, phi0 : real, theta0 : real,
                        lonpoleOpt : real option, latpoleDeg : real) : euler_pole =
    let
      val ctx = "Wcs.computeEulerPole"
      val phiP =
        case lonpoleOpt of
          SOME lp => lp * degToRad
        | NONE =>
            if Real.abs (phi0) < 1.0e~12 then
              if delta0 >= theta0 - 1.0e~13 then 0.0 else pi
            else
              let
                val num = Math.sin delta0 - Math.sin theta0 * Math.cos (theta0 - delta0)
              in
                if Real.abs num < 1.0e~12 then 0.0
                else if delta0 >= theta0 then 0.0 else pi
              end
    in
      if Real.abs (theta0 - halfPi) < 1.0e~12 andalso Real.abs phi0 < 1.0e~12 then
        {alphaP = alpha0, deltaP = delta0, phiP = phiP}
      else if Real.abs (theta0 + halfPi) < 1.0e~12 andalso Real.abs phi0 < 1.0e~12 then
        {alphaP = wrap2PiRad (alpha0 + pi), deltaP = ~delta0, phiP = phiP}
      else
        let
          val a = Math.sin theta0
          val b = Math.cos theta0 * Math.cos (phi0 - phiP)
          val r = hypot2 (a, b)
          val s = Math.sin delta0
          val _ =
            if Real.abs s > r + 1.0e~11 then
              singularErr (ctx, "inconsistent CRVAL/LONPOLE Euler rotation")
            else ()
          val latpole = latpoleDeg * degToRad
          val deltaP =
            if r <= 1.0e~15 then
              clamp (~halfPi, halfPi, latpole)
            else
              let
                val sr = clamp (~1.0, 1.0, s / r)
                val gamma = Math.atan2 (b, a)
                val asr = Math.asin sr
                val cand1 = wrapPiRad (asr - gamma)
                val cand2 = wrapPiRad (pi - asr - gamma)
                val valid1 = Real.abs cand1 <= halfPi + 1.0e~10
                val valid2 = Real.abs cand2 <= halfPi + 1.0e~10
              in
                if valid1 andalso valid2 then
                  let
                    val d1 = clamp (~halfPi, halfPi, cand1)
                    val d2 = clamp (~halfPi, halfPi, cand2)
                  in
                    if Real.abs (d1 - latpole) <= Real.abs (d2 - latpole) then d1 else d2
                  end
                else if valid1 then clamp (~halfPi, halfPi, cand1)
                else if valid2 then clamp (~halfPi, halfPi, cand2)
                else singularErr (ctx, "no valid native pole latitude")
              end
          val y = ~(Math.cos theta0) * Math.sin (phi0 - phiP)
          val x = Math.sin theta0 * Math.cos deltaP - Math.cos theta0 * Math.sin deltaP * Math.cos (phi0 - phiP)
          val alphaP = wrap2PiRad (alpha0 - Math.atan2 (y, x))
        in
          {alphaP = alphaP, deltaP = deltaP, phiP = phiP}
        end
    end

  fun celToNative ({alphaP, deltaP, phiP} : euler_pole) (alpha : real, delta : real) : real * real =
    let
      val da = alpha - alphaP
      val cd = Math.cos delta
      val sdp = Math.sin deltaP
      val cdp = Math.cos deltaP
      val sda = Math.sin da
      val sHalf = Math.sin (0.5 * da)
      val hav = 2.0 * sHalf * sHalf
      val x = Math.sin (delta - deltaP) + cd * sdp * hav
      val y = ~cd * sda
      val z = Math.cos (delta - deltaP) - cd * cdp * hav
      val phi = wrapPiRad (phiP + Math.atan2 (y, x))
      val theta = Math.atan2 (z, hypot2 (x, y))
    in
      (phi, theta)
    end

  fun nativeToCel ({alphaP, deltaP, phiP} : euler_pole) (phi : real, theta : real) : real * real =
    let
      val dphi = phi - phiP
      val ct = Math.cos theta
      val sdp = Math.sin deltaP
      val cdp = Math.cos deltaP
      val sdp2 = Math.sin dphi
      val sHalf = Math.sin (0.5 * dphi)
      val hav = 2.0 * sHalf * sHalf
      val x = Math.sin (theta - deltaP) + ct * sdp * hav
      val y = ~ct * sdp2
      val z = Math.cos (theta - deltaP) - ct * cdp * hav
      val alpha = wrap2PiRad (alphaP + Math.atan2 (y, x))
      val delta = Math.atan2 (z, hypot2 (x, y))
    in
      (alpha, delta)
    end

  (* ---- Distortions: SIP, TPV, TabLookup ---- *)

  fun evalPoly2D (coeffs : (int * int * real) list, u : real, v : real) : real * real * real =
    let
      fun powInt (x, n) =
        if n <= 0 then 1.0
        else if n = 1 then x
        else
          let val h = powInt (x, n div 2)
          in if n mod 2 = 0 then h * h else h * h * x end
      fun step ((p, q, c), (acc, du, dv)) =
        let
          val up = if p = 0 then 1.0 else powInt (u, p)
          val vq = if q = 0 then 1.0 else powInt (v, q)
          val acc' = acc + c * up * vq
          val du' = if p >= 1 then du + c * Real.fromInt p * powInt (u, p - 1) * vq else du
          val dv' = if q >= 1 then dv + c * up * Real.fromInt q * powInt (v, q - 1) else dv
        in
          (acc', du', dv')
        end
    in
      List.foldl step (0.0, 0.0, 0.0) coeffs
    end

  fun sipForward (sip : sip_distortion) (u : real, v : real) : real * real =
    let
      val (du, _, _) = evalPoly2D (#aCoeffs sip, u, v)
      val (dv, _, _) = evalPoly2D (#bCoeffs sip, u, v)
    in
      (u + du, v + dv)
    end

  fun sipInverse (sip : sip_distortion) (uTarget : real, vTarget : real) : real * real =
    let
      val (u0, v0) =
        case (#apCoeffs sip, #bpCoeffs sip) of
          ([], _) => (uTarget, vTarget)
        | (_, []) => (uTarget, vTarget)
        | (ap, bp) =>
            let
              val (du, _, _) = evalPoly2D (ap, uTarget, vTarget)
              val (dv, _, _) = evalPoly2D (bp, uTarget, vTarget)
            in
              (uTarget + du, vTarget + dv)
            end
      fun newton (iter, u, v) =
        let
          val (au, dAuDu, dAuDv) = evalPoly2D (#aCoeffs sip, u, v)
          val (bv, dBvDu, dBvDv) = evalPoly2D (#bCoeffs sip, u, v)
          val fu = u + au - uTarget
          val fv = v + bv - vTarget
          val err2 = fu * fu + fv * fv
          val scale = 1.0 + Real.abs u + Real.abs v
          val tol = 1.0e~12 * scale
        in
          if err2 <= tol * tol then (u, v)
          else if iter >= 50 then
            convErr ("Wcs.worldToPix", "SIP inverse Newton failed to converge")
          else
            let
              val j11 = 1.0 + dAuDu
              val j12 = dAuDv
              val j21 = dBvDu
              val j22 = 1.0 + dBvDv
              val det = j11 * j22 - j12 * j21
            in
              if Real.abs det < 1.0e~15 then
                singularErr ("Wcs.worldToPix", "singular SIP Jacobian")
              else
                let
                  val stepU = (fu * j22 - fv * j12) / det
                  val stepV = (j11 * fv - j21 * fu) / det
                in
                  if Real.abs stepU <= 1.0e~13 * scale
                     andalso Real.abs stepV <= 1.0e~13 * scale
                     andalso err2 <= 1.0e~18 * scale * scale then
                    (u, v)
                  else
                    let
                      fun backtrack (alpha, k) =
                        let
                          val un = u - alpha * stepU
                          val vn = v - alpha * stepV
                          val (aun, _, _) = evalPoly2D (#aCoeffs sip, un, vn)
                          val (bvn, _, _) = evalPoly2D (#bCoeffs sip, un, vn)
                          val funew = un + aun - uTarget
                          val fvnew = vn + bvn - vTarget
                          val errNew = funew * funew + fvnew * fvnew
                        in
                          if errNew < err2 orelse k >= 12 then (un, vn)
                          else backtrack (0.5 * alpha, k + 1)
                        end
                      val (uNext, vNext) = backtrack (1.0, 0)
                    in
                      if Real.== (uNext, u) andalso Real.== (vNext, v)
                         andalso err2 <= 1.0e~18 * scale * scale then
                        (u, v)
                      else
                        newton (iter + 1, uNext, vNext)
                    end
                end
            end
        end
    in
      newton (0, u0, v0)
    end

  (* Full 39-term TPV polynomial evaluation with exact partial derivatives *)
  fun evalTpvPoly (coeffs : (int * real) list, a : real, b : real) : real * real * real =
    let
      val r2 = a * a + b * b
      val r = Math.sqrt r2
      val a2 = a * a val a3 = a2 * a val a4 = a2 * a2 val a5 = a4 * a val a6 = a4 * a2 val a7 = a4 * a3
      val b2 = b * b val b3 = b2 * b val b4 = b2 * b2 val b5 = b4 * b val b6 = b4 * b2 val b7 = b4 * b3
      val r3 = r2 * r val r5 = r3 * r2 val r7 = r5 * r2
      val (drDa, drDb) = if r < 1.0e~15 then (0.0, 0.0) else (a / r, b / r)
      fun term m =
        case m of
          0 => (1.0, 0.0, 0.0)
        | 1 => (a, 1.0, 0.0)
        | 2 => (b, 0.0, 1.0)
        | 3 => (r, drDa, drDb)
        | 4 => (a2, 2.0 * a, 0.0)
        | 5 => (a * b, b, a)
        | 6 => (b2, 0.0, 2.0 * b)
        | 7 => (a3, 3.0 * a2, 0.0)
        | 8 => (a2 * b, 2.0 * a * b, a2)
        | 9 => (a * b2, b2, 2.0 * a * b)
        | 10 => (b3, 0.0, 3.0 * b2)
        | 11 => (r3, 3.0 * a * r, 3.0 * b * r)
        | 12 => (a4, 4.0 * a3, 0.0)
        | 13 => (a3 * b, 3.0 * a2 * b, a3)
        | 14 => (a2 * b2, 2.0 * a * b2, 2.0 * a2 * b)
        | 15 => (a * b3, b3, 3.0 * a * b2)
        | 16 => (b4, 0.0, 4.0 * b3)
        | 17 => (a5, 5.0 * a4, 0.0)
        | 18 => (a4 * b, 4.0 * a3 * b, a4)
        | 19 => (a3 * b2, 3.0 * a2 * b2, 2.0 * a3 * b)
        | 20 => (a2 * b3, 2.0 * a * b3, 3.0 * a2 * b2)
        | 21 => (a * b4, b4, 4.0 * a * b3)
        | 22 => (b5, 0.0, 5.0 * b4)
        | 23 => (r5, 5.0 * a * r3, 5.0 * b * r3)
        | 24 => (a6, 6.0 * a5, 0.0)
        | 25 => (a5 * b, 5.0 * a4 * b, a5)
        | 26 => (a4 * b2, 4.0 * a3 * b2, 2.0 * a4 * b)
        | 27 => (a3 * b3, 3.0 * a2 * b3, 3.0 * a3 * b2)
        | 28 => (a2 * b4, 2.0 * a * b4, 4.0 * a2 * b3)
        | 29 => (a * b5, b5, 5.0 * a * b4)
        | 30 => (b6, 0.0, 6.0 * b5)
        | 31 => (a7, 7.0 * a6, 0.0)
        | 32 => (a6 * b, 6.0 * a5 * b, a6)
        | 33 => (a5 * b2, 5.0 * a4 * b2, 2.0 * a5 * b)
        | 34 => (a4 * b3, 4.0 * a3 * b3, 3.0 * a4 * b2)
        | 35 => (a3 * b4, 3.0 * a2 * b4, 4.0 * a3 * b3)
        | 36 => (a2 * b5, 2.0 * a * b5, 5.0 * a2 * b4)
        | 37 => (a * b6, b6, 6.0 * a * b5)
        | 38 => (b7, 0.0, 7.0 * b6)
        | 39 => (r7, 7.0 * a * r5, 7.0 * b * r5)
        | _ => (0.0, 0.0, 0.0)
      fun add ((m, c), (valAcc, daAcc, dbAcc)) =
        let val (t, ta, tb) = term m
        in (valAcc + c * t, daAcc + c * ta, dbAcc + c * tb) end
    in
      List.foldl add (0.0, 0.0, 0.0) coeffs
    end

  fun normalizeTpv (tpv : tpv_distortion) : tpv_distortion =
    let
      val pv1 =
        if List.null (#pv1 tpv) orelse (not (pvHas (#pv1 tpv, 1)) andalso not (pvHas (#pv1 tpv, 2))) then
          (1, 1.0) :: #pv1 tpv
        else #pv1 tpv
      val pv2 =
        if List.null (#pv2 tpv) orelse (not (pvHas (#pv2 tpv, 1)) andalso not (pvHas (#pv2 tpv, 2))) then
          (1, 1.0) :: #pv2 tpv
        else #pv2 tpv
    in
      {pv1 = pv1, pv2 = pv2}
    end

  fun tpvForward (tpv : tpv_distortion) (x : real, y : real) : real * real =
    let
      val t = normalizeTpv tpv
      val (xi, _, _) = evalTpvPoly (#pv1 t, x, y)
      val (eta, _, _) = evalTpvPoly (#pv2 t, y, x)
    in
      (xi, eta)
    end

  fun tpvInverse (tpv : tpv_distortion) (xiTarget : real, etaTarget : real) : real * real =
    let
      val t = normalizeTpv tpv
      fun newton (iter, x, y) =
        let
          val (xi, dXiDx, dXiDy) = evalTpvPoly (#pv1 t, x, y)
          val (eta, dEtaDy, dEtaDx) = evalTpvPoly (#pv2 t, y, x)
          val fx = xi - xiTarget
          val fy = eta - etaTarget
          val err2 = fx * fx + fy * fy
          val scale = 1.0 + Real.abs x + Real.abs y
          val tol = 1.0e~13 * scale
        in
          if err2 <= tol * tol then (x, y)
          else if iter >= 60 then
            convErr ("Wcs.worldToPix", "TPV inverse Newton failed to converge")
          else
            let
              val det = dXiDx * dEtaDy - dXiDy * dEtaDx
            in
              if Real.abs det < 1.0e~16 then
                singularErr ("Wcs.worldToPix", "singular TPV Jacobian")
              else
                let
                  val stepX = (fx * dEtaDy - fy * dXiDy) / det
                  val stepY = (dXiDx * fy - dEtaDx * fx) / det
                in
                  if Real.abs stepX <= 1.0e~14 * scale
                     andalso Real.abs stepY <= 1.0e~14 * scale
                     andalso err2 <= 1.0e~18 * scale * scale then
                    (x, y)
                  else
                    let
                      fun backtrack (alpha, k) =
                        let
                          val xn = x - alpha * stepX
                          val yn = y - alpha * stepY
                          val (xin, _, _) = evalTpvPoly (#pv1 t, xn, yn)
                          val (etan, _, _) = evalTpvPoly (#pv2 t, yn, xn)
                          val fxn = xin - xiTarget
                          val fyn = etan - etaTarget
                          val errNew = fxn * fxn + fyn * fyn
                        in
                          if errNew < err2 orelse k >= 12 then (xn, yn)
                          else backtrack (0.5 * alpha, k + 1)
                        end
                      val (xNext, yNext) = backtrack (1.0, 0)
                    in
                      if Real.== (xNext, x) andalso Real.== (yNext, y)
                         andalso err2 <= 1.0e~18 * scale * scale then
                        (x, y)
                      else
                        newton (iter + 1, xNext, yNext)
                    end
                end
            end
        end
    in
      newton (0, xiTarget, etaTarget)
    end

  (* 2D Bilinear TabLookup distortion *)
  fun findGridCell (grid : real vector, x : real) : int * real =
    let
      val n = Vector.length grid
    in
      if x <= Vector.sub (grid, 0) then (0, 0.0)
      else if x >= Vector.sub (grid, n - 1) then (n - 2, 1.0)
      else
        let
          fun bsearch (lo, hi) =
            if hi - lo <= 1 then lo
            else
              let val mid = lo + (hi - lo) div 2
              in if x < Vector.sub (grid, mid) then bsearch (lo, mid) else bsearch (mid, hi) end
          val idx = bsearch (0, n - 1)
          val g0 = Vector.sub (grid, idx)
          val g1 = Vector.sub (grid, idx + 1)
        in
          (idx, (x - g0) / (g1 - g0))
        end
    end

  fun evalBilinear (nx : int, xGrid : real vector, yGrid : real vector, table : real vector, x : real, y : real) : real =
    let
      val (ix, tx) = findGridCell (xGrid, x)
      val (iy, ty) = findGridCell (yGrid, y)
      val v00 = Vector.sub (table, iy * nx + ix)
      val v10 = Vector.sub (table, iy * nx + ix + 1)
      val v01 = Vector.sub (table, (iy + 1) * nx + ix)
      val v11 = Vector.sub (table, (iy + 1) * nx + ix + 1)
      val v0 = v00 + tx * (v10 - v00)
      val v1 = v01 + tx * (v11 - v01)
    in
      v0 + ty * (v1 - v0)
    end

  fun tabLookupForward (xGrid, yGrid, dxTable, dyTable) (x : real, y : real) : real * real =
    let
      val nx = Vector.length xGrid
      val dx = evalBilinear (nx, xGrid, yGrid, dxTable, x, y)
      val dy = evalBilinear (nx, xGrid, yGrid, dyTable, x, y)
    in
      (x + dx, y + dy)
    end

  fun tabLookupInverse (xGrid, yGrid, dxTable, dyTable) (xTarget : real, yTarget : real) : real * real =
    let
      val nx = Vector.length xGrid
      fun fixedPoint (iter, x, y) =
        let
          val dx = evalBilinear (nx, xGrid, yGrid, dxTable, x, y)
          val dy = evalBilinear (nx, xGrid, yGrid, dyTable, x, y)
          val resX = x + dx - xTarget
          val resY = y + dy - yTarget
          val scale = 1.0 + Real.abs x + Real.abs y
          val tol = 1.0e~12 * scale
        in
          if resX * resX + resY * resY <= tol * tol then (x, y)
          else if iter >= 80 then
            convErr ("Wcs.worldToPix", "TabLookup inverse failed to converge")
          else
            let
              val xNext = xTarget - dx
              val yNext = yTarget - dy
            in
              if Real.== (xNext, x) andalso Real.== (yNext, y)
                 andalso resX * resX + resY * resY <= 1.0e~18 * scale * scale then
                (x, y)
              else
                fixedPoint (iter + 1, xNext, yNext)
            end
        end
    in
      fixedPoint (0, xTarget, yTarget)
    end

  (* ---- Paper I & III Units ---- *)

  fun angleUnitScale (unitStr : string) : real option =
    case trimAscii unitStr of
      "" => SOME 1.0
    | "deg" => SOME 1.0
    | "degree" => SOME 1.0
    | "degrees" => SOME 1.0
    | "rad" => SOME radToDeg
    | "radian" => SOME radToDeg
    | "radians" => SOME radToDeg
    | "arcmin" => SOME (1.0 / 60.0)
    | "arcminute" => SOME (1.0 / 60.0)
    | "arcminutes" => SOME (1.0 / 60.0)
    | "'" => SOME (1.0 / 60.0)
    | "arcsec" => SOME (1.0 / 3600.0)
    | "arcsecond" => SOME (1.0 / 3600.0)
    | "arcseconds" => SOME (1.0 / 3600.0)
    | "\"" => SOME (1.0 / 3600.0)
    | "mas" => SOME (1.0 / 3600000.0)
    | _ => NONE

  fun spectralUnitScale (st : spectral_type, unitStr : string) : real option =
    let val u = trimAscii unitStr
    in
      case st of
        SpecFreq =>
          (case u of
             "" => SOME 1.0
           | "Hz" => SOME 1.0
           | "kHz" => SOME 1.0e3
           | "MHz" => SOME 1.0e6
           | "GHz" => SOME 1.0e9
           | "THz" => SOME 1.0e12
           | _ => NONE)
      | SpecWave =>
          (case u of
             "" => SOME 1.0
           | "m" => SOME 1.0
           | "cm" => SOME 1.0e~2
           | "mm" => SOME 1.0e~3
           | "um" => SOME 1.0e~6
           | "micron" => SOME 1.0e~6
           | "microns" => SOME 1.0e~6
           | "nm" => SOME 1.0e~9
           | "Angstrom" => SOME 1.0e~10
           | "angstrom" => SOME 1.0e~10
           | "A" => SOME 1.0e~10
           | _ => NONE)
      | SpecAwav =>
          (case u of
             "" => SOME 1.0
           | "m" => SOME 1.0
           | "cm" => SOME 1.0e~2
           | "mm" => SOME 1.0e~3
           | "um" => SOME 1.0e~6
           | "micron" => SOME 1.0e~6
           | "microns" => SOME 1.0e~6
           | "nm" => SOME 1.0e~9
           | "Angstrom" => SOME 1.0e~10
           | "angstrom" => SOME 1.0e~10
           | "A" => SOME 1.0e~10
           | _ => NONE)
      | SpecVrad =>
          (case u of
             "" => SOME 1.0
           | "m/s" => SOME 1.0
           | "m s-1" => SOME 1.0
           | "m.s-1" => SOME 1.0
           | "km/s" => SOME 1.0e3
           | "km s-1" => SOME 1.0e3
           | "km.s-1" => SOME 1.0e3
           | _ => NONE)
      | SpecVopt =>
          (case u of
             "" => SOME 1.0
           | "m/s" => SOME 1.0
           | "m s-1" => SOME 1.0
           | "m.s-1" => SOME 1.0
           | "km/s" => SOME 1.0e3
           | "km s-1" => SOME 1.0e3
           | "km.s-1" => SOME 1.0e3
           | _ => NONE)
      | SpecVelo =>
          (case u of
             "" => SOME 1.0
           | "m/s" => SOME 1.0
           | "m s-1" => SOME 1.0
           | "m.s-1" => SOME 1.0
           | "km/s" => SOME 1.0e3
           | "km s-1" => SOME 1.0e3
           | "km.s-1" => SOME 1.0e3
           | _ => NONE)
      | SpecZopt =>
          if u = "" then SOME 1.0 else NONE
      | SpecBeta =>
          if u = "" then SOME 1.0 else NONE
    end

  fun timeUnitToDays (unitStr : string) : real option =
    case trimAscii unitStr of
      "" => SOME (1.0 / 86400.0)
    | "s" => SOME (1.0 / 86400.0)
    | "sec" => SOME (1.0 / 86400.0)
    | "ms" => SOME (1.0e~3 / 86400.0)
    | "us" => SOME (1.0e~6 / 86400.0)
    | "ns" => SOME (1.0e~9 / 86400.0)
    | "min" => SOME (1.0 / 1440.0)
    | "h" => SOME (1.0 / 24.0)
    | "hr" => SOME (1.0 / 24.0)
    | "d" => SOME 1.0
    | "day" => SOME 1.0
    | "days" => SOME 1.0
    | "yr" => SOME 365.25
    | "a" => SOME 365.25
    | _ => NONE

  fun canonicalSpectralUnit (st : spectral_type) : string =
    case st of
      SpecFreq => "Hz"
    | SpecWave => "m"
    | SpecAwav => "m"
    | SpecVrad => "m/s"
    | SpecVopt => "m/s"
    | SpecVelo => "m/s"
    | SpecZopt => ""
    | SpecBeta => ""

  (* ---- Paper III Spectral Algorithms & Tabular -TAB ---- *)

  datatype spec_algo =
      SpecLin
    | SpecLog
    | SpecGri of {g : real, m : real, alphaDeg : real, n0 : real, dn : real}
    | SpecTab of {indexVec : real vector, coordVec : real vector}

  fun parseSpecAlgo (code : string, pvs : (int * real) list, tabOpt : {indexVec : real vector, coordVec : real vector} option) : spec_algo =
    case code of
      "" => SpecLin
    | "LIN" => SpecLin
    | "LOG" => SpecLog
    | "GRI" =>
        SpecGri {
          g = pvGet (pvs, 0, 0.0),
          m = pvGet (pvs, 1, 1.0),
          alphaDeg = pvGet (pvs, 2, 0.0),
          n0 = pvGet (pvs, 3, 1.0),
          dn = pvGet (pvs, 4, 0.0)
        }
    | "TAB" =>
        (case tabOpt of
           SOME tb => SpecTab tb
         | NONE => missingErr ("Wcs.fromFitsHeader", "missing -TAB extension data for spectral axis"))
    | _ => unsuppErr ("Wcs.fromFitsHeader", "unsupported spectral algorithm -" ^ code)

  fun tab1dForward (indexVec : real vector, coordVec : real vector, psi : real) : real =
    let
      val ctx = "Wcs.pixToWorld"
      val n = Vector.length coordVec
      val _ = if n = 0 then singularErr (ctx, "empty -TAB table") else ()
    in
      if n = 1 then Vector.sub (coordVec, 0)
      else
        let
          val inc = Vector.sub (indexVec, n - 1) >= Vector.sub (indexVec, 0)
          val i0 = Vector.sub (indexVec, 0)
          val i1 = Vector.sub (indexVec, 1)
          val iLast = Vector.sub (indexVec, n - 1)
          val iPrev = Vector.sub (indexVec, n - 2)
          val loEdge = if inc then i0 - 0.5 * (i1 - i0) else i0 + 0.5 * (i0 - i1)
          val hiEdge = if inc then iLast + 0.5 * (iLast - iPrev) else iLast - 0.5 * (iPrev - iLast)
          val inBounds =
            if inc then psi >= loEdge - 1.0e~11 andalso psi <= hiEdge + 1.0e~11
            else psi <= i0 + 0.5 * (i0 - i1) + 1.0e~11 andalso psi >= iLast - 0.5 * (iPrev - iLast) - 1.0e~11
        in
          if not inBounds then
            outOfRange (ctx, "-TAB lookup index out of table range")
          else
            let
              fun findSeg (lo, hi) =
                if lo >= hi then lo
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val vk1 = Vector.sub (indexVec, mid + 1)
                  in
                    if (inc andalso psi <= vk1) orelse (not inc andalso psi >= vk1) then
                      findSeg (lo, mid)
                    else
                      findSeg (mid + 1, hi)
                  end
              val k =
                if (inc andalso psi <= i0) orelse (not inc andalso psi >= i0) then 0
                else if (inc andalso psi >= iLast) orelse (not inc andalso psi <= iLast) then n - 2
                else findSeg (0, n - 2)
              val a = Vector.sub (indexVec, k)
              val b = Vector.sub (indexVec, k + 1)
              val c0 = Vector.sub (coordVec, k)
              val c1 = Vector.sub (coordVec, k + 1)
            in
              if Real.abs (b - a) < 1.0e~15 then c0
              else c0 + ((psi - a) / (b - a)) * (c1 - c0)
            end
        end
    end

  fun tab1dInverse (indexVec : real vector, coordVec : real vector, w : real) : real =
    let
      val ctx = "Wcs.worldToPix"
      val n = Vector.length coordVec
      val _ = if n = 0 then singularErr (ctx, "empty -TAB table") else ()
    in
      if n = 1 then
        if Real.abs (w - Vector.sub (coordVec, 0)) < 1.0e~12 then Vector.sub (indexVec, 0)
        else outOfRange (ctx, "value outside 1-element -TAB table")
      else
        let
          val inc = Vector.sub (coordVec, n - 1) >= Vector.sub (coordVec, 0)
          val c0 = Vector.sub (coordVec, 0)
          val c1 = Vector.sub (coordVec, 1)
          val cLast = Vector.sub (coordVec, n - 1)
          val cPrev = Vector.sub (coordVec, n - 2)
          val inBounds =
            if inc then w >= c0 - 0.5 * (c1 - c0) - 1.0e~11 andalso w <= cLast + 0.5 * (cLast - cPrev) + 1.0e~11
            else w <= c0 + 0.5 * (c0 - c1) + 1.0e~11 andalso w >= cLast - 0.5 * (cPrev - cLast) - 1.0e~11
        in
          if not inBounds then
            outOfRange (ctx, "world value outside -TAB coordinate table range")
          else
            let
              fun findSeg (lo, hi) =
                if lo >= hi then lo
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val ck1 = Vector.sub (coordVec, mid + 1)
                  in
                    if (inc andalso w <= ck1) orelse (not inc andalso w >= ck1) then
                      findSeg (lo, mid)
                    else
                      findSeg (mid + 1, hi)
                  end
              val k =
                if (inc andalso w <= c0) orelse (not inc andalso w >= c0) then 0
                else if (inc andalso w >= cLast) orelse (not inc andalso w <= cLast) then n - 2
                else findSeg (0, n - 2)
              val a = Vector.sub (coordVec, k)
              val b = Vector.sub (coordVec, k + 1)
              val i0 = Vector.sub (indexVec, k)
              val i1 = Vector.sub (indexVec, k + 1)
            in
              if Real.abs (b - a) < 1.0e~15 then i0
              else i0 + ((w - a) / (b - a)) * (i1 - i0)
            end
        end
    end

  fun specForward (st : spectral_type, algo : spec_algo, crval : real, x : real) : real =
    let
      val ctx = "Wcs.pixToWorld"
    in
      case algo of
        SpecLin => crval + x
      | SpecLog =>
          if Real.abs crval < 1.0e~300 then
            singularErr (ctx, "-LOG requires non-zero CRVAL")
          else
            crval * Math.exp (x / crval)
      | SpecGri {g, m, alphaDeg, n0, dn} =>
          let
            val mg = m * g
            val eps = alphaDeg * degToRad
            val se = Math.sin eps
            val denom = mg - dn * se
          in
            if Real.abs denom < 1.0e~18 then
              singularErr (ctx, "-GRI singular grating/prism dispersion")
            else
              let
                fun toWave s =
                  case st of
                    SpecWave => s
                  | SpecAwav => s
                  | SpecFreq => if Real.abs s < 1.0e~300 then singularErr (ctx, "zero frequency") else cLight / s
                  | _ => s
                fun fromWave w =
                  case st of
                    SpecWave => w
                  | SpecAwav => w
                  | SpecFreq => if Real.abs w < 1.0e~300 then singularErr (ctx, "zero wavelength") else cLight / w
                  | _ => w
                val w0 = toWave crval
                val scale =
                  case st of
                    SpecFreq => ~(cLight / (crval * crval))
                  | _ => 1.0
                val xW = x * scale
                val sBeta0 = n0 * se - mg * w0
                val _ = if Real.abs sBeta0 >= 1.0 - 1.0e~12 then singularErr (ctx, "-GRI impossible central angle") else ()
                val beta0 = Math.asin sBeta0
                val cb0 = Math.cos beta0
                val k = (dn * se - mg) / (cb0 * cb0 * cb0)
                val beta = Math.atan (Math.tan beta0 + k * xW)
                val w = ((n0 - dn * w0) * se - Math.sin beta) / denom
              in
                fromWave w
              end
          end
      | SpecTab {indexVec, coordVec} =>
          tab1dForward (indexVec, coordVec, crval + x)
    end

  fun specInverse (st : spectral_type, algo : spec_algo, crval : real, w : real) : real =
    let
      val ctx = "Wcs.worldToPix"
    in
      case algo of
        SpecLin => w - crval
      | SpecLog =>
          if Real.abs crval < 1.0e~300 orelse w / crval <= 0.0 then
            singularErr (ctx, "-LOG inverse requires positive world/CRVAL ratio")
          else
            crval * Math.ln (w / crval)
      | SpecGri {g, m, alphaDeg, n0, dn} =>
          let
            val mg = m * g
            val eps = alphaDeg * degToRad
            val se = Math.sin eps
            val denom = mg - dn * se
          in
            if Real.abs denom < 1.0e~18 then
              singularErr (ctx, "-GRI singular grating/prism dispersion")
            else
              let
                fun toWave s =
                  case st of
                    SpecWave => s
                  | SpecAwav => s
                  | SpecFreq => if Real.abs s < 1.0e~300 then singularErr (ctx, "zero frequency") else cLight / s
                  | _ => s
                val w0 = toWave crval
                val wVal = toWave w
                val scale =
                  case st of
                    SpecFreq => ~(cLight / (crval * crval))
                  | _ => 1.0
                val sBeta0 = n0 * se - mg * w0
                val _ = if Real.abs sBeta0 >= 1.0 - 1.0e~12 then singularErr (ctx, "-GRI impossible central angle") else ()
                val beta0 = Math.asin sBeta0
                val cb0 = Math.cos beta0
                val k = (dn * se - mg) / (cb0 * cb0 * cb0)
                val sBeta = (n0 + dn * (wVal - w0)) * se - mg * wVal
              in
                if Real.abs sBeta >= 1.0 - 1.0e~12 then
                  singularErr (ctx, "-GRI wavelength outside diffracted range")
                else
                  let
                    val beta = Math.asin sBeta
                    val xW = (Math.tan beta - Math.tan beta0) / k
                  in
                    xW / scale
                  end
              end
          end
      | SpecTab {indexVec, coordVec} =>
          tab1dInverse (indexVec, coordVec, w) - crval
    end

  (* ---- Axis Classification & Compiled WCS Representation ---- *)

  datatype axis_kind =
      AxLinear
    | AxCelLon of projection
    | AxCelLat of projection
    | AxSpectral of spectral_type * spec_algo
    | AxTime of {
        scale : AstroTime.scale,
        unitDays : real,
        refTime : AstroTime.t,
        tabOpt : {indexVec : real vector, coordVec : real vector} option
      }
    | AxTab of {indexVec : real vector, coordVec : real vector}

  type axis_desc = {
    ctype : string,
    cunit : string,
    crpix : real,
    crval : real,     (* Canonical units: deg (celestial), SI (spectral), unitDays (time), or raw (linear). *)
    cdelt : real,     (* Canonical units per pixel when PC+CDELT used; 1.0 when CD used directly. *)
    unitScale : real, (* Multiplier converting header units -> canonical units. *)
    kind : axis_kind,
    pvs : (int * real) list
  }

  type cel_info = {
    lonAx : int,
    latAx : int,
    proj : projection,
    frame : AstroFrame.frame,
    pole : euler_pole,
    phi0 : real,
    theta0 : real,
    lonpoleOpt : real option,
    latpoleDeg : real,
    pvLon : (int * real) list,
    pvLat : (int * real) list,
    distortion : distortion
  }

  type t = {
    naxis : int,
    axes : axis_desc vector,
    matrix : real vector,    (* Row-major naxis x naxis effective matrix in canonical units/pix. *)
    invMatrix : real vector, (* Row-major naxis x naxis inverse matrix. *)
    isCdMatrix : bool,
    celestial : cel_info option,
    specAx : int option,
    timeAx : int option
  }

  fun parseProjectionCode (s : string) : projection option =
    case s of
      "AZP" => SOME AZP | "SZP" => SOME SZP | "TAN" => SOME TAN | "STG" => SOME STG
    | "SIN" => SOME SIN | "ARC" => SOME ARC | "ZPN" => SOME ZPN | "ZEA" => SOME ZEA
    | "AIR" => SOME AIR | "CYP" => SOME CYP | "CEA" => SOME CEA | "CAR" => SOME CAR
    | "MER" => SOME MER | "SFL" => SOME SFL | "PAR" => SOME PAR | "MOL" => SOME MOL
    | "AIT" => SOME AIT | "COP" => SOME COP | "COE" => SOME COE | "COD" => SOME COD
    | "COO" => SOME COO | "BON" => SOME BON | "PCO" => SOME PCO | "TSC" => SOME TSC
    | "CSC" => SOME CSC | "QSC" => SOME QSC | "HPX" => SOME HPX | "XPH" => SOME XPH
    | "GLS" => SOME SFL (* Historical GLS alias for SFL per Paper II *)
    | "TPV" => SOME TAN
    | _ => NONE

  fun projToCode (p : projection) : string =
    case p of
      AZP => "AZP" | SZP => "SZP" | TAN => "TAN" | STG => "STG"
    | SIN => "SIN" | ARC => "ARC" | ZPN => "ZPN" | ZEA => "ZEA"
    | AIR => "AIR" | CYP => "CYP" | CEA => "CEA" | CAR => "CAR"
    | MER => "MER" | SFL => "SFL" | PAR => "PAR" | MOL => "MOL"
    | AIT => "AIT" | COP => "COP" | COE => "COE" | COD => "COD"
    | COO => "COO" | BON => "BON" | PCO => "PCO" | TSC => "TSC"
    | CSC => "CSC" | QSC => "QSC" | HPX => "HPX" | XPH => "XPH"

  fun parseSpectralType (prefix : string) : spectral_type option =
    case prefix of
      "FREQ" => SOME SpecFreq
    | "WAVE" => SOME SpecWave
    | "AWAV" => SOME SpecAwav
    | "VRAD" => SOME SpecVrad
    | "VOPT" => SOME SpecVopt
    | "ZOPT" => SOME SpecZopt
    | "VELO" => SOME SpecVelo
    | "BETA" => SOME SpecBeta
    | _ => NONE

  fun splitCtype (ctype : string) : string * string list =
    let
      val upper = toUpper (trimAscii ctype)
      val parts = String.fields (fn c => c = #"-") upper
      val nonEmpty = List.filter (fn p => p <> "") parts
    in
      case nonEmpty of
        [] => ("", [])
      | hd :: tl => (hd, tl)
    end

  fun invertSquareMatrix (ctx : string, n : int, m : real vector) : real vector =
    if n = 1 then
      let val a = Vector.sub (m, 0)
      in
        if Real.abs a < 1.0e~300 then singularErr (ctx, "singular 1x1 WCS matrix")
        else Vector.fromList [1.0 / a]
      end
    else if n = 2 then
      let
        val a = Vector.sub (m, 0)
        val b = Vector.sub (m, 1)
        val c = Vector.sub (m, 2)
        val d = Vector.sub (m, 3)
        val det = a * d - b * c
      in
        if Real.abs det < 1.0e~300 then singularErr (ctx, "singular 2x2 WCS matrix")
        else Vector.fromList [d / det, ~b / det, ~c / det, a / det]
      end
    else
      let
        val mat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [r, c] => Vector.sub (m, r * n + c) | _ => 0.0)
        val invMat =
          Lapack.inv mat
            handle TensorError.TensorError {message, ...} => singularErr (ctx, message)
      in
        Tensor.toVector invMat
      end

  fun parseIsoInScale (ctx : string, sc : AstroTime.scale, text : string) : AstroTime.t =
    let
      val s0 = trimAscii text
      val hasTime =
        let
          val n0 = String.size s0
          fun findSep i =
            if i >= n0 then false
            else
              let val c = String.sub (s0, i) in
                c = #"T" orelse c = #"t" orelse c = #" " orelse findSep (i + 1)
              end
        in
          findSep 0
        end
      val fullText = if hasTime then s0 else s0 ^ "T00:00:00"
      (* Validate syntax via AstroTime.fromIsoUtc first. *)
      val utcTm = AstroTime.fromIsoUtc fullText
    in
      if sc = AstroTime.UTC then utcTm
      else
        let
          val s = fullText
          val n = String.size s
          val (yearNeg, pos0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun scanDigits i =
            if i < n andalso String.sub (s, i) >= #"0" andalso String.sub (s, i) <= #"9"
            then scanDigits (i + 1) else i
          val yEnd = scanDigits pos0
          val yearAbs = Option.valOf (Int.fromString (String.substring (s, pos0, yEnd - pos0)))
          val year = if yearNeg then ~yearAbs else yearAbs
          val month = Option.valOf (Int.fromString (String.substring (s, yEnd + 1, 2)))
          val day = Option.valOf (Int.fromString (String.substring (s, yEnd + 4, 2)))
          val h = Option.valOf (Int.fromString (String.substring (s, yEnd + 7, 2)))
          val mi = Option.valOf (Int.fromString (String.substring (s, yEnd + 10, 2)))
          val secEnd =
            let
              fun scanSec i =
                if i < n andalso ((String.sub (s, i) >= #"0" andalso String.sub (s, i) <= #"9") orelse String.sub (s, i) = #".")
                then scanSec (i + 1) else i
            in scanSec (yEnd + 13) end
          val secStr = String.substring (s, yEnd + 13, secEnd - (yEnd + 13))
          val se = Option.getOpt (Real.fromString secStr, 0.0)
        in
          AstroTime.fromYmdHms (sc, {year = year, month = month, day = day, hour = h, minute = mi, second = se})
        end
    end
    handle AstroError.Error {message, ...} => formatErr (ctx, "invalid DATEREF: " ^ message)

  (* ---- Pure header card helpers and -TAB extension resolution ---- *)

  type card_map = header_val StringMap.map

  fun buildCardMap (cards : header_card list) : card_map =
    List.foldl (fn ((k, v), m) => StringMap.insertIfAbsent (m, toUpper (trimAscii k), v))
      StringMap.empty cards

  fun findCard (cmap : card_map, kw : string) : header_val option =
    StringMap.find (cmap, toUpper (trimAscii kw))

  fun hdrGetString (cmap : card_map, kw : string) : string option =
    case findCard (cmap, kw) of
      SOME (HdrString s) => SOME s
    | _ => NONE

  fun hdrGetInt (cmap : card_map, kw : string) : int option =
    case findCard (cmap, kw) of
      SOME (HdrInt n) =>
        (SOME (IntInf.toInt n)
         handle Overflow => outOfRange ("Wcs.fromHeaderCards", "integer keyword '" ^ kw ^ "' overflows int"))
    | _ => NONE

  fun hdrGetReal (cmap : card_map, kw : string) : real option =
    case findCard (cmap, kw) of
      SOME (HdrReal r) => SOME r
    | SOME (HdrInt n) => SOME (Real.fromLargeInt n)
    | _ => NONE

  fun hdrSetCard (cards : header_card list, kw : string, v : header_val) : header_card list =
    let
      val up = toUpper (trimAscii kw)
      fun go [] = [(up, v)]
        | go ((k, oldV) :: rest) =
            if toUpper (trimAscii k) = up then (up, v) :: rest
            else (k, oldV) :: go rest
    in
      go cards
    end

  fun findTabColumn (tbl : tab_table, name : string) : real vector option =
    let
      val target = toUpper (trimAscii name)
      fun loop [] = NONE
        | loop ((colName, vec) :: rest) =
            if toUpper (trimAscii colName) = target then SOME vec
            else loop rest
    in
      loop (#columns tbl)
    end

  fun resolveTab1D (ctx : string, cmap : card_map, suf : string, axIdx : int, resolveTab : {extName : string, extVer : int option} -> tab_table option) : {indexVec : real vector, coordVec : real vector} =
    let
      val axS = Int.toString axIdx
      val extName =
        case hdrGetString (cmap, "PS" ^ axS ^ "_0" ^ suf) of
          SOME s => s
        | NONE =>
            (case hdrGetString (cmap, "PS" ^ axS ^ "_0") of
               SOME s => s
             | NONE => "WCS-TAB")
      val coordCol =
        case hdrGetString (cmap, "PS" ^ axS ^ "_1" ^ suf) of
          SOME s => s
        | NONE =>
            (case hdrGetString (cmap, "PS" ^ axS ^ "_1") of
               SOME s => s
             | NONE => "COORDS")
      val indexColOpt =
        case hdrGetString (cmap, "PS" ^ axS ^ "_2" ^ suf) of
          SOME s => SOME s
        | NONE => hdrGetString (cmap, "PS" ^ axS ^ "_2")
      val extVerOpt =
        case hdrGetInt (cmap, "PV" ^ axS ^ "_1" ^ suf) of
          SOME v => SOME v
        | NONE => hdrGetInt (cmap, "PV" ^ axS ^ "_1")
      val tbl =
        case resolveTab {extName = extName, extVer = extVerOpt} of
          SOME t => t
        | NONE => missingErr (ctx, "missing -TAB extension '" ^ extName ^ "'")
      fun extractRealVec colName =
        case findTabColumn (tbl, colName) of
          NONE => formatErr (ctx, "-TAB table column '" ^ colName ^ "' not found")
        | SOME vec =>
            if Vector.length vec = 0 then
              formatErr (ctx, "-TAB table column '" ^ colName ^ "' is empty")
            else vec
      val coordVec = extractRealVec coordCol
      val n = Vector.length coordVec
      val _ =
        if n = 0 then
          formatErr (ctx, "-TAB coordinate vector '" ^ coordCol ^ "' is empty")
        else if not (Vector.all Real.isFinite coordVec) then
          formatErr (ctx, "-TAB coordinate vector '" ^ coordCol ^ "' contains non-finite value")
        else ()
      val indexVec =
        case indexColOpt of
          SOME idxCol =>
            (case findTabColumn (tbl, idxCol) of
               SOME iv =>
                 let
                   val _ =
                     if Vector.length iv <> n then
                       formatErr (ctx, "-TAB index vector length mismatch")
                     else if not (Vector.all Real.isFinite iv) then
                       formatErr (ctx, "-TAB index vector '" ^ idxCol ^ "' contains non-finite value")
                     else ()
                 in
                   iv
                 end
             | NONE => Vector.tabulate (n, fn i => Real.fromInt (i + 1)))
        | NONE => Vector.tabulate (n, fn i => Real.fromInt (i + 1))
      val () =
        if n >= 2 then
          let
            val d0 = Vector.sub (indexVec, 1) - Vector.sub (indexVec, 0)
            fun isMono i =
              if i + 1 >= n then true
              else
                let val d = Vector.sub (indexVec, i + 1) - Vector.sub (indexVec, i)
                in
                  if d0 > 0.0 then d > 0.0 andalso isMono (i + 1)
                  else if d0 < 0.0 then d < 0.0 andalso isMono (i + 1)
                  else false
                end
          in
            if not (isMono 0) then
              formatErr (ctx, "-TAB index vector must be strictly monotonic")
            else ()
          end
        else ()
    in
      {indexVec = indexVec, coordVec = coordVec}
    end

  fun resolveTabLookup (ctx : string, cmap : card_map, resolveTab : {extName : string, extVer : int option} -> tab_table option) : distortion option =
    let
      val cp1 = Option.map toUpper (hdrGetString (cmap, "CPDIS1"))
      val cp2 = Option.map toUpper (hdrGetString (cmap, "CPDIS2"))
      val d1 = Option.map toUpper (hdrGetString (cmap, "D2IMDIS1"))
      val d2 = Option.map toUpper (hdrGetString (cmap, "D2IMDIS2"))
      val hasLookup =
        cp1 = SOME "LOOKUP" orelse cp2 = SOME "LOOKUP"
        orelse d1 = SOME "LOOKUP" orelse d2 = SOME "LOOKUP"
    in
      if not hasLookup then NONE
      else
        let
          val extName =
            case hdrGetString (cmap, "DP1.EXTNAME") of
              SOME s => s
            | NONE =>
                (case hdrGetString (cmap, "D2IMEXT") of
                   SOME s => s
                 | NONE => "WCSDVARR")
          val extVer = Option.getOpt (hdrGetInt (cmap, "DP1.EXTVER"), 1)
          val tbl =
            case resolveTab {extName = extName, extVer = SOME extVer} of
              SOME t => t
            | NONE => missingErr (ctx, "missing lookup extension '" ^ extName ^ "'")
          fun getFiniteReals name =
            case findTabColumn (tbl, name) of
              SOME raw =>
                let
                  val _ = Vector.app (fn r =>
                    if Real.isFinite r then ()
                    else formatErr (ctx, "lookup table column '" ^ name ^ "' contains non-finite value")) raw
                in
                  SOME raw
                end
            | NONE => NONE
          fun isStrictlyInc (v : real vector) : bool =
            let
              val len = Vector.length v
              fun loop i =
                if i + 1 >= len then true
                else if Vector.sub (v, i) < Vector.sub (v, i + 1) then loop (i + 1)
                else false
            in
              len >= 2 andalso loop 0
            end
          val xg = case getFiniteReals "XGRID" of SOME v => v | NONE => Vector.fromList [0.0, 1.0]
          val yg = case getFiniteReals "YGRID" of SOME v => v | NONE => Vector.fromList [0.0, 1.0]
          val nx = Vector.length xg
          val ny = Vector.length yg
          val _ =
            if not (isStrictlyInc xg) orelse not (isStrictlyInc yg) then
              formatErr (ctx, "lookup table XGRID/YGRID must be strictly increasing with length >= 2")
            else ()
          val dxt = case getFiniteReals "DX" of SOME v => v | NONE => Vector.tabulate (nx * ny, fn _ => 0.0)
          val dyt = case getFiniteReals "DY" of SOME v => v | NONE => Vector.tabulate (nx * ny, fn _ => 0.0)
          val _ =
            if Vector.length dxt <> nx * ny orelse Vector.length dyt <> nx * ny then
              formatErr (ctx, "lookup table DX/DY size does not match XGRID * YGRID")
            else ()
        in
          SOME (TabLookup {extName = extName, xGrid = xg, yGrid = yg, dxTable = dxt, dyTable = dyt})
        end
    end

  (* ---- Parsing from pure header cards ---- *)

  fun parseSipFromHeader (ctx : string, cmap : card_map, suf : string) : sip_distortion =
    let
      fun getIntKey k =
        case hdrGetInt (cmap, k ^ suf) of
          SOME v => SOME v
        | NONE => hdrGetInt (cmap, k)
      fun getRealKey k =
        case hdrGetReal (cmap, k ^ suf) of
          SOME v => SOME v
        | NONE => hdrGetReal (cmap, k)
      val aOrder = Option.getOpt (getIntKey "A_ORDER", 0)
      val bOrder = Option.getOpt (getIntKey "B_ORDER", 0)
      val apOrder = getIntKey "AP_ORDER"
      val bpOrder = getIntKey "BP_ORDER"
      fun checkOrdOpt NONE = ()
        | checkOrdOpt (SOME k) =
            if k < 0 orelse k > 20 then formatErr (ctx, "invalid SIP inverse polynomial order")
            else ()
      val _ =
        if aOrder < 0 orelse bOrder < 0 orelse aOrder > 20 orelse bOrder > 20 then
          formatErr (ctx, "invalid SIP polynomial order")
        else (checkOrdOpt apOrder; checkOrdOpt bpOrder)
      fun collectCoeffs (prefix, maxOrd) =
        let
          fun loopP (p, acc) =
            if p > maxOrd then List.rev acc
            else
              let
                fun loopQ (q, accQ) =
                  if p + q > maxOrd then accQ
                  else
                    let
                      val key = prefix ^ "_" ^ Int.toString p ^ "_" ^ Int.toString q
                    in
                      case getRealKey key of
                        SOME c => loopQ (q + 1, (p, q, ensureFinite (ctx, key, c)) :: accQ)
                      | NONE => loopQ (q + 1, accQ)
                    end
              in
                loopP (p + 1, loopQ (0, acc))
              end
        in
          loopP (0, [])
        end
    in
      {
        aOrder = aOrder,
        bOrder = bOrder,
        aCoeffs = collectCoeffs ("A", aOrder),
        bCoeffs = collectCoeffs ("B", bOrder),
        apOrder = apOrder,
        bpOrder = bpOrder,
        apCoeffs = case apOrder of SOME ord => collectCoeffs ("AP", ord) | NONE => [],
        bpCoeffs = case bpOrder of SOME ord => collectCoeffs ("BP", ord) | NONE => []
      }
    end

  fun parsePvList (ctx : string, cards : header_card list, suf : string, axIdx : int) : (int * real) list =
    let
      val prefix = "PV" ^ Int.toString axIdx ^ "_"
      fun extractM kw =
        let
          val np = String.size prefix
          val nkw = String.size kw
          val base =
            if suf <> "" andalso endsWith (suf, kw) andalso nkw > String.size suf then
              String.substring (kw, 0, nkw - String.size suf)
            else kw
        in
          if startsWith (prefix, base) then
            let val rest = String.extract (base, np, NONE)
            in
              if rest <> "" andalso CharVector.all Char.isDigit rest then
                (Int.fromString rest handle Overflow => NONE)
              else NONE
            end
          else NONE
        end
      fun gather ((keyword, value), acc) =
        let
          val kw = toUpper (trimAscii keyword)
          val sufOk =
            if kw = "" then false
            else if suf = "" then
              not (Char.isAlpha (String.sub (kw, String.size kw - 1)))
            else
              endsWith (suf, kw)
        in
          if sufOk then
            case extractM kw of
              SOME m =>
                let
                  val vOpt =
                    case value of
                      HdrReal r => SOME r
                    | HdrInt n => SOME (Real.fromLargeInt n)
                    | _ => NONE
                in
                  case vOpt of
                    SOME r => (m, ensureFinite (ctx, kw, r)) :: acc
                  | NONE => acc
                end
            | NONE => acc
          else acc
        end
      val raw = List.foldl gather [] cards
      (* Deduplicate keeping first occurrence *)
      fun dedup ([], seen, acc) = List.rev acc
        | dedup ((m, v) :: rest, seen, acc) =
            if List.exists (fn k => k = m) seen then dedup (rest, seen, acc)
            else dedup (rest, m :: seen, (m, v) :: acc)
    in
      dedup (raw, [], [])
    end

  fun inferNaxis (cmap : card_map, cards : header_card list, suf : string) : int =
    let
      val wcsAxes =
        case hdrGetInt (cmap, "WCSAXES" ^ suf) of
          SOME n => SOME n
        | NONE => if suf <> "" then hdrGetInt (cmap, "WCSAXES") else NONE
    in
      case wcsAxes of
        SOME n => n
      | NONE =>
          let
            val naxisHdr = Option.getOpt (hdrGetInt (cmap, "NAXIS"), 0)
            fun scanCard ((keyword, _), mx) =
              let
                val kw = toUpper (trimAscii keyword)
                val base =
                  if suf <> "" andalso endsWith (suf, kw) andalso String.size kw > String.size suf then
                    String.substring (kw, 0, String.size kw - String.size suf)
                  else kw
                fun checkPrefix p =
                  if startsWith (p, base) then
                    let val rest = String.extract (base, String.size p, NONE)
                    in
                      if rest <> "" andalso CharVector.all Char.isDigit rest then
                        Int.max (mx, Option.getOpt (Int.fromString rest handle Overflow => NONE, 0))
                      else mx
                    end
                  else mx
              in
                List.foldl (fn (p, m) => Int.max (m, checkPrefix p)) mx
                  ["CTYPE", "CRPIX", "CRVAL", "CDELT", "CUNIT"]
              end
            val inferred = List.foldl scanCard naxisHdr cards
          in
            inferred
          end
    end

  fun fromHeaderCards {cards : header_card list, alt : char option, resolveTab : {extName : string, extVer : int option} -> tab_table option} : t =
    let
      val ctx = "Wcs.fromHeaderCards"
      val suf = validateAlt (ctx, alt)
      val cmap = buildCardMap cards
      val naxis = inferNaxis (cmap, cards, suf)
      val _ =
        if naxis <= 0 then
          missingErr (ctx, "no WCS axes present in FITS header")
        else if naxis > 16 then
          fail (AstroError.LimitExceeded, ctx, "WCSAXES exceeds 16")
        else ()
      fun getStr k = hdrGetString (cmap, k ^ suf)
      fun getReal k = hdrGetReal (cmap, k ^ suf)
      val hasCd =
        let
          fun check i j =
            if i > naxis then false
            else if j > naxis then check (i + 1) 1
            else if Option.isSome (getReal ("CD" ^ Int.toString i ^ "_" ^ Int.toString j)) then true
            else check i (j + 1)
        in check 1 1 end
      val hasPc =
        let
          fun check i j =
            if i > naxis then false
            else if j > naxis then check (i + 1) 1
            else if Option.isSome (getReal ("PC" ^ Int.toString i ^ "_" ^ Int.toString j)) then true
            else check i (j + 1)
        in check 1 1 end
      val crota2Opt = if not hasCd andalso not hasPc then getReal "CROTA2" else NONE

      (* Time metadata (Paper IV) *)
      val timesys =
        let
          val tsStr =
            case getStr "TIMESYS" of
              SOME s => SOME s
            | NONE => hdrGetString (cmap, "TIMESYS")
        in
          case tsStr of
            NONE => AstroTime.UTC
          | SOME s =>
              (case AstroTime.scaleFromString s of
                 SOME sc => sc
               | NONE => unsuppErr (ctx, "unsupported TIMESYS '" ^ s ^ "'"))
        end
      val timeUnitStr =
        case getStr "TIMEUNIT" of
          SOME s => s
        | NONE => Option.getOpt (hdrGetString (cmap, "TIMEUNIT"), "s")
      val defaultTimeUnitDays =
        case timeUnitToDays timeUnitStr of
          SOME d => d
        | NONE => formatErr (ctx, "unrecognized TIMEUNIT '" ^ timeUnitStr ^ "'")
      fun resolveTimeRef (ctypeHead : string) : AstroTime.t =
        let
          val mjdRef =
            case (hdrGetReal (cmap, "MJDREFI"), hdrGetReal (cmap, "MJDREFF")) of
              (SOME i, SOME f) => SOME (i, f)
            | (SOME i, NONE) => SOME (i, 0.0)
            | (NONE, SOME f) => SOME (0.0, f)
            | (NONE, NONE) => Option.map (fn m => (m, 0.0)) (hdrGetReal (cmap, "MJDREF"))
          val jdRef =
            case (hdrGetReal (cmap, "JDREFI"), hdrGetReal (cmap, "JDREFF")) of
              (SOME i, SOME f) => SOME (i, f)
            | (SOME i, NONE) => SOME (i, 0.0)
            | (NONE, SOME f) => SOME (0.0, f)
            | (NONE, NONE) => Option.map (fn j => (j, 0.0)) (hdrGetReal (cmap, "JDREF"))
          val dateRef = hdrGetString (cmap, "DATEREF")
        in
          case mjdRef of
            SOME (m1, m2) => AstroTime.fromMjd2 (timesys, m1, m2)
          | NONE =>
              (case jdRef of
                 SOME (j1, j2) => AstroTime.fromJd2 (timesys, j1, j2)
               | NONE =>
                   (case dateRef of
                      SOME iso => parseIsoInScale (ctx, timesys, iso)
                    | NONE =>
                        if ctypeHead = "JD" then AstroTime.fromJd (timesys, 0.0)
                        else AstroTime.fromMjd (timesys, 0.0)))
        end

      (* Parse each axis *)
      val axList = List.tabulate (naxis, fn idx0 =>
        let
          val ax = idx0 + 1
          val axS = Int.toString ax
          val ctype = Option.getOpt (getStr ("CTYPE" ^ axS), "")
          val cunit = Option.getOpt (getStr ("CUNIT" ^ axS), "")
          val crpix = ensureFinite (ctx, "CRPIX" ^ axS, Option.getOpt (getReal ("CRPIX" ^ axS), 0.0))
          val pvs = parsePvList (ctx, cards, suf, ax)
          val (head, tags) = splitCtype ctype
          val isTimeHead =
            head = "TIME" orelse head = "JD" orelse head = "MJD"
            orelse Option.isSome (AstroTime.scaleFromString head)
          val isLonHead =
            head = "RA" orelse head = "GLON" orelse head = "SLON"
            orelse head = "ELON" orelse head = "HLON" orelse head = "BLON"
            orelse endsWith ("LON", head)
          val isLatHead =
            head = "DEC" orelse head = "GLAT" orelse head = "SLAT"
            orelse head = "ELAT" orelse head = "HLAT" orelse head = "BLAT"
            orelse endsWith ("LAT", head)
          val hasTabTag = List.exists (fn t => t = "TAB") tags
          val projTagOpt =
            let
              fun findP [] = NONE
                | findP (t :: rest) =
                    case parseProjectionCode t of
                      SOME p => SOME p
                    | NONE => findP rest
            in findP tags end
        in
          case (parseSpectralType head, isTimeHead, isLonHead, isLatHead, projTagOpt) of
            (SOME st, _, _, _, _) =>
              let
                val uScale =
                  case spectralUnitScale (st, cunit) of
                    SOME sc => sc
                  | NONE => formatErr (ctx, "unsupported spectral CUNIT" ^ axS ^ " '" ^ cunit ^ "'")
                val algoCode =
                  case List.filter (fn t => t <> "SIP" andalso t <> "TPV") tags of
                    [] => ""
                  | t :: _ => t
                val tabOpt =
                  if algoCode = "TAB" then SOME (resolveTab1D (ctx, cmap, suf, ax, resolveTab))
                  else NONE
                val algo = parseSpecAlgo (algoCode, pvs, tabOpt)
                val crvalRaw = ensureFinite (ctx, "CRVAL" ^ axS, Option.getOpt (getReal ("CRVAL" ^ axS), 0.0))
                val cdeltRaw = ensureFinite (ctx, "CDELT" ^ axS, Option.getOpt (getReal ("CDELT" ^ axS), 1.0))
                val crval = if algoCode = "TAB" then crvalRaw else crvalRaw * uScale
                val cdelt = if algoCode = "TAB" then cdeltRaw else cdeltRaw * uScale
                val uScaleEff = if algoCode = "TAB" then 1.0 else uScale
              in
                {ctype = ctype, cunit = cunit, crpix = crpix, crval = crval, cdelt = cdelt,
                 unitScale = uScaleEff, kind = AxSpectral (st, algo), pvs = pvs}
              end
          | (_, true, _, _, _) =>
              let
                val axTimesys =
                  case AstroTime.scaleFromString head of
                    SOME sc => sc
                  | NONE => timesys
                val uStr = if cunit <> "" then cunit else if head = "JD" orelse head = "MJD" then "d" else timeUnitStr
                val unitDays =
                  case timeUnitToDays uStr of
                    SOME d => d
                  | NONE => formatErr (ctx, "unsupported time CUNIT" ^ axS ^ " '" ^ uStr ^ "'")
                val tstartOpt = if head = "TIME" then hdrGetReal (cmap, "TSTART") else NONE
                val crvalRaw =
                  case getReal ("CRVAL" ^ axS) of
                    SOME v => ensureFinite (ctx, "CRVAL" ^ axS, v)
                  | NONE => Option.getOpt (tstartOpt, 0.0)
                val cdeltRaw = ensureFinite (ctx, "CDELT" ^ axS, Option.getOpt (getReal ("CDELT" ^ axS), 1.0))
                val tabOpt = if hasTabTag then SOME (resolveTab1D (ctx, cmap, suf, ax, resolveTab)) else NONE
                val refTime = resolveTimeRef head
              in
                {ctype = ctype, cunit = uStr, crpix = crpix, crval = crvalRaw, cdelt = cdeltRaw,
                 unitScale = 1.0,
                 kind = AxTime {scale = axTimesys, unitDays = unitDays, refTime = refTime, tabOpt = tabOpt},
                 pvs = pvs}
              end
          | (_, _, true, _, SOME proj) =>
              let
                val uScale =
                  case angleUnitScale cunit of
                    SOME sc => sc
                  | NONE => formatErr (ctx, "unsupported angle CUNIT" ^ axS ^ " '" ^ cunit ^ "'")
                val crval = ensureFinite (ctx, "CRVAL" ^ axS, Option.getOpt (getReal ("CRVAL" ^ axS), 0.0)) * uScale
                val cdelt = ensureFinite (ctx, "CDELT" ^ axS, Option.getOpt (getReal ("CDELT" ^ axS), 1.0)) * uScale
              in
                {ctype = ctype, cunit = cunit, crpix = crpix, crval = crval, cdelt = cdelt,
                 unitScale = uScale, kind = AxCelLon proj, pvs = pvs}
              end
          | (_, _, _, true, SOME proj) =>
              let
                val uScale =
                  case angleUnitScale cunit of
                    SOME sc => sc
                  | NONE => formatErr (ctx, "unsupported angle CUNIT" ^ axS ^ " '" ^ cunit ^ "'")
                val crval = ensureFinite (ctx, "CRVAL" ^ axS, Option.getOpt (getReal ("CRVAL" ^ axS), 0.0)) * uScale
                val cdelt = ensureFinite (ctx, "CDELT" ^ axS, Option.getOpt (getReal ("CDELT" ^ axS), 1.0)) * uScale
              in
                {ctype = ctype, cunit = cunit, crpix = crpix, crval = crval, cdelt = cdelt,
                 unitScale = uScale, kind = AxCelLat proj, pvs = pvs}
              end
          | _ =>
              let
                val uScale = Option.getOpt (angleUnitScale cunit, 1.0)
                val crval = ensureFinite (ctx, "CRVAL" ^ axS, Option.getOpt (getReal ("CRVAL" ^ axS), 0.0))
                val cdelt = ensureFinite (ctx, "CDELT" ^ axS, Option.getOpt (getReal ("CDELT" ^ axS), 1.0))
                val kind =
                  if hasTabTag then AxTab (resolveTab1D (ctx, cmap, suf, ax, resolveTab))
                  else AxLinear
                val _ = uScale
              in
                {ctype = ctype, cunit = cunit, crpix = crpix, crval = crval, cdelt = cdelt,
                 unitScale = 1.0, kind = kind, pvs = pvs}
              end
        end)
      val axes = Vector.fromList axList

      (* Effective naxis x naxis linear matrix *)
      val matList = List.tabulate (naxis * naxis, fn idx =>
        let
          val r = idx div naxis
          val c = idx mod naxis
          val rS = Int.toString (r + 1)
          val cS = Int.toString (c + 1)
          val axR = Vector.sub (axes, r)
          val uScaleR = #unitScale axR
        in
          if hasCd then
            ensureFinite (ctx, "CD" ^ rS ^ "_" ^ cS, Option.getOpt (getReal ("CD" ^ rS ^ "_" ^ cS), 0.0)) * uScaleR
          else
            let
              val pcVal =
                case crota2Opt of
                  SOME rhoDeg =>
                    if naxis >= 2 andalso r < 2 andalso c < 2 then
                      let
                        val rho = rhoDeg * degToRad
                        val cr = Math.cos rho
                        val sr = Math.sin rho
                        val d0 = #cdelt (Vector.sub (axes, 0))
                        val d1 = #cdelt (Vector.sub (axes, 1))
                      in
                        case (r, c) of
                          (0, 0) => cr
                        | (0, 1) => if Real.abs d0 > 1.0e~300 then ~(d1 / d0) * sr else 0.0
                        | (1, 0) => if Real.abs d1 > 1.0e~300 then (d0 / d1) * sr else 0.0
                        | _ => cr
                      end
                    else if r = c then 1.0 else 0.0
                | NONE =>
                    ensureFinite (ctx, "PC" ^ rS ^ "_" ^ cS,
                      Option.getOpt (getReal ("PC" ^ rS ^ "_" ^ cS), if r = c then 1.0 else 0.0))
            in
              (#cdelt axR) * pcVal
            end
        end)
      val matrix = Vector.fromList matList
      val invMatrix = invertSquareMatrix (ctx, naxis, matrix)

      (* Celestial pair detection & frame/pole/distortion *)
      fun findAx pred =
        let
          fun loop i =
            if i >= naxis then NONE
            else if pred (#kind (Vector.sub (axes, i))) then SOME i
            else loop (i + 1)
        in loop 0 end
      val lonAxOpt = findAx (fn AxCelLon _ => true | _ => false)
      val latAxOpt = findAx (fn AxCelLat _ => true | _ => false)
      val celestial =
        case (lonAxOpt, latAxOpt) of
          (SOME lonI, SOME latI) =>
            let
              val lonAx = Vector.sub (axes, lonI)
              val latAx = Vector.sub (axes, latI)
              val (projLon, projLat) =
                case (#kind lonAx, #kind latAx) of
                  (AxCelLon p1, AxCelLat p2) => (p1, p2)
                | _ => (TAN, TAN)
              val _ =
                if projLon <> projLat then
                  formatErr (ctx, "mismatched celestial projections on lon/lat axes")
                else ()
              val proj = projLon
              val (headLon, tagsLon) = splitCtype (#ctype lonAx)
              val (_, tagsLat) = splitCtype (#ctype latAx)
              val hasSip = List.exists (fn t => t = "SIP") tagsLon orelse List.exists (fn t => t = "SIP") tagsLat
              val hasTpvTag = List.exists (fn t => t = "TPV") tagsLon orelse List.exists (fn t => t = "TPV") tagsLat
              val pvLon = #pvs lonAx
              val pvLat = #pvs latAx
              val hasTpvTerms =
                proj = TAN andalso
                (hasTpvTag orelse List.exists (fn (m, _) => m >= 5) pvLon orelse not (List.null pvLat))
              val distortion =
                if hasSip then
                  Sip (parseSipFromHeader (ctx, cmap, suf))
                else if hasTpvTerms then
                  Tpv {pv1 = pvLon, pv2 = pvLat}
                else
                  (case resolveTabLookup (ctx, cmap, resolveTab) of
                     SOME tab => tab
                   | NONE => NoDistortion)
              val radesysOpt =
                case getStr "RADESYS" of
                  SOME s => SOME (toUpper s)
                | NONE =>
                    (case getStr "RADECSYS" of
                       SOME s => SOME (toUpper s)
                     | NONE => Option.map toUpper (hdrGetString (cmap, "RADESYS")))
              val equinoxOpt =
                case getReal "EQUINOX" of
                  SOME e => SOME e
                | NONE =>
                    (case hdrGetReal (cmap, "EQUINOX") of
                       SOME e => SOME e
                     | NONE => hdrGetReal (cmap, "EPOCH"))
              val frame =
                if headLon = "GLON" then AstroFrame.Galactic
                else if headLon = "SLON" then AstroFrame.Supergalactic
                else if headLon = "ELON" then
                  AstroFrame.GeocentricMeanEcliptic (AstroTime.fromJulianEpoch (AstroTime.TT, Option.getOpt (equinoxOpt, 2000.0)))
                else
                  case radesysOpt of
                    SOME "ICRS" => AstroFrame.ICRS
                  | SOME "FK5" =>
                      AstroFrame.FK5 (AstroTime.fromJulianEpoch (AstroTime.TT, Option.getOpt (equinoxOpt, 2000.0)))
                  | SOME "FK4" =>
                      AstroFrame.FK4 (AstroTime.fromBesselianEpoch (AstroTime.TT, Option.getOpt (equinoxOpt, 1950.0)))
                  | SOME "FK4-NO-E" =>
                      AstroFrame.FK4 (AstroTime.fromBesselianEpoch (AstroTime.TT, Option.getOpt (equinoxOpt, 1950.0)))
                  | SOME "GAPPT" => AstroFrame.CIRS
                  | SOME other => unsuppErr (ctx, "unsupported RADESYS '" ^ other ^ "'")
                  | NONE =>
                      (case equinoxOpt of
                         NONE => AstroFrame.ICRS
                       | SOME eq =>
                           if eq >= 1984.0 then AstroFrame.FK5 (AstroTime.fromJulianEpoch (AstroTime.TT, eq))
                           else AstroFrame.FK4 (AstroTime.fromBesselianEpoch (AstroTime.TT, eq)))
              val lonpoleOpt =
                case getReal "LONPOLE" of
                  SOME v => SOME v
                | NONE =>
                    if proj <> TAN andalso pvHas (pvLon, 3) then SOME (pvGet (pvLon, 3, 0.0))
                    else NONE
              val latpoleDeg =
                case getReal "LATPOLE" of
                  SOME v => v
                | NONE =>
                    if proj <> TAN andalso pvHas (pvLon, 4) then pvGet (pvLon, 4, 90.0)
                    else 90.0
              val pvLonForRef = if hasTpvTerms then [] else pvLon
              val pvLatForRef = if hasTpvTerms then [] else pvLat
              val (phi0, theta0) = defaultNativeRef (proj, pvLatForRef, pvLonForRef)
              val alpha0 = #crval lonAx * degToRad
              val delta0 = #crval latAx * degToRad
              val _ =
                if Real.abs delta0 > halfPi + 1.0e~11 then
                  formatErr (ctx, "celestial CRVAL2 outside [-90, 90] deg")
                else ()
              val pole = computeEulerPole (alpha0, clamp (~halfPi, halfPi, delta0), phi0, theta0, lonpoleOpt, latpoleDeg)
            in
              SOME {
                lonAx = lonI,
                latAx = latI,
                proj = proj,
                frame = frame,
                pole = pole,
                phi0 = phi0,
                theta0 = theta0,
                lonpoleOpt = lonpoleOpt,
                latpoleDeg = latpoleDeg,
                pvLon = pvLonForRef,
                pvLat = pvLatForRef,
                distortion = distortion
              }
            end
        | (NONE, NONE) => NONE
        | _ => formatErr (ctx, "unpaired celestial longitude/latitude axis")
      val specAx = findAx (fn AxSpectral _ => true | _ => false)
      val timeAx = findAx (fn AxTime _ => true | _ => false)
    in
      {
        naxis = naxis,
        axes = axes,
        matrix = matrix,
        invMatrix = invMatrix,
        isCdMatrix = hasCd,
        celestial = celestial,
        specAx = specAx,
        timeAx = timeAx
      }
    end

  (* ---- Direct Constructor: makeCelestialTan ---- *)

  fun frameToCtypePair (fr : AstroFrame.frame, suffix : string) : string * string =
    let
      val (lonHead, latHead) =
        case fr of
          AstroFrame.Galactic => ("GLON", "GLAT")
        | AstroFrame.Supergalactic => ("SLON", "SLAT")
        | AstroFrame.GeocentricMeanEcliptic _ => ("ELON", "ELAT")
        | AstroFrame.GeocentricTrueEcliptic _ => ("ELON", "ELAT")
        | AstroFrame.HeliocentricMeanEcliptic _ => ("ELON", "ELAT")
        | AstroFrame.BarycentricMeanEcliptic _ => ("ELON", "ELAT")
        | _ => ("RA--", "DEC-")
      fun pad4 s = if String.size s < 4 then s ^ CharVector.tabulate (4 - String.size s, fn _ => #"-") else s
    in
      (pad4 lonHead ^ "-" ^ suffix, pad4 latHead ^ "-" ^ suffix)
    end

  fun makeCelestialTan {frame, crpix = (cx, cy), crvalDeg = (ra0, dec0), cdMatrix = ((cd11, cd12), (cd21, cd22)), distortion} : t =
    let
      val ctx = "Wcs.makeCelestialTan"
      val _ = ensureFinite (ctx, "crpix1", cx)
      val _ = ensureFinite (ctx, "crpix2", cy)
      val _ = ensureFinite (ctx, "crval1", ra0)
      val _ = ensureFinite (ctx, "crval2", dec0)
      val _ = if dec0 < ~90.0 orelse dec0 > 90.0 then invalidArg (ctx, "crval2 must be in [-90, 90]") else ()
      val _ = ensureFinite (ctx, "cd1_1", cd11)
      val _ = ensureFinite (ctx, "cd1_2", cd12)
      val _ = ensureFinite (ctx, "cd2_1", cd21)
      val _ = ensureFinite (ctx, "cd2_2", cd22)
      val _ =
        case distortion of
          TabLookup {xGrid, yGrid, dxTable, dyTable, ...} =>
            let
              val nx = Vector.length xGrid
              val ny = Vector.length yGrid
              fun isInc v =
                let
                  fun loop i =
                    if i + 1 >= Vector.length v then true
                    else if Vector.sub (v, i) < Vector.sub (v, i + 1) then loop (i + 1)
                    else false
                in Vector.length v >= 2 andalso loop 0 end
            in
              if not (Vector.all Real.isFinite xGrid) orelse not (Vector.all Real.isFinite yGrid)
                 orelse not (Vector.all Real.isFinite dxTable) orelse not (Vector.all Real.isFinite dyTable) then
                invalidArg (ctx, "TabLookup arrays must contain finite values")
              else if not (isInc xGrid) orelse not (isInc yGrid) then
                invalidArg (ctx, "TabLookup grids must be strictly increasing with length >= 2")
              else if Vector.length dxTable <> nx * ny orelse Vector.length dyTable <> nx * ny then
                invalidArg (ctx, "TabLookup table size does not match xGrid * yGrid")
              else ()
            end
        | Sip {aOrder, bOrder, ...} =>
            if aOrder < 0 orelse bOrder < 0 then invalidArg (ctx, "SIP orders must be >= 0") else ()
        | _ => ()
      val ctypeTag =
        case distortion of
          Sip _ => "TAN-SIP"
        | Tpv _ => "TPV"
        | _ => "TAN"
      val (ct1, ct2) = frameToCtypePair (frame, ctypeTag)
      val matrix = Vector.fromList [cd11, cd12, cd21, cd22]
      val invMatrix = invertSquareMatrix (ctx, 2, matrix)
      val axes = Vector.fromList [
        {ctype = ct1, cunit = "deg", crpix = cx, crval = ra0, cdelt = 1.0, unitScale = 1.0, kind = AxCelLon TAN, pvs = []},
        {ctype = ct2, cunit = "deg", crpix = cy, crval = dec0, cdelt = 1.0, unitScale = 1.0, kind = AxCelLat TAN, pvs = []}
      ]
      val pole = computeEulerPole (ra0 * degToRad, dec0 * degToRad, 0.0, halfPi, NONE, 90.0)
      val cel = {
        lonAx = 0,
        latAx = 1,
        proj = TAN,
        frame = frame,
        pole = pole,
        phi0 = 0.0,
        theta0 = halfPi,
        lonpoleOpt = NONE,
        latpoleDeg = 90.0,
        pvLon = [],
        pvLat = [],
        distortion = distortion
      }
    in
      {
        naxis = 2,
        axes = axes,
        matrix = matrix,
        invMatrix = invMatrix,
        isCdMatrix = true,
        celestial = SOME cel,
        specAx = NONE,
        timeAx = NONE
      }
    end

  (* ---- Serialization: toHeaderCards ---- *)

  fun toHeaderCards {wcs : t, alt : char option} : header_card list =
    let
      val ctx = "Wcs.toHeaderCards"
      val suf = validateAlt (ctx, alt)
      val n = #naxis wcs
      fun addReal (h, k, v) = hdrSetCard (h, k ^ suf, HdrReal v)
      fun addInt (h, k, v) = hdrSetCard (h, k ^ suf, HdrInt (IntInf.fromInt v))
      fun addStr (h, k, v) = hdrSetCard (h, k ^ suf, HdrString v)

      val h0 = addInt ([], "WCSAXES", n)
      fun emitAxis (i, h) =
        let
          val ax = Vector.sub (#axes wcs, i)
          val iS = Int.toString (i + 1)
          val uScale = #unitScale ax
          val cunitOut =
            case #kind ax of
              AxSpectral (st, _) => if #cunit ax = "" then canonicalSpectralUnit st else #cunit ax
            | _ => if #cunit ax = "" then "" else #cunit ax
          val crvalOut =
            case #kind ax of
              AxTime _ => #crval ax
            | _ => #crval ax / uScale
          val h1 = addStr (h, "CTYPE" ^ iS, #ctype ax)
          val h2 = if cunitOut <> "" then addStr (h1, "CUNIT" ^ iS, cunitOut) else h1
          val h3 = addReal (h2, "CRPIX" ^ iS, #crpix ax)
          val h4 = addReal (h3, "CRVAL" ^ iS, crvalOut)
          val h5 =
            if #isCdMatrix wcs then h4
            else addReal (h4, "CDELT" ^ iS, #cdelt ax / uScale)
        in
          h5
        end
      val hAxes =
        let
          fun loop (i, h) = if i >= n then h else loop (i + 1, emitAxis (i, h))
        in loop (0, h0) end
      val hMat =
        let
          fun loop (r, c, h) =
            if r >= n then h
            else if c >= n then loop (r + 1, 0, h)
            else
              let
                val axR = Vector.sub (#axes wcs, r)
                val v = Vector.sub (#matrix wcs, r * n + c)
                val rS = Int.toString (r + 1)
                val cS = Int.toString (c + 1)
              in
                if #isCdMatrix wcs then
                  loop (r, c + 1, addReal (h, "CD" ^ rS ^ "_" ^ cS, v / #unitScale axR))
                else
                  let
                    val d = #cdelt axR
                    val pc = if Real.abs d > 1.0e~300 then v / d else (if r = c then 1.0 else 0.0)
                  in
                    loop (r, c + 1, addReal (h, "PC" ^ rS ^ "_" ^ cS, pc))
                  end
              end
        in loop (0, 0, hAxes) end

      (* PV parameters *)
      val hPv =
        let
          fun emitAxPv (i, h) =
            let
              val ax = Vector.sub (#axes wcs, i)
              val iS = Int.toString (i + 1)
            in
              List.foldl (fn ((m, v), acc) => addReal (acc, "PV" ^ iS ^ "_" ^ Int.toString m, v)) h (#pvs ax)
            end
          fun loop (i, h) = if i >= n then h else loop (i + 1, emitAxPv (i, h))
        in loop (0, hMat) end

      (* Celestial frame, LONPOLE/LATPOLE, distortions *)
      val hCel =
        case #celestial wcs of
          NONE => hPv
        | SOME cel =>
            let
              val h1 =
                case #lonpoleOpt cel of
                  SOME lp => addReal (hPv, "LONPOLE", lp)
                | NONE => addReal (hPv, "LONPOLE", #phiP (#pole cel) * radToDeg)
              val h2 = addReal (h1, "LATPOLE", #latpoleDeg cel)
              val h3 =
                case #frame cel of
                  AstroFrame.ICRS => addStr (h2, "RADESYS", "ICRS")
                | AstroFrame.FK5 eq =>
                    addReal (addStr (h2, "RADESYS", "FK5"), "EQUINOX", AstroTime.toJulianEpoch eq)
                | AstroFrame.FK4 eq =>
                    addReal (addStr (h2, "RADESYS", "FK4"), "EQUINOX", AstroTime.toBesselianEpoch eq)
                | AstroFrame.CIRS => addStr (h2, "RADESYS", "GAPPT")
                | AstroFrame.GeocentricMeanEcliptic eq =>
                    addReal (h2, "EQUINOX", AstroTime.toJulianEpoch eq)
                | _ => h2
              val h4 =
                case #distortion cel of
                  NoDistortion => h3
                | Sip sip =>
                    let
                      val hs1 = addInt (h3, "A_ORDER", #aOrder sip)
                      val hs2 = addInt (hs1, "B_ORDER", #bOrder sip)
                      val hs3 = List.foldl (fn ((p, q, c), acc) =>
                        addReal (acc, "A_" ^ Int.toString p ^ "_" ^ Int.toString q, c)) hs2 (#aCoeffs sip)
                      val hs4 = List.foldl (fn ((p, q, c), acc) =>
                        addReal (acc, "B_" ^ Int.toString p ^ "_" ^ Int.toString q, c)) hs3 (#bCoeffs sip)
                      val hs5 = case #apOrder sip of SOME o1 => addInt (hs4, "AP_ORDER", o1) | NONE => hs4
                      val hs6 = case #bpOrder sip of SOME o2 => addInt (hs5, "BP_ORDER", o2) | NONE => hs5
                      val hs7 = List.foldl (fn ((p, q, c), acc) =>
                        addReal (acc, "AP_" ^ Int.toString p ^ "_" ^ Int.toString q, c)) hs6 (#apCoeffs sip)
                      val hs8 = List.foldl (fn ((p, q, c), acc) =>
                        addReal (acc, "BP_" ^ Int.toString p ^ "_" ^ Int.toString q, c)) hs7 (#bpCoeffs sip)
                    in hs8 end
                | Tpv tpv =>
                    let
                      val lS = Int.toString (#lonAx cel + 1)
                      val bS = Int.toString (#latAx cel + 1)
                      val ht1 = List.foldl (fn ((m, c), acc) =>
                        addReal (acc, "PV" ^ lS ^ "_" ^ Int.toString m, c)) h3 (#pv1 tpv)
                      val ht2 = List.foldl (fn ((m, c), acc) =>
                        addReal (acc, "PV" ^ bS ^ "_" ^ Int.toString m, c)) ht1 (#pv2 tpv)
                    in ht2 end
                | TabLookup {extName, ...} =>
                    let
                      val ht1 = hdrSetCard (h3, "CPDIS1", HdrString "Lookup")
                      val ht2 = hdrSetCard (ht1, "DP1.EXTNAME", HdrString extName)
                    in ht2 end
            in h4 end

      (* Time keywords *)
      val hFinal =
        case #timeAx wcs of
          NONE => hCel
        | SOME i =>
            (case #kind (Vector.sub (#axes wcs, i)) of
               AxTime {scale, refTime, ...} =>
                 let
                   val ax = Vector.sub (#axes wcs, i)
                   val ht1 = hdrSetCard (hCel, "TIMESYS", HdrString (AstroTime.scaleToString scale))
                   val ht2 = hdrSetCard (ht1, "TIMEUNIT", HdrString (#cunit ax))
                   val ht3 = hdrSetCard (ht2, "MJDREF", HdrReal (AstroTime.toMjd refTime))
                 in ht3 end
             | _ => hCel)
    in
      hFinal
    end

  (* ---- Introspection ---- *)

  fun naxis (w : t) : int = #naxis w

  fun celestialProjection (w : t) : projection option =
    Option.map #proj (#celestial w)

  fun celestialFrame (w : t) : AstroFrame.frame option =
    Option.map #frame (#celestial w)

  fun spectralType (w : t) : spectral_type option =
    case #specAx w of
      NONE => NONE
    | SOME i =>
        (case #kind (Vector.sub (#axes w, i)) of
           AxSpectral (st, _) => SOME st
         | _ => NONE)

  fun timeScale (w : t) : AstroTime.scale option =
    case #timeAx w of
      NONE => NONE
    | SOME i =>
        (case #kind (Vector.sub (#axes w, i)) of
           AxTime {scale, ...} => SOME scale
         | _ => NONE)

  fun cdMatrix2d (w : t) : (real * real) * (real * real) =
    let
      val ctx = "Wcs.cdMatrix2d"
      val n = #naxis w
    in
      if n < 2 then invalidArg (ctx, "WCS has fewer than 2 axes")
      else
        let
          val (r0, r1, c0, c1) =
            case #celestial w of
              SOME {lonAx, latAx, ...} => (lonAx, latAx, Int.min (lonAx, latAx), Int.max (lonAx, latAx))
            | NONE => (0, 1, 0, 1)
          val m = #matrix w
        in
          ((Vector.sub (m, r0 * n + c0), Vector.sub (m, r0 * n + c1)),
           (Vector.sub (m, r1 * n + c0), Vector.sub (m, r1 * n + c1)))
        end
    end

  fun pixelScaleArcsec (w : t) : real * real =
    let
      val ((c11, c12), (c21, c22)) = cdMatrix2d w
    in
      (3600.0 * hypot2 (c11, c21), 3600.0 * hypot2 (c12, c22))
    end

  (* ---- Coordinate Transformations: pixToWorld & worldToPix ---- *)

  fun toOneBased (orig : origin) (p : real) : real =
    case orig of
      FitsOneBased => p
    | ZeroBased => p + 1.0

  fun fromOneBased (orig : origin) (p : real) : real =
    case orig of
      FitsOneBased => p
    | ZeroBased => p - 1.0

  fun pixToWorld (orig : origin) (w : t) (pix : real vector) : real vector =
    let
      val ctx = "Wcs.pixToWorld"
      val n = #naxis w
      val _ =
        if Vector.length pix <> n then invalidArg (ctx, "pixel vector length does not match WCS NAXIS")
        else ()
      val uRaw = Array.tabulate (n, fn i =>
        let
          val p = ensureFinite (ctx, "pixel", Vector.sub (pix, i))
        in
          toOneBased orig p - #crpix (Vector.sub (#axes w, i))
        end)
      (* Apply SIP or TabLookup pre-CD distortion if present *)
      val () =
        case #celestial w of
          SOME {lonAx, latAx, distortion = Sip sip, ...} =>
            let
              val u = Array.sub (uRaw, lonAx)
              val v = Array.sub (uRaw, latAx)
              val (u', v') = sipForward sip (u, v)
            in
              Array.update (uRaw, lonAx, u');
              Array.update (uRaw, latAx, v')
            end
        | SOME {lonAx, latAx, distortion = TabLookup {xGrid, yGrid, dxTable, dyTable, ...}, ...} =>
            let
              val p1 = toOneBased orig (Vector.sub (pix, lonAx))
              val p2 = toOneBased orig (Vector.sub (pix, latAx))
              val (p1', p2') = tabLookupForward (xGrid, yGrid, dxTable, dyTable) (p1, p2)
            in
              Array.update (uRaw, lonAx, p1' - #crpix (Vector.sub (#axes w, lonAx)));
              Array.update (uRaw, latAx, p2' - #crpix (Vector.sub (#axes w, latAx)))
            end
        | _ => ()

      (* Linear matrix multiplication: x_i = sum_j M_{i,j} * u_j *)
      val xInter = Vector.tabulate (n, fn i =>
        let
          fun dot (j, acc) =
            if j >= n then acc
            else dot (j + 1, acc + Vector.sub (#matrix w, i * n + j) * Array.sub (uRaw, j))
        in dot (0, 0.0) end)

      val worldArr = Array.array (n, 0.0)
      (* Non-celestial axes *)
      val () =
        let
          fun loop i =
            if i >= n then ()
            else
              let
                val ax = Vector.sub (#axes w, i)
                val xi = Vector.sub (xInter, i)
              in
                (case #kind ax of
                   AxLinear => Array.update (worldArr, i, #crval ax + xi)
                 | AxSpectral (st, algo) => Array.update (worldArr, i, specForward (st, algo, #crval ax, xi))
                 | AxTime {tabOpt = SOME {indexVec, coordVec}, ...} =>
                     Array.update (worldArr, i, tab1dForward (indexVec, coordVec, #crval ax + xi))
                 | AxTime {tabOpt = NONE, ...} =>
                     Array.update (worldArr, i, #crval ax + xi)
                 | AxTab {indexVec, coordVec} =>
                     Array.update (worldArr, i, tab1dForward (indexVec, coordVec, #crval ax + xi))
                 | AxCelLon _ => ()
                 | AxCelLat _ => ());
                loop (i + 1)
              end
        in loop 0 end

      (* Celestial pair *)
      val () =
        case #celestial w of
          NONE => ()
        | SOME cel =>
            let
              val xProj = Vector.sub (xInter, #lonAx cel)
              val yProj = Vector.sub (xInter, #latAx cel)
              val (xi, eta) =
                case #distortion cel of
                  Tpv tpv => tpvForward tpv (xProj, yProj)
                | _ => (xProj, yProj)
              val (phi, theta) = deprojectNative (#proj cel, #pvLat cel) (xi, eta)
              val (alpha, delta) = nativeToCel (#pole cel) (phi, theta)
            in
              Array.update (worldArr, #lonAx cel, wrap2PiRad alpha * radToDeg);
              Array.update (worldArr, #latAx cel, delta * radToDeg)
            end
    in
      Array.vector worldArr
    end

  fun worldToPix (orig : origin) (w : t) (world : real vector) : real vector =
    let
      val ctx = "Wcs.worldToPix"
      val n = #naxis w
      val _ =
        if Vector.length world <> n then invalidArg (ctx, "world vector length does not match WCS NAXIS")
        else ()
      val xInter = Array.array (n, 0.0)
      val () =
        let
          fun loop i =
            if i >= n then ()
            else
              let
                val ax = Vector.sub (#axes w, i)
                val wi = ensureFinite (ctx, "world", Vector.sub (world, i))
              in
                (case #kind ax of
                   AxLinear => Array.update (xInter, i, wi - #crval ax)
                 | AxSpectral (st, algo) => Array.update (xInter, i, specInverse (st, algo, #crval ax, wi))
                 | AxTime {tabOpt = SOME {indexVec, coordVec}, ...} =>
                     Array.update (xInter, i, tab1dInverse (indexVec, coordVec, wi) - #crval ax)
                 | AxTime {tabOpt = NONE, ...} =>
                     Array.update (xInter, i, wi - #crval ax)
                 | AxTab {indexVec, coordVec} =>
                     Array.update (xInter, i, tab1dInverse (indexVec, coordVec, wi) - #crval ax)
                 | AxCelLon _ => ()
                 | AxCelLat _ => ());
                loop (i + 1)
              end
        in loop 0 end

      val () =
        case #celestial w of
          NONE => ()
        | SOME cel =>
            let
              val alpha = ensureFinite (ctx, "lon", Vector.sub (world, #lonAx cel)) * degToRad
              val deltaDeg = ensureFinite (ctx, "lat", Vector.sub (world, #latAx cel))
              val _ =
                if deltaDeg < ~90.0 - 1.0e~10 orelse deltaDeg > 90.0 + 1.0e~10 then
                  outOfRange (ctx, "celestial latitude outside [-90, 90] deg")
                else ()
              val delta = clamp (~halfPi, halfPi, deltaDeg * degToRad)
              val (phi, theta) = celToNative (#pole cel) (alpha, delta)
              val (xi, eta) = projectNative (#proj cel, #pvLat cel) (phi, theta)
              val (xProj, yProj) =
                case #distortion cel of
                  Tpv tpv => tpvInverse tpv (xi, eta)
                | _ => (xi, eta)
            in
              Array.update (xInter, #lonAx cel, xProj);
              Array.update (xInter, #latAx cel, yProj)
            end

      val uDist = Array.tabulate (n, fn i =>
        let
          fun dot (j, acc) =
            if j >= n then acc
            else dot (j + 1, acc + Vector.sub (#invMatrix w, i * n + j) * Array.sub (xInter, j))
        in dot (0, 0.0) end)

      val () =
        case #celestial w of
          SOME {lonAx, latAx, distortion = Sip sip, ...} =>
            let
              val u' = Array.sub (uDist, lonAx)
              val v' = Array.sub (uDist, latAx)
              val (u, v) = sipInverse sip (u', v')
            in
              Array.update (uDist, lonAx, u);
              Array.update (uDist, latAx, v)
            end
        | SOME {lonAx, latAx, distortion = TabLookup {xGrid, yGrid, dxTable, dyTable, ...}, ...} =>
            let
              val p1' = Array.sub (uDist, lonAx) + #crpix (Vector.sub (#axes w, lonAx))
              val p2' = Array.sub (uDist, latAx) + #crpix (Vector.sub (#axes w, latAx))
              val (p1, p2) = tabLookupInverse (xGrid, yGrid, dxTable, dyTable) (p1', p2')
            in
              Array.update (uDist, lonAx, p1 - #crpix (Vector.sub (#axes w, lonAx)));
              Array.update (uDist, latAx, p2 - #crpix (Vector.sub (#axes w, latAx)))
            end
        | _ => ()
    in
      Vector.tabulate (n, fn i =>
        fromOneBased orig (Array.sub (uDist, i) + #crpix (Vector.sub (#axes w, i))))
    end

  (* ---- High-Level Sky, Time & Footprint Functions ---- *)

  fun pixToSky (orig : origin) (w : t) (x : real, y : real) : AstroFrame.sky_coord =
    let
      val ctx = "Wcs.pixToSky"
    in
      case #celestial w of
        NONE => missingErr (ctx, "WCS has no celestial axes")
      | SOME {lonAx, latAx, frame, ...} =>
          let
            val n = #naxis w
            val pix = Vector.tabulate (n, fn i =>
              if i = lonAx andalso lonAx < latAx then x
              else if i = latAx andalso lonAx < latAx then y
              else if i = latAx andalso latAx < lonAx then x
              else if i = lonAx andalso latAx < lonAx then y
              else fromOneBased orig (#crpix (Vector.sub (#axes w, i))))
            val world = pixToWorld orig w pix
            val lonDeg = Vector.sub (world, lonAx)
            val latDeg = Vector.sub (world, latAx)
          in
            {
              frame = frame,
              lon = AstroConst.wrap2Pi (AstroConst.deg lonDeg),
              lat = AstroConst.deg (clamp (~90.0, 90.0, latDeg)),
              distancePc = NONE
            }
          end
    end

  fun skyToPix (orig : origin) (obsCtx : AstroFrame.obs_context) (w : t) (coord : AstroFrame.sky_coord) : real * real =
    let
      val ctx = "Wcs.skyToPix"
    in
      case #celestial w of
        NONE => missingErr (ctx, "WCS has no celestial axes")
      | SOME {lonAx, latAx, frame, ...} =>
          let
            val cInFrame = AstroFrame.transform obsCtx frame coord
            val lonDeg = AstroConst.toDeg (#lon cInFrame)
            val latDeg = AstroConst.toDeg (#lat cInFrame)
            val n = #naxis w
            val world = Vector.tabulate (n, fn i =>
              if i = lonAx then lonDeg
              else if i = latAx then latDeg
              else #crval (Vector.sub (#axes w, i)))
            val pix = worldToPix orig w world
          in
            if lonAx < latAx then
              (Vector.sub (pix, lonAx), Vector.sub (pix, latAx))
            else
              (Vector.sub (pix, latAx), Vector.sub (pix, lonAx))
          end
    end

  fun pixToTime (orig : origin) (w : t) (p : real) : AstroTime.t =
    let
      val ctx = "Wcs.pixToTime"
      val _ = ensureFinite (ctx, "p", p)
    in
      case #timeAx w of
        NONE => missingErr (ctx, "WCS has no Paper IV time axis")
      | SOME tAx =>
          (case #kind (Vector.sub (#axes w, tAx)) of
             AxTime {unitDays, refTime, ...} =>
               let
                 val n = #naxis w
                 val pix = Vector.tabulate (n, fn i =>
                   if i = tAx then p
                   else fromOneBased orig (#crpix (Vector.sub (#axes w, i))))
                 val world = pixToWorld orig w pix
                 val wVal = Vector.sub (world, tAx)
                 val daysOffset = wVal * unitDays
               in
                 AstroTime.addDays (refTime, daysOffset)
               end
           | _ => missingErr (ctx, "WCS time axis malformed"))
    end

  fun calcFootprint (w : t) {width : int, height : int} : AstroFrame.sky_coord list =
    let
      val ctx = "Wcs.calcFootprint"
      val _ =
        if width <= 0 orelse height <= 0 then
          invalidArg (ctx, "width and height must be positive")
        else ()
      val xMax = Real.fromInt (width - 1)
      val yMax = Real.fromInt (height - 1)
    in
      [
        pixToSky ZeroBased w (0.0, 0.0),
        pixToSky ZeroBased w (0.0, yMax),
        pixToSky ZeroBased w (xMax, yMax),
        pixToSky ZeroBased w (xMax, 0.0)
      ]
    end

  (* ---- Tie-Point TAN + SIP Fitting (fitTanSip) ---- *)

  fun monomialList (maxOrder : int, minDeg : int) : (int * int) list =
    let
      fun loopDeg (d, acc) =
        if d > maxOrder then List.rev acc
        else
          let
            fun loopP (p, accD) =
              if p < 0 then accD
              else loopP (p - 1, (p, d - p) :: accD)
          in
            loopDeg (d + 1, loopP (d, acc))
          end
    in
      loopDeg (minDeg, [])
    end

  fun evalMonomial (u : real, v : real, p : int, q : int) : real =
    let
      fun powInt (x, k) =
        if k <= 0 then 1.0
        else if k = 1 then x
        else
          let val h = powInt (x, k div 2)
          in if k mod 2 = 0 then h * h else h * h * x end
    in
      powInt (u, p) * powInt (v, q)
    end

  fun fitTanSip {frame : AstroFrame.frame,
                 pairs : ((real * real) * AstroFrame.sky_coord) vector,
                 sipOrder : int option,
                 crpixOpt : (real * real) option} =
    let
      val ctx = "Wcs.fitTanSip"
      val n = Vector.length pairs
      val _ = if n < 3 then invalidArg (ctx, "at least 3 tie points required for TAN fit") else ()
      val sipOrd =
        case sipOrder of
          NONE => NONE
        | SOME k =>
            if k < 2 orelse k > 9 then invalidArg (ctx, "sipOrder must be in [2, 9]")
            else SOME k
      val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val coords = Vector.tabulate (n, fn i =>
        let
          val ((px, py), sky) = Vector.sub (pairs, i)
          val _ = ensureFinite (ctx, "px", px)
          val _ = ensureFinite (ctx, "py", py)
          val s = AstroFrame.transform obsCtx frame sky
        in
          ((px, py), s)
        end)

      (* CRPIX in 1-based FITS pixel convention *)
      val (crpix1, crpix2) =
        case crpixOpt of
          SOME (cx, cy) => (ensureFinite (ctx, "crpix1", cx), ensureFinite (ctx, "crpix2", cy))
        | NONE =>
            let
              val sx = Vector.foldl (fn (((x, _), _), a) => a + x) 0.0 coords
              val sy = Vector.foldl (fn (((_, y), _), a) => a + y) 0.0 coords
            in
              (sx / Real.fromInt n, sy / Real.fromInt n)
            end

      val uvVec = Vector.tabulate (n, fn i =>
        let val ((px, py), _) = Vector.sub (coords, i)
        in (px - crpix1, py - crpix2) end)

      val maxScale =
        let
          val m = Vector.foldl (fn ((u, v), acc) => Real.max (acc, Real.max (Real.abs u, Real.abs v))) 0.0 uvVec
        in
          if m < 1.0e~12 then 1.0 else m
        end

      (* Initial tangent point from unit-vector centroid *)
      val (initAlpha, initDelta) =
        let
          val sumV = Vector.foldl (fn ((_, s), acc) =>
            let val u = AstroConst.sphericalToUnit {lon = #lon s, lat = #lat s}
            in AstroConst.vecAdd (acc, u) end) (AstroConst.vec3 (0.0, 0.0, 0.0)) coords
          val normV = AstroConst.vecNorm sumV
          val unitV =
            if normV > 1.0e~12 then AstroConst.vecScale (1.0 / normV, sumV)
            else
              let val (_, s0) = Vector.sub (coords, 0)
              in AstroConst.sphericalToUnit {lon = #lon s0, lat = #lat s0} end
          val sph = AstroConst.unitToSpherical unitV
        in
          (AstroConst.toRad (#lon sph), AstroConst.toRad (#lat sph))
        end

      fun projectAll (alpha0, delta0) =
        let
          val pole = computeEulerPole (alpha0, delta0, 0.0, halfPi, NONE, 90.0)
        in
          Vector.tabulate (n, fn i =>
            let
              val (_, s) = Vector.sub (coords, i)
              val (phi, theta) = celToNative pole (AstroConst.toRad (#lon s), AstroConst.toRad (#lat s))
            in
              projectNative (TAN, []) (phi, theta)
            end)
        end

      fun solveQr (rows : real vector vector, rhs : real vector) =
        let
          val nRows = Vector.length rows
          val nCols = if nRows = 0 then 0 else Vector.length (Vector.sub (rows, 0))
          val mat = Tensor.tabulate TensorDtype.f64 ([nRows, nCols], fn [r, c] =>
            Vector.sub (Vector.sub (rows, r), c) | _ => 0.0)
          val rhsT = Tensor.fromVector TensorDtype.f64 ([nRows], rhs)
          val {solution, rank, ...} =
            Lapack.lstsq {rcond = NONE} (mat, rhsT)
              handle TensorError.TensorError {message, ...} => singularErr (ctx, message)
        in
          if Int64.toInt (Tensor.item rank) < nCols then
            singularErr (ctx, "rank-deficient least-squares system")
          else
            Tensor.toVector solution
        end

      (* Linear TAN refinement (re-center CRVAL to CRPIX if crpixOpt was given or centroid differs) *)
      fun refineTan (iter, alpha0, delta0) =
        let
          val xyTan = projectAll (alpha0, delta0)
          val rows3 = Vector.tabulate (n, fn i =>
            let val (u, v) = Vector.sub (uvVec, i)
            in Vector.fromList [1.0, u / maxScale, v / maxScale] end)
          val rhsX = Vector.tabulate (n, fn i => #1 (Vector.sub (xyTan, i)))
          val rhsY = Vector.tabulate (n, fn i => #2 (Vector.sub (xyTan, i)))
          val cX = solveQr (rows3, rhsX)
          val cY = solveQr (rows3, rhsY)
          val offX = Vector.sub (cX, 0)
          val offY = Vector.sub (cY, 0)
          val pole = computeEulerPole (alpha0, delta0, 0.0, halfPi, NONE, 90.0)
          val (phiN, thetaN) = deprojectNative (TAN, []) (offX, offY)
          val (alphaNew, deltaNew) = nativeToCel pole (phiN, thetaN)
        in
          if iter >= 5 orelse (Real.abs offX < 1.0e~13 andalso Real.abs offY < 1.0e~13) then
            let
              val xyFinal = projectAll (alphaNew, deltaNew)
              val rows2 = Vector.tabulate (n, fn i =>
                let val (u, v) = Vector.sub (uvVec, i)
                in Vector.fromList [u / maxScale, v / maxScale] end)
              val rhsX2 = Vector.tabulate (n, fn i => #1 (Vector.sub (xyFinal, i)))
              val rhsY2 = Vector.tabulate (n, fn i => #2 (Vector.sub (xyFinal, i)))
              val cX2 = solveQr (rows2, rhsX2)
              val cY2 = solveQr (rows2, rhsY2)
            in
              (alphaNew, deltaNew,
               ((Vector.sub (cX2, 0) / maxScale, Vector.sub (cX2, 1) / maxScale),
                (Vector.sub (cY2, 0) / maxScale, Vector.sub (cY2, 1) / maxScale)))
            end
          else
            refineTan (iter + 1, alphaNew, deltaNew)
        end

      val (alphaTan, deltaTan, cdTan) = refineTan (0, initAlpha, initDelta)

      val (crvalAlpha, crvalDelta, cdFinal, distFinal) =
        case sipOrd of
          NONE => (alphaTan, deltaTan, cdTan, NoDistortion)
        | SOME k =>
            let
              val monosAll = monomialList (k, 0)
              val mAll = List.length monosAll
              val _ =
                if n < mAll then
                  invalidArg (ctx, "insufficient tie points for SIP order " ^ Int.toString k)
                else ()
              val monoVec = Vector.fromList monosAll
              fun fitOnce (alpha0, delta0) =
                let
                  val xyTan = projectAll (alpha0, delta0)
                  val rows = Vector.tabulate (n, fn i =>
                    let val (u, v) = Vector.sub (uvVec, i)
                        val us = u / maxScale
                        val vs = v / maxScale
                    in
                      Vector.tabulate (mAll, fn j =>
                        let val (p, q) = Vector.sub (monoVec, j)
                        in evalMonomial (us, vs, p, q) end)
                    end)
                  val rhsX = Vector.tabulate (n, fn i => #1 (Vector.sub (xyTan, i)))
                  val rhsY = Vector.tabulate (n, fn i => #2 (Vector.sub (xyTan, i)))
                  val coeffX = solveQr (rows, rhsX)
                  val coeffY = solveQr (rows, rhsY)
                in
                  (coeffX, coeffY)
                end
              (* Re-center CRVAL once so constant term (0, 0) vanishes *)
              val (cx0, cy0) = fitOnce (alphaTan, deltaTan)
              val offX = Vector.sub (cx0, 0)
              val offY = Vector.sub (cy0, 0)
              val pole0 = computeEulerPole (alphaTan, deltaTan, 0.0, halfPi, NONE, 90.0)
              val (phiC, thetaC) = deprojectNative (TAN, []) (offX, offY)
              val (alphaSip, deltaSip) = nativeToCel pole0 (phiC, thetaC)
              val (cx, cy) = fitOnce (alphaSip, deltaSip)

              (* Index 1 = (1,0), Index 2 = (0,1) in degree-ordered monomials [ (0,0), (1,0), (0,1), ... ] *)
              val cd11 = Vector.sub (cx, 1) / maxScale
              val cd12 = Vector.sub (cx, 2) / maxScale
              val cd21 = Vector.sub (cy, 1) / maxScale
              val cd22 = Vector.sub (cy, 2) / maxScale
              val det = cd11 * cd22 - cd12 * cd21
              val _ = if Real.abs det < 1.0e~300 then singularErr (ctx, "singular fitted CD matrix") else ()
              val inv11 = cd22 / det
              val inv12 = ~cd12 / det
              val inv21 = ~cd21 / det
              val inv22 = cd11 / det

              fun powScale d =
                let
                  fun loop (i, acc) = if i >= d then acc else loop (i + 1, acc * maxScale)
                in loop (0, 1.0) end

              val (aList, bList) =
                let
                  fun loop (j, aAcc, bAcc) =
                    if j >= mAll then (List.rev aAcc, List.rev bAcc)
                    else
                      let
                        val (p, q) = Vector.sub (monoVec, j)
                      in
                        if p + q < 2 then loop (j + 1, aAcc, bAcc)
                        else
                          let
                            val sPow = powScale (p + q)
                            val ax = Vector.sub (cx, j) / sPow
                            val by = Vector.sub (cy, j) / sPow
                            val apq = inv11 * ax + inv12 * by
                            val bpq = inv21 * ax + inv22 * by
                          in
                            loop (j + 1, (p, q, apq) :: aAcc, (p, q, bpq) :: bAcc)
                          end
                      end
                in loop (0, [], []) end

              (* Fit inverse AP / BP on a dense grid over the tie-point bounding box *)
              val (uInit, vInit) = Vector.sub (uvVec, 0)
              val (uMin, uMax, vMin, vMax) =
                Vector.foldl (fn ((u, v), (u0, u1, v0, v1)) =>
                  (Real.min (u0, u), Real.max (u1, u), Real.min (v0, v), Real.max (v1, v)))
                  (uInit, uInit, vInit, vInit) uvVec
              val gSide = Int.max (6, 2 * k + 3)
              val gridPts = List.tabulate (gSide * gSide, fn idx =>
                let
                  val ix = idx mod gSide
                  val iy = idx div gSide
                  val tx = Real.fromInt ix / Real.fromInt (gSide - 1)
                  val ty = Real.fromInt iy / Real.fromInt (gSide - 1)
                  val u = uMin + tx * (uMax - uMin)
                  val v = vMin + ty * (vMax - vMin)
                  val (du, _, _) = evalPoly2D (aList, u, v)
                  val (dv, _, _) = evalPoly2D (bList, u, v)
                in
                  (u + du, v + dv, ~du, ~dv)
                end)
              val gridVec = Vector.fromList gridPts
              val monosInv = monomialList (k, 0)
              val mInv = List.length monosInv
              val monoInvVec = Vector.fromList monosInv
              val invRows = Vector.tabulate (Vector.length gridVec, fn i =>
                let
                  val (up, vp, _, _) = Vector.sub (gridVec, i)
                  val ups = up / maxScale
                  val vps = vp / maxScale
                in
                  Vector.tabulate (mInv, fn j =>
                    let val (p, q) = Vector.sub (monoInvVec, j)
                    in evalMonomial (ups, vps, p, q) end)
                end)
              val rhsAp = Vector.tabulate (Vector.length gridVec, fn i => #3 (Vector.sub (gridVec, i)))
              val rhsBp = Vector.tabulate (Vector.length gridVec, fn i => #4 (Vector.sub (gridVec, i)))
              val apRaw = solveQr (invRows, rhsAp)
              val bpRaw = solveQr (invRows, rhsBp)
              val (apList, bpList) =
                let
                  fun loop (j, apAcc, bpAcc) =
                    if j >= mInv then (List.rev apAcc, List.rev bpAcc)
                    else
                      let
                        val (p, q) = Vector.sub (monoInvVec, j)
                        val sPow = powScale (p + q)
                      in
                        loop (j + 1,
                              (p, q, Vector.sub (apRaw, j) / sPow) :: apAcc,
                              (p, q, Vector.sub (bpRaw, j) / sPow) :: bpAcc)
                      end
                in loop (0, [], []) end
              val sip : sip_distortion = {
                aOrder = k,
                bOrder = k,
                aCoeffs = aList,
                bCoeffs = bList,
                apOrder = SOME k,
                bpOrder = SOME k,
                apCoeffs = apList,
                bpCoeffs = bpList
              }
            in
              (alphaSip, deltaSip, ((cd11, cd12), (cd21, cd22)), Sip sip)
            end

      val wcs = makeCelestialTan {
        frame = frame,
        crpix = (crpix1, crpix2),
        crvalDeg = (wrap2PiRad crvalAlpha * radToDeg, clamp (~90.0, 90.0, crvalDelta * radToDeg)),
        cdMatrix = cdFinal,
        distortion = distFinal
      }

      val (sumSq, maxErr) = Vector.foldl (fn (((px, py), sky), (s2, mx)) =>
        let
          val pred = pixToSky FitsOneBased wcs (px, py)
          val err = AstroConst.toArcsec (AstroFrame.separation (pred, sky))
        in
          (s2 + err * err, Real.max (mx, err))
        end) (0.0, 0.0) coords
      val rms = Math.sqrt (sumSq / Real.fromInt n)
    in
      {
        wcs = wcs,
        rmsArcsec = rms,
        maxResidArcsec = maxErr
      }
    end
end
