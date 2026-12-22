(* Two-body Keplerian/equinoctial orbital mechanics, universal-variable
   propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit
   parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite
   propagation.

   Area: Science and engineering *)
signature ASTRO_ORBIT =
sig
  (* ---- Classical & Equinoctial Two-Body Elements ---- *)

  (* Classical Keplerian orbital elements around a body with gravitational parameter `muKm3S2`. *)
  type kepler_elements = {
    muKm3S2 : real,                 (* Central body GM in km^3/s^2. *)
    epoch : AstroTime.t,            (* Osculating epoch. *)
    periapsisKm : real,             (* Periapsis distance `q` in km (valid for elliptic, parabolic, and hyperbolic orbits). *)
    eccentricity : real,            (* Orbital eccentricity `e >= 0`. *)
    inclination : AstroConst.angle, (* Inclination `i` in `[0, pi]`. *)
    raan : AstroConst.angle,        (* Longitude of ascending node `Omega` in `[0, 2*pi)`. *)
    argPeriapsis : AstroConst.angle,(* Argument of periapsis `omega` in `[0, 2*pi)`. *)
    trueAnomaly : AstroConst.angle  (* True anomaly `nu` at `epoch` in `(-pi, pi]`. *)
  }

  (* Non-singular equinoctial orbital elements `(p, f, g, h, k, L)`. *)
  type equinoctial_elements = {
    muKm3S2 : real,
    epoch : AstroTime.t,
    semiLatusKm : real,
    f : real,
    g : real,
    h : real,
    k : real,
    trueLongitude : AstroConst.angle
  }

  (* Cartesian orbital state `{posKm, velKmS}` in km and km/s. *)
  type state = {
    posKm : AstroConst.vec3,
    velKmS : AstroConst.vec3
  }

  (* `solveKeplerElliptic (meanAnomalyRad, ecc)` solves `M = E - e*sin(E)` to `< 1e-14 rad`. *)
  val solveKeplerElliptic : real * real -> real

  (* `solveKeplerHyperbolic (meanAnomalyRad, ecc)` solves `M = e*sinh(H) - H` to `< 1e-14 rad`. *)
  val solveKeplerHyperbolic : real * real -> real

  (* `keplerToState el` converts classical Keplerian elements to Cartesian `(r, v)`. *)
  val keplerToState : kepler_elements -> state

  (* `stateToKepler {muKm3S2, epoch, state}` converts Cartesian `(r, v)` to classical Keplerian elements. *)
  val stateToKepler : {muKm3S2 : real, epoch : AstroTime.t, state : state} -> kepler_elements

  (* `keplerToEquinoctial el` converts classical elements to non-singular equinoctial elements. *)
  val keplerToEquinoctial : kepler_elements -> equinoctial_elements

  (* `equinoctialToKepler eq` converts equinoctial elements back to classical elements. *)
  val equinoctialToKepler : equinoctial_elements -> kepler_elements

  (* `propagateKepler {muKm3S2, state, dtSec}` propagates two-body `state` by `dtSec` via universal variables (Stumpff functions). *)
  val propagateKepler : {muKm3S2 : real, state : state, dtSec : real} -> state

  (* `solveLambert {muKm3S2, r1Km, r2Km, dtSec, prograde, maxRevs}` solves Lambert's boundary-value problem returning `(v1, v2)` transfer solutions. *)
  val solveLambert : {
    muKm3S2 : real,
    r1Km : AstroConst.vec3,
    r2Km : AstroConst.vec3,
    dtSec : real,
    prograde : bool,
    maxRevs : int
  } -> {v1KmS : AstroConst.vec3, v2KmS : AstroConst.vec3} list

  (* ---- Minor Planet Center (MPC) Elements ---- *)

  (* Parsed MPC asteroid or comet record. *)
  type mpc_orbit = {
    designation : string,
    elements : kepler_elements,
    absMagH : real option,
    slopeG : real option
  }

  (* `parseMpcAsteroidLine line` parses a fixed-width MPCORB 1-line minor-planet record. *)
  val parseMpcAsteroidLine : string -> mpc_orbit

  (* `parseMpcCometLine line` parses a fixed-width MPC 1-line comet orbital-element record. *)
  val parseMpcCometLine : string -> mpc_orbit

  (* ---- NORAD TLE, CCSDS OMM & Vallado SGP4 / SDP4 ---- *)

  (* Gravity constant model for SGP4/SDP4 propagation. *)
  datatype sgp4_gravity = Sgp4Wgs72 | Sgp4Wgs84

  (* General Perturbations orbital element set (from NORAD TLE or CCSDS OMM). *)
  type gp_elements = {
    objectName : string option,
    noradId : int,
    classification : char,
    intlDesignator : string,
    epoch : AstroTime.t,            (* UTC epoch of the TLE/OMM. *)
    meanMotionDot : real,           (* First derivative of mean motion (rev/day^2). *)
    meanMotionDdot : real,          (* Second derivative of mean motion (rev/day^3). *)
    bstar : real,                   (* SGP4 drag term `B*` in 1/Earth-radii. *)
    ephemerisType : int,
    elementSetNo : int,
    inclinationDeg : real,
    raanDeg : real,
    eccentricity : real,
    argPeriapsisDeg : real,
    meanAnomalyDeg : real,
    meanMotionRevDay : real,
    revAtEpoch : int
  }

  (* Compiled Vallado (2006) SGP4 / SDP4 propagator state. *)
  type sgp4_sat

  (* `parseTle {line0, line1, line2}` parses and checksum-validates a NORAD 2-line or 3-line element set. *)
  val parseTle : {line0 : string option, line1 : string, line2 : string} -> gp_elements

  (* `formatTle gp` formats `gp` as canonical checksummed `(line1, line2)` NORAD TLE strings. *)
  val formatTle : gp_elements -> string * string

  (* `parseOmmXml doc` parses CCSDS OMM (Orbit Mean-Elements Message) XML elements via `lib/xml`. *)
  val parseOmmXml : Xml.document -> gp_elements list

  (* `parseOmmJson v` parses CCSDS / Celestrak OMM JSON elements via `lib/json`. *)
  val parseOmmJson : Json.value -> gp_elements list

  (* `initSgp4 (grav, gp)` initializes a Vallado SGP4 (near-Earth) or SDP4 (deep-space, period >= 225 min) propagator. *)
  val initSgp4 : sgp4_gravity * gp_elements -> sgp4_sat

  (* `isDeepSpace sat` returns `true` iff `sat` uses SDP4 deep-space lunar-solar resonance perturbations. *)
  val isDeepSpace : sgp4_sat -> bool

  (* `propagateSgp4Minutes (sat, tsinceMin)` propagates `sat` to `tsinceMin` minutes from epoch in the TEME frame. *)
  val propagateSgp4Minutes : sgp4_sat * real -> state

  (* `propagateSgp4Time ctx (sat, tm)` propagates `sat` to instant `tm`, returning TEME state, ITRS ECEF position, and sub-satellite geodetic location. *)
  val propagateSgp4Time : AstroTime.context -> sgp4_sat * AstroTime.t -> {
    teme : state,
    itrsKm : AstroConst.vec3,
    subSat : AstroFrame.earth_location
  }

  (* Topocentric satellite visibility pass summary. *)
  type sat_pass = {
    aosTime : AstroTime.t,
    tcaTime : AstroTime.t,
    losTime : AstroTime.t,
    maxElevation : AstroConst.angle,
    aosAzimuth : AstroConst.angle,
    losAzimuth : AstroConst.angle
  }

  (* `predictPasses obsCtx {sat, start, stop, minElevation, stepSec}` finds satellite visibility passes above `minElevation`. *)
  val predictPasses : AstroFrame.obs_context -> {
    sat : sgp4_sat,
    start : AstroTime.t,
    stop : AstroTime.t,
    minElevation : AstroConst.angle,
    stepSec : real
  } -> sat_pass list
end
