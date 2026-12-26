(* High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT,
   UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth
   Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges.

   Area: Science and engineering *)
signature ASTRO_TIME =
sig
  (* ---- Types ---- *)

  (* All 8 IAU/SOFA astronomical time scales. *)
  datatype scale =
      UTC (* Coordinated Universal Time (civil atomic time with leap seconds). *)
    | TAI (* International Atomic Time (`TT = TAI + 32.184 s`). *)
    | TT  (* Terrestrial Time (ideal clock on the rotating geoid). *)
    | UT1 (* Universal Time determined by actual Earth rotation angle (`ERA`). *)
    | TCG (* Geocentric Coordinate Time (non-rotating geocentric metric). *)
    | TCB (* Barycentric Coordinate Time (Solar System barycenter metric). *)
    | TDB (* Barycentric Dynamical Time (scaled TCB for JPL/INPOP ephemerides). *)
    | GPS (* Global Positioning System time (`TAI - 19.0 s`). *)

  (* Immutable astronomical instant represented as a SOFA two-part Julian Date `(jd1, jd2)` tagged with `scale`.

     Maintains ~20 ps resolution across millennia without double-precision cancellation. *)
  type t

  (* Single IERS Earth Orientation Parameter (EOP) daily record at `mjdUtc`. *)
  type eop_entry = {
    mjdUtc : real,       (* Integer MJD (UTC midnight) of the IERS entry. *)
    dut1Sec : real,      (* `UT1 - UTC` in seconds. *)
    xpArcsec : real,     (* Terrestrial pole x-coordinate in arcseconds. *)
    ypArcsec : real,     (* Terrestrial pole y-coordinate in arcseconds. *)
    dXMas : real,        (* IAU 2006/2000A celestial pole offset dX in milliarcseconds. *)
    dYMas : real         (* IAU 2006/2000A celestial pole offset dY in milliarcseconds. *)
  }

  (* Immutable sorted table of IERS EOP records with fallback Delta-T policy. *)
  type eop_table

  (* Policy when querying `eop_table` outside its tabulated MJD span. *)
  datatype eop_fallback =
      FallbackEspenakMeeus (* Estimate `UT1 - TT` via Espenak & Meeus (2006) polynomials; zero pole offsets. *)
    | FallbackZeroDut1     (* Assume `dUT1 = 0`, `xp = yp = dX = dY = 0`. *)
    | FallbackReject       (* Raise `AstroError` (`MissingData`) outside the table range. *)

  (* Context supplying leap seconds and Earth orientation parameters for scale conversions. *)
  type context = {
    leapTable : DateTime.leap_table,
    eopTable : eop_table,
    eopFallback : eop_fallback
  }

  (* Geocentric topocentric observer parameters for relativistic `TT <-> TDB` `dtdb`. *)
  type tdb_site = {
    eastLonRad : real,    (* East longitude in radians. *)
    uKm : real,           (* Distance from Earth spin axis in km. *)
    vKm : real            (* Distance north of equatorial plane in km. *)
  }

  (* ---- Context & IERS EOP Tables ---- *)

  (* Empty EOP table relying solely on `eopFallback`. *)
  val emptyEop : eop_table

  (* Default time context using `DateTime.defaultIersLeapTable`, `emptyEop`, and `FallbackEspenakMeeus`. *)
  val defaultContext : context

  (* `eopFromEntries entries` validates and indexes `entries` sorted by `mjdUtc`. *)
  val eopFromEntries : eop_entry list -> eop_table

  (* `parseIersFinals2000ALines lim feedLines` parses an IERS Bulletin A/B finals2000A.all or `.data` line stream into an `eop_table`. *)
  val parseIersFinals2000ALines : AstroError.limits -> ((string -> unit) -> unit) -> eop_table

  (* `parseIersFinals2000AText lim text` parses an IERS Bulletin A/B finals2000A.all or `.data` string into an `eop_table`. *)
  val parseIersFinals2000AText : AstroError.limits -> string -> eop_table

  (* `parseIersEopc04Lines lim feedLines` parses an IERS `eopc04` 14/20 C04 daily EOP line stream into an `eop_table`. *)
  val parseIersEopc04Lines : AstroError.limits -> ((string -> unit) -> unit) -> eop_table

  (* `parseIersEopc04Text lim text` parses an IERS `eopc04` 14/20 C04 daily EOP string into an `eop_table`. *)
  val parseIersEopc04Text : AstroError.limits -> string -> eop_table

  (* `eopAt ctx tm` interpolates `{dut1Sec, xpArcsec, ypArcsec, dXMas, dYMas}` at instant `tm`. *)
  val eopAt : context -> t -> eop_entry

  (* `deltaTSeconds year` evaluates the Espenak & Meeus (2006) historical `Delta T = TT - UT1` polynomial in seconds. *)
  val deltaTSeconds : real -> real

  (* ---- Constructors & Projections ---- *)

  (* The J2000.0 TT epoch (`JD 2451545.0 TT`). *)
  val j2000TT : t

  (* The J2000.0 TDB epoch (`JD 2451545.0 TDB`). *)
  val j2000TDB : t

  (* `fromJd2 (sc, jd1, jd2)` constructs an instant in scale `sc` from two-part Julian Date `(jd1, jd2)`. *)
  val fromJd2 : scale * real * real -> t

  (* `fromJd (sc, jd)` constructs an instant in scale `sc` from a single-double Julian Date. *)
  val fromJd : scale * real -> t

  (* `fromMjd2 (sc, mjd1, mjd2)` constructs an instant in scale `sc` from two-part Modified Julian Date. *)
  val fromMjd2 : scale * real * real -> t

  (* `fromMjd (sc, mjd)` constructs an instant in scale `sc` from a single-double Modified Julian Date. *)
  val fromMjd : scale * real -> t

  (* `fromJulianEpoch (sc, epoch)` constructs an instant from Julian epoch (e.g. `2000.0` -> J2000.0). *)
  val fromJulianEpoch : scale * real -> t

  (* `fromBesselianEpoch (sc, epoch)` constructs an instant from Besselian epoch (e.g. `1950.0` -> B1950.0). *)
  val fromBesselianEpoch : scale * real -> t

  (* `fromYmdHms (sc, {year, month, day, hour, minute, second})` builds an instant (allowing `second in [60, 61)` on UTC leap seconds). *)
  val fromYmdHms : scale * {year : int, month : int, day : int, hour : int, minute : int, second : real} -> t

  (* `fromIsoUtc text` parses an ISO-8601 / FITS `YYYY-MM-DDThh:mm:ss.sss` UTC timestamp (including `:60`). *)
  val fromIsoUtc : string -> t

  (* `scaleOf tm` returns the time scale tag of `tm`. *)
  val scaleOf : t -> scale

  (* `toJd2 tm` returns normalized two-part Julian Date `(jd1, jd2)`. *)
  val toJd2 : t -> real * real

  (* `toJd tm` returns `jd1 + jd2`. *)
  val toJd : t -> real

  (* `toMjd2 tm` returns two-part Modified Julian Date `(mjd1, mjd2)`. *)
  val toMjd2 : t -> real * real

  (* `toMjd tm` returns `toJd tm - 2400000.5`. *)
  val toMjd : t -> real

  (* `toJulianEpoch tm` returns the Julian epoch `2000.0 + ((jd1 - 2451545.0) + jd2) / 365.25`. *)
  val toJulianEpoch : t -> real

  (* `toBesselianEpoch tm` returns the Besselian epoch (SOFA `iauEpb`). *)
  val toBesselianEpoch : t -> real

  (* `toIsoUtc prec tm` formats UTC instant `tm` as `"YYYY-MM-DDThh:mm:ss.sss"` with `prec` fractional digits. *)
  val toIsoUtc : int -> t -> string

  (* ---- Lossless `lib/calendar` Bridges ---- *)

  (* `fromCalendarInstant inst` lifts a `DateTime.instant` into a two-part `UTC` `AstroTime.t`. *)
  val fromCalendarInstant : DateTime.instant -> t

  (* `toCalendarInstant ctx tm` converts `tm` (via UTC) to the nearest nanosecond `DateTime.instant`. *)
  val toCalendarInstant : context -> t -> DateTime.instant

  (* `fromCivilDate (sc, d)` constructs midnight `00:00:00` of civil date `d` in scale `sc`. *)
  val fromCivilDate : scale * CivilDate.t -> t

  (* ---- Scale Conversions & Arithmetic ---- *)

  (* `convert ctx targetScale tm` converts `tm` accurately to `targetScale` across all 8 IAU scales. *)
  val convert : context -> scale -> t -> t

  (* `convertWithSite ctx site targetScale tm` converts `tm` using topocentric observer `site` for `TT <-> TDB`. *)
  val convertWithSite : context -> tdb_site -> scale -> t -> t

  (* `dtdb (tt1, tt2, utFrac, site)` evaluates the Fairhead & Bretagnon (1990) / SOFA `iauDtdb` `TDB - TT` offset in seconds. *)
  val dtdb : real * real * real * tdb_site -> real

  (* `addDays (tm, days)` advances `tm` by `days` days in its own scale. *)
  val addDays : t * real -> t

  (* `addSeconds (tm, secs)` advances `tm` by `secs` seconds in its own scale. *)
  val addSeconds : t * real -> t

  (* `diffDays ctx (a, b)` returns exact `(a - b)` in days after aligning scales through TAI/TT. *)
  val diffDays : context -> t * t -> real

  (* `diffSeconds ctx (a, b)` returns exact `(a - b)` in seconds after aligning scales through TAI/TT. *)
  val diffSeconds : context -> t * t -> real

  (* `compare ctx (a, b)` orders two astronomical instants chronologically. *)
  val compare : context -> t * t -> order

  (* ---- Earth Rotation Angle & Sidereal Time ---- *)

  (* `earthRotationAngle ctx tm` returns the IAU 2000 Earth Rotation Angle `ERA` (SOFA `iauEra00`). *)
  val earthRotationAngle : context -> t -> AstroConst.angle

  (* `gmst ctx tm` returns IAU 2006 Greenwich Mean Sidereal Time (SOFA `iauGmst06`). *)
  val gmst : context -> t -> AstroConst.angle

  (* `gast ctx tm` returns IAU 2006/2000A Greenwich Apparent Sidereal Time (SOFA `iauGst06a`). *)
  val gast : context -> t -> AstroConst.angle

  (* `lmst ctx eastLon tm` returns Local Mean Sidereal Time at east longitude `eastLon`. *)
  val lmst : context -> AstroConst.angle -> t -> AstroConst.angle

  (* `last ctx eastLon tm` returns Local Apparent Sidereal Time at east longitude `eastLon`. *)
  val last : context -> AstroConst.angle -> t -> AstroConst.angle

  (* `scaleToString sc` returns the canonical FITS/IAU scale string (`"UTC"`, `"TT"`, `"TDB"`, etc.). *)
  val scaleToString : scale -> string

  (* `scaleFromString s` parses a case-insensitive IAU/FITS scale name. *)
  val scaleFromString : string -> scale option
end