(* IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession-
   nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec,
   AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion,
   relativistic aberration & light deflection, and SOFA atmospheric refraction.

   Area: Science and engineering *)
signature ASTRO_FRAME =
sig
  (* ---- Types ---- *)

  (* Precession-nutation model selection. *)
  datatype nutation_model =
      Iau2006_2000A (* Full 1,365-term luni-solar + planetary nutation (sub-microarcsecond ERFA parity). *)
    | Iau2006_2000B (* Fast 77-term truncated nutation (~1 mas accuracy over 1995-2050). *)

  (* Reference ellipsoid for geodetic <-> ITRS ECEF conversions. *)
  datatype ellipsoid =
      Wgs84
    | Grs80
    | CustomEllipsoid of {equatorialRadiusM : real, flattening : real}

  (* Topocentric observer location on or above Earth's surface. *)
  type earth_location = {
    lon : AstroConst.angle, (* Geodetic east longitude (`[-pi, pi]`). *)
    lat : AstroConst.angle, (* Geodetic latitude (`[-pi/2, pi/2]`). *)
    heightM : real,         (* Ellipsoidal height in meters. *)
    ellipsoid : ellipsoid
  }

  (* Atmospheric weather & wavelength parameters for SOFA `iauRefco` refraction. *)
  type weather = {
    pressureHpa : real,     (* Ambient pressure in hPa / mbar (`0.0` disables refraction). *)
    tempC : real,           (* Ambient temperature in degrees Celsius. *)
    relHumidity : real,     (* Relative humidity in `[0.0, 1.0]`. *)
    wavelengthUm : real     (* Effective observing wavelength in micrometers (`0.55` optical, `> 100.0` radio). *)
  }

  (* Full astronomical observation context governing frame transformations. *)
  type obs_context = {
    time : AstroTime.t,
    timeCtx : AstroTime.context,
    location : earth_location option,
    weather : weather,
    nutation : nutation_model
  }

  (* Supported celestial, terrestrial, and horizontal reference frames. *)
  datatype frame =
      ICRS                                 (* International Celestial Reference System (barycentric). *)
    | GCRS                                 (* Geocentric Celestial Reference System. *)
    | CIRS                                 (* Celestial Intermediate Reference System (CIO-based). *)
    | TIRS                                 (* Terrestrial Intermediate Reference System. *)
    | ITRS                                 (* International Terrestrial Reference System (Earth-fixed). *)
    | HADec                                (* Topocentric Hour Angle & Declination. *)
    | AltAz                                (* Topocentric Azimuth (N=0, E=90) & Altitude. *)
    | Galactic                             (* IAU 1958 Galactic System II (Hipparcos/ERFA matrix). *)
    | Supergalactic                        (* de Vaucouleurs Supergalactic coordinates. *)
    | GeocentricMeanEcliptic of AstroTime.t  (* Mean ecliptic of given equinox epoch. *)
    | GeocentricTrueEcliptic of AstroTime.t  (* True ecliptic of date (including nutation). *)
    | HeliocentricMeanEcliptic of AstroTime.t (* Heliocentric mean ecliptic of equinox. *)
    | BarycentricMeanEcliptic of AstroTime.t  (* Barycentric mean ecliptic of equinox. *)
    | FK5 of AstroTime.t                   (* IAU 1976 FK5 mean equator & equinox of epoch (e.g. J2000). *)
    | FK4 of AstroTime.t                   (* Legacy B1950 FK4 equator & equinox (including E-terms). *)

  (* Spherical sky position tagged with its reference `frame` and optional distance in parsecs. *)
  type sky_coord = {
    frame : frame,
    lon : AstroConst.angle,
    lat : AstroConst.angle,
    distancePc : real option
  }

  (* 6D astrometric catalog star record matching Hipparcos / Gaia / SOFA `iauPmsafe`. *)
  type catalog_star = {
    ra : AstroConst.angle,
    dec : AstroConst.angle,
    pmRaCosDecMasYr : real, (* Proper motion in RA * cos(Dec) in mas/yr. *)
    pmDecMasYr : real,      (* Proper motion in Dec in mas/yr. *)
    parallaxMas : real,     (* Trigonometric parallax in mas (`0.0` if unknown). *)
    radialVelKmS : real,    (* Barycentric radial velocity in km/s (`+` receding). *)
    epoch : AstroTime.t     (* Catalog reference epoch (e.g. `J2000.0` or Gaia `J2016.0`). *)
  }

  (* Complete astrometric reduction output from ICRS catalog star to observed AltAz/CIRS. *)
  type observed_place = {
    azimuth : AstroConst.angle,       (* Observed azimuth (N=0, E=90). *)
    altitude : AstroConst.angle,      (* Observed refracted altitude (`90 deg - zenithDist`). *)
    zenithDist : AstroConst.angle,    (* Observed refracted zenith distance. *)
    hourAngle : AstroConst.angle,     (* Local hour angle. *)
    observedDec : AstroConst.angle,   (* Observed topocentric declination. *)
    observedRa : AstroConst.angle,    (* Observed topocentric right ascension (CIO-based). *)
    cirsRa : AstroConst.angle,        (* Geocentric CIRS right ascension. *)
    cirsDec : AstroConst.angle        (* Geocentric CIRS declination. *)
  }

  (* ---- Default Weather & Observer Locations ---- *)

  (* Vacuum weather (`pressureHpa = 0.0`, disables atmospheric refraction). *)
  val vacuumWeather : weather

  (* Standard optical observing weather (`1013.25 hPa`, `10 C`, `50% RH`, `0.55 um`). *)
  val standardWeather : weather

  (* `makeLocation {lonDeg, latDeg, heightM}` builds a WGS84 `earth_location`. *)
  val makeLocation : {lonDeg : real, latDeg : real, heightM : real} -> earth_location

  (* `defaultObsContext tm` constructs an observation context at `tm` with `Iau2006_2000A` and `standardWeather`. *)
  val defaultObsContext : AstroTime.t -> obs_context

  (* `geodeticToItrs loc` converts geodetic `loc` to geocentric ITRS Cartesian meters (SOFA `iauGd2gc`). *)
  val geodeticToItrs : earth_location -> AstroConst.vec3

  (* `itrsToGeodetic (ellip, xyzM)` converts geocentric ITRS Cartesian meters to geodetic `earth_location` (SOFA `iauGc2gd`). *)
  val itrsToGeodetic : ellipsoid * AstroConst.vec3 -> earth_location

  (* ---- IAU 2006/2000A Precession, Nutation & Bias Matrices ---- *)

  (* `nutation (model, tt)` computes nutation in longitude and obliquity `{dPsi, dEps}` (SOFA `iauNut00a`/`iauNut00b`). *)
  val nutation : nutation_model * AstroTime.t -> {dPsi : AstroConst.angle, dEps : AstroConst.angle}

  (* `meanObliquity06 tt` returns IAU 2006 mean obliquity of the ecliptic (SOFA `iauObl06`). *)
  val meanObliquity06 : AstroTime.t -> AstroConst.angle

  (* `cipXY (model, tt)` returns Celestial Intermediate Pole coordinates `{x, y}` and CIO locator `s` (SOFA `iauXys06a`). *)
  val cipXY : nutation_model * AstroTime.t -> {x : real, y : real, s : real}

  (* `c2iMatrix ctx` computes the GCRS-to-CIRS matrix `C` including optional IERS `(dX, dY)` offsets (SOFA `iauC2i06a`). *)
  val c2iMatrix : obs_context -> AstroConst.mat3

  (* `c2tMatrix ctx` computes the full GCRS-to-ITRS celestial-to-terrestrial rotation matrix (SOFA `iauC2t06a`). *)
  val c2tMatrix : obs_context -> AstroConst.mat3

  (* `icrsToGalacticMatrix` is the exact IAU/Hipparcos/ERFA `ICRS -> Galactic` 3x3 rotation matrix. *)
  val icrsToGalacticMatrix : AstroConst.mat3

  (* `galacticToSupergalacticMatrix` is the de Vaucouleurs `Galactic -> Supergalactic` 3x3 rotation matrix. *)
  val galacticToSupergalacticMatrix : AstroConst.mat3

  (* ---- Sky Coordinates, Space Motion & Frame Transforms ---- *)

  (* `icrsDeg (raDeg, decDeg)` builds an `ICRS` `sky_coord` from degrees. *)
  val icrsDeg : real * real -> sky_coord

  (* `transform ctx targetFrame coord` transforms `coord` from its frame to `targetFrame`. *)
  val transform : obs_context -> frame -> sky_coord -> sky_coord

  (* `propagateSpaceMotion (star, targetEpoch)` propagates a 6D catalog star to `targetEpoch` (SOFA `iauPmsafe`). *)
  val propagateSpaceMotion : catalog_star * AstroTime.t -> catalog_star

  (* `catalogToObserved ctx star` runs the full ERFA `iauAtco13` chain (space motion, parallax, light deflection, aberration, CIO, refraction). *)
  val catalogToObserved : obs_context -> catalog_star -> observed_place

  (* `observedToIcrs ctx {azimuth, altitude}` inverts observed AltAz back to astrometric ICRS (SOFA `iauAtoc13`). *)
  val observedToIcrs : obs_context -> {azimuth : AstroConst.angle, altitude : AstroConst.angle} -> sky_coord

  (* `refractionConstants w` returns SOFA `iauRefco` constants `{refa, refb}` in radians. *)
  val refractionConstants : weather -> {refa : real, refb : real}

  (* `applyRefraction (w, trueAlt)` computes apparent refracted altitude from unrefracted `trueAlt`. *)
  val applyRefraction : weather * AstroConst.angle -> AstroConst.angle

  (* `removeRefraction (w, appAlt)` inverts atmospheric refraction to recover unrefracted altitude. *)
  val removeRefraction : weather * AstroConst.angle -> AstroConst.angle

  (* ---- Spherical Geometry Helpers ---- *)

  (* `separation (a, b)` computes exact great-circle angular separation via the numerically stable Vincenty formula (requires matching frames). *)
  val separation : sky_coord * sky_coord -> AstroConst.angle

  (* `positionAngle (from, to)` returns the East-of-North position angle from `from` to `to` in `[0, 2*pi)`. *)
  val positionAngle : sky_coord * sky_coord -> AstroConst.angle

  (* `offsetBy {origin, posAngle, separation}` steps along the great circle from `origin` by `separation` at `posAngle`. *)
  val offsetBy : {origin : sky_coord, posAngle : AstroConst.angle, separation : AstroConst.angle} -> sky_coord
end
