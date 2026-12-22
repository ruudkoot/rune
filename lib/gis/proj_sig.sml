(* Composable PROJ transformation pipelines, 3/7/14-parameter Helmert and
   Molodensky datum shifts, NTv2 shift-grid evaluation, 40 map projections,
   and Tissot distortion metrics for `lib/gis`.

   Area: Geospatial and GIS

   See also: `CRS`, `GEODESY`, `GEO_GEOM`, `GIS_ERROR` *)
signature PROJ =
sig
  (* ---- Binary shift grids and pure grid providers ---- *)

  (* Regular latitude-longitude datum shift grid with optional nested child sub-grids. *)
  type shift_grid

  (* Pure callback resolving a grid identifier (e.g. `"OSTN15"`) to a loaded `shift_grid`. *)
  type grid_provider = string -> shift_grid option

  (* `makeShiftGrid spec` constructs a datum shift grid from row-major east/north arcsecond shifts.

     Raises: `GisError.GisError` with `DatumUnsupported` or `LimitExceeded` if dimensions or vectors are invalid.

     Example: `let val g = Proj.makeShiftGrid {lonMinDeg = 0.0, latMinDeg = 0.0, dLonDeg = 1.0, dLatDeg = 1.0, cols = 2, rows = 2, dLonArcSec = Vector.fromList [1.0, 1.0, 1.0, 1.0], dLatArcSec = Vector.fromList [2.0, 2.0, 2.0, 2.0]} in isSome (Proj.evalShiftGrid g (0.5, 0.5)) end` *)
  val makeShiftGrid : {
    lonMinDeg : real,
    latMinDeg : real,
    dLonDeg : real,
    dLatDeg : real,
    cols : int,
    rows : int,
    dLonArcSec : real vector,
    dLatArcSec : real vector
  } -> shift_grid

  (* `makeShiftGridWithSubgrids spec` constructs a named shift grid carrying finer child sub-grids.

     Raises: `GisError.GisError` with `DatumUnsupported` or `LimitExceeded` on invalid grid dimensions. *)
  val makeShiftGridWithSubgrids : {
    name : string,
    lonMinDeg : real,
    latMinDeg : real,
    dLonDeg : real,
    dLatDeg : real,
    cols : int,
    rows : int,
    dLonArcSec : real vector,
    dLatArcSec : real vector,
    subGrids : shift_grid list
  } -> shift_grid

  (* `parseNtv2Gsb bytes` parses an NTv2 `.gsb` binary shift-grid file (little- or big-endian).

     Supports parent grids and finer child sub-grids with strict bounds checks.

     Raises: `GisError.GisError` with `FormatError`, `DatumUnsupported`, or `LimitExceeded` on malformed input. *)
  val parseNtv2Gsb : Word8Vector.vector -> shift_grid

  (* `evalShiftGrid grid (lonDeg, latDeg)` bilinearly evaluates `(dLonArcSec, dLatArcSec)` at `(lonDeg, latDeg)`.

     Prefers the finest matching child sub-grid when overlapping sub-grids are present. *)
  val evalShiftGrid : shift_grid -> real * real -> (real * real) option

  (* `shiftGridInfo grid` returns the header metadata and child sub-grid count of `grid`. *)
  val shiftGridInfo : shift_grid -> {
    name : string,
    lonMinDeg : real,
    latMinDeg : real,
    dLonDeg : real,
    dLatDeg : real,
    cols : int,
    rows : int,
    subGridCount : int
  }

  (* Default pure grid provider returning `NONE` for all grid names. *)
  val emptyGridProvider : grid_provider

  (* `gridProviderFromList entries` builds a `grid_provider` from `(name, shift_grid)` pairs. *)
  val gridProviderFromList : (string * shift_grid) list -> grid_provider

  (* ---- Direct map projection kernels ---- *)

  (* `forward (ell, method, params) (lonDeg, latDeg)` projects geographic degrees to `(xMeters, yMeters)`.

     Raises: `GisError.GisError` with `ProjectionDomain` outside the valid mathematical domain.

     Example: `let val (x, y) = Proj.forward (Geodesy.wgs84, Crs.WebMercator, Crs.defaultProjParams) (0.0, 0.0) in Real.abs x < 1.0e~9 andalso Real.abs y < 1.0e~9 end` *)
  val forward : Geodesy.ellipsoid * Crs.proj_method * Crs.proj_params -> real * real -> real * real

  (* `inverseProj (ell, method, params) (xMeters, yMeters)` unprojects metres to `(lonDeg, latDeg)`.

     Raises: `GisError.GisError` with `ProjectionDomain` if `(xMeters, yMeters)` is outside the inverse domain.

     Example: `let val (lon, lat) = Proj.inverseProj (Geodesy.wgs84, Crs.WebMercator, Crs.defaultProjParams) (0.0, 0.0) in Real.abs lon < 1.0e~9 andalso Real.abs lat < 1.0e~9 end` *)
  val inverseProj : Geodesy.ellipsoid * Crs.proj_method * Crs.proj_params -> real * real -> real * real

  (* ---- Composable transformation pipelines ---- *)

  (* Atomic coordinate transformation step inside a PROJ pipeline. *)
  datatype step =
      AxisSwap
    | UnitScale of real
    | UnitScale3D of real * real
    | PrimeMeridianShift of real
    | GeodeticToGeocentric of Geodesy.ellipsoid
    | GeocentricToGeodetic of Geodesy.ellipsoid
    | Helmert3 of {dx : real, dy : real, dz : real}
    | Helmert7 of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real
      }
    | Helmert7Inverse of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real
      }
    | Helmert14 of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real,
        ddx : real, ddy : real, ddz : real,
        drx : real, dry : real, drz : real,
        dds : real,
        epoch0 : real,
        targetEpoch : real
      }
    | Helmert14Inverse of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real,
        ddx : real, ddy : real, ddz : real,
        drx : real, dry : real, drz : real,
        dds : real,
        epoch0 : real,
        targetEpoch : real
      }
    | Molodensky of {
        src : Geodesy.ellipsoid,
        dst : Geodesy.ellipsoid,
        dx : real,
        dy : real,
        dz : real,
        abridged : bool
      }
    | GridShiftForward of shift_grid
    | GridShiftInverse of shift_grid
    | ProjForward of {
        ellipsoid : Geodesy.ellipsoid,
        method : Crs.proj_method,
        params : Crs.proj_params
      }
    | ProjInverse of {
        ellipsoid : Geodesy.ellipsoid,
        method : Crs.proj_method,
        params : Crs.proj_params
      }

  (* Compiled coordinate transformation pipeline. *)
  type t

  (* `create (src, dst)` builds a coordinate pipeline between `src` and `dst` in GIS XY coordinate order.

     Raises: `GisError.GisError` with `InvalidCrs` or `DatumUnsupported` if the CRSs are incompatible.

     Example: `let val tr = Proj.create (Crs.wgs84, Crs.webMercator) val p = Proj.transformCoord tr (GeoGeom.xy (0.0, 0.0)) in Real.abs (#x p) < 1.0e~9 end` *)
  val create : Crs.t * Crs.t -> t

  (* `createWith {gridProvider, epochYear} (src, dst)` builds a pipeline using `gridProvider` and optional epoch.

     Raises: `GisError.GisError` with `InvalidCrs` or `DatumUnsupported` when required grids or transforms are missing. *)
  val createWith : {
    gridProvider : grid_provider,
    epochYear : real option
  } -> Crs.t * Crs.t -> t

  (* `createWithOptions {gridProvider, epochYear, alwaysXy} (src, dst)` builds a pipeline with configurable axis ordering.

     When `alwaysXy = false`, coordinates follow each CRS's declared authority axis order.

     Raises: `GisError.GisError` with `InvalidCrs` or `DatumUnsupported` if incompatible. *)
  val createWithOptions : {
    gridProvider : grid_provider,
    epochYear : real option,
    alwaysXy : bool
  } -> Crs.t * Crs.t -> t

  (* `pipeline steps` constructs a transformation pipeline directly from `steps`. *)
  val pipeline : step list -> t

  (* `pipelineWith {source, target, steps}` constructs a pipeline tagged with optional source and target CRSs. *)
  val pipelineWith : {
    source : Crs.t option,
    target : Crs.t option,
    steps : step list
  } -> t

  (* `steps tr` returns the ordered step list of `tr`. *)
  val steps : t -> step list

  (* `sourceCrs tr` returns the source CRS attached to `tr`, if any. *)
  val sourceCrs : t -> Crs.t option

  (* `targetCrs tr` returns the target CRS attached to `tr`, if any. *)
  val targetCrs : t -> Crs.t option

  (* `inverse tr` returns the exact reversed and inverted transformation pipeline of `tr`. *)
  val inverse : t -> t

  (* `transformCoord tr c` applies pipeline `tr` to coordinate `c`, preserving unmapped `z`/`m` fields.

     Raises: `GisError.GisError` with `ProjectionDomain` or `DatumUnsupported` on domain failure. *)
  val transformCoord : t -> GeoGeom.coord -> GeoGeom.coord

  (* `transform tr cs` applies pipeline `tr` to every coordinate in `cs`.

     Raises: `GisError.GisError` with `ProjectionDomain` or `DatumUnsupported` on domain failure. *)
  val transform : t -> GeoGeom.coord vector -> GeoGeom.coord vector

  (* `inverseTransform tr cs` applies the inverse of pipeline `tr` to every coordinate in `cs`.

     Raises: `GisError.GisError` with `ProjectionDomain` or `DatumUnsupported` on domain failure. *)
  val inverseTransform : t -> GeoGeom.coord vector -> GeoGeom.coord vector

  (* `transformGeom tr g` transforms every coordinate of geometry `g` and updates its SRID to the target CRS.

     Raises: `GisError.GisError` with `ProjectionDomain` or `DatumUnsupported` on domain failure. *)
  val transformGeom : t -> GeoGeom.t -> GeoGeom.t

  (* `transformGeomWith {densifyMaxErrorMeters, maxSubdivisions} tr g` transforms `g` with adaptive segment densification.

     Raises: `GisError.GisError` with `ProjectionDomain`, `DatumUnsupported`, or `LimitExceeded`. *)
  val transformGeomWith : {
    densifyMaxErrorMeters : real option,
    maxSubdivisions : int
  } -> t -> GeoGeom.t -> GeoGeom.t

  (* ---- Differential distortion metrics ---- *)

  (* `scaleFactors crs (lonDeg, latDeg)` computes local meridional/parallel/areal scales and meridian convergence.

     Raises: `GisError.GisError` with `ProjectionDomain` or `InvalidCrs` outside domain or on non-horizontal CRSs.

     Example: `let val sf = Proj.scaleFactors (Crs.fromEpsg 3395) (0.0, 0.0) in Real.abs (#s sf - 1.0) < 1.0e~6 end` *)
  val scaleFactors : Crs.t -> real * real -> {
    h : real,
    k : real,
    s : real,
    angularDistortionRad : real,
    meridianConvergenceRad : real
  }

  (* `tissotIndicatrix crs (lonDeg, latDeg)` computes Tissot's indicatrix ellipse parameters at `(lonDeg, latDeg)`.

     Raises: `GisError.GisError` with `ProjectionDomain` or `InvalidCrs` outside domain or on non-horizontal CRSs.

     Example: `let val ti = Proj.tissotIndicatrix (Crs.fromEpsg 8857) (0.0, 0.0) in Real.abs (#areaScale ti - 1.0) < 1.0e~6 end` *)
  val tissotIndicatrix : Crs.t -> real * real -> {
    semiMajor : real,
    semiMinor : real,
    areaScale : real,
    maxAngularDistortionDeg : real,
    azimuthRad : real
  }
end
