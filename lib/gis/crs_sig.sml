(* Coordinate Reference Systems (CRS), datums, ellipsoids, units, WKT1/WKT2,
   PROJ strings, and offline EPSG registry for `lib/gis`.

   Area: Geospatial and GIS

   See also: `PROJ`, `GEODESY`, `GIS_ERROR` *)
signature CRS =
sig
  (* ---- Units and prime meridians ---- *)

  (* Measurement domain of a coordinate reference system unit. *)
  datatype unit_kind =
      Linear   (* Distance unit convertible to metres. *)
    | Angular  (* Angle unit convertible to radians. *)
    | Scale    (* Dimensionless ratio convertible to unity. *)

  (* A linear, angular, or scale unit with conversion factor to SI base units. *)
  type crs_unit = {
    name : string,
    kind : unit_kind,
    toBaseFactor : real,
    epsg : int option
  }

  (* Standard SI metre (`EPSG:9001`).

     Example: `Real.== (#toBaseFactor Crs.metre, 1.0)` *)
  val metre : crs_unit

  (* Standard kilometre (`1000.0` m, `EPSG:9036`). *)
  val kilometre : crs_unit

  (* Arc degree (`pi / 180` rad, `EPSG:9122`). *)
  val degree : crs_unit

  (* SI radian (`1.0` rad, `EPSG:9101`). *)
  val radian : crs_unit

  (* Gon / grad (`pi / 200` rad, `EPSG:9105`). *)
  val grad : crs_unit

  (* International foot (`0.3048` m, `EPSG:9002`). *)
  val foot : crs_unit

  (* US survey foot (`1200.0 / 3937.0` m, `EPSG:9003`). *)
  val usSurveyFoot : crs_unit

  (* Dimensionless unity scale factor (`1.0`, `EPSG:9201`). *)
  val unity : crs_unit

  (* `customUnit spec` validates and constructs a CRS unit.

     Raises: `GisError.GisError` with `InvalidCrs` if `toBaseFactor` is non-positive or non-finite. *)
  val customUnit : {
    name : string,
    kind : unit_kind,
    toBaseFactor : real,
    epsg : int option
  } -> crs_unit

  (* Reference prime meridian with east-positive Greenwich offset in degrees. *)
  type prime_meridian = {
    name : string,
    lonDeg : real,
    epsg : int option
  }

  (* Greenwich prime meridian (`0.0` deg, `EPSG:8901`).

     Example: `Real.== (#lonDeg Crs.greenwich, 0.0)` *)
  val greenwich : prime_meridian

  (* Paris prime meridian (`2.33722917` deg E, `EPSG:8903`). *)
  val paris : prime_meridian

  (* Ferro prime meridian (`~17.666666666666668` deg E, `EPSG:8909`). *)
  val ferro : prime_meridian

  (* Rome (Monte Mario) prime meridian (`12.452333333333334` deg E, `EPSG:8906`). *)
  val rome : prime_meridian

  (* Madrid prime meridian (`~3.687938888888889` deg E, `EPSG:8905`). *)
  val madrid : prime_meridian

  (* Lisbon prime meridian (`~9.131906111111112` deg E, `EPSG:8902`). *)
  val lisbon : prime_meridian

  (* Stockholm prime meridian (`18.05827777777778` deg E, `EPSG:8911`). *)
  val stockholm : prime_meridian

  (* ---- Datums and Helmert / grid transformation parameters ---- *)

  (* Geodetic datum transformation parameters relative to WGS 84 (Position Vector convention). *)
  datatype datum_shift =
      NoShift
    | Helmert3 of {dx : real, dy : real, dz : real}
    | Helmert7 of {
        dx : real,
        dy : real,
        dz : real,
        rx : real,
        ry : real,
        rz : real,
        ds : real
      }
    | Helmert14 of {
        dx : real,
        dy : real,
        dz : real,
        rx : real,
        ry : real,
        rz : real,
        ds : real,
        ddx : real,
        ddy : real,
        ddz : real,
        drx : real,
        dry : real,
        drz : real,
        dds : real,
        epochYear : real
      }
    | GridShift of string

  (* Geodetic datum pairing an ellipsoid, prime meridian, shift parameters, and optional grid hint. *)
  type datum = {
    name : string,
    ellipsoid : Geodesy.ellipsoid,
    primeMeridian : prime_meridian,
    shift : datum_shift,
    gridHint : string option,
    epsg : int option
  }

  (* World Geodetic System 1984 datum (`EPSG:6326`). *)
  val wgs84Datum : datum

  (* European Terrestrial Reference System 1989 datum (`EPSG:6258`). *)
  val etrs89Datum : datum

  (* North American Datum 1983 (`EPSG:6269`). *)
  val nad83Datum : datum

  (* North American Datum 1927 (`EPSG:6267`). *)
  val nad27Datum : datum

  (* Ordnance Survey of Great Britain 1936 datum (`EPSG:6277`). *)
  val osgb36Datum : datum

  (* Amersfoort datum (`EPSG:6289`). *)
  val amersfoortDatum : datum

  (* Deutsches Hauptdreiecksnetz datum (`EPSG:6314`). *)
  val dhdnDatum : datum

  (* European Datum 1950 (`EPSG:6230`). *)
  val ed50Datum : datum

  (* Nouvelle Triangulation Francaise (`EPSG:6275`). *)
  val ntfDatum : datum

  (* ---- Coordinate axes ---- *)

  (* Cardinal or geocentric direction of a single coordinate axis. *)
  datatype axis_direction =
      East
    | West
    | North
    | South
    | Up
    | Down
    | GeocentricX
    | GeocentricY
    | GeocentricZ
    | OtherAxis of string

  (* Named coordinate axis with abbreviation, direction, and unit. *)
  type axis = {
    name : string,
    abbreviation : string,
    direction : axis_direction,
    unit : crs_unit
  }

  (* Standard or custom axis ordering of a coordinate reference system. *)
  datatype axis_order =
      EastNorth
    | NorthEast
    | LonLat
    | LatLon
    | LonLatH
    | LatLonH
    | EastNorthUp
    | NorthEastUp
    | GeocentricXYZ
    | CustomAxes of axis list

  (* `axisOrderAxes (ord, u)` returns the concrete axis list for `ord` using unit `u`. *)
  val axisOrderAxes : axis_order * crs_unit -> axis list

  (* `isLatLonOrder ord` returns `true` when latitude precedes longitude or northing precedes easting.

     Example: `Crs.isLatLonOrder Crs.LatLon andalso not (Crs.isLatLonOrder Crs.LonLat)` *)
  val isLatLonOrder : axis_order -> bool

  (* ---- Map projection methods and parameters ---- *)

  (* Supported map projection methods across engineering and world cartographic families. *)
  datatype proj_method =
      TransverseMercator
    | Mercator
    | WebMercator
    | LambertConformalConic
    | AlbersEqualArea
    | Stereographic
    | ObliqueStereographic
    | PolarStereographic
    | LambertAzimuthalEqualArea
    | CylindricalEqualArea
    | ObliqueMercator
    | SwissObliqueMercator
    | CassiniSoldner
    | Polyconic
    | EquidistantConic
    | Krovak
    | Sinusoidal
    | Equirectangular
    | EqualEarth
    | NaturalEarth
    | Robinson
    | WinkelTripel
    | Mollweide
    | EckertIV
    | EckertVI
    | WagnerIV
    | WagnerVII
    | Hammer
    | Aitoff
    | KavrayskiyVII
    | Bonne
    | VanDerGrinten
    | Orthographic
    | Gnomonic
    | AzimuthalEquidistant
    | VerticalPerspective
    | Geostationary
    | GallPeters
    | Behrmann
    | GoodeHomolosine

  (* Projection parameters (angles in degrees, linear offsets/heights in metres). *)
  type proj_params = {
    lat0Deg : real,
    lon0Deg : real,
    lat1Deg : real,
    lat2Deg : real,
    k0 : real,
    x0 : real,
    y0 : real,
    aziDeg : real,
    rectifiedGridAngleDeg : real,
    heightMeters : real,
    south : bool,
    zone : int option,
    noUoff : bool,
    sweep : string option
  }

  (* Default projection parameters centered at `(0, 0)` with `k0 = 1.0`.

     Example: `Real.== (#k0 Crs.defaultProjParams, 1.0)` *)
  val defaultProjParams : proj_params

  (* `projMethodName m` returns the canonical PROJ short name (e.g. `"tmerc"`, `"eqearth"`).

     Example: `Crs.projMethodName Crs.TransverseMercator = "tmerc"` *)
  val projMethodName : proj_method -> string

  (* `projMethodFromName name` parses a PROJ, WKT1, or WKT2 projection method name. *)
  val projMethodFromName : string -> proj_method option

  (* `listProjMethods ()` returns all supported projection method constructors. *)
  val listProjMethods : unit -> proj_method list

  (* ---- Authority, area of use, and CRS data model ---- *)

  (* Authority identifier pairing a namespace such as `"EPSG"` with an integer code. *)
  type authority = {
    authority : string,
    code : int
  }

  (* Geographic extent of validity for a CRS in WGS 84 degrees. *)
  type area_of_use = {
    name : string,
    westLonDeg : real,
    southLatDeg : real,
    eastLonDeg : real,
    northLatDeg : real
  }

  (* Immutable coordinate reference system value. *)
  type t

  (* Structural classification of a coordinate reference system. *)
  datatype crs_kind =
      Geographic2D of {
        datum : datum,
        unit : crs_unit,
        axisOrder : axis_order
      }
    | Geographic3D of {
        datum : datum,
        unit : crs_unit,
        zUnit : crs_unit,
        axisOrder : axis_order
      }
    | Geocentric of {
        datum : datum,
        unit : crs_unit,
        axisOrder : axis_order
      }
    | Projected of {
        baseCrs : datum,
        method : proj_method,
        params : proj_params,
        unit : crs_unit,
        axisOrder : axis_order
      }
    | Vertical of {
        datumName : string,
        unit : crs_unit,
        axisOrder : axis_order,
        geoidModel : string option
      }
    | Engineering of {
        datumName : string,
        unit : crs_unit,
        axisOrder : axis_order
      }
    | Compound of {
        horizontal : t,
        vertical : t
      }

  (* `make spec` constructs a CRS from its kind and metadata. *)
  val make : {
    name : string,
    kind : crs_kind,
    authority : authority option,
    scope : string option,
    area : area_of_use option
  } -> t

  (* `name crs` returns the human-readable name of `crs`. *)
  val name : t -> string

  (* `kind crs` returns the structural `crs_kind` descriptor of `crs`. *)
  val kind : t -> crs_kind

  (* `authority crs` returns the optional `{authority, code}` tag of `crs`. *)
  val authority : t -> authority option

  (* `scope crs` returns the optional usage scope description of `crs`. *)
  val scope : t -> string option

  (* `area crs` returns the optional geographic area of use of `crs`. *)
  val area : t -> area_of_use option

  (* `epsgCode crs` returns `SOME code` if `authority crs` is `"EPSG"`, else `NONE`.

     Example: `Crs.epsgCode Crs.wgs84 = SOME 4326` *)
  val epsgCode : t -> int option

  (* `datum crs` returns the horizontal geodetic datum of `crs`, or `NONE` for standalone vertical/engineering CRSs. *)
  val datum : t -> datum option

  (* `ellipsoid crs` returns the reference ellipsoid of `crs` when defined. *)
  val ellipsoid : t -> Geodesy.ellipsoid option

  (* `unit crs` returns the primary horizontal or vertical coordinate unit of `crs`. *)
  val unit : t -> crs_unit

  (* `axisOrder crs` returns the axis order of `crs`. *)
  val axisOrder : t -> axis_order

  (* `isGeographic crs` returns `true` for `Geographic2D` or `Geographic3D` CRSs. *)
  val isGeographic : t -> bool

  (* `isProjected crs` returns `true` for `Projected` CRSs. *)
  val isProjected : t -> bool

  (* `isGeocentric crs` returns `true` for `Geocentric` CRSs. *)
  val isGeocentric : t -> bool

  (* `isCompound crs` returns `true` for `Compound` CRSs. *)
  val isCompound : t -> bool

  (* `isVertical crs` returns `true` for `Vertical` CRSs. *)
  val isVertical : t -> bool

  (* `isEngineering crs` returns `true` for `Engineering` CRSs. *)
  val isEngineering : t -> bool

  (* `isSame (a, b)` tests semantic equivalence of CRSs `a` and `b`.

     Example: `Crs.isSame (Crs.wgs84, Crs.fromEpsg 4326)` *)
  val isSame : t * t -> bool

  (* `withAuthority auth crs` replaces the authority metadata on `crs`. *)
  val withAuthority : authority option -> t -> t

  (* `withAxisOrder ord crs` returns `crs` with its horizontal axis order updated to `ord`. *)
  val withAxisOrder : axis_order -> t -> t

  (* `withShift shift crs` updates the datum transformation parameters on `crs`. *)
  val withShift : datum_shift -> t -> t

  (* ---- Built-in canonical CRSs ---- *)

  (* WGS 84 Geographic 2D (`EPSG:4326`, Lat/Lon). *)
  val wgs84 : t

  (* WGS 84 Geographic 3D (`EPSG:4979`, Lat/Lon/H). *)
  val wgs84_3d : t

  (* WGS 84 Geocentric 3D (`EPSG:4978`, X/Y/Z). *)
  val wgs84Geocentric : t

  (* OGC CRS84 Geographic 2D (WGS 84 Lon/Lat). *)
  val crs84 : t

  (* WGS 84 / Pseudo-Mercator (`EPSG:3857`). *)
  val webMercator : t

  (* ETRS89 Geographic 2D (`EPSG:4258`). *)
  val etrs89 : t

  (* NAD83 Geographic 2D (`EPSG:4269`). *)
  val nad83 : t

  (* NAD27 Geographic 2D (`EPSG:6267` / `EPSG:4267`). *)
  val nad27 : t

  (* `utmWgs84 (zone, isNorth)` returns WGS 84 / UTM zone `1..60` North or South (`EPSG:32601..32760`).

     Raises: `GisError.GisError` with `InvalidCrs` if `zone` is outside `1..60`.

     Example: `Crs.epsgCode (Crs.utmWgs84 (32, true)) = SOME 32632` *)
  val utmWgs84 : int * bool -> t

  (* `upsWgs84 isNorth` returns WGS 84 / Universal Polar Stereographic North (`32661`) or South (`32761`).

     Example: `Crs.epsgCode (Crs.upsWgs84 false) = SOME 32761` *)
  val upsWgs84 : bool -> t

  (* ---- WKT2, WKT1, and PROJ string codecs ---- *)

  (* `fromWkt2 text` parses an ISO 19162:2019 WKT2 CRS definition.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded` on malformed or excessively nested input. *)
  val fromWkt2 : string -> t

  (* `toWkt2 crs` serializes `crs` to ISO 19162:2019 WKT2.

     Example: `String.isSubstring "4326" (Crs.toWkt2 Crs.wgs84)` *)
  val toWkt2 : t -> string

  (* `fromWkt1 text` parses an OGC/ESRI WKT1 CRS definition.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded` on malformed or excessively nested input. *)
  val fromWkt1 : string -> t

  (* `toWkt1 crs` serializes `crs` to OGC WKT1.

     Example: `String.isSubstring "GEOGCS" (Crs.toWkt1 Crs.wgs84)` *)
  val toWkt1 : t -> string

  (* `fromProjString text` parses a PROJ `+proj=...` or `+init=epsg:...` string.

     Raises: `GisError.GisError` with `InvalidCrs` on malformed or unsupported parameters. *)
  val fromProjString : string -> t

  (* `toProjString crs` serializes `crs` as a PROJ `+proj=...` string.

     Example: `String.isSubstring "+proj=merc" (Crs.toProjString Crs.webMercator)` *)
  val toProjString : t -> string

  (* `parse text` auto-detects and parses EPSG codes, WKT2, WKT1, or `+proj=` strings.

     Raises: `GisError.GisError` with `InvalidCrs` or `LimitExceeded` if `text` is unrecognized or invalid.

     Example: `Crs.epsgCode (Crs.parse "EPSG:3857") = SOME 3857` *)
  val parse : string -> t

  (* ---- Extensible registry and built-in EPSG catalog ---- *)

  (* Immutable authority lookup registry mapping `(authority, code)` pairs to CRSs. *)
  type registry

  (* Empty CRS registry. *)
  val emptyRegistry : registry

  (* Built-in offline registry containing curated global/national CRSs and parametric UTM/UPS series.

     Example: `Crs.registrySize Crs.builtinRegistry >= 300` *)
  val builtinRegistry : registry

  (* `register (crs, reg)` inserts or replaces `crs` under its authority code in `reg`.

     Raises: `GisError.GisError` with `InvalidCrs` if `crs` has no authority metadata. *)
  val register : t * registry -> registry

  (* `registerMany (crss, reg)` inserts every CRS in `crss` into `reg`.

     Raises: `GisError.GisError` with `InvalidCrs` if any CRS has no authority metadata. *)
  val registerMany : t list * registry -> registry

  (* `lookupEpsg reg code` looks up an EPSG code in `reg`.

     Example: `isSome (Crs.lookupEpsg Crs.builtinRegistry 27700)` *)
  val lookupEpsg : registry -> int -> t option

  (* `lookupCode reg (auth, code)` looks up an arbitrary authority `(auth, code)` pair in `reg`. *)
  val lookupCode : registry -> string * int -> t option

  (* `listEpsg reg` returns all EPSG codes stored in `reg` in ascending order. *)
  val listEpsg : registry -> int list

  (* `registrySize reg` returns the total number of registered CRS entries in `reg`. *)
  val registrySize : registry -> int

  (* `fromEpsg code` looks up `code` in `builtinRegistry` or parametric series.

     Raises: `GisError.GisError` with `InvalidCrs` if `code` is unknown.

     Example: `Crs.epsgCode (Crs.fromEpsg 28992) = SOME 28992` *)
  val fromEpsg : int -> t

  (* `fromAuthority (auth, code)` looks up `(auth, code)` in `builtinRegistry`.

     Raises: `GisError.GisError` with `InvalidCrs` if `(auth, code)` is unknown. *)
  val fromAuthority : string * int -> t
end
