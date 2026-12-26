(* Pure-SML IEEE-754 astronomical algorithms for calendar calculations:
   Espenak & Meeus (2006) polynomial Delta T, Jean Meeus (1998) Ch. 25 apparent
   solar ecliptic longitude, Ch. 28 equation of time and solar noon/sunset,
   exact solar-longitude crossing solver, and Ch. 49 true lunar conjunction
   (new moon) solver.

   Area: Mathematics, time, and finance *)
signature CAL_ASTRO =
sig
  (* ---- Fundamental Astronomical Constants ---- *)

  (* Mathematical constant pi. *)
  val pi : real

  (* Degrees-to-radians conversion factor `pi / 180.0`. *)
  val degToRadFactor : real

  (* Julian Date of the J2000.0 standard epoch (`2451545.0`). *)
  val j2000 : real

  (* Offset added to Rata Die day number to obtain midnight UT Julian Date (`1721424.5`). *)
  val rdToJdMidnightOffset : real

  (* Mean tropical year length in days (`365.2421897`). *)
  val meanTropicalYear : real

  (* Mean synodic month length in days (`29.530588861`). *)
  val meanSynodicMonth : real

  (* JDE of the reference new moon `k = 0` on 2000-01-06 (`2451550.09766`). *)
  val newMoonEpochJde : real

  (* ---- Angle & Modular Arithmetic Helpers ---- *)

  (* `degToRad deg` converts `deg` degrees to radians. *)
  val degToRad : real -> real

  (* `modPos (x, m)` returns the positive remainder of `x` modulo `m` in `[0, m)`. *)
  val modPos : real * real -> real

  (* `mod360 deg` normalizes `deg` degrees into `[0, 360)`. *)
  val mod360 : real -> real

  (* `signedAngleDiff (a, b)` returns the signed angular difference `a - b` wrapped to `[-180, 180)` degrees. *)
  val signedAngleDiff : real * real -> real

  (* `sind deg` evaluates the sine of `deg` degrees. *)
  val sind : real -> real

  (* `cosd deg` evaluates the cosine of `deg` degrees. *)
  val cosd : real -> real

  (* `clamp (lo, hi, x)` clamps `x` to the closed interval `[lo, hi]`. *)
  val clamp : real * real * real -> real

  (* ---- Julian Date, Rata Die & Delta T ---- *)

  (* `rdToJdUt rd` returns midnight UTC of Rata Die day `rd` as an astronomical Julian Date (UT). *)
  val rdToJdUt : int -> real

  (* `jdUtToRdFloor jdUt` returns the floored Rata Die day number for UT Julian Date `jdUt`. *)
  val jdUtToRdFloor : real -> int

  (* `jdToApproxYear jd` estimates the decimal astronomical year from Julian Date `jd` for Delta T evaluation. *)
  val jdToApproxYear : real -> real

  (* `deltaTSeconds year` evaluates the Espenak & Meeus (2006) polynomial expressions for `Delta T = TT - UT` in seconds.

     Example: `Real.abs (deltaTSeconds 2000.0 - 63.86) < 1.0e~6` *)
  val deltaTSeconds : real -> real

  (* `utToJde jdUt` converts a UT Julian Date to Julian Ephemeris Date (TT/TDT). *)
  val utToJde : real -> real

  (* `jdeToUt jde` converts a Julian Ephemeris Date (TT/TDT) to UT Julian Date. *)
  val jdeToUt : real -> real

  (* ---- Solar Longitude, Equation of Time & Lunar Conjunctions ---- *)

  (* `solarLongitudeDeg jde` evaluates Meeus (1998) Ch. 25 apparent geocentric solar ecliptic longitude in `[0, 360)` degrees. *)
  val solarLongitudeDeg : real -> real

  (* `equationOfTimeDays jde` evaluates Meeus (1998) Ch. 28 Equation of Time (apparent minus mean solar time) in days. *)
  val equationOfTimeDays : real -> real

  (* `trueNoonJdUt (rd, lonEastDeg)` returns true solar noon in UT Julian Date on Rata Die `rd` at east longitude `lonEastDeg`. *)
  val trueNoonJdUt : int * real -> real

  (* `sunsetJdUt (rd, latNorthDeg, lonEastDeg)` returns apparent sunset in UT Julian Date on Rata Die `rd` at `(latNorthDeg, lonEastDeg)`. *)
  val sunsetJdUt : int * real * real -> real

  (* `solarLongitudeNear (jdeGuess, targetDeg)` refines a JDE near `jdeGuess` where apparent solar longitude equals `targetDeg`. *)
  val solarLongitudeNear : real * real -> real

  (* `solarLongitudeAfter (jdeStart, targetDeg)` finds the earliest JDE `>= jdeStart` where apparent solar longitude equals `targetDeg`. *)
  val solarLongitudeAfter : real * real -> real

  (* `newMoonJdeForK k` evaluates Meeus (1998) Ch. 49 true lunar conjunction (new moon) JDE for integer lunation `k`. *)
  val newMoonJdeForK : int -> real

  (* `newMoonKApprox jde` estimates the integer lunation index `k` nearest to `jde`. *)
  val newMoonKApprox : real -> int

  (* `newMoonAtOrAfter jde` returns the earliest true new moon JDE `>= jde`. *)
  val newMoonAtOrAfter : real -> real

  (* `newMoonBefore jde` returns the latest true new moon JDE strictly `< jde`. *)
  val newMoonBefore : real -> real
end
