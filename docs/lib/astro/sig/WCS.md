# signature WCS

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **WCS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/astro/wcs\_sig.sml](../../../../lib/astro/wcs_sig.sml) |

## Synopsis

```sml
signature WCS
structure Wcs :> WCS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Wcs`](../str/Wcs.md) | Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &amp; Greisen spherical projections, Paper III spectral axes, Paper IV time axes, Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and tie-point tangent-plane WCS fitting. | [lib/astro/wcs.sml](../../../../lib/astro/wcs.sml) |

Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &amp;
Greisen spherical projections, Paper III spectral axes, Paper IV time axes,
Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and
tie-point tangent-plane WCS fitting.

## Contents

[Types](#types) &middot;
[Parsing, Building &amp; Serialization](#parsing-building--serialization) &middot;
[Introspection](#introspection) &middot;
[Coordinate Transformations](#coordinate-transformations) &middot;
[Low-Level Paper II Projection Kernels &amp; WCS Fitting](#low-level-paper-ii-projection-kernels--wcs-fitting)

## Interface

<pre>
signature WCS =
sig
  datatype <a href="#type-projection">projection</a> =
      <a href="#con-azp">AZP</a> | <a href="#con-szp">SZP</a> | <a href="#con-tan">TAN</a> | <a href="#con-stg">STG</a> | <a href="#con-sin">SIN</a> | <a href="#con-arc">ARC</a> | <a href="#con-zpn">ZPN</a> | <a href="#con-zea">ZEA</a> | <a href="#con-air">AIR</a>
    | <a href="#con-cyp">CYP</a> | <a href="#con-cea">CEA</a> | <a href="#con-car">CAR</a> | <a href="#con-mer">MER</a>
    | <a href="#con-sfl">SFL</a> | <a href="#con-par">PAR</a> | <a href="#con-mol">MOL</a> | <a href="#con-ait">AIT</a>
    | <a href="#con-cop">COP</a> | <a href="#con-coe">COE</a> | <a href="#con-cod">COD</a> | <a href="#con-coo">COO</a>
    | <a href="#con-bon">BON</a> | <a href="#con-pco">PCO</a>
    | <a href="#con-tsc">TSC</a> | <a href="#con-csc">CSC</a> | <a href="#con-qsc">QSC</a>
    | <a href="#con-hpx">HPX</a> | <a href="#con-xph">XPH</a>
  datatype <a href="#type-spectral_type">spectral_type</a> =
      <a href="#con-specfreq">SpecFreq</a> | <a href="#con-specwave">SpecWave</a> | <a href="#con-specawav">SpecAwav</a> | <a href="#con-specvrad">SpecVrad</a> | <a href="#con-specvopt">SpecVopt</a> | <a href="#con-speczopt">SpecZopt</a> | <a href="#con-specvelo">SpecVelo</a> | <a href="#con-specbeta">SpecBeta</a>
  type <a href="#type-sip_distortion">sip_distortion</a> = {
    <a href="#fld-sip_distortion.aorder">aOrder</a> : int,
    <a href="#fld-sip_distortion.border">bOrder</a> : int,
    <a href="#fld-sip_distortion.acoeffs">aCoeffs</a> : (int * int * real) list,
    <a href="#fld-sip_distortion.bcoeffs">bCoeffs</a> : (int * int * real) list,
    <a href="#fld-sip_distortion.aporder">apOrder</a> : int option,
    <a href="#fld-sip_distortion.bporder">bpOrder</a> : int option,
    <a href="#fld-sip_distortion.apcoeffs">apCoeffs</a> : (int * int * real) list,
    <a href="#fld-sip_distortion.bpcoeffs">bpCoeffs</a> : (int * int * real) list
  }
  type <a href="#type-tpv_distortion">tpv_distortion</a> = {
    <a href="#fld-tpv_distortion.pv1">pv1</a> : (int * real) list,
    <a href="#fld-tpv_distortion.pv2">pv2</a> : (int * real) list
  }
  datatype <a href="#type-distortion">distortion</a> =
      <a href="#con-nodistortion">NoDistortion</a>
    | <a href="#con-sip">Sip</a> of sip_distortion
    | <a href="#con-tpv">Tpv</a> of tpv_distortion
    | <a href="#con-tablookup">TabLookup</a> of {
        <a href="#fld-tablookup.extname">extName</a> : string,
        <a href="#fld-tablookup.xgrid">xGrid</a> : real vector,
        <a href="#fld-tablookup.ygrid">yGrid</a> : real vector,
        <a href="#fld-tablookup.dxtable">dxTable</a> : real vector,
        <a href="#fld-tablookup.dytable">dyTable</a> : real vector
      }
  datatype <a href="#type-origin">origin</a> = <a href="#con-zerobased">ZeroBased</a> | <a href="#con-fitsonebased">FitsOneBased</a>
  type <a href="#type-t">t</a>
  datatype <a href="#type-header_val">header_val</a> =
      <a href="#con-hdrlogical">HdrLogical</a> of bool
    | <a href="#con-hdrint">HdrInt</a> of IntInf.int
    | <a href="#con-hdrreal">HdrReal</a> of real
    | <a href="#con-hdrstring">HdrString</a> of string
  type <a href="#type-header_card">header_card</a> = string * header_val
  type <a href="#type-tab_table">tab_table</a> = {
    <a href="#fld-tab_table.columns">columns</a> : (string * real vector) list
  }
  val <a href="#val-fromheadercards">fromHeaderCards</a> : {
    <a href="#fld-fromheadercards.cards">cards</a> : header_card list,
    <a href="#fld-fromheadercards.alt">alt</a> : char option,
    <a href="#fld-fromheadercards.resolvetab">resolveTab</a> : {extName : string, extVer : int option} -&gt; tab_table option
  } -&gt; t
  val <a href="#val-toheadercards">toHeaderCards</a> : {<a href="#fld-toheadercards.wcs">wcs</a> : t, <a href="#fld-toheadercards.alt">alt</a> : char option} -&gt; header_card list
  val <a href="#val-makecelestialtan">makeCelestialTan</a> : {
    <a href="#fld-makecelestialtan.frame">frame</a> : AstroFrame.frame,
    <a href="#fld-makecelestialtan.crpix">crpix</a> : real * real,
    <a href="#fld-makecelestialtan.crvaldeg">crvalDeg</a> : real * real,
    <a href="#fld-makecelestialtan.cdmatrix">cdMatrix</a> : (real * real) * (real * real),
    <a href="#fld-makecelestialtan.distortion">distortion</a> : distortion
  } -&gt; t
  val <a href="#val-naxis">naxis</a> : t -&gt; int
  val <a href="#val-celestialprojection">celestialProjection</a> : t -&gt; projection option
  val <a href="#val-celestialframe">celestialFrame</a> : t -&gt; AstroFrame.frame option
  val <a href="#val-spectraltype">spectralType</a> : t -&gt; spectral_type option
  val <a href="#val-timescale">timeScale</a> : t -&gt; AstroTime.scale option
  val <a href="#val-pixelscalearcsec">pixelScaleArcsec</a> : t -&gt; real * real
  val <a href="#val-cdmatrix2d">cdMatrix2d</a> : t -&gt; (real * real) * (real * real)
  val <a href="#val-pixtoworld">pixToWorld</a> : origin -&gt; t -&gt; real vector -&gt; real vector
  val <a href="#val-worldtopix">worldToPix</a> : origin -&gt; t -&gt; real vector -&gt; real vector
  val <a href="#val-pixtosky">pixToSky</a> : origin -&gt; t -&gt; real * real -&gt; AstroFrame.sky_coord
  val <a href="#val-skytopix">skyToPix</a> : origin -&gt; AstroFrame.obs_context -&gt; t -&gt; AstroFrame.sky_coord -&gt; real * real
  val <a href="#val-pixtotime">pixToTime</a> : origin -&gt; t -&gt; real -&gt; AstroTime.t
  val <a href="#val-calcfootprint">calcFootprint</a> : t -&gt; {<a href="#fld-calcfootprint.width">width</a> : int, <a href="#fld-calcfootprint.height">height</a> : int} -&gt; AstroFrame.sky_coord list
  val <a href="#val-projectnative">projectNative</a> : projection * (int * real) list -&gt; real * real -&gt; real * real
  val <a href="#val-deprojectnative">deprojectNative</a> : projection * (int * real) list -&gt; real * real -&gt; real * real
  val <a href="#val-fittansip">fitTanSip</a> : {
    <a href="#fld-fittansip.frame">frame</a> : AstroFrame.frame,
    <a href="#fld-fittansip.pairs">pairs</a> : ((real * real) * AstroFrame.sky_coord) vector,
    <a href="#fld-fittansip.siporder">sipOrder</a> : int option,
    <a href="#fld-fittansip.crpixopt">crpixOpt</a> : (real * real) option
  } -&gt; {
    wcs : t,
    rmsArcsec : real,
    maxResidArcsec : real
  }
end
</pre>

## Types

### <a name="type-projection"></a>`projection`

```sml
datatype projection =
    AZP | SZP | TAN | STG | SIN | ARC | ZPN | ZEA | AIR
  | CYP | CEA | CAR | MER
  | SFL | PAR | MOL | AIT
  | COP | COE | COD | COO
  | BON | PCO
  | TSC | CSC | QSC
  | HPX | XPH
```

All 27 FITS WCS Paper II Calabretta &amp; Greisen (2002) spherical projections.

Includes zenithal ([`AZP`](#con-azp), [`SZP`](#con-szp), [`TAN`](#con-tan), [`STG`](#con-stg), [`SIN`](#con-sin), [`ARC`](#con-arc), [`ZPN`](#con-zpn), [`ZEA`](#con-zea), [`AIR`](#con-air)),
cylindrical ([`CYP`](#con-cyp), [`CEA`](#con-cea), [`CAR`](#con-car), [`MER`](#con-mer)), pseudo-cylindrical ([`SFL`](#con-sfl), [`PAR`](#con-par),
[`MOL`](#con-mol), [`AIT`](#con-ait)), conic ([`COP`](#con-cop), [`COE`](#con-coe), [`COD`](#con-cod), [`COO`](#con-coo)), polyconic ([`BON`](#con-bon), [`PCO`](#con-pco)),
quad-cube ([`TSC`](#con-tsc), [`CSC`](#con-csc), [`QSC`](#con-qsc)), and HEALPix ([`HPX`](#con-hpx), [`XPH`](#con-xph)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-azp"></a>`AZP` |  |  |
| <a name="con-szp"></a>`SZP` |  |  |
| <a name="con-tan"></a>`TAN` |  |  |
| <a name="con-stg"></a>`STG` |  |  |
| <a name="con-sin"></a>`SIN` |  |  |
| <a name="con-arc"></a>`ARC` |  |  |
| <a name="con-zpn"></a>`ZPN` |  |  |
| <a name="con-zea"></a>`ZEA` |  |  |
| <a name="con-air"></a>`AIR` |  |  |
| <a name="con-cyp"></a>`CYP` |  |  |
| <a name="con-cea"></a>`CEA` |  |  |
| <a name="con-car"></a>`CAR` |  |  |
| <a name="con-mer"></a>`MER` |  |  |
| <a name="con-sfl"></a>`SFL` |  |  |
| <a name="con-par"></a>`PAR` |  |  |
| <a name="con-mol"></a>`MOL` |  |  |
| <a name="con-ait"></a>`AIT` |  |  |
| <a name="con-cop"></a>`COP` |  |  |
| <a name="con-coe"></a>`COE` |  |  |
| <a name="con-cod"></a>`COD` |  |  |
| <a name="con-coo"></a>`COO` |  |  |
| <a name="con-bon"></a>`BON` |  |  |
| <a name="con-pco"></a>`PCO` |  |  |
| <a name="con-tsc"></a>`TSC` |  |  |
| <a name="con-csc"></a>`CSC` |  |  |
| <a name="con-qsc"></a>`QSC` |  |  |
| <a name="con-hpx"></a>`HPX` |  |  |
| <a name="con-xph"></a>`XPH` |  |  |

### <a name="type-spectral_type"></a>`spectral_type`

```sml
datatype spectral_type =
    SpecFreq | SpecWave | SpecAwav | SpecVrad | SpecVopt | SpecZopt | SpecVelo | SpecBeta
```

FITS WCS Paper III spectral coordinate types and non-linear algorithm codes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-specfreq"></a>`SpecFreq` |  |  |
| <a name="con-specwave"></a>`SpecWave` |  |  |
| <a name="con-specawav"></a>`SpecAwav` |  |  |
| <a name="con-specvrad"></a>`SpecVrad` |  |  |
| <a name="con-specvopt"></a>`SpecVopt` |  |  |
| <a name="con-speczopt"></a>`SpecZopt` |  |  |
| <a name="con-specvelo"></a>`SpecVelo` |  |  |
| <a name="con-specbeta"></a>`SpecBeta` |  |  |

### <a name="type-sip_distortion"></a>`sip_distortion`

```sml
type sip_distortion = {
  aOrder : int,
  bOrder : int,
  aCoeffs : (int * int * real) list,
  bCoeffs : (int * int * real) list,
  apOrder : int option,
  bpOrder : int option,
  apCoeffs : (int * int * real) list,
  bpCoeffs : (int * int * real) list
}
```

Spitzer SIP polynomial distortion coefficients (`A_p_q`, `B_p_q` and optional analytical inverse `AP_p_q`, `BP_p_q`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sip_distortion.aorder"></a>`aOrder` | `int` |  |
| <a name="fld-sip_distortion.border"></a>`bOrder` | `int` |  |
| <a name="fld-sip_distortion.acoeffs"></a>`aCoeffs` | `(int * int * real) list` |  |
| <a name="fld-sip_distortion.bcoeffs"></a>`bCoeffs` | `(int * int * real) list` |  |
| <a name="fld-sip_distortion.aporder"></a>`apOrder` | `int option` |  |
| <a name="fld-sip_distortion.bporder"></a>`bpOrder` | `int option` |  |
| <a name="fld-sip_distortion.apcoeffs"></a>`apCoeffs` | `(int * int * real) list` |  |
| <a name="fld-sip_distortion.bpcoeffs"></a>`bpCoeffs` | `(int * int * real) list` |  |

### <a name="type-tpv_distortion"></a>`tpv_distortion`

```sml
type tpv_distortion = {
  pv1 : (int * real) list,
  pv2 : (int * real) list
}
```

TPV / PV polynomial distortion coefficients (`PVi_m`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tpv_distortion.pv1"></a>`pv1` | `(int * real) list` |  |
| <a name="fld-tpv_distortion.pv2"></a>`pv2` | `(int * real) list` |  |

### <a name="type-distortion"></a>`distortion`

```sml
datatype distortion =
    NoDistortion
  | Sip of sip_distortion
  | Tpv of tpv_distortion
  | TabLookup of {
      extName : string,
      xGrid : real vector,
      yGrid : real vector,
      dxTable : real vector,
      dyTable : real vector
    }
```

Spatial non-linear distortion model attached to a celestial WCS pair.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodistortion"></a>`NoDistortion` |  |  |
| <a name="con-sip"></a>`Sip` | `sip_distortion` |  |
| <a name="con-tpv"></a>`Tpv` | `tpv_distortion` |  |
| <a name="con-tablookup"></a>`TabLookup` | `{ extName : string, xGrid : real vector, yGrid : real vector, dxTable : real vector, dyTable : real vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablookup.extname"></a>`extName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablookup.xgrid"></a>`xGrid` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablookup.ygrid"></a>`yGrid` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablookup.dxtable"></a>`dxTable` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablookup.dytable"></a>`dyTable` | `real vector` |  |

### <a name="type-origin"></a>`origin`

```sml
datatype origin = ZeroBased | FitsOneBased
```

Pixel index origin convention ([`FitsOneBased`](#con-fitsonebased) matches FITS `CRPIX` starting at `1.0`; [`ZeroBased`](#con-zerobased) matches 0-indexed array coordinates).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zerobased"></a>`ZeroBased` |  |  |
| <a name="con-fitsonebased"></a>`FitsOneBased` |  |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled immutable FITS WCS transformation object (supporting 1D..N-D mixed celestial, spectral, time, and linear axes).

### <a name="type-header_val"></a>`header_val`

```sml
datatype header_val =
    HdrLogical of bool
  | HdrInt of IntInf.int
  | HdrReal of real
  | HdrString of string
```

Pure FITS-independent header keyword value used by [`fromHeaderCards`](#val-fromheadercards) and [`toHeaderCards`](#val-toheadercards).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hdrlogical"></a>`HdrLogical` | `bool` |  |
| <a name="con-hdrint"></a>`HdrInt` | `IntInf.int` |  |
| <a name="con-hdrreal"></a>`HdrReal` | `real` |  |
| <a name="con-hdrstring"></a>`HdrString` | `string` |  |

### <a name="type-header_card"></a>`header_card`

```sml
type header_card = string * header_val
```

Pure `(keyword, value)` FITS WCS header card.

### <a name="type-tab_table"></a>`tab_table`

```sml
type tab_table = {
  columns : (string * real vector) list
}
```

Pure numeric table columns resolved for `-TAB` or `CPDIS`/`D2IM` distortion extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tab_table.columns"></a>`columns` | `(string * real vector) list` |  |

## Parsing, Building &amp; Serialization

### <a name="val-fromheadercards"></a>`fromHeaderCards`

```sml
val fromHeaderCards : {
  cards : header_card list,
  alt : char option,
  resolveTab : {extName : string, extVer : int option} -> tab_table option
} -> t
```

`fromHeaderCards {cards, alt, resolveTab}` parses a primary or alternating WCS from pure header `cards`.

Uses `alt = NONE` for primary or `SOME #"A"..#"Z"` for alternating WCS, and `resolveTab` to resolve `-TAB` / `CPDIS` lookup extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromheadercards.cards"></a>`cards` | `header_card list` |  |
| <a name="fld-fromheadercards.alt"></a>`alt` | `char option` |  |
| <a name="fld-fromheadercards.resolvetab"></a>`resolveTab` | `{extName : string, extVer : int option} -> tab_table option` |  |

### <a name="val-toheadercards"></a>`toHeaderCards`

```sml
val toHeaderCards : {wcs : t, alt : char option} -> header_card list
```

`toHeaderCards {wcs, alt}` emits canonical FITS WCS `(keyword, value)` cards (`CTYPEi`, `CRPIXi`, `CRVALi`, `CDi_j`/`PCi_j`, `PVi_m`, `SIP`, `RADESYS`, `EQUINOX`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toheadercards.wcs"></a>`wcs` | `t` |  |
| <a name="fld-toheadercards.alt"></a>`alt` | `char option` |  |

### <a name="val-makecelestialtan"></a>`makeCelestialTan`

```sml
val makeCelestialTan : {
  frame : AstroFrame.frame,
  crpix : real * real,
  crvalDeg : real * real,
  cdMatrix : (real * real) * (real * real),
  distortion : distortion
} -> t
```

`makeCelestialTan spec` constructs a standard 2D tangent-plane ([`TAN`](#con-tan)) celestial WCS directly in SML.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makecelestialtan.frame"></a>`frame` | `AstroFrame.frame` |  |
| <a name="fld-makecelestialtan.crpix"></a>`crpix` | `real * real` |  |
| <a name="fld-makecelestialtan.crvaldeg"></a>`crvalDeg` | `real * real` |  |
| <a name="fld-makecelestialtan.cdmatrix"></a>`cdMatrix` | `(real * real) * (real * real)` | `((cd1_1, cd1_2), (cd2_1, cd2_2))` in deg/pixel. |
| <a name="fld-makecelestialtan.distortion"></a>`distortion` | `distortion` |  |

## Introspection

### <a name="val-naxis"></a>`naxis`

```sml
val naxis : t -> int
```

`naxis w` returns the number of pixel/world axes in `w`.

### <a name="val-celestialprojection"></a>`celestialProjection`

```sml
val celestialProjection : t -> projection option
```

`celestialProjection w` returns the spherical projection of the celestial axis pair, if present.

### <a name="val-celestialframe"></a>`celestialFrame`

```sml
val celestialFrame : t -> AstroFrame.frame option
```

`celestialFrame w` returns the [`AstroFrame.frame`](../sig/ASTRO_FRAME.md#type-frame) of the celestial axis pair (`ICRS`, `FK5`, `Galactic`, `Ecliptic`, etc.).

### <a name="val-spectraltype"></a>`spectralType`

```sml
val spectralType : t -> spectral_type option
```

`spectralType w` returns the spectral axis type of `w`, if present.

### <a name="val-timescale"></a>`timeScale`

```sml
val timeScale : t -> AstroTime.scale option
```

`timeScale w` returns the Paper IV time axis scale of `w`, if present.

### <a name="val-pixelscalearcsec"></a>`pixelScaleArcsec`

```sml
val pixelScaleArcsec : t -> real * real
```

`pixelScaleArcsec w` computes local pixel scales `(scaleX, scaleY)` in arcseconds/pixel at `CRPIX`.

### <a name="val-cdmatrix2d"></a>`cdMatrix2d`

```sml
val cdMatrix2d : t -> (real * real) * (real * real)
```

`cdMatrix2d w` returns the effective 2x2 CD matrix `((cd1_1, cd1_2), (cd2_1, cd2_2))` in deg/pixel.

## Coordinate Transformations

### <a name="val-pixtoworld"></a>`pixToWorld`

```sml
val pixToWorld : origin -> t -> real vector -> real vector
```

`pixToWorld origin w pix` transforms N-D pixel coordinates `pix` to N-D world coordinates (degrees for celestial axes, SI for spectral, JD/s for time).

### <a name="val-worldtopix"></a>`worldToPix`

```sml
val worldToPix : origin -> t -> real vector -> real vector
```

`worldToPix origin w world` inverts N-D world coordinates back to N-D pixel coordinates.

### <a name="val-pixtosky"></a>`pixToSky`

```sml
val pixToSky : origin -> t -> real * real -> AstroFrame.sky_coord
```

`pixToSky origin w (x, y)` maps 2D pixel `(x, y)` directly to a tagged [`AstroFrame.sky_coord`](../sig/ASTRO_FRAME.md#type-sky_coord).

### <a name="val-skytopix"></a>`skyToPix`

```sml
val skyToPix : origin -> AstroFrame.obs_context -> t -> AstroFrame.sky_coord -> real * real
```

`skyToPix origin obsCtx w coord` transforms `coord` into `w`'s celestial frame (if needed) and projects to 2D pixel `(x, y)`.

### <a name="val-pixtotime"></a>`pixToTime`

```sml
val pixToTime : origin -> t -> real -> AstroTime.t
```

`pixToTime origin w p` maps a 1D time-axis pixel coordinate directly to an [`AstroTime.t`](../sig/ASTRO_TIME.md#type-t).

### <a name="val-calcfootprint"></a>`calcFootprint`

```sml
val calcFootprint : t -> {width : int, height : int} -> AstroFrame.sky_coord list
```

`calcFootprint w {width, height}` returns the 4 sky corner coordinates `[BL, TL, TR, BR]` of an image of size `(width, height)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calcfootprint.width"></a>`width` | `int` |  |
| <a name="fld-calcfootprint.height"></a>`height` | `int` |  |

## Low-Level Paper II Projection Kernels &amp; WCS Fitting

### <a name="val-projectnative"></a>`projectNative`

```sml
val projectNative : projection * (int * real) list -> real * real -> real * real
```

`projectNative (proj, pvParams) (phiRad, thetaRad)` evaluates Paper II native spherical `(phi, theta)` \-\> projection plane `(xDeg, yDeg)`.

### <a name="val-deprojectnative"></a>`deprojectNative`

```sml
val deprojectNative : projection * (int * real) list -> real * real -> real * real
```

`deprojectNative (proj, pvParams) (xDeg, yDeg)` evaluates Paper II inverse `(xDeg, yDeg)` \-\> native spherical `(phiRad, thetaRad)`.

### <a name="val-fittansip"></a>`fitTanSip`

```sml
val fitTanSip : {
  frame : AstroFrame.frame,
  pairs : ((real * real) * AstroFrame.sky_coord) vector,
  sipOrder : int option,
  crpixOpt : (real * real) option
} -> {
  wcs : t,
  rmsArcsec : real,
  maxResidArcsec : real
}
```

`fitTanSip {frame, pairs, sipOrder, crpixOpt}` fits a [`TAN`](#con-tan) (and optional `SIP` polynomial of degree `sipOrder >= 2`) WCS to matched `(pixel, sky)` tie points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittansip.frame"></a>`frame` | `AstroFrame.frame` |  |
| <a name="fld-fittansip.pairs"></a>`pairs` | `((real * real) * AstroFrame.sky_coord) vector` |  |
| <a name="fld-fittansip.siporder"></a>`sipOrder` | `int option` |  |
| <a name="fld-fittansip.crpixopt"></a>`crpixOpt` | `(real * real) option` |  |

---

<sub>Generated by runedoc from lib/astro/wcs\_sig.sml; do not edit.</sub>
