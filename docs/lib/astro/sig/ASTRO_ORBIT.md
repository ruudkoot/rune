# signature ASTRO_ORBIT

[Astronomy and astrophysics](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_ORBIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_orbit\_sig.sml](../../../../lib/astro/astro_orbit_sig.sml) |

## Synopsis

```sml
signature ASTRO_ORBIT
structure AstroOrbit :> ASTRO_ORBIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroOrbit`](../str/AstroOrbit.md) | Two-body Keplerian/equinoctial orbital mechanics, universal-variable propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite propagation. | [lib/astro/astro\_orbit.sml](../../../../lib/astro/astro_orbit.sml) |

Two-body Keplerian/equinoctial orbital mechanics, universal-variable
propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit
parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite
propagation.

## Contents

[Classical &amp; Equinoctial Two-Body Elements](#classical--equinoctial-two-body-elements) &middot;
[Minor Planet Center (MPC) Elements](#minor-planet-center-mpc-elements) &middot;
[NORAD TLE, CCSDS OMM &amp; Vallado SGP4 / SDP4](#norad-tle-ccsds-omm--vallado-sgp4--sdp4)

## Interface

<pre>
signature ASTRO_ORBIT =
sig
  type <a href="#type-kepler_elements">kepler_elements</a> = {
    <a href="#fld-kepler_elements.mukm3s2">muKm3S2</a> : real,
    <a href="#fld-kepler_elements.epoch">epoch</a> : AstroTime.t,
    <a href="#fld-kepler_elements.periapsiskm">periapsisKm</a> : real,
    <a href="#fld-kepler_elements.eccentricity">eccentricity</a> : real,
    <a href="#fld-kepler_elements.inclination">inclination</a> : AstroConst.angle,
    <a href="#fld-kepler_elements.raan">raan</a> : AstroConst.angle,
    <a href="#fld-kepler_elements.argperiapsis">argPeriapsis</a> : AstroConst.angle,
    <a href="#fld-kepler_elements.trueanomaly">trueAnomaly</a> : AstroConst.angle
  }
  type <a href="#type-equinoctial_elements">equinoctial_elements</a> = {
    <a href="#fld-equinoctial_elements.mukm3s2">muKm3S2</a> : real,
    <a href="#fld-equinoctial_elements.epoch">epoch</a> : AstroTime.t,
    <a href="#fld-equinoctial_elements.semilatuskm">semiLatusKm</a> : real,
    <a href="#fld-equinoctial_elements.f">f</a> : real,
    <a href="#fld-equinoctial_elements.g">g</a> : real,
    <a href="#fld-equinoctial_elements.h">h</a> : real,
    <a href="#fld-equinoctial_elements.k">k</a> : real,
    <a href="#fld-equinoctial_elements.truelongitude">trueLongitude</a> : AstroConst.angle
  }
  type <a href="#type-state">state</a> = {
    <a href="#fld-state.poskm">posKm</a> : AstroConst.vec3,
    <a href="#fld-state.velkms">velKmS</a> : AstroConst.vec3
  }
  val <a href="#val-solvekeplerelliptic">solveKeplerElliptic</a> : real * real -&gt; real
  val <a href="#val-solvekeplerhyperbolic">solveKeplerHyperbolic</a> : real * real -&gt; real
  val <a href="#val-keplertostate">keplerToState</a> : kepler_elements -&gt; state
  val <a href="#val-statetokepler">stateToKepler</a> : {<a href="#fld-statetokepler.mukm3s2">muKm3S2</a> : real, <a href="#fld-statetokepler.epoch">epoch</a> : AstroTime.t, <a href="#fld-statetokepler.state">state</a> : state} -&gt; kepler_elements
  val <a href="#val-keplertoequinoctial">keplerToEquinoctial</a> : kepler_elements -&gt; equinoctial_elements
  val <a href="#val-equinoctialtokepler">equinoctialToKepler</a> : equinoctial_elements -&gt; kepler_elements
  val <a href="#val-propagatekepler">propagateKepler</a> : {<a href="#fld-propagatekepler.mukm3s2">muKm3S2</a> : real, <a href="#fld-propagatekepler.state">state</a> : state, <a href="#fld-propagatekepler.dtsec">dtSec</a> : real} -&gt; state
  val <a href="#val-solvelambert">solveLambert</a> : {
    <a href="#fld-solvelambert.mukm3s2">muKm3S2</a> : real,
    <a href="#fld-solvelambert.r1km">r1Km</a> : AstroConst.vec3,
    <a href="#fld-solvelambert.r2km">r2Km</a> : AstroConst.vec3,
    <a href="#fld-solvelambert.dtsec">dtSec</a> : real,
    <a href="#fld-solvelambert.prograde">prograde</a> : bool,
    <a href="#fld-solvelambert.maxrevs">maxRevs</a> : int
  } -&gt; {v1KmS : AstroConst.vec3, v2KmS : AstroConst.vec3} list
  type <a href="#type-mpc_orbit">mpc_orbit</a> = {
    <a href="#fld-mpc_orbit.designation">designation</a> : string,
    <a href="#fld-mpc_orbit.elements">elements</a> : kepler_elements,
    <a href="#fld-mpc_orbit.absmagh">absMagH</a> : real option,
    <a href="#fld-mpc_orbit.slopeg">slopeG</a> : real option
  }
  val <a href="#val-parsempcasteroidline">parseMpcAsteroidLine</a> : string -&gt; mpc_orbit
  val <a href="#val-parsempccometline">parseMpcCometLine</a> : string -&gt; mpc_orbit
  datatype <a href="#type-sgp4_gravity">sgp4_gravity</a> = <a href="#con-sgp4wgs72">Sgp4Wgs72</a> | <a href="#con-sgp4wgs84">Sgp4Wgs84</a>
  type <a href="#type-gp_elements">gp_elements</a> = {
    <a href="#fld-gp_elements.objectname">objectName</a> : string option,
    <a href="#fld-gp_elements.noradid">noradId</a> : int,
    <a href="#fld-gp_elements.classification">classification</a> : char,
    <a href="#fld-gp_elements.intldesignator">intlDesignator</a> : string,
    <a href="#fld-gp_elements.epoch">epoch</a> : AstroTime.t,
    <a href="#fld-gp_elements.meanmotiondot">meanMotionDot</a> : real,
    <a href="#fld-gp_elements.meanmotionddot">meanMotionDdot</a> : real,
    <a href="#fld-gp_elements.bstar">bstar</a> : real,
    <a href="#fld-gp_elements.ephemeristype">ephemerisType</a> : int,
    <a href="#fld-gp_elements.elementsetno">elementSetNo</a> : int,
    <a href="#fld-gp_elements.inclinationdeg">inclinationDeg</a> : real,
    <a href="#fld-gp_elements.raandeg">raanDeg</a> : real,
    <a href="#fld-gp_elements.eccentricity">eccentricity</a> : real,
    <a href="#fld-gp_elements.argperiapsisdeg">argPeriapsisDeg</a> : real,
    <a href="#fld-gp_elements.meananomalydeg">meanAnomalyDeg</a> : real,
    <a href="#fld-gp_elements.meanmotionrevday">meanMotionRevDay</a> : real,
    <a href="#fld-gp_elements.revatepoch">revAtEpoch</a> : int
  }
  type <a href="#type-sgp4_sat">sgp4_sat</a>
  val <a href="#val-parsetle">parseTle</a> : {<a href="#fld-parsetle.line0">line0</a> : string option, <a href="#fld-parsetle.line1">line1</a> : string, <a href="#fld-parsetle.line2">line2</a> : string} -&gt; gp_elements
  val <a href="#val-formattle">formatTle</a> : gp_elements -&gt; string * string
  val <a href="#val-parseommxml">parseOmmXml</a> : Xml.document -&gt; gp_elements list
  val <a href="#val-parseommjson">parseOmmJson</a> : Json.value -&gt; gp_elements list
  val <a href="#val-initsgp4">initSgp4</a> : sgp4_gravity * gp_elements -&gt; sgp4_sat
  val <a href="#val-isdeepspace">isDeepSpace</a> : sgp4_sat -&gt; bool
  val <a href="#val-propagatesgp4minutes">propagateSgp4Minutes</a> : sgp4_sat * real -&gt; state
  val <a href="#val-propagatesgp4time">propagateSgp4Time</a> : AstroTime.context -&gt; sgp4_sat * AstroTime.t -&gt; {
    <a href="#fld-propagatesgp4time.teme">teme</a> : state,
    <a href="#fld-propagatesgp4time.itrskm">itrsKm</a> : AstroConst.vec3,
    <a href="#fld-propagatesgp4time.subsat">subSat</a> : AstroFrame.earth_location
  }
  type <a href="#type-sat_pass">sat_pass</a> = {
    <a href="#fld-sat_pass.aostime">aosTime</a> : AstroTime.t,
    <a href="#fld-sat_pass.tcatime">tcaTime</a> : AstroTime.t,
    <a href="#fld-sat_pass.lostime">losTime</a> : AstroTime.t,
    <a href="#fld-sat_pass.maxelevation">maxElevation</a> : AstroConst.angle,
    <a href="#fld-sat_pass.aosazimuth">aosAzimuth</a> : AstroConst.angle,
    <a href="#fld-sat_pass.losazimuth">losAzimuth</a> : AstroConst.angle
  }
  val <a href="#val-predictpasses">predictPasses</a> : AstroFrame.obs_context -&gt; {
    <a href="#fld-predictpasses.sat">sat</a> : sgp4_sat,
    <a href="#fld-predictpasses.start">start</a> : AstroTime.t,
    <a href="#fld-predictpasses.stop">stop</a> : AstroTime.t,
    <a href="#fld-predictpasses.minelevation">minElevation</a> : AstroConst.angle,
    <a href="#fld-predictpasses.stepsec">stepSec</a> : real
  } -&gt; sat_pass list
end
</pre>

## Classical &amp; Equinoctial Two-Body Elements

### <a name="type-kepler_elements"></a>`kepler_elements`

```sml
type kepler_elements = {
  muKm3S2 : real,
  epoch : AstroTime.t,
  periapsisKm : real,
  eccentricity : real,
  inclination : AstroConst.angle,
  raan : AstroConst.angle,
  argPeriapsis : AstroConst.angle,
  trueAnomaly : AstroConst.angle
}
```

Classical Keplerian orbital elements around a body with gravitational parameter `muKm3S2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kepler_elements.mukm3s2"></a>`muKm3S2` | `real` | Central body GM in km^3/s^2. |
| <a name="fld-kepler_elements.epoch"></a>`epoch` | `AstroTime.t` | Osculating epoch. |
| <a name="fld-kepler_elements.periapsiskm"></a>`periapsisKm` | `real` | Periapsis distance `q` in km (valid for elliptic, parabolic, and hyperbolic orbits). |
| <a name="fld-kepler_elements.eccentricity"></a>`eccentricity` | `real` | Orbital eccentricity `e >= 0`. |
| <a name="fld-kepler_elements.inclination"></a>`inclination` | `AstroConst.angle` | Inclination `i` in `[0, pi]`. |
| <a name="fld-kepler_elements.raan"></a>`raan` | `AstroConst.angle` | Longitude of ascending node `Omega` in `[0, 2*pi)`. |
| <a name="fld-kepler_elements.argperiapsis"></a>`argPeriapsis` | `AstroConst.angle` | Argument of periapsis `omega` in `[0, 2*pi)`. |
| <a name="fld-kepler_elements.trueanomaly"></a>`trueAnomaly` | `AstroConst.angle` | True anomaly `nu` at `epoch` in `(-pi, pi]`. |

### <a name="type-equinoctial_elements"></a>`equinoctial_elements`

```sml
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
```

Non-singular equinoctial orbital elements `(p, f, g, h, k, L)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equinoctial_elements.mukm3s2"></a>`muKm3S2` | `real` |  |
| <a name="fld-equinoctial_elements.epoch"></a>`epoch` | `AstroTime.t` |  |
| <a name="fld-equinoctial_elements.semilatuskm"></a>`semiLatusKm` | `real` |  |
| <a name="fld-equinoctial_elements.f"></a>`f` | `real` |  |
| <a name="fld-equinoctial_elements.g"></a>`g` | `real` |  |
| <a name="fld-equinoctial_elements.h"></a>`h` | `real` |  |
| <a name="fld-equinoctial_elements.k"></a>`k` | `real` |  |
| <a name="fld-equinoctial_elements.truelongitude"></a>`trueLongitude` | `AstroConst.angle` |  |

### <a name="type-state"></a>`state`

```sml
type state = {
  posKm : AstroConst.vec3,
  velKmS : AstroConst.vec3
}
```

Cartesian orbital state `{posKm, velKmS}` in km and km/s.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-state.poskm"></a>`posKm` | `AstroConst.vec3` |  |
| <a name="fld-state.velkms"></a>`velKmS` | `AstroConst.vec3` |  |

### <a name="val-solvekeplerelliptic"></a>`solveKeplerElliptic`

```sml
val solveKeplerElliptic : real * real -> real
```

`solveKeplerElliptic (meanAnomalyRad, ecc)` solves `M = E - e*sin(E)` to `< 1e-14 rad`.

### <a name="val-solvekeplerhyperbolic"></a>`solveKeplerHyperbolic`

```sml
val solveKeplerHyperbolic : real * real -> real
```

`solveKeplerHyperbolic (meanAnomalyRad, ecc)` solves `M = e*sinh(H) - H` to `< 1e-14 rad`.

### <a name="val-keplertostate"></a>`keplerToState`

```sml
val keplerToState : kepler_elements -> state
```

`keplerToState el` converts classical Keplerian elements to Cartesian `(r, v)`.

### <a name="val-statetokepler"></a>`stateToKepler`

```sml
val stateToKepler : {muKm3S2 : real, epoch : AstroTime.t, state : state} -> kepler_elements
```

`stateToKepler {muKm3S2, epoch, state}` converts Cartesian `(r, v)` to classical Keplerian elements.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-statetokepler.mukm3s2"></a>`muKm3S2` | `real` |  |
| <a name="fld-statetokepler.epoch"></a>`epoch` | `AstroTime.t` |  |
| <a name="fld-statetokepler.state"></a>`state` | `state` |  |

### <a name="val-keplertoequinoctial"></a>`keplerToEquinoctial`

```sml
val keplerToEquinoctial : kepler_elements -> equinoctial_elements
```

`keplerToEquinoctial el` converts classical elements to non-singular equinoctial elements.

### <a name="val-equinoctialtokepler"></a>`equinoctialToKepler`

```sml
val equinoctialToKepler : equinoctial_elements -> kepler_elements
```

`equinoctialToKepler eq` converts equinoctial elements back to classical elements.

### <a name="val-propagatekepler"></a>`propagateKepler`

```sml
val propagateKepler : {muKm3S2 : real, state : state, dtSec : real} -> state
```

`propagateKepler {muKm3S2, state, dtSec}` propagates two-body `state` by `dtSec` via universal variables (Stumpff functions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagatekepler.mukm3s2"></a>`muKm3S2` | `real` |  |
| <a name="fld-propagatekepler.state"></a>`state` | `state` |  |
| <a name="fld-propagatekepler.dtsec"></a>`dtSec` | `real` |  |

### <a name="val-solvelambert"></a>`solveLambert`

```sml
val solveLambert : {
  muKm3S2 : real,
  r1Km : AstroConst.vec3,
  r2Km : AstroConst.vec3,
  dtSec : real,
  prograde : bool,
  maxRevs : int
} -> {v1KmS : AstroConst.vec3, v2KmS : AstroConst.vec3} list
```

`solveLambert {muKm3S2, r1Km, r2Km, dtSec, prograde, maxRevs}` solves Lambert's boundary-value problem returning `(v1, v2)` transfer solutions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvelambert.mukm3s2"></a>`muKm3S2` | `real` |  |
| <a name="fld-solvelambert.r1km"></a>`r1Km` | `AstroConst.vec3` |  |
| <a name="fld-solvelambert.r2km"></a>`r2Km` | `AstroConst.vec3` |  |
| <a name="fld-solvelambert.dtsec"></a>`dtSec` | `real` |  |
| <a name="fld-solvelambert.prograde"></a>`prograde` | `bool` |  |
| <a name="fld-solvelambert.maxrevs"></a>`maxRevs` | `int` |  |

## Minor Planet Center (MPC) Elements

### <a name="type-mpc_orbit"></a>`mpc_orbit`

```sml
type mpc_orbit = {
  designation : string,
  elements : kepler_elements,
  absMagH : real option,
  slopeG : real option
}
```

Parsed MPC asteroid or comet record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mpc_orbit.designation"></a>`designation` | `string` |  |
| <a name="fld-mpc_orbit.elements"></a>`elements` | `kepler_elements` |  |
| <a name="fld-mpc_orbit.absmagh"></a>`absMagH` | `real option` |  |
| <a name="fld-mpc_orbit.slopeg"></a>`slopeG` | `real option` |  |

### <a name="val-parsempcasteroidline"></a>`parseMpcAsteroidLine`

```sml
val parseMpcAsteroidLine : string -> mpc_orbit
```

`parseMpcAsteroidLine line` parses a fixed-width MPCORB 1-line minor-planet record.

### <a name="val-parsempccometline"></a>`parseMpcCometLine`

```sml
val parseMpcCometLine : string -> mpc_orbit
```

`parseMpcCometLine line` parses a fixed-width MPC 1-line comet orbital-element record.

## NORAD TLE, CCSDS OMM &amp; Vallado SGP4 / SDP4

### <a name="type-sgp4_gravity"></a>`sgp4_gravity`

```sml
datatype sgp4_gravity = Sgp4Wgs72 | Sgp4Wgs84
```

Gravity constant model for SGP4/SDP4 propagation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sgp4wgs72"></a>`Sgp4Wgs72` |  |  |
| <a name="con-sgp4wgs84"></a>`Sgp4Wgs84` |  |  |

### <a name="type-gp_elements"></a>`gp_elements`

```sml
type gp_elements = {
  objectName : string option,
  noradId : int,
  classification : char,
  intlDesignator : string,
  epoch : AstroTime.t,
  meanMotionDot : real,
  meanMotionDdot : real,
  bstar : real,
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
```

General Perturbations orbital element set (from NORAD TLE or CCSDS OMM).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gp_elements.objectname"></a>`objectName` | `string option` |  |
| <a name="fld-gp_elements.noradid"></a>`noradId` | `int` |  |
| <a name="fld-gp_elements.classification"></a>`classification` | `char` |  |
| <a name="fld-gp_elements.intldesignator"></a>`intlDesignator` | `string` |  |
| <a name="fld-gp_elements.epoch"></a>`epoch` | `AstroTime.t` | UTC epoch of the TLE/OMM. |
| <a name="fld-gp_elements.meanmotiondot"></a>`meanMotionDot` | `real` | First derivative of mean motion (rev/day^2). |
| <a name="fld-gp_elements.meanmotionddot"></a>`meanMotionDdot` | `real` | Second derivative of mean motion (rev/day^3). |
| <a name="fld-gp_elements.bstar"></a>`bstar` | `real` | SGP4 drag term `B*` in 1/Earth-radii. |
| <a name="fld-gp_elements.ephemeristype"></a>`ephemerisType` | `int` |  |
| <a name="fld-gp_elements.elementsetno"></a>`elementSetNo` | `int` |  |
| <a name="fld-gp_elements.inclinationdeg"></a>`inclinationDeg` | `real` |  |
| <a name="fld-gp_elements.raandeg"></a>`raanDeg` | `real` |  |
| <a name="fld-gp_elements.eccentricity"></a>`eccentricity` | `real` |  |
| <a name="fld-gp_elements.argperiapsisdeg"></a>`argPeriapsisDeg` | `real` |  |
| <a name="fld-gp_elements.meananomalydeg"></a>`meanAnomalyDeg` | `real` |  |
| <a name="fld-gp_elements.meanmotionrevday"></a>`meanMotionRevDay` | `real` |  |
| <a name="fld-gp_elements.revatepoch"></a>`revAtEpoch` | `int` |  |

### <a name="type-sgp4_sat"></a>`sgp4_sat`

```sml
type sgp4_sat
```

Compiled Vallado (2006) SGP4 / SDP4 propagator state.

### <a name="val-parsetle"></a>`parseTle`

```sml
val parseTle : {line0 : string option, line1 : string, line2 : string} -> gp_elements
```

`parseTle {line0, line1, line2}` parses and checksum-validates a NORAD 2-line or 3-line element set.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsetle.line0"></a>`line0` | `string option` |  |
| <a name="fld-parsetle.line1"></a>`line1` | `string` |  |
| <a name="fld-parsetle.line2"></a>`line2` | `string` |  |

### <a name="val-formattle"></a>`formatTle`

```sml
val formatTle : gp_elements -> string * string
```

`formatTle gp` formats `gp` as canonical checksummed `(line1, line2)` NORAD TLE strings.

### <a name="val-parseommxml"></a>`parseOmmXml`

```sml
val parseOmmXml : Xml.document -> gp_elements list
```

`parseOmmXml doc` parses CCSDS OMM (Orbit Mean-Elements Message) XML elements via `lib/xml`.

### <a name="val-parseommjson"></a>`parseOmmJson`

```sml
val parseOmmJson : Json.value -> gp_elements list
```

`parseOmmJson v` parses CCSDS / Celestrak OMM JSON elements via `lib/json`.

### <a name="val-initsgp4"></a>`initSgp4`

```sml
val initSgp4 : sgp4_gravity * gp_elements -> sgp4_sat
```

`initSgp4 (grav, gp)` initializes a Vallado SGP4 (near-Earth) or SDP4 (deep-space, period \>= 225 min) propagator.

### <a name="val-isdeepspace"></a>`isDeepSpace`

```sml
val isDeepSpace : sgp4_sat -> bool
```

`isDeepSpace sat` returns `true` iff `sat` uses SDP4 deep-space lunar-solar resonance perturbations.

### <a name="val-propagatesgp4minutes"></a>`propagateSgp4Minutes`

```sml
val propagateSgp4Minutes : sgp4_sat * real -> state
```

`propagateSgp4Minutes (sat, tsinceMin)` propagates `sat` to `tsinceMin` minutes from epoch in the TEME frame.

### <a name="val-propagatesgp4time"></a>`propagateSgp4Time`

```sml
val propagateSgp4Time : AstroTime.context -> sgp4_sat * AstroTime.t -> {
  teme : state,
  itrsKm : AstroConst.vec3,
  subSat : AstroFrame.earth_location
}
```

`propagateSgp4Time ctx (sat, tm)` propagates `sat` to instant `tm`, returning TEME state, ITRS ECEF position, and sub-satellite geodetic location.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagatesgp4time.teme"></a>`teme` | `state` |  |
| <a name="fld-propagatesgp4time.itrskm"></a>`itrsKm` | `AstroConst.vec3` |  |
| <a name="fld-propagatesgp4time.subsat"></a>`subSat` | `AstroFrame.earth_location` |  |

### <a name="type-sat_pass"></a>`sat_pass`

```sml
type sat_pass = {
  aosTime : AstroTime.t,
  tcaTime : AstroTime.t,
  losTime : AstroTime.t,
  maxElevation : AstroConst.angle,
  aosAzimuth : AstroConst.angle,
  losAzimuth : AstroConst.angle
}
```

Topocentric satellite visibility pass summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sat_pass.aostime"></a>`aosTime` | `AstroTime.t` |  |
| <a name="fld-sat_pass.tcatime"></a>`tcaTime` | `AstroTime.t` |  |
| <a name="fld-sat_pass.lostime"></a>`losTime` | `AstroTime.t` |  |
| <a name="fld-sat_pass.maxelevation"></a>`maxElevation` | `AstroConst.angle` |  |
| <a name="fld-sat_pass.aosazimuth"></a>`aosAzimuth` | `AstroConst.angle` |  |
| <a name="fld-sat_pass.losazimuth"></a>`losAzimuth` | `AstroConst.angle` |  |

### <a name="val-predictpasses"></a>`predictPasses`

```sml
val predictPasses : AstroFrame.obs_context -> {
  sat : sgp4_sat,
  start : AstroTime.t,
  stop : AstroTime.t,
  minElevation : AstroConst.angle,
  stepSec : real
} -> sat_pass list
```

`predictPasses obsCtx {sat, start, stop, minElevation, stepSec}` finds satellite visibility passes above `minElevation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictpasses.sat"></a>`sat` | `sgp4_sat` |  |
| <a name="fld-predictpasses.start"></a>`start` | `AstroTime.t` |  |
| <a name="fld-predictpasses.stop"></a>`stop` | `AstroTime.t` |  |
| <a name="fld-predictpasses.minelevation"></a>`minElevation` | `AstroConst.angle` |  |
| <a name="fld-predictpasses.stepsec"></a>`stepSec` | `real` |  |

---

<sub>Generated by runedoc from lib/astro/astro\_orbit\_sig.sml; do not edit.</sub>
