(* IAU 2012/2015 nominal astronomical and CODATA physical constants,
   sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision
   SOFA-compatible 3D spherical vector/matrix primitives.

   Area: Science and engineering *)
signature ASTRO_CONST =
sig
  (* ---- Mathematical & Angular Constants ---- *)

  (* Mathematical constant pi. *)
  val pi : real

  (* Two times pi (`2 * pi` radians = 360 degrees). *)
  val twoPi : real

  (* Radians per degree (`pi / 180`). *)
  val degToRad : real

  (* Degrees per radian (`180 / pi`). *)
  val radToDeg : real

  (* Radians per arcsecond (`pi / 648000`). *)
  val arcsecToRad : real

  (* Arcseconds per radian (`648000 / pi`). *)
  val radToArcsec : real

  (* Radians per milliarcsecond (`arcsecToRad / 1000`). *)
  val masToRad : real

  (* ---- IAU 2012 / 2015 Nominal & CODATA Physical Constants (SI) ---- *)

  (* Exact speed of light in vacuum (`299792458.0 m/s`). *)
  val c : real

  (* Exact IAU 2012 Astronomical Unit (`149597870700.0 m`). *)
  val auMeters : real

  (* Exact parsec (`648000 / pi * auMeters` m). *)
  val pcMeters : real

  (* Exact Julian light-year (`c * 365.25 * 86400` m). *)
  val lyMeters : real

  (* IAU 2015 nominal solar mass parameter `GM_sun` (`1.3271244e20 m^3/s^2`). *)
  val gmSun : real

  (* IAU 2015 nominal terrestrial mass parameter `GM_earth` (`3.986004e14 m^3/s^2`). *)
  val gmEarth : real

  (* IAU 2015 nominal solar equatorial radius (`6.957e8 m`). *)
  val solarRadius : real

  (* IAU 2015 nominal solar luminosity (`3.828e26 W`). *)
  val solarLuminosity : real

  (* CODATA gravitational constant `G` (`6.67430e-11 m^3/(kg*s^2)`). *)
  val gravConst : real

  (* Exact Planck constant `h` (`6.62607015e-34 J*s`). *)
  val hPlanck : real

  (* Exact Boltzmann constant `k_B` (`1.380649e-23 J/K`). *)
  val kBoltzmann : real

  (* Stefan-Boltzmann constant `sigma` (`5.670374419e-8 W/(m^2*K^4)`). *)
  val sigmaStefan : real

  (* WGS84 Earth equatorial radius `a` (`6378137.0 m`). *)
  val earthRadiusWgs84 : real

  (* WGS84 Earth flattening `f` (`1.0 / 298.257223563`). *)
  val earthFlatteningWgs84 : real

  (* GRS80 Earth flattening `f` (`1.0 / 298.257222101`). *)
  val earthFlatteningGrs80 : real

  (* Standard J2000.0 epoch Julian Date (`2451545.0`). *)
  val j2000Jd : real

  (* Offset between Julian Date and Modified Julian Date (`2400000.5`). *)
  val mjdOffset : real

  (* Standard Besselian B1950.0 epoch Julian Date (`2433282.42345905`). *)
  val b1950Jd : real

  (* Exact length of one Julian year in days (`365.25`). *)
  val julianYearDays : real

  (* Exact length of one Julian century in days (`36525.0`). *)
  val julianCenturyDays : real

  (* Exact length of one SI day in seconds (`86400.0`). *)
  val secondsPerDay : real

  (* ---- Angles & Sexagesimal Formatting ---- *)

  (* Opaque finite angle stored canonically in radians. *)
  type angle

  (* Signed sexagesimal components `{negative, units, minutes, seconds}` (hours or degrees). *)
  type sexagesimal = {
    negative : bool,
    units : int,
    minutes : int,
    seconds : real
  }

  (* `rad r` constructs an angle from `r` radians; raises `AstroError` (`InvalidArgument`) if non-finite. *)
  val rad : real -> angle

  (* `deg d` constructs an angle from `d` degrees. *)
  val deg : real -> angle

  (* `arcmin m` constructs an angle from `m` arcminutes. *)
  val arcmin : real -> angle

  (* `arcsec s` constructs an angle from `s` arcseconds. *)
  val arcsec : real -> angle

  (* `mas m` constructs an angle from `m` milliarcseconds. *)
  val mas : real -> angle

  (* `hours h` constructs an angle from `h` right-ascension hours (`15` degrees per hour). *)
  val hours : real -> angle

  (* `fromDms s` constructs an angle from signed degree-minute-second sexagesimal components. *)
  val fromDms : sexagesimal -> angle

  (* `fromHms s` constructs an angle from signed hour-minute-second sexagesimal components. *)
  val fromHms : sexagesimal -> angle

  (* `toRad a` returns `a` in radians. *)
  val toRad : angle -> real

  (* `toDeg a` returns `a` in degrees. *)
  val toDeg : angle -> real

  (* `toArcsec a` returns `a` in arcseconds. *)
  val toArcsec : angle -> real

  (* `toMas a` returns `a` in milliarcseconds. *)
  val toMas : angle -> real

  (* `toHours a` returns `a` in hours (`toDeg a / 15.0`). *)
  val toHours : angle -> real

  (* `toDms a` decomposes `a` into signed degrees, arcminutes, and arcseconds. *)
  val toDms : angle -> sexagesimal

  (* `toHms a` decomposes `a` normalized into `[0, 24)` hours into hours, minutes, and seconds. *)
  val toHms : angle -> sexagesimal

  (* `wrap2Pi a` normalizes `a` into `[0, 2*pi)`. *)
  val wrap2Pi : angle -> angle

  (* `wrapPi a` normalizes `a` into `[-pi, pi)`. *)
  val wrapPi : angle -> angle

  (* `parseDms text` parses DMS text (`+12:34:56.78`, `-12d34m56.78s`, `-12 34 56.78`, or decimal degrees). *)
  val parseDms : string -> angle

  (* `parseHms text` parses HMS text (`12:34:56.789`, `12h34m56.789s`, `12 34 56.789`, or decimal hours). *)
  val parseHms : string -> angle

  (* `formatDms {precision, sep, alwaysSign} a` formats `a` as DMS text (`sep = ":"` or `"dms"` or `" "`). *)
  val formatDms : {precision : int, sep : string, alwaysSign : bool} -> angle -> string

  (* `formatHms {precision, sep} a` formats `a` wrapped into `[0, 24h)` as HMS text. *)
  val formatHms : {precision : int, sep : string} -> angle -> string

  (* `formatIauDesignation {prefix, ra, dec}` formats an IAU J2000 source name (e.g. `"J123456.78-012345.6"`). *)
  val formatIauDesignation : {prefix : string, ra : angle, dec : angle} -> string

  (* ---- SOFA-Compatible 3D Vectors, Position-Velocity Pairs & 3x3 Matrices ---- *)

  (* 3D Cartesian vector `(x, y, z)` matching SOFA `p`-vector conventions. *)
  type vec3 = {x : real, y : real, z : real}

  (* 3D position and velocity state `{pos, vel}` matching SOFA `pv`-vector conventions. *)
  type pv3 = {pos : vec3, vel : vec3}

  (* Row-major 3x3 real matrix matching SOFA `r`-matrix conventions. *)
  type mat3 = {
    r00 : real, r01 : real, r02 : real,
    r10 : real, r11 : real, r12 : real,
    r20 : real, r21 : real, r22 : real
  }

  (* `vec3 (x, y, z)` builds `{x = x, y = y, z = z}`. *)
  val vec3 : real * real * real -> vec3

  (* `vecAdd (a, b)` returns componentwise `a + b`. *)
  val vecAdd : vec3 * vec3 -> vec3

  (* `vecSub (a, b)` returns componentwise `a - b`. *)
  val vecSub : vec3 * vec3 -> vec3

  (* `vecScale (s, v)` returns `s * v`. *)
  val vecScale : real * vec3 -> vec3

  (* `vecDot (a, b)` returns the Euclidean inner product `a . b`. *)
  val vecDot : vec3 * vec3 -> real

  (* `vecCross (a, b)` returns the right-handed cross product `a x b`. *)
  val vecCross : vec3 * vec3 -> vec3

  (* `vecNorm v` returns the overflow-safe Euclidean length `|v|`. *)
  val vecNorm : vec3 -> real

  (* `vecUnit v` returns `v / |v|` and its original norm, raising `SingularTransform` if zero. *)
  val vecUnit : vec3 -> vec3 * real

  (* `sphericalToUnit {lon, lat}` converts `(lon, lat)` to a unit `vec3` (SOFA `iauS2c`). *)
  val sphericalToUnit : {lon : angle, lat : angle} -> vec3

  (* `unitToSpherical v` converts `v` to `{lon, lat}` with `lon in [0, 2*pi)` (SOFA `iauC2s`). *)
  val unitToSpherical : vec3 -> {lon : angle, lat : angle}

  (* `mat3Identity` is the 3x3 identity rotation matrix. *)
  val mat3Identity : mat3

  (* `mat3RotX a` builds the right-handed frame rotation about the X axis by `a` (SOFA `iauRx`). *)
  val mat3RotX : angle -> mat3

  (* `mat3RotY a` builds the right-handed frame rotation about the Y axis by `a` (SOFA `iauRy`). *)
  val mat3RotY : angle -> mat3

  (* `mat3RotZ a` builds the right-handed frame rotation about the Z axis by `a` (SOFA `iauRz`). *)
  val mat3RotZ : angle -> mat3

  (* `mat3Mul (a, b)` computes matrix product `a * b`. *)
  val mat3Mul : mat3 * mat3 -> mat3

  (* `mat3Transpose m` returns the transpose `m^T`. *)
  val mat3Transpose : mat3 -> mat3

  (* `mat3Apply (m, v)` computes `m * v`. *)
  val mat3Apply : mat3 * vec3 -> vec3

  (* `mat3ApplyPv (m, pv)` applies rotation `m` to both position and velocity of `pv`. *)
  val mat3ApplyPv : mat3 * pv3 -> pv3
end
