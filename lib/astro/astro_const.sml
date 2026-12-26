(* IAU 2012/2015 nominal astronomical and CODATA physical constants,
   sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision
   SOFA-compatible 3D spherical vector/matrix primitives.

   Implements: ASTRO_CONST *)
structure AstroConst :> ASTRO_CONST =
struct
  val pi = Math.pi
  val twoPi = 2.0 * Math.pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi
  val arcsecToRad = pi / 648000.0
  val radToArcsec = 648000.0 / pi
  val masToRad = arcsecToRad / 1000.0

  val c = UncertainQuantity.value PhysConst.c
  val auMeters = UncertainQuantity.value PhysConst.au
  val pcMeters = UncertainQuantity.value PhysConst.parsec
  val lyMeters = UncertainQuantity.value PhysConst.lightYear
  val gmSun = UncertainQuantity.value PhysConst.gmSun
  val gmEarth = UncertainQuantity.value PhysConst.gmEarth
  val solarRadius = UncertainQuantity.value PhysConst.solarRadius
  val solarLuminosity = UncertainQuantity.value PhysConst.solarLuminosity
  val gravConst = UncertainQuantity.value PhysConst.gravG
  val hPlanck = UncertainQuantity.value PhysConst.h
  val kBoltzmann = UncertainQuantity.value PhysConst.kB
  val sigmaStefan = UncertainQuantity.value PhysConst.stefanBoltzmann
  (* WGS84 / GRS80 reference Earth ellipsoid constants aligned with lib/gis Geodesy. *)
  val earthRadiusWgs84 = 6378137.0
  val earthFlatteningWgs84 = 1.0 / 298.257223563
  val earthFlatteningGrs80 = 1.0 / 298.257222101
  val j2000Jd = 2451545.0
  val mjdOffset = 2400000.5
  val b1950Jd = 2433282.42345905
  val julianYearDays = 365.25
  val julianCenturyDays = 36525.0
  val secondsPerDay = 86400.0

  type angle = real

  type sexagesimal = {
    negative : bool,
    units : int,
    minutes : int,
    seconds : real
  }

  fun invalidArg (ctx, msg) =
    raise AstroError.AstroError {
      code = AstroError.InvalidArgument,
      context = ctx,
      message = msg
    }

  fun formatErr (ctx, msg) =
    raise AstroError.AstroError {
      code = AstroError.FormatError,
      context = ctx,
      message = msg
    }

  fun ensureFinite (ctx, r) =
    if Real.isFinite r then r
    else invalidArg (ctx, "angle must be finite")

  fun rad r = ensureFinite ("AstroConst.rad", r)
  fun deg d = ensureFinite ("AstroConst.deg", d * degToRad)
  fun arcmin m = ensureFinite ("AstroConst.arcmin", (m / 60.0) * degToRad)
  fun arcsec s = ensureFinite ("AstroConst.arcsec", s * arcsecToRad)
  fun mas m = ensureFinite ("AstroConst.mas", m * masToRad)
  fun hours h = ensureFinite ("AstroConst.hours", (h * 15.0) * degToRad)

  fun validateSexagesimal (ctx, {negative, units, minutes, seconds} : sexagesimal) =
    if units < 0 then invalidArg (ctx, "units must be non-negative")
    else if minutes < 0 orelse minutes >= 60 then invalidArg (ctx, "minutes must be in [0, 59]")
    else if not (Real.isFinite seconds) orelse seconds < 0.0 orelse seconds >= 60.0 then
      invalidArg (ctx, "seconds must be finite and in [0, 60)")
    else
      let
        val mag = Real.fromInt units + Real.fromInt minutes / 60.0 + seconds / 3600.0
      in
        if negative then ~mag else mag
      end

  fun fromDms s =
    ensureFinite ("AstroConst.fromDms", validateSexagesimal ("AstroConst.fromDms", s) * degToRad)

  fun fromHms s =
    ensureFinite ("AstroConst.fromHms", validateSexagesimal ("AstroConst.fromHms", s) * 15.0 * degToRad)

  fun toRad a = a
  fun toDeg a = a * radToDeg
  fun toArcsec a = a * radToArcsec
  fun toMas a = a * radToArcsec * 1000.0
  fun toHours a = (a * radToDeg) / 15.0

  fun wrap2PiVal r =
    let
      val w = Real.rem (r, twoPi)
      val w' = if w < 0.0 then w + twoPi else w
    in
      if w' >= twoPi orelse Real.== (w', 0.0) then 0.0 else w'
    end

  fun wrapPiVal r =
    let
      val w = wrap2PiVal (r + pi) - pi
    in
      if w >= pi then w - twoPi else if w < ~pi then w + twoPi else w
    end

  fun wrap2Pi a = wrap2PiVal a
  fun wrapPi a = wrapPiVal a

  fun splitSexagesimal (ctx, mag) =
    let
      val uR = Real.realFloor mag
      val remMin = (mag - uR) * 60.0
      val mR = Real.realFloor remMin
      val sR = (remMin - mR) * 60.0
      val (uR', mR', sR') =
        if sR >= 60.0 then
          let
            val m1 = mR + 1.0
          in
            if m1 >= 60.0 then (uR + 1.0, 0.0, 0.0)
            else (uR, m1, 0.0)
          end
        else if sR < 0.0 then (uR, mR, 0.0)
        else (uR, mR, sR)
      val units = Real.floor uR' handle Overflow =>
        raise AstroError.AstroError {
          code = AstroError.OutOfRange,
          context = ctx,
          message = "sexagesimal units overflow int"
        }
      val minutes = Real.floor mR'
    in
      {units = units, minutes = minutes, seconds = sR'}
    end

  fun toDms a =
    let
      val d = toDeg a
      val neg = d < 0.0
      val {units, minutes, seconds} = splitSexagesimal ("AstroConst.toDms", Real.abs d)
    in
      {negative = neg, units = units, minutes = minutes, seconds = seconds}
    end

  fun toHms a =
    let
      val w = wrap2PiVal a
      val h = (w / twoPi) * 24.0
      val h' = if h >= 24.0 then 0.0 else h
      val {units, minutes, seconds} = splitSexagesimal ("AstroConst.toHms", h')
    in
      {negative = false, units = units mod 24, minutes = minutes, seconds = seconds}
    end

  fun trimAscii s =
    let
      fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      val ss = Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s))
    in
      Substring.string ss
    end

  fun parseNonNegReal str =
    let
      val n = size str
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigs i = if i < n andalso isDig (String.sub (str, i)) then scanDigs (i + 1) else i
      val i1 = scanDigs 0
      val hasInt = i1 > 0
      val (i2, hasFrac) =
        if i1 < n andalso String.sub (str, i1) = #"." then
          let val j = scanDigs (i1 + 1) in (j, j > i1 + 1) end
        else (i1, false)
    in
      if not (hasInt orelse hasFrac) then NONE
      else if i2 <> n then NONE
      else
        case Real.fromString str of
          SOME r => if Real.isFinite r andalso r >= 0.0 then SOME r else NONE
        | NONE => NONE
    end

  fun parseNonNegInt str =
    let
      val n = size str
      fun isDig c = c >= #"0" andalso c <= #"9"
    in
      if n = 0 orelse not (CharVector.all isDig str) then NONE
      else (Int.fromString str handle Overflow => NONE)
    end

  fun parseSexagesimal (ctx, isHms, text) =
    let
      val s0 = trimAscii text
      val _ = if s0 = "" then formatErr (ctx, "empty angle string") else ()
      val (neg, s1) =
        case String.sub (s0, 0) of
          #"-" => (true, trimAscii (String.extract (s0, 1, NONE)))
        | #"+" => (false, trimAscii (String.extract (s0, 1, NONE)))
        | _ => (false, s0)
      val _ = if s1 = "" then formatErr (ctx, "missing digits after sign") else ()
      val n = size s1
      fun isSep c =
        c = #":" orelse c = #" " orelse c = #"\t"
        orelse (if isHms then c = #"h" orelse c = #"H"
                else c = #"d" orelse c = #"D")
        orelse c = #"m" orelse c = #"M"
        orelse c = #"s" orelse c = #"S"
        orelse c = #"'" orelse c = #"\""
      fun isNumChar c =
        (c >= #"0" andalso c <= #"9") orelse c = #"."
        orelse c = #"e" orelse c = #"E" orelse c = #"+" orelse c = #"-"
      (* Split into numeric tokens separated by valid delimiters, ensuring no garbage *)
      fun tokenize (i, curKind, accToks, accSeps) =
        if i >= n then (List.rev accToks, List.rev accSeps)
        else
          let
            val c = String.sub (s1, i)
          in
            if isSep c then
              if curKind = 0 andalso (c = #" " orelse c = #"\t") then
                tokenize (i + 1, 0, accToks, accSeps)
              else
                let
                  fun skipWs j =
                    if j < n andalso (String.sub (s1, j) = #" " orelse String.sub (s1, j) = #"\t")
                    then skipWs (j + 1) else j
                  val j = skipWs (i + 1)
                in
                  tokenize (j, 0, accToks, c :: accSeps)
                end
            else if (c >= #"0" andalso c <= #"9") orelse c = #"." then
              let
                fun scanToken j =
                  if j >= n then j
                  else
                    let val ch = String.sub (s1, j) in
                      if (ch >= #"0" andalso ch <= #"9") orelse ch = #"." then
                        scanToken (j + 1)
                      else if (ch = #"e" orelse ch = #"E") andalso curKind = 0 then
                        (* Allow scientific notation only if single decimal number *)
                        let
                          val j1 = j + 1
                          val j2 =
                            if j1 < n andalso (String.sub (s1, j1) = #"+" orelse String.sub (s1, j1) = #"-" orelse String.sub (s1, j1) = #"~")
                            then j1 + 1 else j1
                          fun scanExp k =
                            if k < n andalso String.sub (s1, k) >= #"0" andalso String.sub (s1, k) <= #"9"
                            then scanExp (k + 1) else k
                          val j3 = scanExp j2
                        in
                          if j3 > j2 then j3 else j
                        end
                      else j
                    end
                val j = scanToken i
                val tok = String.substring (s1, i, j - i)
              in
                if j = i then formatErr (ctx, "unexpected token in angle: " ^ s0)
                else tokenize (j, 1, tok :: accToks, accSeps)
              end
            else
              formatErr (ctx, "invalid character in angle: " ^ s0)
          end
      val (toks, seps) = tokenize (0, 0, [], [])
      val _ =
        if List.exists (fn sep =>
          (sep = #"h" orelse sep = #"H") andalso not isHms
          orelse (sep = #"d" orelse sep = #"D") andalso isHms) seps
        then formatErr (ctx, "wrong unit designator in angle: " ^ s0)
        else ()
      val mag =
        case toks of
          [t1] =>
            let
              (* Single decimal value, optionally suffixed by d/h *)
              val okSep =
                case seps of
                  [] => true
                | [c] => (if isHms then c = #"h" orelse c = #"H" else c = #"d" orelse c = #"D")
                | _ => false
              val _ = if okSep then () else formatErr (ctx, "malformed single-component angle: " ^ s0)
              val r =
                case Real.fromString t1 of
                  SOME v => if Real.isFinite v andalso v >= 0.0 then v else formatErr (ctx, "non-finite angle: " ^ s0)
                | NONE => formatErr (ctx, "invalid decimal angle: " ^ s0)
            in
              r
            end
        | [t1, t2] =>
            let
              val u = case parseNonNegInt t1 of SOME v => v | NONE => formatErr (ctx, "invalid units in angle: " ^ s0)
              val m = case parseNonNegReal t2 of SOME v => v | NONE => formatErr (ctx, "invalid minutes in angle: " ^ s0)
              val _ = if m >= 60.0 then formatErr (ctx, "minutes out of range [0, 60): " ^ s0) else ()
            in
              Real.fromInt u + m / 60.0
            end
        | [t1, t2, t3] =>
            let
              val u = case parseNonNegInt t1 of SOME v => v | NONE => formatErr (ctx, "invalid units in angle: " ^ s0)
              val m = case parseNonNegInt t2 of SOME v => v | NONE => formatErr (ctx, "invalid minutes in angle: " ^ s0)
              val _ = if m >= 60 then formatErr (ctx, "minutes out of range [0, 59]: " ^ s0) else ()
              val sec = case parseNonNegReal t3 of SOME v => v | NONE => formatErr (ctx, "invalid seconds in angle: " ^ s0)
              val _ = if sec >= 60.0 then formatErr (ctx, "seconds out of range [0, 60): " ^ s0) else ()
            in
              Real.fromInt u + Real.fromInt m / 60.0 + sec / 3600.0
            end
        | _ => formatErr (ctx, "expected 1 to 3 numeric components in angle: " ^ s0)
      val _ = ignore isNumChar
      val signed = if neg then ~mag else mag
      val factor = if isHms then 15.0 * degToRad else degToRad
    in
      ensureFinite (ctx, signed * factor)
    end

  fun parseDms text = parseSexagesimal ("AstroConst.parseDms", false, text)
  fun parseHms text = parseSexagesimal ("AstroConst.parseHms", true, text)

  fun padZero (width, s) =
    let
      val n = size s
    in
      if n >= width then s
      else CharVector.tabulate (width - n, fn _ => #"0") ^ s
    end

  fun formatSexagesimal {isHms, precision, sep, alwaysSign, neg, totalSec} =
    let
      val prec = if precision < 0 then 0 else if precision > 15 then 15 else precision
      val scale = Math.pow (10.0, Real.fromInt prec)
      val ticksReal = Real.realRound (totalSec * scale)
      val totalTicks = Real.toLargeInt IEEEReal.TO_NEAREST ticksReal
      val p10 = IntInf.pow (10, prec)
      val fracTicks = totalTicks mod p10
      val wholeSec = totalTicks div p10
      val secInt = IntInf.toInt (wholeSec mod 60)
      val totalMin = wholeSec div 60
      val minInt = IntInf.toInt (totalMin mod 60)
      val unitRaw = totalMin div 60
      val unitInt = if isHms then unitRaw mod 24 else unitRaw
      val unitStr = padZero (2, IntInf.toString unitInt)
      val minStr = padZero (2, Int.toString minInt)
      val secIntStr = padZero (2, Int.toString secInt)
      val secStr =
        if prec = 0 then secIntStr
        else secIntStr ^ "." ^ padZero (prec, IntInf.toString fracTicks)
      val signStr =
        if isHms then ""
        else if neg then "-"
        else if alwaysSign then "+"
        else ""
    in
      if sep = "dms" andalso not isHms then
        signStr ^ unitStr ^ "d" ^ minStr ^ "m" ^ secStr ^ "s"
      else if sep = "hms" andalso isHms then
        unitStr ^ "h" ^ minStr ^ "m" ^ secStr ^ "s"
      else
        signStr ^ unitStr ^ sep ^ minStr ^ sep ^ secStr
    end

  fun formatDms {precision, sep, alwaysSign} a =
    let
      val d = toDeg a
      val neg = d < 0.0
      val totalSec = Real.abs d * 3600.0
    in
      formatSexagesimal {
        isHms = false,
        precision = precision,
        sep = sep,
        alwaysSign = alwaysSign,
        neg = neg,
        totalSec = totalSec
      }
    end

  fun formatHms {precision, sep} a =
    let
      val w = wrap2PiVal a
      val totalSec = (w / twoPi) * 86400.0
    in
      formatSexagesimal {
        isHms = true,
        precision = precision,
        sep = sep,
        alwaysSign = false,
        neg = false,
        totalSec = totalSec
      }
    end

  fun formatIauDesignation {prefix, ra, dec} =
    let
      val raSecTotal = (wrap2PiVal ra / twoPi) * 86400.0
      val raCentisec = Real.toLargeInt IEEEReal.TO_NEGINF (raSecTotal * 100.0 + 1.0e~7)
      val raCsec = IntInf.toInt (raCentisec mod 100)
      val raWhole = raCentisec div 100
      val raS = IntInf.toInt (raWhole mod 60)
      val raMinTot = raWhole div 60
      val raM = IntInf.toInt (raMinTot mod 60)
      val raH = IntInf.toInt ((raMinTot div 60) mod 24)
      val raStr =
        padZero (2, Int.toString raH) ^
        padZero (2, Int.toString raM) ^
        padZero (2, Int.toString raS) ^ "." ^
        padZero (2, Int.toString raCsec)

      val decDeg = toDeg dec
      val decSign = if decDeg < 0.0 then "-" else "+"
      val decArcsecTotal = Real.abs decDeg * 3600.0
      val decDecisec = Real.toLargeInt IEEEReal.TO_NEGINF (decArcsecTotal * 10.0 + 1.0e~7)
      val decDsec = IntInf.toInt (decDecisec mod 10)
      val decWhole = decDecisec div 10
      val decS = IntInf.toInt (decWhole mod 60)
      val decMinTot = decWhole div 60
      val decM = IntInf.toInt (decMinTot mod 60)
      val decD = IntInf.toInt (decMinTot div 60)
      val decStr =
        decSign ^
        padZero (2, Int.toString decD) ^
        padZero (2, Int.toString decM) ^
        padZero (2, Int.toString decS) ^ "." ^
        Int.toString decDsec
      val pfx =
        if prefix = "" then "J"
        else if Char.isSpace (String.sub (prefix, size prefix - 1)) then prefix ^ "J"
        else prefix ^ " J"
    in
      pfx ^ raStr ^ decStr
    end

  type vec3 = {x : real, y : real, z : real}
  type pv3 = {pos : vec3, vel : vec3}
  type mat3 = {
    r00 : real, r01 : real, r02 : real,
    r10 : real, r11 : real, r12 : real,
    r20 : real, r21 : real, r22 : real
  }

  fun toGVec ({x, y, z} : vec3) : Geom3d.vec3 = {dx = x, dy = y, dz = z}
  fun fromGVec ({dx, dy, dz} : Geom3d.vec3) : vec3 = {x = dx, y = dy, z = dz}

  fun toMat4 (m : mat3) : Geom3d.mat4 =
    Geom3d.fromCols4 (Vector.fromList [
      #r00 m, #r10 m, #r20 m, 0.0,
      #r01 m, #r11 m, #r21 m, 0.0,
      #r02 m, #r12 m, #r22 m, 0.0,
      0.0,    0.0,    0.0,    1.0
    ])

  fun fromMat4 (m4 : Geom3d.mat4) : mat3 =
    let
      val c = Geom3d.toCols4 m4
    in
      {
        r00 = Vector.sub (c, 0), r01 = Vector.sub (c, 4), r02 = Vector.sub (c, 8),
        r10 = Vector.sub (c, 1), r11 = Vector.sub (c, 5), r12 = Vector.sub (c, 9),
        r20 = Vector.sub (c, 2), r21 = Vector.sub (c, 6), r22 = Vector.sub (c, 10)
      }
    end

  fun vec3 (x, y, z) = {x = x, y = y, z = z}

  fun vecAdd (a : vec3, b : vec3) : vec3 =
    fromGVec (Geom3d.addVec3 (toGVec a, toGVec b))

  fun vecSub (a : vec3, b : vec3) : vec3 =
    fromGVec (Geom3d.subVec3 (toGVec a, toGVec b))

  fun vecScale (s, v : vec3) : vec3 =
    fromGVec (Geom3d.scale3 (s, toGVec v))

  fun vecDot (a : vec3, b : vec3) : real =
    Geom3d.dot3 (toGVec a, toGVec b)

  fun vecCross (a : vec3, b : vec3) : vec3 =
    fromGVec (Geom3d.cross3 (toGVec a, toGVec b))

  fun vecNorm (v as {x, y, z} : vec3) : real =
    if not (Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z) then
      if Real.isNan x orelse Real.isNan y orelse Real.isNan z then 0.0 / 0.0
      else Real.posInf
    else
      Geom3d.norm3 (toGVec v)

  fun vecUnit (v : vec3) : vec3 * real =
    let
      val n = vecNorm v
    in
      if not (Real.isFinite n) orelse Real.== (n, 0.0) then
        raise AstroError.AstroError {
          code = AstroError.SingularTransform,
          context = "AstroConst.vecUnit",
          message = "cannot normalize zero or non-finite vector"
        }
      else
        (fromGVec (Geom3d.normalize3 (toGVec v)), n)
    end

  fun sphericalToUnit {lon, lat} =
    let
      val clat = Math.cos lat
    in
      {
        x = clat * Math.cos lon,
        y = clat * Math.sin lon,
        z = Math.sin lat
      }
    end

  fun unitToSpherical {x, y, z} =
    if not (Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z) then
      invalidArg ("AstroConst.unitToSpherical", "non-finite vector component")
    else
      let
        val ax = Real.abs x
        val ay = Real.abs y
        val az = Real.abs z
        val m = Real.max (ax, Real.max (ay, az))
      in
        if Real.== (m, 0.0) then
          {lon = 0.0, lat = 0.0}
        else
          let
            val sx = x / m
            val sy = y / m
            val sz = z / m
            val rxy = Math.sqrt (sx * sx + sy * sy)
            val lon =
              if Real.== (rxy, 0.0) then 0.0
              else wrap2PiVal (Math.atan2 (sy, sx))
            val lat =
              if Real.== (sz, 0.0) then 0.0
              else Math.atan2 (sz, rxy)
          in
            {lon = lon, lat = lat}
          end
      end

  val mat3Identity : mat3 = fromMat4 Geom3d.identity4

  fun mat3RotX a : mat3 = fromMat4 (Geom3d.rotateX4 (~a))

  fun mat3RotY a : mat3 = fromMat4 (Geom3d.rotateY4 (~a))

  fun mat3RotZ a : mat3 = fromMat4 (Geom3d.rotateZ4 (~a))

  fun mat3Mul (a : mat3, b : mat3) : mat3 =
    fromMat4 (Geom3d.mul4 (toMat4 a, toMat4 b))

  fun mat3Transpose (m : mat3) : mat3 =
    fromMat4 (Geom3d.transpose4 (toMat4 m))

  fun mat3Apply (m : mat3, v : vec3) : vec3 =
    fromGVec (Geom3d.transformVec4 (toMat4 m, toGVec v))

  fun mat3ApplyPv (m : mat3, {pos, vel} : pv3) : pv3 = {
    pos = mat3Apply (m, pos),
    vel = mat3Apply (m, vel)
  }
end
