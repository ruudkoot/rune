# structure Wcs

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **Wcs**

|  |  |
| --- | --- |
| Signature | [`WCS`](../sig/WCS.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/astro/wcs.sml](../../../../lib/astro/wcs.sml) |

## Synopsis

```sml
structure Wcs :> WCS
```

Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &amp;
Greisen spherical projections, Paper III spectral axes, Paper IV time axes,
Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and
tie-point tangent-plane WCS fitting.

## Members

What each means is on [`WCS`](../sig/WCS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`distortion`](../sig/WCS.md#type-distortion) | `NoDistortion` &#124; `Sip` &#124; `Tpv` &#124; `TabLookup` |
| type | [`header_card`](../sig/WCS.md#type-header_card) | `string * header_val` |
| datatype | [`header_val`](../sig/WCS.md#type-header_val) | `HdrLogical` &#124; `HdrInt` &#124; `HdrReal` &#124; `HdrString` |
| datatype | [`origin`](../sig/WCS.md#type-origin) | `ZeroBased` &#124; `FitsOneBased` |
| datatype | [`projection`](../sig/WCS.md#type-projection) | `AZP` &#124; `SZP` &#124; `TAN` &#124; `STG` &#124; `SIN` &#124; `ARC` &#124; `ZPN` &#124; `ZEA` &#124; `AIR` &#124; `CYP` &#124; `CEA` &#124; `CAR` &#124; `MER` &#124; `SFL` &#124; `PAR` &#124; `MOL` &#124; `AIT` &#124; `COP` &#124; `COE` &#124; `COD` &#124; `COO` &#124; `BON` &#124; `PCO` &#124; `TSC` &#124; `CSC` &#124; `QSC` &#124; `HPX` &#124; `XPH` |
| type | [`sip_distortion`](../sig/WCS.md#type-sip_distortion) | `{aCoeffs : (int * int * real) list, aOrder : int, apCoeffs : (int * int * real) list, apOrder : int option, bCoeffs : (int * int * real) list, bOrder : int, bpCoeffs : (int * int * real) list, bpOrder : int option}` |
| datatype | [`spectral_type`](../sig/WCS.md#type-spectral_type) | `SpecFreq` &#124; `SpecWave` &#124; `SpecAwav` &#124; `SpecVrad` &#124; `SpecVopt` &#124; `SpecZopt` &#124; `SpecVelo` &#124; `SpecBeta` |
| type | [`t`](../sig/WCS.md#type-t) | *a type of its own* |
| type | [`tab_table`](../sig/WCS.md#type-tab_table) | `{columns : (string * real vector) list}` |
| type | [`tpv_distortion`](../sig/WCS.md#type-tpv_distortion) | `{pv1 : (int * real) list, pv2 : (int * real) list}` |
| val | [`calcFootprint`](../sig/WCS.md#val-calcfootprint) | `t -> {height : int, width : int} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} list` |
| val | [`cdMatrix2d`](../sig/WCS.md#val-cdmatrix2d) | `t -> (real * real) * (real * real)` |
| val | [`celestialFrame`](../sig/WCS.md#val-celestialframe) | `t -> AstroFrame.frame option` |
| val | [`celestialProjection`](../sig/WCS.md#val-celestialprojection) | `t -> projection option` |
| val | [`deprojectNative`](../sig/WCS.md#val-deprojectnative) | `projection * (int * real) list -> real * real -> real * real` |
| val | [`fitTanSip`](../sig/WCS.md#val-fittansip) | `{crpixOpt : (real * real) option, frame : AstroFrame.frame, pairs : ((real * real) * {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle}) vector, sipOrder : int option} -> {maxResidArcsec : real, rmsArcsec : real, wcs : t}` |
| val | [`fromHeaderCards`](../sig/WCS.md#val-fromheadercards) | `{alt : char option, cards : header_card list, resolveTab : {extName : string, extVer : int option} -> tab_table option} -> t` |
| val | [`makeCelestialTan`](../sig/WCS.md#val-makecelestialtan) | `{cdMatrix : (real * real) * (real * real), crpix : real * real, crvalDeg : real * real, distortion : distortion, frame : AstroFrame.frame} -> t` |
| val | [`naxis`](../sig/WCS.md#val-naxis) | `t -> int` |
| val | [`pixToSky`](../sig/WCS.md#val-pixtosky) | `origin -> t -> real * real -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle}` |
| val | [`pixToTime`](../sig/WCS.md#val-pixtotime) | `origin -> t -> real -> AstroTime.t` |
| val | [`pixToWorld`](../sig/WCS.md#val-pixtoworld) | `origin -> t -> real vector -> real vector` |
| val | [`pixelScaleArcsec`](../sig/WCS.md#val-pixelscalearcsec) | `t -> real * real` |
| val | [`projectNative`](../sig/WCS.md#val-projectnative) | `projection * (int * real) list -> real * real -> real * real` |
| val | [`skyToPix`](../sig/WCS.md#val-skytopix) | `origin -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> t -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real * real` |
| val | [`spectralType`](../sig/WCS.md#val-spectraltype) | `t -> spectral_type option` |
| val | [`timeScale`](../sig/WCS.md#val-timescale) | `t -> AstroTime.scale option` |
| val | [`toHeaderCards`](../sig/WCS.md#val-toheadercards) | `{alt : char option, wcs : t} -> header_card list` |
| val | [`worldToPix`](../sig/WCS.md#val-worldtopix) | `origin -> t -> real vector -> real vector` |

---

<sub>Generated by runedoc from lib/astro/wcs.sml; do not edit.</sub>
