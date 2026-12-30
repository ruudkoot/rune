(* Pure-SML IEEE-754 astronomical algorithms for calendar calculations:
   Espenak & Meeus (2006) polynomial Delta T, Jean Meeus (1998) Ch. 25 apparent
   solar ecliptic longitude, Ch. 28 equation of time and solar noon/sunset,
   exact solar-longitude crossing solver, and Ch. 49 true lunar conjunction
   (new moon) solver (docs/plans/lib/calendar.md, M6). *)

(* Implements: CAL_ASTRO *)
structure CalAstro :> CAL_ASTRO =
struct
  val pi : real = Math.pi
  val degToRadFactor : real = pi / 180.0
  val j2000 : real = 2451545.0
  val rdToJdMidnightOffset : real = 1721424.5
  val meanTropicalYear : real = 365.2421897
  val meanSynodicMonth : real = 29.530588861
  val newMoonEpochJde : real = 2451550.09766

  fun degToRad (deg : real) : real = deg * degToRadFactor

  fun modPos (x : real, m : real) : real =
    let
      val r = Real.rem (x, m)
      val r' = if r < 0.0 then r + m else r
    in
      if r' >= m orelse Real.== (r', 0.0) then 0.0 else r'
    end

  fun mod360 (deg : real) : real = modPos (deg, 360.0)

  fun signedAngleDiff (a : real, b : real) : real =
    modPos (a - b + 180.0, 360.0) - 180.0

  fun sind (deg : real) : real = Math.sin (degToRad deg)
  fun cosd (deg : real) : real = Math.cos (degToRad deg)

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* Midnight UTC of Rata Die day `rd` as an astronomical Julian Date (UT). *)
  fun rdToJdUt (rd : int) : real = Real.fromInt rd + rdToJdMidnightOffset

  (* Floor of UT Julian Date to Rata Die day number. *)
  fun jdUtToRdFloor (jdUt : real) : int = Real.floor (jdUt - rdToJdMidnightOffset)

  (* Approximate decimal year from Julian Date for Delta T evaluation. *)
  fun jdToApproxYear (jd : real) : real = 2000.0 + (jd - j2000) / 365.25

  (* Espenak & Meeus (2006) polynomial expressions for Delta T = TT - UT in seconds. *)
  fun deltaTSeconds (y : real) : real =
    if y < ~500.0 then
      let
        val u = (y - 1820.0) / 100.0
      in
        ~20.0 + 32.0 * u * u
      end
    else if y < 500.0 then
      let
        val u = y / 100.0
      in
        10583.6 + u * (~1014.41 + u * (33.78311 + u * (~5.952053 +
          u * (~0.1798452 + u * (0.022174192 + u * 0.0090316521)))))
      end
    else if y < 1600.0 then
      let
        val u = (y - 1000.0) / 100.0
      in
        1574.2 + u * (~556.01 + u * (71.23472 + u * (0.319781 +
          u * (~0.8503463 + u * (~0.005050998 + u * 0.0083572073)))))
      end
    else if y < 1700.0 then
      let
        val t = y - 1600.0
      in
        120.0 + t * (~0.9808 + t * (~0.01532 + t / 7129.0))
      end
    else if y < 1800.0 then
      let
        val t = y - 1700.0
      in
        8.83 + t * (0.1603 + t * (~0.0059285 + t * (0.00013336 - t / 1174000.0)))
      end
    else if y < 1860.0 then
      let
        val t = y - 1800.0
      in
        13.72 + t * (~0.332447 + t * (0.0068612 + t * (0.0041116 +
          t * (~0.00037436 + t * (0.0000121272 + t * (~0.0000001699 + t * 0.000000000875))))))
      end
    else if y < 1900.0 then
      let
        val t = y - 1860.0
      in
        7.62 + t * (0.5737 + t * (~0.251754 + t * (0.01680668 +
          t * (~0.0004473624 + t / 233174.0))))
      end
    else if y < 1920.0 then
      let
        val t = y - 1900.0
      in
        ~2.79 + t * (1.494119 + t * (~0.0598939 + t * (0.0061966 - t * 0.000197)))
      end
    else if y < 1941.0 then
      let
        val t = y - 1920.0
      in
        21.20 + t * (0.84493 + t * (~0.076100 + t * 0.0020936))
      end
    else if y < 1961.0 then
      let
        val t = y - 1950.0
      in
        29.07 + t * (0.407 + t * (~1.0 / 233.0 + t / 2547.0))
      end
    else if y < 1986.0 then
      let
        val t = y - 1975.0
      in
        45.45 + t * (1.067 + t * (~1.0 / 260.0 - t / 718.0))
      end
    else if y < 2005.0 then
      let
        val t = y - 2000.0
      in
        63.86 + t * (0.3345 + t * (~0.060374 + t * (0.0017275 +
          t * (0.000651814 + t * 0.00002373599))))
      end
    else if y < 2050.0 then
      let
        val t = y - 2000.0
      in
        62.92 + t * (0.32217 + t * 0.005589)
      end
    else if y < 2150.0 then
      let
        val u = (y - 1820.0) / 100.0
      in
        ~20.0 + 32.0 * u * u - 0.5628 * (2150.0 - y)
      end
    else
      let
        val u = (y - 1820.0) / 100.0
      in
        ~20.0 + 32.0 * u * u
      end

  fun utToJde (jdUt : real) : real =
    jdUt + deltaTSeconds (jdToApproxYear jdUt) / 86400.0

  fun jdeToUt (jde : real) : real =
    jde - deltaTSeconds (jdToApproxYear jde) / 86400.0

  (* Meeus (1998) Ch. 25 apparent geocentric solar ecliptic longitude in [0, 360) deg. *)
  fun solarLongitudeDeg (jde : real) : real =
    let
      val t = (jde - j2000) / 36525.0
      val l0 = mod360 (280.46646 + t * (36000.76983 + 0.0003032 * t))
      val m = mod360 (357.52911 + t * (35999.05029 - 0.0001537 * t))
      val c =
        (1.914602 - t * (0.004817 + 0.000014 * t)) * sind m
        + (0.019993 - 0.000101 * t) * sind (2.0 * m)
        + 0.000289 * sind (3.0 * m)
      val trueLon = l0 + c
      val omega = 125.04 - 1934.136 * t
      val appLon = trueLon - 0.00569 - 0.00478 * sind omega
    in
      mod360 appLon
    end

  (* Meeus (1998) Ch. 28 Equation of Time (apparent minus mean solar time) in days. *)
  fun equationOfTimeDays (jde : real) : real =
    let
      val t = (jde - j2000) / 36525.0
      val tau = t / 10.0
      val l0Deg = mod360 (
        280.4664567
        + tau * (360007.6982779 + tau * (0.03032028
          + tau * (1.0 / 49931.0 + tau * (~1.0 / 15300.0 - tau / 2000000.0)))))
      val l0 = degToRad l0Deg
      val eps0 = 23.4392911 - (t * (46.8150 + t * (0.00059 - t * 0.001813))) / 3600.0
      val omega = 125.04 - 1934.136 * t
      val eps = degToRad (eps0 + 0.00256 * cosd omega)
      val tanHalf = Math.tan (eps / 2.0)
      val y = tanHalf * tanHalf
      val e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
      val m = degToRad (mod360 (357.52911 + t * (35999.05029 - 0.0001537 * t)))
      val eRad =
        y * Math.sin (2.0 * l0)
        - 2.0 * e * Math.sin m
        + 4.0 * e * y * Math.sin m * Math.cos (2.0 * l0)
        - 0.5 * y * y * Math.sin (4.0 * l0)
        - 1.25 * e * e * Math.sin (2.0 * m)
    in
      eRad / (2.0 * pi)
    end

  (* True solar noon in UT Julian Date on Rata Die `rd` at east longitude `lonEastDeg`. *)
  fun trueNoonJdUt (rd : int, lonEastDeg : real) : real =
    let
      val meanNoonUt = rdToJdUt rd + 0.5 - lonEastDeg / 360.0
      val eot = equationOfTimeDays (utToJde meanNoonUt)
    in
      meanNoonUt - eot
    end

  (* Apparent sunset in UT Julian Date on Rata Die `rd` at `(latNorthDeg, lonEastDeg)`. *)
  fun sunsetJdUt (rd : int, latNorthDeg : real, lonEastDeg : real) : real =
    let
      val meanNoonUt = rdToJdUt rd + 0.5 - lonEastDeg / 360.0
      val jde = utToJde meanNoonUt
      val t = (jde - j2000) / 36525.0
      val lam = degToRad (solarLongitudeDeg jde)
      val eps0 = 23.4392911 - (t * (46.8150 + t * (0.00059 - t * 0.001813))) / 3600.0
      val omega = 125.04 - 1934.136 * t
      val eps = degToRad (eps0 + 0.00256 * cosd omega)
      val dec = Math.asin (clamp (~1.0, 1.0, Math.sin eps * Math.sin lam))
      val lat = degToRad latNorthDeg
      val denom = Math.cos lat * Math.cos dec
      val cosH =
        if Real.abs denom < 1.0E~12 then 0.0
        else clamp (~1.0, 1.0, (sind ~0.8333 - Math.sin lat * Math.sin dec) / denom)
      val hDays = Math.acos cosH / (2.0 * pi)
    in
      meanNoonUt - equationOfTimeDays jde + hDays
    end

  (* Refine JDE near `jdeGuess` where apparent solar longitude equals `targetDeg` (< 1e-8 days). *)
  fun solarLongitudeNear (jdeGuess : real, targetDeg : real) : real =
    let
      val target = mod360 targetDeg
      val rate = meanTropicalYear / 360.0
      fun iter (n, t) =
        if n <= 0 then t
        else
          let
            val diff = signedAngleDiff (solarLongitudeDeg t, target)
          in
            if Real.abs diff < 1.0E~9 then t
            else iter (n - 1, t - diff * rate)
          end
    in
      iter (20, jdeGuess)
    end

  (* Earliest JDE >= `jdeStart` where apparent solar longitude equals `targetDeg`. *)
  fun solarLongitudeAfter (jdeStart : real, targetDeg : real) : real =
    let
      val target = mod360 targetDeg
      val lon0 = solarLongitudeDeg jdeStart
      val delta = modPos (target - lon0, 360.0)
      val guess = jdeStart + delta * (meanTropicalYear / 360.0)
      val cand = solarLongitudeNear (guess, target)
    in
      if cand < jdeStart - 1.0E~7 then
        solarLongitudeNear (cand + meanTropicalYear, target)
      else
        cand
    end

  (* Meeus (1998) Ch. 49 true lunar conjunction (new moon) JDE for integer lunation `k`
     (`k = 0` corresponds to the new moon of 2000-01-06, JDE 2451550.09766). *)
  fun newMoonJdeForK (kInt : int) : real =
    let
      val k = Real.fromInt kInt
      val t = k / 1236.85
      val t2 = t * t
      val t3 = t2 * t
      val t4 = t3 * t
      val jdeMean =
        newMoonEpochJde
        + meanSynodicMonth * k
        + 0.00015437 * t2
        - 0.000000150 * t3
        + 0.00000000073 * t4
      val e = 1.0 - 0.002516 * t - 0.0000074 * t2
      val e2 = e * e
      val m = mod360 (2.5534 + 29.10535670 * k - 0.0000014 * t2 - 0.00000011 * t3)
      val mp = mod360 (201.5643 + 385.81693528 * k + 0.0107582 * t2 + 0.00001238 * t3 - 0.000000058 * t4)
      val f = mod360 (160.7108 + 390.67050284 * k - 0.0016118 * t2 - 0.00000227 * t3 + 0.000000011 * t4)
      val om = mod360 (124.7746 - 1.56375588 * k + 0.0020672 * t2 + 0.00000215 * t3)
      val corr =
        ~0.40720 * sind mp
        + 0.17241 * e * sind m
        + 0.01608 * sind (2.0 * mp)
        + 0.01039 * sind (2.0 * f)
        + 0.00739 * e * sind (mp - m)
        - 0.00514 * e * sind (mp + m)
        + 0.00208 * e2 * sind (2.0 * m)
        - 0.00111 * sind (mp - 2.0 * f)
        - 0.00057 * sind (mp + 2.0 * f)
        + 0.00056 * e * sind (2.0 * mp + m)
        - 0.00042 * sind (3.0 * mp)
        + 0.00042 * e * sind (m + 2.0 * f)
        + 0.00038 * e * sind (m - 2.0 * f)
        - 0.00024 * e * sind (2.0 * mp - m)
        - 0.00017 * sind om
        - 0.00007 * sind (mp + 2.0 * m)
        + 0.00004 * sind (2.0 * mp - 2.0 * f)
        + 0.00004 * sind (3.0 * m)
        + 0.00003 * sind (mp + m - 2.0 * f)
        + 0.00003 * sind (2.0 * mp + 2.0 * f)
        - 0.00003 * sind (mp + m + 2.0 * f)
        + 0.00003 * sind (mp - m + 2.0 * f)
        - 0.00002 * sind (mp - m - 2.0 * f)
        - 0.00002 * sind (3.0 * mp + m)
        + 0.00002 * sind (4.0 * mp)
      val a1 = 299.77 + 0.107408 * k - 0.009173 * t2
      val a2 = 251.88 + 0.016321 * k
      val a3 = 251.83 + 26.651886 * k
      val a4 = 349.42 + 36.412478 * k
      val a5 = 84.66 + 18.206239 * k
      val a6 = 141.74 + 53.303771 * k
      val a7 = 207.14 + 2.453732 * k
      val a8 = 154.84 + 7.306860 * k
      val a9 = 34.52 + 27.261239 * k
      val a10 = 207.19 + 0.121824 * k
      val a11 = 291.34 + 1.844379 * k
      val a12 = 161.72 + 24.198154 * k
      val a13 = 239.56 + 25.513099 * k
      val a14 = 331.55 + 3.592518 * k
      val plan =
        0.000325 * sind a1
        + 0.000165 * sind a2
        + 0.000164 * sind a3
        + 0.000126 * sind a4
        + 0.000110 * sind a5
        + 0.000062 * sind a6
        + 0.000060 * sind a7
        + 0.000056 * sind a8
        + 0.000047 * sind a9
        + 0.000042 * sind a10
        + 0.000040 * sind a11
        + 0.000037 * sind a12
        + 0.000035 * sind a13
        + 0.000023 * sind a14
    in
      jdeMean + corr + plan
    end

  fun newMoonKApprox (jde : real) : int =
    Real.round ((jde - newMoonEpochJde) / meanSynodicMonth)

  (* Earliest true new moon JDE >= `jde`. *)
  fun newMoonAtOrAfter (jde : real) : real =
    let
      val k0 = newMoonKApprox jde
      fun down (n, k) =
        if n <= 0 then k
        else if newMoonJdeForK (k - 1) >= jde then down (n - 1, k - 1)
        else k
      fun up (n, k) =
        if n <= 0 then newMoonJdeForK k
        else
          let
            val t = newMoonJdeForK k
          in
            if t < jde then up (n - 1, k + 1) else t
          end
    in
      up (16, down (16, k0))
    end

  (* Latest true new moon JDE strictly < `jde`. *)
  fun newMoonBefore (jde : real) : real =
    let
      val k0 = newMoonKApprox jde
      fun up (n, k) =
        if n <= 0 then k
        else if newMoonJdeForK (k + 1) < jde then up (n - 1, k + 1)
        else k
      fun down (n, k) =
        if n <= 0 then newMoonJdeForK k
        else
          let
            val t = newMoonJdeForK k
          in
            if t >= jde then down (n - 1, k - 1) else t
          end
    in
      down (16, up (16, k0))
    end
end
