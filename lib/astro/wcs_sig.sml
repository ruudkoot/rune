(* Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &
   Greisen spherical projections, Paper III spectral axes, Paper IV time axes,
   Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and
   tie-point tangent-plane WCS fitting.

   Area: Science and engineering *)
signature WCS =
sig
  (* ---- Types ---- *)

  (* All 27 FITS WCS Paper II Calabretta & Greisen (2002) spherical projections.

     Includes zenithal (`AZP`, `SZP`, `TAN`, `STG`, `SIN`, `ARC`, `ZPN`, `ZEA`, `AIR`),
     cylindrical (`CYP`, `CEA`, `CAR`, `MER`), pseudo-cylindrical (`SFL`, `PAR`,
     `MOL`, `AIT`), conic (`COP`, `COE`, `COD`, `COO`), polyconic (`BON`, `PCO`),
     quad-cube (`TSC`, `CSC`, `QSC`), and HEALPix (`HPX`, `XPH`). *)
  datatype projection =
      AZP | SZP | TAN | STG | SIN | ARC | ZPN | ZEA | AIR
    | CYP | CEA | CAR | MER
    | SFL | PAR | MOL | AIT
    | COP | COE | COD | COO
    | BON | PCO
    | TSC | CSC | QSC
    | HPX | XPH

  (* FITS WCS Paper III spectral coordinate types and non-linear algorithm codes. *)
  datatype spectral_type =
      SpecFreq | SpecWave | SpecAwav | SpecVrad | SpecVopt | SpecZopt | SpecVelo | SpecBeta

  (* Spitzer SIP polynomial distortion coefficients (`A_p_q`, `B_p_q` and optional analytical inverse `AP_p_q`, `BP_p_q`). *)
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

  (* TPV / PV polynomial distortion coefficients (`PVi_m`). *)
  type tpv_distortion = {
    pv1 : (int * real) list,
    pv2 : (int * real) list
  }

  (* Spatial non-linear distortion model attached to a celestial WCS pair. *)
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

  (* Pixel index origin convention (`FitsOneBased` matches FITS `CRPIX` starting at `1.0`; `ZeroBased` matches 0-indexed array coordinates). *)
  datatype origin = ZeroBased | FitsOneBased

  (* Compiled immutable FITS WCS transformation object (supporting 1D..N-D mixed celestial, spectral, time, and linear axes). *)
  type t

  (* Pure FITS-independent header keyword value used by `fromHeaderCards` and `toHeaderCards`. *)
  datatype header_val =
      HdrLogical of bool
    | HdrInt of IntInf.int
    | HdrReal of real
    | HdrString of string

  (* Pure `(keyword, value)` FITS WCS header card. *)
  type header_card = string * header_val

  (* Pure numeric table columns resolved for `-TAB` or `CPDIS`/`D2IM` distortion extensions. *)
  type tab_table = {
    columns : (string * real vector) list
  }

  (* ---- Parsing, Building & Serialization ---- *)

  (* `fromHeaderCards {cards, alt, resolveTab}` parses a primary or alternating WCS from pure header `cards`.

     Uses `alt = NONE` for primary or `SOME #"A"..#"Z"` for alternating WCS, and `resolveTab` to resolve `-TAB` / `CPDIS` lookup extensions. *)
  val fromHeaderCards : {
    cards : header_card list,
    alt : char option,
    resolveTab : {extName : string, extVer : int option} -> tab_table option
  } -> t

  (* `toHeaderCards {wcs, alt}` emits canonical FITS WCS `(keyword, value)` cards (`CTYPEi`, `CRPIXi`, `CRVALi`, `CDi_j`/`PCi_j`, `PVi_m`, `SIP`, `RADESYS`, `EQUINOX`). *)
  val toHeaderCards : {wcs : t, alt : char option} -> header_card list

  (* `makeCelestialTan spec` constructs a standard 2D tangent-plane (`TAN`) celestial WCS directly in SML. *)
  val makeCelestialTan : {
    frame : AstroFrame.frame,
    crpix : real * real,
    crvalDeg : real * real,
    cdMatrix : (real * real) * (real * real), (* `((cd1_1, cd1_2), (cd2_1, cd2_2))` in deg/pixel. *)
    distortion : distortion
  } -> t

  (* ---- Introspection ---- *)

  (* `naxis w` returns the number of pixel/world axes in `w`. *)
  val naxis : t -> int

  (* `celestialProjection w` returns the spherical projection of the celestial axis pair, if present. *)
  val celestialProjection : t -> projection option

  (* `celestialFrame w` returns the `AstroFrame.frame` of the celestial axis pair (`ICRS`, `FK5`, `Galactic`, `Ecliptic`, etc.). *)
  val celestialFrame : t -> AstroFrame.frame option

  (* `spectralType w` returns the spectral axis type of `w`, if present. *)
  val spectralType : t -> spectral_type option

  (* `timeScale w` returns the Paper IV time axis scale of `w`, if present. *)
  val timeScale : t -> AstroTime.scale option

  (* `pixelScaleArcsec w` computes local pixel scales `(scaleX, scaleY)` in arcseconds/pixel at `CRPIX`. *)
  val pixelScaleArcsec : t -> real * real

  (* `cdMatrix2d w` returns the effective 2x2 CD matrix `((cd1_1, cd1_2), (cd2_1, cd2_2))` in deg/pixel. *)
  val cdMatrix2d : t -> (real * real) * (real * real)

  (* ---- Coordinate Transformations ---- *)

  (* `pixToWorld origin w pix` transforms N-D pixel coordinates `pix` to N-D world coordinates (degrees for celestial axes, SI for spectral, JD/s for time). *)
  val pixToWorld : origin -> t -> real vector -> real vector

  (* `worldToPix origin w world` inverts N-D world coordinates back to N-D pixel coordinates. *)
  val worldToPix : origin -> t -> real vector -> real vector

  (* `pixToSky origin w (x, y)` maps 2D pixel `(x, y)` directly to a tagged `AstroFrame.sky_coord`. *)
  val pixToSky : origin -> t -> real * real -> AstroFrame.sky_coord

  (* `skyToPix origin obsCtx w coord` transforms `coord` into `w`'s celestial frame (if needed) and projects to 2D pixel `(x, y)`. *)
  val skyToPix : origin -> AstroFrame.obs_context -> t -> AstroFrame.sky_coord -> real * real

  (* `pixToTime origin w p` maps a 1D time-axis pixel coordinate directly to an `AstroTime.t`. *)
  val pixToTime : origin -> t -> real -> AstroTime.t

  (* `calcFootprint w {width, height}` returns the 4 sky corner coordinates `[BL, TL, TR, BR]` of an image of size `(width, height)`. *)
  val calcFootprint : t -> {width : int, height : int} -> AstroFrame.sky_coord list

  (* ---- Low-Level Paper II Projection Kernels & WCS Fitting ---- *)

  (* `projectNative (proj, pvParams) (phiRad, thetaRad)` evaluates Paper II native spherical `(phi, theta)` -> projection plane `(xDeg, yDeg)`. *)
  val projectNative : projection * (int * real) list -> real * real -> real * real

  (* `deprojectNative (proj, pvParams) (xDeg, yDeg)` evaluates Paper II inverse `(xDeg, yDeg)` -> native spherical `(phiRad, thetaRad)`. *)
  val deprojectNative : projection * (int * real) list -> real * real -> real * real

  (* `fitTanSip {frame, pairs, sipOrder, crpixOpt}` fits a `TAN` (and optional `SIP` polynomial of degree `sipOrder >= 2`) WCS to matched `(pixel, sky)` tie points. *)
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
end
