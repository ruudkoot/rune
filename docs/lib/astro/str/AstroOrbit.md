# structure AstroOrbit

[Astronomy and astrophysics](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroOrbit**

|  |  |
| --- | --- |
| Signature | [`ASTRO_ORBIT`](../sig/ASTRO_ORBIT.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/astro/astro\_orbit.sml](../../../../lib/astro/astro_orbit.sml) |

## Synopsis

```sml
structure AstroOrbit :> ASTRO_ORBIT
```

Two-body Keplerian/equinoctial orbital mechanics, universal-variable
propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit
parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite
propagation.

## Members

What each means is on [`ASTRO_ORBIT`](../sig/ASTRO_ORBIT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`equinoctial_elements`](../sig/ASTRO_ORBIT.md#type-equinoctial_elements) | `{epoch : AstroTime.t, f : real, g : real, h : real, k : real, muKm3S2 : real, semiLatusKm : real, trueLongitude : AstroConst.angle}` |
| type | [`gp_elements`](../sig/ASTRO_ORBIT.md#type-gp_elements) | `{argPeriapsisDeg : real, bstar : real, classification : char, eccentricity : real, elementSetNo : int, ephemerisType : int, epoch : AstroTime.t, inclinationDeg : real, intlDesignator : string, meanAnomalyDeg : real, meanMotionDdot : real, meanMotionDot : real, meanMotionRevDay : real, noradId : int, objectName : string option, raanDeg : real, revAtEpoch : int}` |
| type | [`kepler_elements`](../sig/ASTRO_ORBIT.md#type-kepler_elements) | `{argPeriapsis : AstroConst.angle, eccentricity : real, epoch : AstroTime.t, inclination : AstroConst.angle, muKm3S2 : real, periapsisKm : real, raan : AstroConst.angle, trueAnomaly : AstroConst.angle}` |
| type | [`mpc_orbit`](../sig/ASTRO_ORBIT.md#type-mpc_orbit) | `{absMagH : real option, designation : string, elements : kepler_elements, slopeG : real option}` |
| type | [`sat_pass`](../sig/ASTRO_ORBIT.md#type-sat_pass) | `{aosAzimuth : AstroConst.angle, aosTime : AstroTime.t, losAzimuth : AstroConst.angle, losTime : AstroTime.t, maxElevation : AstroConst.angle, tcaTime : AstroTime.t}` |
| datatype | [`sgp4_gravity`](../sig/ASTRO_ORBIT.md#type-sgp4_gravity) | `Sgp4Wgs72` &#124; `Sgp4Wgs84` |
| type | [`sgp4_sat`](../sig/ASTRO_ORBIT.md#type-sgp4_sat) | *a type of its own* |
| type | [`state`](../sig/ASTRO_ORBIT.md#type-state) | `{posKm : {x : real, y : real, z : real}, velKmS : {x : real, y : real, z : real}}` |
| val | [`equinoctialToKepler`](../sig/ASTRO_ORBIT.md#val-equinoctialtokepler) | `equinoctial_elements -> kepler_elements` |
| val | [`formatTle`](../sig/ASTRO_ORBIT.md#val-formattle) | `gp_elements -> string * string` |
| val | [`initSgp4`](../sig/ASTRO_ORBIT.md#val-initsgp4) | `sgp4_gravity * gp_elements -> sgp4_sat` |
| val | [`isDeepSpace`](../sig/ASTRO_ORBIT.md#val-isdeepspace) | `sgp4_sat -> bool` |
| val | [`keplerToEquinoctial`](../sig/ASTRO_ORBIT.md#val-keplertoequinoctial) | `kepler_elements -> equinoctial_elements` |
| val | [`keplerToState`](../sig/ASTRO_ORBIT.md#val-keplertostate) | `kepler_elements -> state` |
| val | [`parseMpcAsteroidLine`](../sig/ASTRO_ORBIT.md#val-parsempcasteroidline) | `string -> mpc_orbit` |
| val | [`parseMpcCometLine`](../sig/ASTRO_ORBIT.md#val-parsempccometline) | `string -> mpc_orbit` |
| val | [`parseOmmJson`](../sig/ASTRO_ORBIT.md#val-parseommjson) | `Json.value -> gp_elements list` |
| val | [`parseOmmXml`](../sig/ASTRO_ORBIT.md#val-parseommxml) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> gp_elements list` |
| val | [`parseTle`](../sig/ASTRO_ORBIT.md#val-parsetle) | `{line0 : string option, line1 : string, line2 : string} -> gp_elements` |
| val | [`predictPasses`](../sig/ASTRO_ORBIT.md#val-predictpasses) | `{location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {minElevation : AstroConst.angle, sat : sgp4_sat, start : AstroTime.t, stepSec : real, stop : AstroTime.t} -> sat_pass list` |
| val | [`propagateKepler`](../sig/ASTRO_ORBIT.md#val-propagatekepler) | `{dtSec : real, muKm3S2 : real, state : state} -> state` |
| val | [`propagateSgp4Minutes`](../sig/ASTRO_ORBIT.md#val-propagatesgp4minutes) | `sgp4_sat * real -> state` |
| val | [`propagateSgp4Time`](../sig/ASTRO_ORBIT.md#val-propagatesgp4time) | `{eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table} -> sgp4_sat * AstroTime.t -> {itrsKm : {x : real, y : real, z : real}, subSat : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle}, teme : state}` |
| val | [`solveKeplerElliptic`](../sig/ASTRO_ORBIT.md#val-solvekeplerelliptic) | `real * real -> real` |
| val | [`solveKeplerHyperbolic`](../sig/ASTRO_ORBIT.md#val-solvekeplerhyperbolic) | `real * real -> real` |
| val | [`solveLambert`](../sig/ASTRO_ORBIT.md#val-solvelambert) | `{dtSec : real, maxRevs : int, muKm3S2 : real, prograde : bool, r1Km : {x : real, y : real, z : real}, r2Km : {x : real, y : real, z : real}} -> {v1KmS : {x : real, y : real, z : real}, v2KmS : {x : real, y : real, z : real}} list` |
| val | [`stateToKepler`](../sig/ASTRO_ORBIT.md#val-statetokepler) | `{epoch : AstroTime.t, muKm3S2 : real, state : state} -> kepler_elements` |

---

<sub>Generated by runedoc from lib/astro/astro\_orbit.sml; do not edit.</sub>
