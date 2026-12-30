(* Coordinate Reference Systems, WKT2/WKT1/+proj= parsers and emitters,
   and built-in EPSG registry for `lib/gis` (docs/plans/lib/gis.md, M7).

   Implements: CRS *)
structure Crs :> CRS =
struct
  structure E = GisError
  structure L = GisLimits
  structure D = Geodesy
  structure Epsg = GisCrsEpsg

  fun failCrs msg = E.fail (E.InvalidCrs, msg)
  fun failCrsDet (msg, det) = E.failDetail (E.InvalidCrs, msg, det)

  (* ---- Units ---- *)

  datatype unit_kind = Linear | Angular | Scale

  type crs_unit = {
    name : string,
    kind : unit_kind,
    toBaseFactor : real,
    epsg : int option
  }

  val pi = Math.pi
  val degToRad = pi / 180.0
  val gradToRad = pi / 200.0
  val arcsecToRad = pi / 648000.0

  val metre : crs_unit = {name = "metre", kind = Linear, toBaseFactor = 1.0, epsg = SOME 9001}
  val kilometre : crs_unit = {name = "kilometre", kind = Linear, toBaseFactor = 1000.0, epsg = SOME 9036}
  val degree : crs_unit = {name = "degree", kind = Angular, toBaseFactor = degToRad, epsg = SOME 9122}
  val radian : crs_unit = {name = "radian", kind = Angular, toBaseFactor = 1.0, epsg = SOME 9101}
  val grad : crs_unit = {name = "grad", kind = Angular, toBaseFactor = gradToRad, epsg = SOME 9105}
  val foot : crs_unit = {name = "foot", kind = Linear, toBaseFactor = 0.3048, epsg = SOME 9002}
  val usSurveyFoot : crs_unit = {name = "US survey foot", kind = Linear, toBaseFactor = 1200.0 / 3937.0, epsg = SOME 9003}
  val unity : crs_unit = {name = "unity", kind = Scale, toBaseFactor = 1.0, epsg = SOME 9201}

  fun customUnit {name, kind, toBaseFactor, epsg} : crs_unit =
    if not (Real.isFinite toBaseFactor) orelse toBaseFactor <= 0.0 then
      failCrs "unit conversion factor must be finite and positive"
    else
      {name = name, kind = kind, toBaseFactor = toBaseFactor, epsg = epsg}

  (* ---- Prime meridians ---- *)

  type prime_meridian = {
    name : string,
    lonDeg : real,
    epsg : int option
  }

  val greenwich : prime_meridian = {name = "Greenwich", lonDeg = 0.0, epsg = SOME 8901}
  val paris : prime_meridian = {name = "Paris", lonDeg = 2.33722917, epsg = SOME 8903}
  val ferro : prime_meridian = {name = "Ferro", lonDeg = ~17.666666666666668, epsg = SOME 8909}
  val rome : prime_meridian = {name = "Rome", lonDeg = 12.452333333333334, epsg = SOME 8906}
  val madrid : prime_meridian = {name = "Madrid", lonDeg = ~3.687938888888889, epsg = SOME 8905}
  val lisbon : prime_meridian = {name = "Lisbon", lonDeg = ~9.131906111111112, epsg = SOME 8902}
  val stockholm : prime_meridian = {name = "Stockholm", lonDeg = 18.05827777777778, epsg = SOME 8911}

  (* ---- Datums and shifts ---- *)

  datatype datum_shift =
      NoShift
    | Helmert3 of {dx : real, dy : real, dz : real}
    | Helmert7 of {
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
        epochYear : real
      }
    | GridShift of string

  type datum = {
    name : string,
    ellipsoid : D.ellipsoid,
    primeMeridian : prime_meridian,
    shift : datum_shift,
    gridHint : string option,
    epsg : int option
  }

  (* ---- Axes ---- *)

  datatype axis_direction =
      East | West | North | South | Up | Down
    | GeocentricX | GeocentricY | GeocentricZ
    | OtherAxis of string

  type axis = {
    name : string,
    abbreviation : string,
    direction : axis_direction,
    unit : crs_unit
  }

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

  fun axisOrderAxes (ord, u) =
    case ord of
      EastNorth => [
        {name = "Easting", abbreviation = "E", direction = East, unit = u},
        {name = "Northing", abbreviation = "N", direction = North, unit = u}
      ]
    | NorthEast => [
        {name = "Northing", abbreviation = "N", direction = North, unit = u},
        {name = "Easting", abbreviation = "E", direction = East, unit = u}
      ]
    | LonLat => [
        {name = "Geodetic longitude", abbreviation = "Lon", direction = East, unit = u},
        {name = "Geodetic latitude", abbreviation = "Lat", direction = North, unit = u}
      ]
    | LatLon => [
        {name = "Geodetic latitude", abbreviation = "Lat", direction = North, unit = u},
        {name = "Geodetic longitude", abbreviation = "Lon", direction = East, unit = u}
      ]
    | LonLatH => [
        {name = "Geodetic longitude", abbreviation = "Lon", direction = East, unit = u},
        {name = "Geodetic latitude", abbreviation = "Lat", direction = North, unit = u},
        {name = "Ellipsoidal height", abbreviation = "h", direction = Up, unit = metre}
      ]
    | LatLonH => [
        {name = "Geodetic latitude", abbreviation = "Lat", direction = North, unit = u},
        {name = "Geodetic longitude", abbreviation = "Lon", direction = East, unit = u},
        {name = "Ellipsoidal height", abbreviation = "h", direction = Up, unit = metre}
      ]
    | EastNorthUp => [
        {name = "Easting", abbreviation = "E", direction = East, unit = u},
        {name = "Northing", abbreviation = "N", direction = North, unit = u},
        {name = "Height", abbreviation = "H", direction = Up, unit = metre}
      ]
    | NorthEastUp => [
        {name = "Northing", abbreviation = "N", direction = North, unit = u},
        {name = "Easting", abbreviation = "E", direction = East, unit = u},
        {name = "Height", abbreviation = "H", direction = Up, unit = metre}
      ]
    | GeocentricXYZ => [
        {name = "Geocentric X", abbreviation = "X", direction = GeocentricX, unit = u},
        {name = "Geocentric Y", abbreviation = "Y", direction = GeocentricY, unit = u},
        {name = "Geocentric Z", abbreviation = "Z", direction = GeocentricZ, unit = u}
      ]
    | CustomAxes xs => xs

  fun isLatLonOrder ord =
    case ord of
      LatLon => true
    | LatLonH => true
    | NorthEast => true
    | NorthEastUp => true
    | CustomAxes (a1 :: a2 :: _) =>
        (#direction a1 = North orelse #direction a1 = South)
        andalso (#direction a2 = East orelse #direction a2 = West)
    | _ => false

  (* ---- Projection methods and parameters ---- *)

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

  val defaultProjParams : proj_params = {
    lat0Deg = 0.0,
    lon0Deg = 0.0,
    lat1Deg = 0.0,
    lat2Deg = 0.0,
    k0 = 1.0,
    x0 = 0.0,
    y0 = 0.0,
    aziDeg = 0.0,
    rectifiedGridAngleDeg = 0.0,
    heightMeters = 0.0,
    south = false,
    zone = NONE,
    noUoff = false,
    sweep = NONE
  }

  fun projMethodName m =
    case m of
      TransverseMercator => "tmerc"
    | Mercator => "merc"
    | WebMercator => "webmerc"
    | LambertConformalConic => "lcc"
    | AlbersEqualArea => "aea"
    | Stereographic => "stere"
    | ObliqueStereographic => "sterea"
    | PolarStereographic => "polar_stere"
    | LambertAzimuthalEqualArea => "laea"
    | CylindricalEqualArea => "cea"
    | ObliqueMercator => "omerc"
    | SwissObliqueMercator => "somerc"
    | CassiniSoldner => "cass"
    | Polyconic => "poly"
    | EquidistantConic => "eqdc"
    | Krovak => "krovak"
    | Sinusoidal => "sinu"
    | Equirectangular => "eqc"
    | EqualEarth => "eqearth"
    | NaturalEarth => "natearth"
    | Robinson => "robin"
    | WinkelTripel => "wintri"
    | Mollweide => "moll"
    | EckertIV => "eck4"
    | EckertVI => "eck6"
    | WagnerIV => "wag4"
    | WagnerVII => "wag7"
    | Hammer => "hammer"
    | Aitoff => "aitoff"
    | KavrayskiyVII => "kav7"
    | Bonne => "bonne"
    | VanDerGrinten => "vandg"
    | Orthographic => "ortho"
    | Gnomonic => "gnom"
    | AzimuthalEquidistant => "aeqd"
    | VerticalPerspective => "nsper"
    | Geostationary => "geos"
    | GallPeters => "gall"
    | Behrmann => "behrmann"
    | GoodeHomolosine => "igh"

  fun listProjMethods () = [
    TransverseMercator, Mercator, WebMercator, LambertConformalConic,
    AlbersEqualArea, Stereographic, ObliqueStereographic, PolarStereographic,
    LambertAzimuthalEqualArea, CylindricalEqualArea, ObliqueMercator,
    SwissObliqueMercator, CassiniSoldner, Polyconic, EquidistantConic,
    Krovak, Sinusoidal, Equirectangular, EqualEarth, NaturalEarth,
    Robinson, WinkelTripel, Mollweide, EckertIV, EckertVI, WagnerIV,
    WagnerVII, Hammer, Aitoff, KavrayskiyVII, Bonne, VanDerGrinten,
    Orthographic, Gnomonic, AzimuthalEquidistant, VerticalPerspective,
    Geostationary, GallPeters, Behrmann, GoodeHomolosine
  ]

  fun normKey s =
    let
      fun keep c =
        if Ascii.isAlphaNum c then SOME (Ascii.toLowerChar c)
        else NONE
    in
      String.implode (List.mapPartial keep (String.explode s))
    end

  fun projMethodFromName s =
    case normKey s of
      "tmerc" => SOME TransverseMercator
    | "utm" => SOME TransverseMercator
    | "etmerc" => SOME TransverseMercator
    | "transversemercator" => SOME TransverseMercator
    | "transversemercatorsouthorientated" => SOME TransverseMercator
    | "merc" => SOME Mercator
    | "mercator" => SOME Mercator
    | "mercator1sp" => SOME Mercator
    | "mercator2sp" => SOME Mercator
    | "mercatorvarianta" => SOME Mercator
    | "mercatorvariantb" => SOME Mercator
    | "webmerc" => SOME WebMercator
    | "webmercator" => SOME WebMercator
    | "pseudomercator" => SOME WebMercator
    | "popularvisualisationpseudomercator" => SOME WebMercator
    | "mercatorauxiliarysphere" => SOME WebMercator
    | "lcc" => SOME LambertConformalConic
    | "lambertconformalconic" => SOME LambertConformalConic
    | "lambertconformalconic1sp" => SOME LambertConformalConic
    | "lambertconformalconic2sp" => SOME LambertConformalConic
    | "lambertconicconformal1sp" => SOME LambertConformalConic
    | "lambertconicconformal2sp" => SOME LambertConformalConic
    | "aea" => SOME AlbersEqualArea
    | "albers" => SOME AlbersEqualArea
    | "albersequalarea" => SOME AlbersEqualArea
    | "albersconicequalarea" => SOME AlbersEqualArea
    | "stere" => SOME Stereographic
    | "stereographic" => SOME Stereographic
    | "sterea" => SOME ObliqueStereographic
    | "obliquestereographic" => SOME ObliqueStereographic
    | "polarstere" => SOME PolarStereographic
    | "polarstereographic" => SOME PolarStereographic
    | "polarstereographicvarianta" => SOME PolarStereographic
    | "polarstereographicvariantb" => SOME PolarStereographic
    | "polarstereographicvariantc" => SOME PolarStereographic
    | "ups" => SOME PolarStereographic
    | "laea" => SOME LambertAzimuthalEqualArea
    | "lambertazimuthalequalarea" => SOME LambertAzimuthalEqualArea
    | "cea" => SOME CylindricalEqualArea
    | "cylindricalequalarea" => SOME CylindricalEqualArea
    | "omerc" => SOME ObliqueMercator
    | "hotineobliquemercator" => SOME ObliqueMercator
    | "hotineobliquemercatorvarianta" => SOME ObliqueMercator
    | "hotineobliquemercatorvariantb" => SOME ObliqueMercator
    | "hotineobliquemercatorazimuthcenter" => SOME ObliqueMercator
    | "hotineobliquemercatorazimuthnaturalorigin" => SOME ObliqueMercator
    | "somerc" => SOME SwissObliqueMercator
    | "swissobliquecylindrical" => SOME SwissObliqueMercator
    | "cass" => SOME CassiniSoldner
    | "cassinisoldner" => SOME CassiniSoldner
    | "poly" => SOME Polyconic
    | "polyconic" => SOME Polyconic
    | "americanpolyconic" => SOME Polyconic
    | "eqdc" => SOME EquidistantConic
    | "equidistantconic" => SOME EquidistantConic
    | "krovak" => SOME Krovak
    | "krovaknorthorientated" => SOME Krovak
    | "sinu" => SOME Sinusoidal
    | "sinusoidal" => SOME Sinusoidal
    | "eqc" => SOME Equirectangular
    | "equirectangular" => SOME Equirectangular
    | "equidistantcylindrical" => SOME Equirectangular
    | "platecarree" => SOME Equirectangular
    | "eqearth" => SOME EqualEarth
    | "equalearth" => SOME EqualEarth
    | "natearth" => SOME NaturalEarth
    | "naturalearth" => SOME NaturalEarth
    | "robin" => SOME Robinson
    | "robinson" => SOME Robinson
    | "wintri" => SOME WinkelTripel
    | "winkeltripel" => SOME WinkelTripel
    | "winkeltripelngs" => SOME WinkelTripel
    | "moll" => SOME Mollweide
    | "mollweide" => SOME Mollweide
    | "eck4" => SOME EckertIV
    | "eckertiv" => SOME EckertIV
    | "eck6" => SOME EckertVI
    | "eckertvi" => SOME EckertVI
    | "wag4" => SOME WagnerIV
    | "wagneriv" => SOME WagnerIV
    | "wag7" => SOME WagnerVII
    | "wagnervii" => SOME WagnerVII
    | "hammer" => SOME Hammer
    | "aitoff" => SOME Aitoff
    | "kav7" => SOME KavrayskiyVII
    | "kavrayskiivii" => SOME KavrayskiyVII
    | "bonne" => SOME Bonne
    | "vandg" => SOME VanDerGrinten
    | "vandergrinten" => SOME VanDerGrinten
    | "vandergrinteni" => SOME VanDerGrinten
    | "ortho" => SOME Orthographic
    | "orthographic" => SOME Orthographic
    | "gnom" => SOME Gnomonic
    | "gnomonic" => SOME Gnomonic
    | "aeqd" => SOME AzimuthalEquidistant
    | "azimuthalequidistant" => SOME AzimuthalEquidistant
    | "nsper" => SOME VerticalPerspective
    | "verticalperspective" => SOME VerticalPerspective
    | "geos" => SOME Geostationary
    | "geostationary" => SOME Geostationary
    | "geostationarysatellite" => SOME Geostationary
    | "gall" => SOME GallPeters
    | "gallpeters" => SOME GallPeters
    | "behrmann" => SOME Behrmann
    | "igh" => SOME GoodeHomolosine
    | "goodehomolosine" => SOME GoodeHomolosine
    | "interruptedgoodehomolosine" => SOME GoodeHomolosine
    | _ => NONE

  (* ---- Authority, area of use, CRS model ---- *)

  type authority = {
    authority : string,
    code : int
  }

  type area_of_use = {
    name : string,
    westLonDeg : real,
    southLatDeg : real,
    eastLonDeg : real,
    northLatDeg : real
  }

  datatype t = Crs of {
    name : string,
    kind : crs_kind,
    authority : authority option,
    scope : string option,
    area : area_of_use option
  }
  and crs_kind =
      Geographic2D of {datum : datum, unit : crs_unit, axisOrder : axis_order}
    | Geographic3D of {datum : datum, unit : crs_unit, zUnit : crs_unit, axisOrder : axis_order}
    | Geocentric of {datum : datum, unit : crs_unit, axisOrder : axis_order}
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

  fun make {name, kind, authority, scope, area} =
    Crs {name = name, kind = kind, authority = authority, scope = scope, area = area}

  fun name (Crs r) = #name r
  fun kind (Crs r) = #kind r
  fun authority (Crs r) = #authority r
  fun scope (Crs r) = #scope r
  fun area (Crs r) = #area r

  fun epsgCode crs =
    case authority crs of
      SOME {authority = a, code} =>
        if Ascii.eqIgnoreCase (a, "EPSG") then SOME code else NONE
    | NONE => NONE

  fun datum crs =
    case kind crs of
      Geographic2D {datum = d, ...} => SOME d
    | Geographic3D {datum = d, ...} => SOME d
    | Geocentric {datum = d, ...} => SOME d
    | Projected {baseCrs = d, ...} => SOME d
    | Compound {horizontal, ...} => datum horizontal
    | _ => NONE

  fun ellipsoid crs =
    Option.map #ellipsoid (datum crs)

  fun unit crs =
    case kind crs of
      Geographic2D {unit = u, ...} => u
    | Geographic3D {unit = u, ...} => u
    | Geocentric {unit = u, ...} => u
    | Projected {unit = u, ...} => u
    | Vertical {unit = u, ...} => u
    | Engineering {unit = u, ...} => u
    | Compound {horizontal, ...} => unit horizontal

  fun axisOrder crs =
    case kind crs of
      Geographic2D {axisOrder = a, ...} => a
    | Geographic3D {axisOrder = a, ...} => a
    | Geocentric {axisOrder = a, ...} => a
    | Projected {axisOrder = a, ...} => a
    | Vertical {axisOrder = a, ...} => a
    | Engineering {axisOrder = a, ...} => a
    | Compound {horizontal, ...} => axisOrder horizontal

  fun isGeographic crs =
    case kind crs of
      Geographic2D _ => true
    | Geographic3D _ => true
    | _ => false

  fun isProjected crs =
    case kind crs of
      Projected _ => true
    | _ => false

  fun isGeocentric crs =
    case kind crs of
      Geocentric _ => true
    | _ => false

  fun isCompound crs =
    case kind crs of
      Compound _ => true
    | _ => false

  fun isVertical crs =
    case kind crs of
      Vertical _ => true
    | _ => false

  fun isEngineering crs =
    case kind crs of
      Engineering _ => true
    | _ => false

  fun realClose (a, b) =
    if Real.isNan a orelse Real.isNan b then false
    else Real.abs (a - b) <= 1.0e~12 * (1.0 + Real.max (Real.abs a, Real.abs b))

  fun sameShift (s1, s2) =
    case (s1, s2) of
      (NoShift, NoShift) => true
    | (Helmert3 a, Helmert3 b) =>
        realClose (#dx a, #dx b) andalso realClose (#dy a, #dy b) andalso realClose (#dz a, #dz b)
    | (Helmert7 a, Helmert7 b) =>
        realClose (#dx a, #dx b) andalso realClose (#dy a, #dy b) andalso realClose (#dz a, #dz b)
        andalso realClose (#rx a, #rx b) andalso realClose (#ry a, #ry b)
        andalso realClose (#rz a, #rz b) andalso realClose (#ds a, #ds b)
    | (Helmert14 a, Helmert14 b) =>
        realClose (#dx a, #dx b) andalso realClose (#dy a, #dy b) andalso realClose (#dz a, #dz b)
        andalso realClose (#rx a, #rx b) andalso realClose (#ry a, #ry b)
        andalso realClose (#rz a, #rz b) andalso realClose (#ds a, #ds b)
        andalso realClose (#ddx a, #ddx b) andalso realClose (#ddy a, #ddy b)
        andalso realClose (#ddz a, #ddz b) andalso realClose (#drx a, #drx b)
        andalso realClose (#dry a, #dry b) andalso realClose (#drz a, #drz b)
        andalso realClose (#dds a, #dds b) andalso realClose (#epochYear a, #epochYear b)
    | (GridShift g1, GridShift g2) => g1 = g2
    | _ => false

  fun sameDatum (d1 : datum, d2 : datum) =
    realClose (#a (#ellipsoid d1), #a (#ellipsoid d2))
    andalso realClose (#invF (#ellipsoid d1), #invF (#ellipsoid d2))
    andalso realClose (#lonDeg (#primeMeridian d1), #lonDeg (#primeMeridian d2))
    andalso sameShift (#shift d1, #shift d2)

  fun sameUnit (u1 : crs_unit, u2 : crs_unit) =
    #kind u1 = #kind u2 andalso realClose (#toBaseFactor u1, #toBaseFactor u2)

  fun sameParams (m : proj_method, p1 : proj_params, p2 : proj_params) =
    realClose (#lat0Deg p1, #lat0Deg p2)
    andalso realClose (#lon0Deg p1, #lon0Deg p2)
    andalso realClose (#lat1Deg p1, #lat1Deg p2)
    andalso realClose (#lat2Deg p1, #lat2Deg p2)
    andalso realClose (#k0 p1, #k0 p2)
    andalso realClose (#x0 p1, #x0 p2)
    andalso realClose (#y0 p1, #y0 p2)
    andalso realClose (#aziDeg p1, #aziDeg p2)
    andalso realClose (#rectifiedGridAngleDeg p1, #rectifiedGridAngleDeg p2)
    andalso realClose (#heightMeters p1, #heightMeters p2)
    andalso (if m = PolarStereographic orelse m = Krovak then #south p1 = #south p2 else true)
    andalso (if m = ObliqueMercator then #noUoff p1 = #noUoff p2 else true)
    andalso (if m = Geostationary then #sweep p1 = #sweep p2 else true)

  fun sameAxisOrder (a, b) =
    case (a, b) of
      (EastNorth, EastNorth) => true
    | (NorthEast, NorthEast) => true
    | (LonLat, LonLat) => true
    | (LatLon, LatLon) => true
    | (LonLatH, LonLatH) => true
    | (LatLonH, LatLonH) => true
    | (EastNorthUp, EastNorthUp) => true
    | (NorthEastUp, NorthEastUp) => true
    | (GeocentricXYZ, GeocentricXYZ) => true
    | (CustomAxes xs, CustomAxes ys) =>
        List.length xs = List.length ys andalso
        ListPair.all (fn (x, y) =>
          #name x = #name y andalso #direction x = #direction y andalso sameUnit (#unit x, #unit y)) (xs, ys)
    | _ => false

  fun isSame (c1, c2) =
    case (kind c1, kind c2) of
      (Geographic2D a, Geographic2D b) =>
        sameDatum (#datum a, #datum b) andalso sameUnit (#unit a, #unit b)
        andalso sameAxisOrder (#axisOrder a, #axisOrder b)
    | (Geographic3D a, Geographic3D b) =>
        sameDatum (#datum a, #datum b) andalso sameUnit (#unit a, #unit b)
        andalso sameUnit (#zUnit a, #zUnit b) andalso sameAxisOrder (#axisOrder a, #axisOrder b)
    | (Geocentric a, Geocentric b) =>
        sameDatum (#datum a, #datum b) andalso sameUnit (#unit a, #unit b)
    | (Projected a, Projected b) =>
        sameDatum (#baseCrs a, #baseCrs b)
        andalso #method a = #method b
        andalso sameParams (#method a, #params a, #params b)
        andalso sameUnit (#unit a, #unit b)
        andalso sameAxisOrder (#axisOrder a, #axisOrder b)
    | (Vertical a, Vertical b) =>
        #datumName a = #datumName b andalso sameUnit (#unit a, #unit b)
    | (Engineering a, Engineering b) =>
        #datumName a = #datumName b andalso sameUnit (#unit a, #unit b)
    | (Compound a, Compound b) =>
        isSame (#horizontal a, #horizontal b) andalso isSame (#vertical a, #vertical b)
    | _ => false

  fun withAuthority auth (Crs r) =
    Crs {name = #name r, kind = #kind r, authority = auth, scope = #scope r, area = #area r}

  fun withAxisOrder ord (Crs r) =
    let
      val k =
        case #kind r of
          Geographic2D x => Geographic2D {datum = #datum x, unit = #unit x, axisOrder = ord}
        | Geographic3D x => Geographic3D {datum = #datum x, unit = #unit x, zUnit = #zUnit x, axisOrder = ord}
        | Geocentric x => Geocentric {datum = #datum x, unit = #unit x, axisOrder = ord}
        | Projected x => Projected {baseCrs = #baseCrs x, method = #method x, params = #params x, unit = #unit x, axisOrder = ord}
        | Vertical x => Vertical {datumName = #datumName x, unit = #unit x, axisOrder = ord, geoidModel = #geoidModel x}
        | Engineering x => Engineering {datumName = #datumName x, unit = #unit x, axisOrder = ord}
        | Compound x => Compound {horizontal = withAxisOrder ord (#horizontal x), vertical = #vertical x}
    in
      Crs {name = #name r, kind = k, authority = #authority r, scope = #scope r, area = #area r}
    end

  fun setDatumShift sh (d : datum) : datum = {
    name = #name d, ellipsoid = #ellipsoid d, primeMeridian = #primeMeridian d,
    shift = sh, gridHint = #gridHint d, epsg = #epsg d
  }

  fun withShift sh (Crs r) =
    let
      val k =
        case #kind r of
          Geographic2D x => Geographic2D {datum = setDatumShift sh (#datum x), unit = #unit x, axisOrder = #axisOrder x}
        | Geographic3D x => Geographic3D {datum = setDatumShift sh (#datum x), unit = #unit x, zUnit = #zUnit x, axisOrder = #axisOrder x}
        | Geocentric x => Geocentric {datum = setDatumShift sh (#datum x), unit = #unit x, axisOrder = #axisOrder x}
        | Projected x => Projected {baseCrs = setDatumShift sh (#baseCrs x), method = #method x, params = #params x, unit = #unit x, axisOrder = #axisOrder x}
        | other => other
    in
      Crs {name = #name r, kind = k, authority = #authority r, scope = #scope r, area = #area r}
    end

  (* ---- Built-in datums & catalog instantiation ---- *)

  fun convPm Epsg.PmGreenwich = greenwich
    | convPm Epsg.PmParis = paris
    | convPm Epsg.PmFerro = ferro
    | convPm Epsg.PmRome = rome

  fun convShift Epsg.ShNone = NoShift
    | convShift (Epsg.Sh3 (dx, dy, dz)) = Helmert3 {dx = dx, dy = dy, dz = dz}
    | convShift (Epsg.Sh7 (dx, dy, dz, rx, ry, rz, ds)) =
        Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}

  fun convUnit Epsg.UMetre = metre
    | convUnit Epsg.UDegree = degree
    | convUnit Epsg.UGrad = grad
    | convUnit Epsg.UFoot = foot
    | convUnit Epsg.UUsFoot = usSurveyFoot

  fun convAxis Epsg.AxEN = EastNorth
    | convAxis Epsg.AxNE = NorthEast
    | convAxis Epsg.AxLonLat = LonLat
    | convAxis Epsg.AxLatLon = LatLon
    | convAxis Epsg.AxLatLonH = LatLonH
    | convAxis Epsg.AxXYZ = GeocentricXYZ
    | convAxis Epsg.AxUp = EastNorthUp

  fun convMethod m =
    case m of
      Epsg.MTmerc => TransverseMercator
    | Epsg.MMerc => Mercator
    | Epsg.MWebMerc => WebMercator
    | Epsg.MLcc => LambertConformalConic
    | Epsg.MAea => AlbersEqualArea
    | Epsg.MStere => Stereographic
    | Epsg.MSterea => ObliqueStereographic
    | Epsg.MPolarStere => PolarStereographic
    | Epsg.MLaea => LambertAzimuthalEqualArea
    | Epsg.MCea => CylindricalEqualArea
    | Epsg.MOmerc => ObliqueMercator
    | Epsg.MSomerc => SwissObliqueMercator
    | Epsg.MCass => CassiniSoldner
    | Epsg.MPoly => Polyconic
    | Epsg.MEqdc => EquidistantConic
    | Epsg.MKrovak => Krovak
    | Epsg.MSinu => Sinusoidal
    | Epsg.MEqc => Equirectangular
    | Epsg.MEqEarth => EqualEarth
    | Epsg.MNatEarth => NaturalEarth
    | Epsg.MRobin => Robinson
    | Epsg.MWintri => WinkelTripel
    | Epsg.MMoll => Mollweide
    | Epsg.MEck4 => EckertIV
    | Epsg.MEck6 => EckertVI
    | Epsg.MWag4 => WagnerIV
    | Epsg.MWag7 => WagnerVII
    | Epsg.MHammer => Hammer
    | Epsg.MAitoff => Aitoff
    | Epsg.MKav7 => KavrayskiyVII
    | Epsg.MBonne => Bonne
    | Epsg.MVandg => VanDerGrinten
    | Epsg.MOrtho => Orthographic
    | Epsg.MGnom => Gnomonic
    | Epsg.MAeqd => AzimuthalEquidistant
    | Epsg.MNsper => VerticalPerspective
    | Epsg.MGeos => Geostationary
    | Epsg.MGall => GallPeters
    | Epsg.MBehrmann => Behrmann
    | Epsg.MIgh => GoodeHomolosine

  fun convDatum (d : Epsg.datum_spec) : datum = {
    name = #name d,
    ellipsoid = #ellipsoid d,
    primeMeridian = convPm (#pm d),
    shift = convShift (#shift d),
    gridHint = #gridHint d,
    epsg = #epsg d
  }

  fun convProj (p : Epsg.proj_spec) : proj_params = {
    lat0Deg = #lat0 p,
    lon0Deg = #lon0 p,
    lat1Deg = #lat1 p,
    lat2Deg = #lat2 p,
    k0 = #k0 p,
    x0 = #x0 p,
    y0 = #y0 p,
    aziDeg = #azi p,
    rectifiedGridAngleDeg = #rectAngle p,
    heightMeters = #height p,
    south = #south p,
    zone = #zone p,
    noUoff = #noUoff p,
    sweep = NONE
  }

  val wgs84Datum = convDatum Epsg.dWgs84
  val etrs89Datum = convDatum Epsg.dEtrs89
  val nad83Datum = convDatum Epsg.dNad83
  val nad27Datum = convDatum Epsg.dNad27
  val osgb36Datum = convDatum Epsg.dOsgb36
  val amersfoortDatum = convDatum Epsg.dAmersfoort
  val dhdnDatum = convDatum Epsg.dDhdn
  val ed50Datum = convDatum Epsg.dEd50
  val ntfDatum = convDatum Epsg.dNtf

  (* ---- Registry ---- *)

  datatype registry = Reg of {
    epsg : t IntMap.map,
    byCode : t StringMap.map
  }

  val emptyRegistry = Reg {epsg = IntMap.empty, byCode = StringMap.empty}

  fun codeKey (auth, code) = Ascii.toUpper auth ^ ":" ^ Int.toString code

  fun register (crs, Reg {epsg, byCode}) =
    case authority crs of
      NONE => failCrs "cannot register CRS without authority code"
    | SOME {authority = auth, code} =>
        let
          val key = codeKey (auth, code)
          val epsg' =
            if Ascii.eqIgnoreCase (auth, "EPSG") then IntMap.insert (epsg, code, crs)
            else epsg
          val byCode' = StringMap.insert (byCode, key, crs)
        in
          Reg {epsg = epsg', byCode = byCode'}
        end

  fun registerMany (crss, reg) = List.foldl register reg crss

  fun lookupEpsg (Reg {epsg, ...}) code = IntMap.find (epsg, code)

  fun lookupCode (Reg {byCode, epsg}) (auth, code) =
    if Ascii.eqIgnoreCase (auth, "EPSG") then IntMap.find (epsg, code)
    else StringMap.find (byCode, codeKey (auth, code))

  fun listEpsg (Reg {epsg, ...}) = IntMap.keys epsg

  fun registrySize (Reg {byCode, ...}) = StringMap.size byCode

  val builtinRegistry : registry =
    let
      fun addNonCompound (e : Epsg.entry, reg) =
        case #kind e of
          Epsg.KComp _ => reg
        | Epsg.KGeog2D (d, u, ax) =>
            register (make {
              name = #name e,
              kind = Geographic2D {datum = convDatum d, unit = convUnit u, axisOrder = convAxis ax},
              authority = SOME {authority = #auth e, code = #code e},
              scope = NONE, area = NONE
            }, reg)
        | Epsg.KGeog3D (d, u, ax) =>
            register (make {
              name = #name e,
              kind = Geographic3D {datum = convDatum d, unit = convUnit u, zUnit = metre, axisOrder = convAxis ax},
              authority = SOME {authority = #auth e, code = #code e},
              scope = NONE, area = NONE
            }, reg)
        | Epsg.KGeoc (d, u, ax) =>
            register (make {
              name = #name e,
              kind = Geocentric {datum = convDatum d, unit = convUnit u, axisOrder = convAxis ax},
              authority = SOME {authority = #auth e, code = #code e},
              scope = NONE, area = NONE
            }, reg)
        | Epsg.KProj (d, p, u, ax) =>
            register (make {
              name = #name e,
              kind = Projected {
                baseCrs = convDatum d,
                method = convMethod (#method p),
                params = convProj p,
                unit = convUnit u,
                axisOrder = convAxis ax
              },
              authority = SOME {authority = #auth e, code = #code e},
              scope = NONE, area = NONE
            }, reg)
        | Epsg.KVert (dname, u, gm) =>
            register (make {
              name = #name e,
              kind = Vertical {datumName = dname, unit = convUnit u, axisOrder = EastNorthUp, geoidModel = gm},
              authority = SOME {authority = #auth e, code = #code e},
              scope = NONE, area = NONE
            }, reg)
      val baseReg = List.foldl addNonCompound emptyRegistry Epsg.allEntries
      fun addCompound (e : Epsg.entry, reg) =
        case #kind e of
          Epsg.KComp (hCode, vCode) =>
            (case (lookupEpsg reg hCode, lookupEpsg reg vCode) of
              (SOME hCrs, SOME vCrs) =>
                register (make {
                  name = #name e,
                  kind = Compound {horizontal = hCrs, vertical = vCrs},
                  authority = SOME {authority = #auth e, code = #code e},
                  scope = NONE, area = NONE
                }, reg)
            | _ => reg)
        | _ => reg
    in
      List.foldl addCompound baseReg Epsg.allEntries
    end

  fun fromAuthority (auth, code) =
    case lookupCode builtinRegistry (auth, code) of
      SOME c => c
    | NONE => failCrsDet ("unknown CRS code", auth ^ ":" ^ Int.toString code)

  fun fromEpsg code = fromAuthority ("EPSG", code)

  val wgs84 = fromEpsg 4326
  val wgs84_3d = fromEpsg 4979
  val wgs84Geocentric = fromEpsg 4978
  val crs84 = fromAuthority ("OGC", 84)
  val webMercator = fromEpsg 3857
  val etrs89 = fromEpsg 4258
  val nad83 = fromEpsg 4269
  val nad27 = fromEpsg 4267

  fun utmWgs84 (zone, isNorth) =
    if zone < 1 orelse zone > 60 then
      failCrsDet ("UTM zone must be in 1..60", Int.toString zone)
    else
      fromEpsg ((if isNorth then 32600 else 32700) + zone)

  fun upsWgs84 isNorth =
    fromEpsg (if isNorth then 32661 else 32761)

  (* ---- Number & string formatting helpers ---- *)

  fun fmtNum x =
    if not (Real.isFinite x) then
      failCrs "cannot format non-finite CRS numeric parameter"
    else
      let
        val y = if Real.abs x < 1.0e~15 then 0.0 else x
        val s = Real.fmt (StringCvt.GEN (SOME 15)) y
        fun fixTilde c = if c = #"~" then #"-" else c
        val s1 = String.map fixTilde s
      in
        if String.isSuffix ".0" s1 then String.substring (s1, 0, String.size s1 - 2)
        else s1
      end

  fun parseStrictInt s =
    let
      val t = Ascii.trim s
      val n = String.size t
      val start =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+") then 1 else 0
      fun allDigits i =
        if i >= n then i > start
        else Ascii.isDigit (String.sub (t, i)) andalso allDigits (i + 1)
    in
      if not (allDigits start) then NONE
      else
        let
          val smlStr =
            if String.sub (t, 0) = #"-" then "~" ^ String.extract (t, 1, NONE)
            else if String.sub (t, 0) = #"+" then String.extract (t, 1, NONE)
            else t
        in
          (case Int.scan StringCvt.DEC Substring.getc (Substring.full smlStr) of
             SOME (v, rest) => if Substring.isEmpty rest then SOME v else NONE
           | NONE => NONE)
          handle Overflow => NONE
        end
    end

  fun quoteWkt s =
    let
      val cs = String.explode s
      fun esc (#"\"", acc) = #"\"" :: #"\"" :: acc
        | esc (c, acc) = c :: acc
    in
      "\"" ^ String.implode (List.rev (List.foldl esc [] cs)) ^ "\""
    end

  (* ---- WKT1 / WKT2 generic tree parser ---- *)

  datatype wkt_node = WNode of string * wkt_arg list
  and wkt_arg =
      WStr of string
    | WNum of real
    | WSub of wkt_node

  datatype wkt_tok =
      TIdent of string
    | TString of string
    | TNum of real
    | TLBrack
    | TRBrack
    | TComma

  fun parseRealStr s =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun hasTilde i =
        if i >= n then false
        else String.sub (t, i) = #"~" orelse hasTilde (i + 1)
      fun normalize (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (t, i) in
            if i = 0 andalso c = #"+" then normalize (i + 1, acc)
            else if c = #"-" then normalize (i + 1, #"~" :: acc)
            else if c = #"." then
              if i + 1 < n andalso Ascii.isDigit (String.sub (t, i + 1)) then
                normalize (i + 1, #"." :: acc)
              else
                normalize (i + 1, #"0" :: #"." :: acc)
            else normalize (i + 1, c :: acc)
          end
    in
      if n = 0 orelse hasTilde 0 then NONE
      else
        let val s1 = normalize (0, []) in
          case Real.scan Substring.getc (Substring.full s1) of
            SOME (v, rest) =>
              if Substring.isEmpty rest andalso Real.isFinite v then SOME v else NONE
          | NONE => NONE
        end
    end

  fun tokenizeWkt src =
    let
      val n = String.size src
      val _ = L.checkInputBytes (L.defaults, IntInf.fromInt n)
      fun sub i = String.sub (src, i)
      fun skipWs i =
        if i < n andalso Ascii.isSpace (sub i) then skipWs (i + 1) else i
      fun readQuoted i acc =
        if i >= n then failCrs "unterminated string in WKT"
        else
          let val c = sub i in
            if c = #"\"" then
              if i + 1 < n andalso sub (i + 1) = #"\"" then
                readQuoted (i + 2) (#"\"" :: acc)
              else
                (TString (String.implode (List.rev acc)), i + 1)
            else readQuoted (i + 1) (c :: acc)
          end
      fun isIdentChar c =
        Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #":" orelse c = #"."
      fun readNumOrIdent i =
        let
          fun scan j =
            if j >= n then j
            else
              let val c = sub j in
                if isIdentChar c orelse c = #"+" then scan (j + 1)
                else j
              end
          val j = scan i
          val tokStr = String.substring (src, i, j - i)
          val first = sub i
        in
          if Ascii.isDigit first orelse first = #"-" orelse first = #"+" orelse first = #"." then
            (case parseRealStr tokStr of
              SOME v => (TNum v, j)
            | NONE => (TIdent tokStr, j))
          else
            (TIdent tokStr, j)
        end
      fun loop i acc =
        let val i = skipWs i in
          if i >= n then List.rev acc
          else
            let val c = sub i in
              if c = #"[" orelse c = #"(" then loop (i + 1) (TLBrack :: acc)
              else if c = #"]" orelse c = #")" then loop (i + 1) (TRBrack :: acc)
              else if c = #"," then loop (i + 1) (TComma :: acc)
              else if c = #"\"" then
                let val (tok, next) = readQuoted (i + 1) [] in loop next (tok :: acc) end
              else
                let val (tok, next) = readNumOrIdent i in
                  if next = i then failCrs "unexpected character in WKT"
                  else loop next (tok :: acc)
                end
            end
        end
    in
      loop 0 []
    end

  fun parseWktNode (depth, toks) =
    let
      val _ = L.checkDepth (L.defaults, depth)
    in
      case toks of
        TIdent kw :: TLBrack :: rest =>
          let
            fun parseArgs (TRBrack :: rem, acc) = (List.rev acc, rem)
              | parseArgs (TComma :: rem, acc) = parseArgs (rem, acc)
              | parseArgs (TString s :: rem, acc) = parseArgs (rem, WStr s :: acc)
              | parseArgs (TNum v :: rem, acc) = parseArgs (rem, WNum v :: acc)
              | parseArgs (ts as (TIdent _ :: TLBrack :: _), acc) =
                  let val (subNode, rem) = parseWktNode (depth + 1, ts) in
                    parseArgs (rem, WSub subNode :: acc)
                  end
              | parseArgs (TIdent s :: rem, acc) = parseArgs (rem, WStr s :: acc)
              | parseArgs _ = failCrs ("malformed WKT node inside " ^ kw)
            val (args, rem) = parseArgs (rest, [])
          in
            (WNode (Ascii.toUpper kw, args), rem)
          end
      | _ => failCrs "expected WKT keyword followed by '['"
    end

  fun parseWktRoot src =
    let
      val toks = tokenizeWkt src
      val (node, rem) = parseWktNode (1, toks)
    in
      case rem of
        [] => node
      | _ => failCrs "trailing tokens after WKT definition"
    end

  fun findSub (kw, args) =
    case List.find (fn WSub (WNode (k, _)) => Ascii.eqIgnoreCase (k, kw) | _ => false) args of
      SOME (WSub nd) => SOME nd
    | _ => NONE

  fun findSubs (kw, args) =
    List.mapPartial (fn WSub (nd as WNode (k, _)) =>
      if Ascii.eqIgnoreCase (k, kw) then SOME nd else NONE | _ => NONE) args

  fun firstStr args =
    case List.find (fn WStr _ => true | _ => false) args of
      SOME (WStr s) => SOME s
    | _ => NONE

  fun allNums args =
    List.mapPartial (fn WNum v => SOME v | _ => NONE) args

  fun extractAuthority args =
    let
      fun fromId (WNode (_, a)) =
        case a of
          WStr auth :: WNum c :: _ =>
            let
              val _ =
                if not (Real.isFinite c) orelse c < ~1.0e9 orelse c > 1.0e9 then
                  failCrs "authority code out of range"
                else ()
              val code = Real.round c handle Overflow => failCrs "authority code out of range"
            in
              SOME {authority = auth, code = code}
            end
        | WStr auth :: WStr c :: _ =>
            (case parseStrictInt c of SOME n => SOME {authority = auth, code = n} | NONE => NONE)
        | _ => NONE
    in
      case findSubs ("ID", args) @ findSubs ("AUTHORITY", args) of
        [] => NONE
      | xs => fromId (List.last xs)
    end

  fun extractUnitOpt (args, fallbackKind) =
    let
      fun fromUnitNode (WNode (kw, uargs)) =
        let
          val uname = Option.getOpt (firstStr uargs, "unit")
          val factor = case allNums uargs of v :: _ => v | [] => 1.0
          val kind =
            if Ascii.eqIgnoreCase (kw, "ANGLEUNIT") then Angular
            else if Ascii.eqIgnoreCase (kw, "LENGTHUNIT") then Linear
            else if Ascii.eqIgnoreCase (kw, "SCALEUNIT") then Scale
            else
              let val ln = normKey uname in
                if ln = "degree" orelse ln = "radian" orelse ln = "grad" orelse ln = "gon" then Angular
                else if ln = "unity" orelse ln = "partspermillion" then Scale
                else fallbackKind
              end
          val authCode = Option.map #code (extractAuthority uargs)
        in
          customUnit {name = uname, kind = kind, toBaseFactor = factor, epsg = authCode}
        end
    in
      case findSubs ("LENGTHUNIT", args) @ findSubs ("ANGLEUNIT", args) @
           findSubs ("SCALEUNIT", args) @ findSubs ("UNIT", args) of
        nd :: _ => SOME (fromUnitNode nd)
      | [] => NONE
    end

  fun extractUnit (args, fallback) =
    Option.getOpt (extractUnitOpt (args, #kind fallback), fallback)

  fun extractAxisOrTopUnit (args, fallback) =
    case extractUnitOpt (args, #kind fallback) of
      SOME u => u
    | NONE =>
        (case findSubs ("AXIS", args) of
           WNode (_, axArgs) :: _ => extractUnit (axArgs, fallback)
         | [] => fallback)

  fun parseAxisNode defaultUnit (WNode (_, args)) : axis =
    let
      val aname = Option.getOpt (firstStr args, "Axis")
      val strs = List.mapPartial (fn WStr s => SOME s | _ => NONE) args
      val dirStr =
        case strs of
          _ :: d :: _ => Ascii.toLower d
        | _ => "east"
      val dir =
        if dirStr = "east" orelse dirStr = "e" then East
        else if dirStr = "west" orelse dirStr = "w" then West
        else if dirStr = "north" orelse dirStr = "n" then North
        else if dirStr = "south" orelse dirStr = "s" then South
        else if dirStr = "up" then Up
        else if dirStr = "down" then Down
        else if dirStr = "geocentricx" then GeocentricX
        else if dirStr = "geocentricy" then GeocentricY
        else if dirStr = "geocentricz" then GeocentricZ
        else OtherAxis dirStr
      val abbr =
        case dir of
          East => "E" | West => "W" | North => "N" | South => "S"
        | Up => "h" | Down => "D" | GeocentricX => "X"
        | GeocentricY => "Y" | GeocentricZ => "Z" | OtherAxis s => s
      val u = extractUnit (args, defaultUnit)
    in
      {name = aname, abbreviation = abbr, direction = dir, unit = u}
    end

  fun inferAxisOrder (axes, isGeog, is3D) =
    case axes of
      [] => if isGeog then (if is3D then LatLonH else LatLon) else EastNorth
    | [a1, a2] =>
        (case (#direction a1, #direction a2) of
          (East, North) => if isGeog then LonLat else EastNorth
        | (North, East) => if isGeog then LatLon else NorthEast
        | _ => CustomAxes axes)
    | [a1, a2, a3] =>
        (case (#direction a1, #direction a2, #direction a3) of
          (East, North, Up) => if isGeog then LonLatH else EastNorthUp
        | (North, East, Up) => if isGeog then LatLonH else NorthEastUp
        | (GeocentricX, GeocentricY, GeocentricZ) => GeocentricXYZ
        | _ => CustomAxes axes)
    | _ => CustomAxes axes

  fun extractAxes (args, defaultUnit, isGeog, is3D) =
    let
      val direct = findSubs ("AXIS", args)
      val csAxes =
        case findSub ("CS", args) of
          SOME _ => direct
        | NONE => direct
      val parsed = List.map (parseAxisNode defaultUnit) csAxes
    in
      inferAxisOrder (parsed, isGeog, is3D)
    end

  fun extractEllipsoid args =
    let
      val ndOpt =
        case findSub ("ELLIPSOID", args) of
          SOME nd => SOME nd
        | NONE => findSub ("SPHEROID", args)
    in
      case ndOpt of
        SOME (WNode (_, eargs)) =>
          let
            val ename = Option.getOpt (firstStr eargs, "Custom")
            val nums = allNums eargs
          in
            case nums of
              a :: invF :: _ =>
                let val u = extractUnit (eargs, metre)
                in D.customEllipsoid {name = ename, a = a * #toBaseFactor u, invF = invF} end
            | _ => failCrs "ELLIPSOID requires semi-major axis and inverse flattening"
          end
      | NONE => D.wgs84
    end

  fun extractPrimeMeridian (args, _ : crs_unit) =
    let
      val ndOpt =
        case findSub ("PRIMEM", args) of
          SOME nd => SOME nd
        | NONE => findSub ("MERIDIAN", args)
    in
      case ndOpt of
        SOME (WNode (_, pargs)) =>
          let
            val pname = Option.getOpt (firstStr pargs, "Greenwich")
            val v = case allNums pargs of x :: _ => x | [] => 0.0
            val u = extractUnit (pargs, degree)
            val lonDeg = (v * #toBaseFactor u) / degToRad
            val code = Option.map #code (extractAuthority pargs)
          in
            {name = pname, lonDeg = lonDeg, epsg = code}
          end
      | NONE => greenwich
    end

  fun extractTowgs84 args =
    case findSub ("TOWGS84", args) of
      SOME (WNode (_, targs)) =>
        (case allNums targs of
          [dx, dy, dz] => Helmert3 {dx = dx, dy = dy, dz = dz}
        | [dx, dy, dz, rx, ry, rz, ds] =>
            if realClose (rx, 0.0) andalso realClose (ry, 0.0)
               andalso realClose (rz, 0.0) andalso realClose (ds, 0.0)
            then
              if realClose (dx, 0.0) andalso realClose (dy, 0.0) andalso realClose (dz, 0.0)
              then NoShift
              else Helmert3 {dx = dx, dy = dy, dz = dz}
            else Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
        | _ => failCrs "TOWGS84 requires 3 or 7 numeric parameters")
    | NONE => NoShift

  fun extractDatum (args, angUnit) : datum =
    let
      val dnodeOpt =
        case findSub ("DATUM", args) of
          SOME nd => SOME nd
        | NONE => findSub ("ENSEMBLE", args)
      val pm = extractPrimeMeridian (args, angUnit)
      val outerShift = extractTowgs84 args
    in
      case dnodeOpt of
        SOME (WNode (_, dargs)) =>
          let
            val dname = Option.getOpt (firstStr dargs, "Unknown")
            val ell = extractEllipsoid dargs
            val sh =
              case extractTowgs84 dargs of
                NoShift => outerShift
              | s => s
            val code = Option.map #code (extractAuthority dargs)
          in
            {name = dname, ellipsoid = ell, primeMeridian = pm,
             shift = sh, gridHint = NONE, epsg = code}
          end
      | NONE =>
          {name = "WGS 84", ellipsoid = extractEllipsoid args,
           primeMeridian = pm, shift = outerShift, gridHint = NONE, epsg = NONE}
    end

  fun applyParam (pname, v, pUnitOpt, linearUnit, angUnit, p : proj_params) : proj_params =
    let
      val k = normKey pname
      fun toDeg () =
        case pUnitOpt of
          SOME u => (v * #toBaseFactor u) / degToRad
        | NONE => (v * #toBaseFactor angUnit) / degToRad
      fun toMeters () =
        case pUnitOpt of
          SOME u => v * #toBaseFactor u
        | NONE => v * #toBaseFactor linearUnit
    in
      if k = "latitudeoforigin" orelse k = "latitudeofnaturalorigin"
         orelse k = "latitudeofcenter" orelse k = "latitudeofprojectioncenter"
         orelse k = "latitudeoffalseorigin"
      then
        {lat0Deg = toDeg (), lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "centralmeridian" orelse k = "longitudeoforigin"
              orelse k = "longitudeofnaturalorigin" orelse k = "longitudeofcenter"
              orelse k = "longitudeofprojectioncenter" orelse k = "longitudeoffalseorigin"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = toDeg (), lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "standardparallel1" orelse k = "latitudeof1ststandardparallel"
              orelse k = "latitudeofstandardparallel"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = toDeg (), lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "standardparallel2" orelse k = "latitudeof2ndstandardparallel"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = toDeg (),
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "scalefactor" orelse k = "scalefactoratnaturalorigin"
              orelse k = "scalefactoroninitialLine" orelse k = "scalefactoroninitialline"
              orelse k = "scalefactoratprojectioncenter"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = v, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "falseeasting" orelse k = "eastingatfalseorigin" orelse k = "eastingatprojectioncenter"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = toMeters (), y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "falsenorthing" orelse k = "northingatfalseorigin" orelse k = "northingatprojectioncenter"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = toMeters (), aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "azimuth" orelse k = "azimuthofinitialline"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = toDeg (),
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "rectifiedgridangle" orelse k = "anglefromrectifiedtoskewgrid"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = toDeg (), heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "satelliteheight"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = toMeters (),
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else p
    end

  fun extractMethod (mname : string, params : proj_params) =
    case projMethodFromName mname of
      NONE => failCrsDet ("unsupported projection method", mname)
    | SOME m =>
        let
          val nk = normKey mname
          val noUoff =
            if m = ObliqueMercator then
              nk = "hotineobliquemercatorvarianta"
              orelse nk = "hotineobliquemercatorazimuthnaturalorigin"
              orelse nk = "hotineobliquemercator"
              orelse #noUoff params
            else #noUoff params
          val south =
            (m = PolarStereographic andalso #lat0Deg params < 0.0)
            orelse #south params
        in
          (m, {
            lat0Deg = #lat0Deg params, lon0Deg = #lon0Deg params,
            lat1Deg = #lat1Deg params, lat2Deg = #lat2Deg params,
            k0 = #k0 params, x0 = #x0 params, y0 = #y0 params,
            aziDeg = #aziDeg params, rectifiedGridAngleDeg = #rectifiedGridAngleDeg params,
            heightMeters = #heightMeters params, south = south, zone = #zone params,
            noUoff = noUoff, sweep = #sweep params
          })
        end

  fun nodeToCrs (WNode (kw, args)) : t =
    let
      val cname = Option.getOpt (firstStr args, "Unnamed CRS")
      val auth = extractAuthority args
      val scopeStr =
        case findSub ("SCOPE", args) of
          SOME (WNode (_, a)) => firstStr a
        | NONE =>
            (case findSub ("USAGE", args) of
              SOME (WNode (_, uargs)) =>
                (case findSub ("SCOPE", uargs) of SOME (WNode (_, sa)) => firstStr sa | NONE => NONE)
            | NONE => NONE)
      val areaVal =
        let
          fun fromUsage uargs =
            case (findSub ("AREA", uargs), findSub ("BBOX", uargs)) of
              (SOME (WNode (_, aa)), SOME (WNode (_, ba))) =>
                (case allNums ba of
                  [s, w, n, e] => SOME {
                    name = Option.getOpt (firstStr aa, ""),
                    westLonDeg = w, southLatDeg = s, eastLonDeg = e, northLatDeg = n
                  }
                | _ => NONE)
            | _ => NONE
        in
          case findSub ("USAGE", args) of
            SOME (WNode (_, uargs)) => fromUsage uargs
          | NONE => fromUsage args
        end
    in
      if kw = "BOUNDCRS" then
        let
          val src =
            case findSub ("SOURCECRS", args) of
              SOME (WNode (_, WSub inner :: _)) => nodeToCrs inner
            | _ => failCrs "BOUNDCRS missing SOURCECRS"
          val shift =
            case findSub ("ABRIDGEDTRANSFORMATION", args) of
              SOME (WNode (_, targs)) =>
                let
                  val mname =
                    case findSub ("METHOD", targs) of
                      SOME (WNode (_, ma)) => Option.getOpt (firstStr ma, "")
                    | NONE => ""
                  val isCoordFrame = String.isSubstring "coordinateframe" (normKey mname)
                  val rotSign = if isCoordFrame then ~1.0 else 1.0
                  val pnodes = findSubs ("PARAMETER", targs)
                  fun getP k =
                    List.find (fn WNode (_, pa) =>
                      case firstStr pa of SOME s => normKey s = k | NONE => false) pnodes
                  fun linOf k =
                    case getP k of
                      SOME (WNode (_, pa)) =>
                        let
                          val v = case allNums pa of x :: _ => x | [] => 0.0
                          val u = extractUnit (pa, metre)
                        in v * #toBaseFactor u end
                    | NONE => 0.0
                  fun rotArcSecOf k =
                    case getP k of
                      SOME (WNode (_, pa)) =>
                        let
                          val v = case allNums pa of x :: _ => x | [] => 0.0
                        in
                          case extractUnitOpt (pa, Angular) of
                            SOME u => v * #toBaseFactor u / arcsecToRad
                          | NONE => v
                        end
                    | NONE => 0.0
                  fun scalePpmOf k =
                    case getP k of
                      SOME (WNode (_, pa)) =>
                        let
                          val v = case allNums pa of x :: _ => x | [] => 0.0
                        in
                          case extractUnitOpt (pa, Scale) of
                            SOME u => v * #toBaseFactor u * 1.0e6
                          | NONE => v
                        end
                    | NONE => 0.0
                  val dx = linOf "xaxis" + linOf "xaxistranslation"
                  val dy = linOf "yaxis" + linOf "yaxistranslation"
                  val dz = linOf "zaxis" + linOf "zaxistranslation"
                  val rx = rotSign * rotArcSecOf "xaxisrotation"
                  val ry = rotSign * rotArcSecOf "yaxisrotation"
                  val rz = rotSign * rotArcSecOf "zaxisrotation"
                  val ds = scalePpmOf "scaledifference"
                in
                  if not (realClose (rx, 0.0)) orelse not (realClose (ry, 0.0))
                     orelse not (realClose (rz, 0.0)) orelse not (realClose (ds, 0.0))
                  then Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
                  else if not (realClose (dx, 0.0)) orelse not (realClose (dy, 0.0))
                          orelse not (realClose (dz, 0.0))
                  then Helmert3 {dx = dx, dy = dy, dz = dz}
                  else NoShift
                end
            | NONE => NoShift
        in
          withShift shift src
        end
      else if kw = "GEOGCRS" orelse kw = "GEODCRS" orelse kw = "BASEGEOGCRS"
              orelse kw = "BASEGEODCRS" orelse kw = "GEOGCS"
      then
        let
          val axesNodes = findSubs ("AXIS", args)
          val isCartesianCs =
            (case findSub ("CS", args) of
               SOME (WNode (_, csArgs)) =>
                 (case firstStr csArgs of
                    SOME csType => Ascii.eqIgnoreCase (csType, "Cartesian")
                  | NONE => false)
             | NONE => false)
            orelse
            (case axesNodes of
               nd :: _ => #direction (parseAxisNode metre nd) = GeocentricX
             | [] => false)
        in
          if isCartesianCs then
            let
              val u = extractAxisOrTopUnit (args, metre)
              val d = extractDatum (args, degree)
            in
              make {name = cname, kind = Geocentric {datum = d, unit = u, axisOrder = GeocentricXYZ},
                    authority = auth, scope = scopeStr, area = areaVal}
            end
          else
            let
              val u = extractAxisOrTopUnit (args, degree)
              val d = extractDatum (args, u)
              val is3d = List.length axesNodes >= 3
              val ord = extractAxes (args, u, true, is3d)
              val zu =
                case axesNodes of
                  _ :: _ :: WNode (_, a3Args) :: _ => extractUnit (a3Args, metre)
                | _ => metre
            in
              if is3d then
                make {name = cname, kind = Geographic3D {datum = d, unit = u, zUnit = zu, axisOrder = ord},
                      authority = auth, scope = scopeStr, area = areaVal}
              else
                make {name = cname, kind = Geographic2D {datum = d, unit = u, axisOrder = ord},
                      authority = auth, scope = scopeStr, area = areaVal}
            end
        end
      else if kw = "GEOCCS" then
        let
          val u = extractAxisOrTopUnit (args, metre)
          val d = extractDatum (args, degree)
        in
          make {name = cname, kind = Geocentric {datum = d, unit = u, axisOrder = GeocentricXYZ},
                authority = auth, scope = scopeStr, area = areaVal}
        end
      else if kw = "PROJCRS" orelse kw = "PROJCS" then
        let
          val u = extractAxisOrTopUnit (args, metre)
          val (baseDatum, baseAngUnit) =
            case findSub ("BASEGEOGCRS", args) of
              SOME nd =>
                let val gc = nodeToCrs nd in
                  (Option.getOpt (datum gc, wgs84Datum), unit gc)
                end
            | NONE =>
                (case findSub ("GEOGCS", args) of
                  SOME nd =>
                    let val gc = nodeToCrs nd in
                      (Option.getOpt (datum gc, wgs84Datum), unit gc)
                    end
                | NONE => (wgs84Datum, degree))
          val (mname, pnodes) =
            case findSub ("CONVERSION", args) of
              SOME (WNode (_, cargs)) =>
                let
                  val m =
                    case findSub ("METHOD", cargs) of
                      SOME (WNode (_, ma)) => Option.getOpt (firstStr ma, "")
                    | NONE => ""
                in
                  (m, findSubs ("PARAMETER", cargs))
                end
            | NONE =>
                let
                  val m =
                    case findSub ("PROJECTION", args) of
                      SOME (WNode (_, ma)) => Option.getOpt (firstStr ma, "")
                    | NONE => ""
                in
                  (m, findSubs ("PARAMETER", args))
                end
          fun foldParam (WNode (_, pa), acc) =
            let
              val pname = Option.getOpt (firstStr pa, "")
              val v = case allNums pa of x :: _ => x | [] => 0.0
              val puOpt =
                case findSubs ("LENGTHUNIT", pa) @ findSubs ("ANGLEUNIT", pa) @
                     findSubs ("SCALEUNIT", pa) @ findSubs ("UNIT", pa) of
                  [] => NONE
                | _ => SOME (extractUnit (pa, metre))
            in
              applyParam (pname, v, puOpt, u, baseAngUnit, acc)
            end
          val params0 = List.foldl foldParam defaultProjParams pnodes
          val (meth, params) = extractMethod (mname, params0)
          val ord = extractAxes (args, u, false, false)
        in
          make {
            name = cname,
            kind = Projected {baseCrs = baseDatum, method = meth, params = params, unit = u, axisOrder = ord},
            authority = auth, scope = scopeStr, area = areaVal
          }
        end
      else if kw = "VERTCRS" orelse kw = "VERT_CS" then
        let
          val u = extractAxisOrTopUnit (args, metre)
          val dname =
            case findSub ("VDATUM", args) of
              SOME (WNode (_, da)) => Option.getOpt (firstStr da, "Vertical Datum")
            | NONE =>
                (case findSub ("VERT_DATUM", args) of
                  SOME (WNode (_, da)) => Option.getOpt (firstStr da, "Vertical Datum")
                | NONE => "Vertical Datum")
        in
          make {name = cname, kind = Vertical {datumName = dname, unit = u, axisOrder = EastNorthUp, geoidModel = NONE},
                authority = auth, scope = scopeStr, area = areaVal}
        end
      else if kw = "ENGCRS" orelse kw = "LOCAL_CS" then
        let
          val u = extractAxisOrTopUnit (args, metre)
          val dname =
            case findSub ("EDATUM", args) of
              SOME (WNode (_, da)) => Option.getOpt (firstStr da, "Engineering Datum")
            | NONE =>
                (case findSub ("LOCAL_DATUM", args) of
                  SOME (WNode (_, da)) => Option.getOpt (firstStr da, "Engineering Datum")
                | NONE => "Engineering Datum")
        in
          make {name = cname, kind = Engineering {datumName = dname, unit = u, axisOrder = EastNorth},
                authority = auth, scope = scopeStr, area = areaVal}
        end
      else if kw = "COMPOUNDCRS" orelse kw = "COMPD_CS" then
        let
          val subs = List.mapPartial (fn WSub nd => SOME nd | _ => NONE) args
        in
          case subs of
            hNd :: vNd :: _ =>
              make {
                name = cname,
                kind = Compound {horizontal = nodeToCrs hNd, vertical = nodeToCrs vNd},
                authority = auth, scope = scopeStr, area = areaVal
              }
          | _ => failCrs "COMPOUNDCRS requires horizontal and vertical sub-CRSs"
        end
      else
        failCrsDet ("unsupported WKT CRS keyword", kw)
    end

  fun fromWkt2 src = nodeToCrs (parseWktRoot src)
  fun fromWkt1 src = nodeToCrs (parseWktRoot src)

  (* ---- WKT2 and WKT1 serialization ---- *)

  fun dirStr d =
    case d of
      East => "east" | West => "west" | North => "north" | South => "south"
    | Up => "up" | Down => "down" | GeocentricX => "geocentricX"
    | GeocentricY => "geocentricY" | GeocentricZ => "geocentricZ"
    | OtherAxis s => s

  fun wkt2Unit (u : crs_unit) =
    let
      val kw =
        case #kind u of
          Linear => "LENGTHUNIT"
        | Angular => "ANGLEUNIT"
        | Scale => "SCALEUNIT"
      val auth =
        case #epsg u of
          SOME c => ",ID[\"EPSG\"," ^ Int.toString c ^ "]"
        | NONE => ""
    in
      kw ^ "[" ^ quoteWkt (#name u) ^ "," ^ fmtNum (#toBaseFactor u) ^ auth ^ "]"
    end

  fun wkt1Unit (u : crs_unit) =
    let
      val auth =
        case #epsg u of
          SOME c => ",AUTHORITY[\"EPSG\",\"" ^ Int.toString c ^ "\"]"
        | NONE => ""
    in
      "UNIT[" ^ quoteWkt (#name u) ^ "," ^ fmtNum (#toBaseFactor u) ^ auth ^ "]"
    end

  fun wkt2Auth (SOME {authority = a, code}) =
        ",ID[" ^ quoteWkt a ^ "," ^ Int.toString code ^ "]"
    | wkt2Auth NONE = ""

  fun wkt1Auth (SOME {authority = a, code}) =
        ",AUTHORITY[" ^ quoteWkt a ^ "," ^ quoteWkt (Int.toString code) ^ "]"
    | wkt1Auth NONE = ""

  fun wkt2Ellipsoid (e : D.ellipsoid) =
    "ELLIPSOID[" ^ quoteWkt (#name e) ^ "," ^ fmtNum (#a e) ^ "," ^ fmtNum (#invF e) ^ ",LENGTHUNIT[\"metre\",1]]"

  fun wkt1Spheroid (e : D.ellipsoid) =
    "SPHEROID[" ^ quoteWkt (#name e) ^ "," ^ fmtNum (#a e) ^ "," ^ fmtNum (#invF e) ^ "]"

  fun wkt2Datum (d : datum) =
    let
      val auth = case #epsg d of SOME c => ",ID[\"EPSG\"," ^ Int.toString c ^ "]" | NONE => ""
      val pm = #primeMeridian d
      val pmStr =
        if realClose (#lonDeg pm, 0.0) then ""
        else ",PRIMEM[" ^ quoteWkt (#name pm) ^ "," ^ fmtNum (#lonDeg pm) ^ ",ANGLEUNIT[\"degree\",0.0174532925199433]]"
    in
      "DATUM[" ^ quoteWkt (#name d) ^ "," ^ wkt2Ellipsoid (#ellipsoid d) ^ auth ^ "]" ^ pmStr
    end

  fun wkt1Towgs84 NoShift = ""
    | wkt1Towgs84 (Helmert3 {dx, dy, dz}) =
        ",TOWGS84[" ^ fmtNum dx ^ "," ^ fmtNum dy ^ "," ^ fmtNum dz ^ ",0,0,0,0]"
    | wkt1Towgs84 (Helmert7 {dx, dy, dz, rx, ry, rz, ds}) =
        ",TOWGS84[" ^ String.concatWith "," (List.map fmtNum [dx, dy, dz, rx, ry, rz, ds]) ^ "]"
    | wkt1Towgs84 (Helmert14 {dx, dy, dz, rx, ry, rz, ds, ...}) =
        ",TOWGS84[" ^ String.concatWith "," (List.map fmtNum [dx, dy, dz, rx, ry, rz, ds]) ^ "]"
    | wkt1Towgs84 (GridShift _) = ""

  fun wkt1Datum (d : datum) =
    let
      val auth = case #epsg d of SOME c => ",AUTHORITY[\"EPSG\",\"" ^ Int.toString c ^ "\"]" | NONE => ""
      val pm = #primeMeridian d
    in
      "DATUM[" ^ quoteWkt (#name d) ^ "," ^ wkt1Spheroid (#ellipsoid d) ^ wkt1Towgs84 (#shift d) ^ auth ^ "]," ^
      "PRIMEM[" ^ quoteWkt (#name pm) ^ "," ^ fmtNum (#lonDeg pm) ^ "]"
    end

  fun wkt2Axes (ord, u, csKind) =
    let
      val axes = axisOrderAxes (ord, u)
      val n = List.length axes
      fun oneAxis (idx, ax : axis) =
        "AXIS[" ^ quoteWkt (#name ax) ^ "," ^ dirStr (#direction ax) ^
        ",ORDER[" ^ Int.toString idx ^ "]," ^ wkt2Unit (#unit ax) ^ "]"
      val indexed = List.tabulate (n, fn i => oneAxis (i + 1, List.nth (axes, i)))
    in
      "CS[" ^ csKind ^ "," ^ Int.toString n ^ "]," ^ String.concatWith "," indexed
    end

  fun wkt1MethodName (m, p : proj_params) =
    case m of
      TransverseMercator => "Transverse_Mercator"
    | Mercator => "Mercator_1SP"
    | WebMercator => "Popular_Visualisation_Pseudo_Mercator"
    | LambertConformalConic => "Lambert_Conformal_Conic_2SP"
    | AlbersEqualArea => "Albers_Conic_Equal_Area"
    | Stereographic => "Stereographic"
    | ObliqueStereographic => "Oblique_Stereographic"
    | PolarStereographic => "Polar_Stereographic"
    | LambertAzimuthalEqualArea => "Lambert_Azimuthal_Equal_Area"
    | CylindricalEqualArea => "Cylindrical_Equal_Area"
    | ObliqueMercator =>
        if #noUoff p then "Hotine_Oblique_Mercator"
        else "Hotine_Oblique_Mercator_Azimuth_Center"
    | SwissObliqueMercator => "Swiss_Oblique_Cylindrical"
    | CassiniSoldner => "Cassini_Soldner"
    | Polyconic => "Polyconic"
    | EquidistantConic => "Equidistant_Conic"
    | Krovak => "Krovak"
    | Sinusoidal => "Sinusoidal"
    | Equirectangular => "Equirectangular"
    | EqualEarth => "Equal_Earth"
    | NaturalEarth => "Natural_Earth"
    | Robinson => "Robinson"
    | WinkelTripel => "Winkel_Tripel"
    | Mollweide => "Mollweide"
    | EckertIV => "Eckert_IV"
    | EckertVI => "Eckert_VI"
    | WagnerIV => "Wagner_IV"
    | WagnerVII => "Wagner_VII"
    | Hammer => "Hammer"
    | Aitoff => "Aitoff"
    | KavrayskiyVII => "Kavrayskiy_VII"
    | Bonne => "Bonne"
    | VanDerGrinten => "VanDerGrinten"
    | Orthographic => "Orthographic"
    | Gnomonic => "Gnomonic"
    | AzimuthalEquidistant => "Azimuthal_Equidistant"
    | VerticalPerspective => "Vertical_Perspective"
    | Geostationary => "Geostationary_Satellite"
    | GallPeters => "Gall_Peters"
    | Behrmann => "Behrmann"
    | GoodeHomolosine => "Goode_Homolosine"

  fun wkt2MethodName (m, p : proj_params) =
    case m of
      TransverseMercator => "Transverse Mercator"
    | Mercator => "Mercator (variant A)"
    | WebMercator => "Popular Visualisation Pseudo Mercator"
    | LambertConformalConic => "Lambert Conic Conformal (2SP)"
    | AlbersEqualArea => "Albers Equal Area"
    | Stereographic => "Stereographic"
    | ObliqueStereographic => "Oblique Stereographic"
    | PolarStereographic => "Polar Stereographic (variant A)"
    | LambertAzimuthalEqualArea => "Lambert Azimuthal Equal Area"
    | CylindricalEqualArea => "Lambert Cylindrical Equal Area"
    | ObliqueMercator =>
        if #noUoff p then "Hotine Oblique Mercator (variant A)"
        else "Hotine Oblique Mercator (variant B)"
    | SwissObliqueMercator => "Swiss Oblique Cylindrical"
    | _ => wkt1MethodName (m, p)

  fun wkt2Params (p : proj_params) =
    let
      fun ang (k, v) = "PARAMETER[" ^ quoteWkt k ^ "," ^ fmtNum v ^ ",ANGLEUNIT[\"degree\",0.0174532925199433]]"
      fun lin (k, v) = "PARAMETER[" ^ quoteWkt k ^ "," ^ fmtNum v ^ ",LENGTHUNIT[\"metre\",1]]"
      fun scl (k, v) = "PARAMETER[" ^ quoteWkt k ^ "," ^ fmtNum v ^ ",SCALEUNIT[\"unity\",1]]"
      val base = [
        ang ("Latitude of natural origin", #lat0Deg p),
        ang ("Longitude of natural origin", #lon0Deg p),
        scl ("Scale factor at natural origin", #k0 p),
        lin ("False easting", #x0 p),
        lin ("False northing", #y0 p)
      ]
      val extra1 =
        if realClose (#lat1Deg p, 0.0) andalso realClose (#lat2Deg p, 0.0) then []
        else [ang ("Latitude of 1st standard parallel", #lat1Deg p),
              ang ("Latitude of 2nd standard parallel", #lat2Deg p)]
      val extra2 =
        if realClose (#aziDeg p, 0.0) then []
        else [ang ("Azimuth of initial line", #aziDeg p),
              ang ("Angle from Rectified to Skew Grid", #rectifiedGridAngleDeg p)]
      val extra3 =
        if realClose (#heightMeters p, 0.0) then []
        else [lin ("Satellite height", #heightMeters p)]
    in
      String.concatWith "," (base @ extra1 @ extra2 @ extra3)
    end

  fun wkt1Params (p : proj_params, u : crs_unit) =
    let
      val f = #toBaseFactor u
      fun param (k, v) = "PARAMETER[" ^ quoteWkt k ^ "," ^ fmtNum v ^ "]"
      val base = [
        param ("latitude_of_origin", #lat0Deg p),
        param ("central_meridian", #lon0Deg p),
        param ("scale_factor", #k0 p),
        param ("false_easting", #x0 p / f),
        param ("false_northing", #y0 p / f)
      ]
      val extra1 =
        if realClose (#lat1Deg p, 0.0) andalso realClose (#lat2Deg p, 0.0) then []
        else [param ("standard_parallel_1", #lat1Deg p),
              param ("standard_parallel_2", #lat2Deg p)]
      val extra2 =
        if realClose (#aziDeg p, 0.0) then []
        else [param ("azimuth", #aziDeg p),
              param ("rectified_grid_angle", #rectifiedGridAngleDeg p)]
      val extra3 =
        if realClose (#heightMeters p, 0.0) then []
        else [param ("satellite_height", #heightMeters p)]
    in
      String.concatWith "," (base @ extra1 @ extra2 @ extra3)
    end

  fun wrapBoundWkt2 (crsStr, d : datum) =
    case #shift d of
      NoShift => crsStr
    | Helmert3 {dx, dy, dz} =>
        "BOUNDCRS[SOURCECRS[" ^ crsStr ^ "],TARGETCRS[GEOGCRS[\"WGS 84\",DATUM[\"World Geodetic System 1984\",ELLIPSOID[\"WGS 84\",6378137,298.257223563,LENGTHUNIT[\"metre\",1]]],CS[ellipsoidal,2],AXIS[\"latitude\",north],AXIS[\"longitude\",east],ANGLEUNIT[\"degree\",0.0174532925199433],ID[\"EPSG\",4326]]]," ^
        "ABRIDGEDTRANSFORMATION[\"Transformation to WGS 84\",METHOD[\"Geocentric translations (geog2D domain)\"]," ^
        "PARAMETER[\"X-axis translation\"," ^ fmtNum dx ^ ",LENGTHUNIT[\"metre\",1]]," ^
        "PARAMETER[\"Y-axis translation\"," ^ fmtNum dy ^ ",LENGTHUNIT[\"metre\",1]]," ^
        "PARAMETER[\"Z-axis translation\"," ^ fmtNum dz ^ ",LENGTHUNIT[\"metre\",1]]]]"
    | Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
        "BOUNDCRS[SOURCECRS[" ^ crsStr ^ "],TARGETCRS[GEOGCRS[\"WGS 84\",DATUM[\"World Geodetic System 1984\",ELLIPSOID[\"WGS 84\",6378137,298.257223563,LENGTHUNIT[\"metre\",1]]],CS[ellipsoidal,2],AXIS[\"latitude\",north],AXIS[\"longitude\",east],ANGLEUNIT[\"degree\",0.0174532925199433],ID[\"EPSG\",4326]]]," ^
        "ABRIDGEDTRANSFORMATION[\"Transformation to WGS 84\",METHOD[\"Position Vector transformation (geog2D domain)\"]," ^
        "PARAMETER[\"X-axis translation\"," ^ fmtNum dx ^ ",LENGTHUNIT[\"metre\",1]]," ^
        "PARAMETER[\"Y-axis translation\"," ^ fmtNum dy ^ ",LENGTHUNIT[\"metre\",1]]," ^
        "PARAMETER[\"Z-axis translation\"," ^ fmtNum dz ^ ",LENGTHUNIT[\"metre\",1]]," ^
        "PARAMETER[\"X-axis rotation\"," ^ fmtNum rx ^ ",ANGLEUNIT[\"arc-second\",4.84813681109536e-6]]," ^
        "PARAMETER[\"Y-axis rotation\"," ^ fmtNum ry ^ ",ANGLEUNIT[\"arc-second\",4.84813681109536e-6]]," ^
        "PARAMETER[\"Z-axis rotation\"," ^ fmtNum rz ^ ",ANGLEUNIT[\"arc-second\",4.84813681109536e-6]]," ^
        "PARAMETER[\"Scale difference\"," ^ fmtNum ds ^ ",SCALEUNIT[\"parts per million\",1e-6]]]]"
    | Helmert14 {dx, dy, dz, rx, ry, rz, ds, ...} =>
        wrapBoundWkt2 (crsStr, setDatumShift (Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}) d)
    | GridShift _ => crsStr

  fun toWkt2 crs =
    case kind crs of
      Geographic2D {datum = d, unit = u, axisOrder = ord} =>
        wrapBoundWkt2 ("GEOGCRS[" ^ quoteWkt (name crs) ^ "," ^ wkt2Datum d ^ "," ^
          wkt2Axes (ord, u, "ellipsoidal") ^ wkt2Auth (authority crs) ^ "]", d)
    | Geographic3D {datum = d, unit = u, axisOrder = ord, ...} =>
        wrapBoundWkt2 ("GEOGCRS[" ^ quoteWkt (name crs) ^ "," ^ wkt2Datum d ^ "," ^
          wkt2Axes (ord, u, "ellipsoidal") ^ wkt2Auth (authority crs) ^ "]", d)
    | Geocentric {datum = d, unit = u, axisOrder = ord} =>
        "GEODCRS[" ^ quoteWkt (name crs) ^ "," ^ wkt2Datum d ^ "," ^
        wkt2Axes (ord, u, "Cartesian") ^ wkt2Auth (authority crs) ^ "]"
    | Projected {baseCrs = d, method, params, unit = u, axisOrder = ord} =>
        let
          val baseStr =
            "BASEGEOGCRS[" ^ quoteWkt (#name d) ^ "," ^ wkt2Datum d ^ "]"
          val convStr =
            "CONVERSION[\"Projection\",METHOD[" ^ quoteWkt (wkt2MethodName (method, params)) ^ "]," ^
            wkt2Params params ^ "]"
          val pstr =
            "PROJCRS[" ^ quoteWkt (name crs) ^ "," ^ baseStr ^ "," ^ convStr ^ "," ^
            wkt2Axes (ord, u, "Cartesian") ^ wkt2Auth (authority crs) ^ "]"
        in
          wrapBoundWkt2 (pstr, d)
        end
    | Vertical {datumName, unit = u, ...} =>
        "VERTCRS[" ^ quoteWkt (name crs) ^ ",VDATUM[" ^ quoteWkt datumName ^ "]," ^
        "CS[vertical,1],AXIS[\"gravity-related height (H)\",up," ^ wkt2Unit u ^ "]" ^
        wkt2Auth (authority crs) ^ "]"
    | Engineering {datumName, unit = u, axisOrder = ord} =>
        "ENGCRS[" ^ quoteWkt (name crs) ^ ",EDATUM[" ^ quoteWkt datumName ^ "]," ^
        wkt2Axes (ord, u, "Cartesian") ^ wkt2Auth (authority crs) ^ "]"
    | Compound {horizontal, vertical} =>
        "COMPOUNDCRS[" ^ quoteWkt (name crs) ^ "," ^ toWkt2 horizontal ^ "," ^
        toWkt2 vertical ^ wkt2Auth (authority crs) ^ "]"

  fun wkt1AxesPart (ord, u, defaultOrd) =
    if sameAxisOrder (ord, defaultOrd) then ""
    else
      let
        val axes = axisOrderAxes (ord, u)
        fun oneAxis (ax : axis) =
          "AXIS[" ^ quoteWkt (#name ax) ^ "," ^ Ascii.toUpper (dirStr (#direction ax)) ^ "]"
      in
        "," ^ String.concatWith "," (List.map oneAxis axes)
      end

  fun toWkt1 crs =
    case kind crs of
      Geographic2D {datum = d, unit = u, axisOrder = ord} =>
        "GEOGCS[" ^ quoteWkt (name crs) ^ "," ^ wkt1Datum d ^ "," ^
        wkt1Unit u ^ wkt1AxesPart (ord, u, LatLon) ^ wkt1Auth (authority crs) ^ "]"
    | Geographic3D {datum = d, unit = u, axisOrder = ord, ...} =>
        "GEOGCS[" ^ quoteWkt (name crs) ^ "," ^ wkt1Datum d ^ "," ^
        wkt1Unit u ^ wkt1AxesPart (ord, u, LatLon) ^ wkt1Auth (authority crs) ^ "]"
    | Geocentric {datum = d, unit = u, ...} =>
        "GEOCCS[" ^ quoteWkt (name crs) ^ "," ^ wkt1Datum d ^ "," ^
        wkt1Unit u ^ wkt1Auth (authority crs) ^ "]"
    | Projected {baseCrs = d, method, params, unit = u, axisOrder = ord} =>
        "PROJCS[" ^ quoteWkt (name crs) ^ "," ^
        "GEOGCS[" ^ quoteWkt (#name d) ^ "," ^ wkt1Datum d ^ "," ^ wkt1Unit degree ^ "]," ^
        "PROJECTION[" ^ quoteWkt (wkt1MethodName (method, params)) ^ "]," ^
        wkt1Params (params, u) ^ "," ^ wkt1Unit u ^ wkt1AxesPart (ord, u, EastNorth) ^
        wkt1Auth (authority crs) ^ "]"
    | Vertical {datumName, unit = u, ...} =>
        "VERT_CS[" ^ quoteWkt (name crs) ^ ",VERT_DATUM[" ^ quoteWkt datumName ^ ",2005]," ^
        wkt1Unit u ^ wkt1Auth (authority crs) ^ "]"
    | Engineering {datumName, unit = u, ...} =>
        "LOCAL_CS[" ^ quoteWkt (name crs) ^ ",LOCAL_DATUM[" ^ quoteWkt datumName ^ ",0]," ^
        wkt1Unit u ^ wkt1Auth (authority crs) ^ "]"
    | Compound {horizontal, vertical} =>
        "COMPD_CS[" ^ quoteWkt (name crs) ^ "," ^ toWkt1 horizontal ^ "," ^
        toWkt1 vertical ^ wkt1Auth (authority crs) ^ "]"

  (* ---- +proj= string parser and emitter ---- *)

  fun lookupEllps name =
    case Ascii.toLower name of
      "wgs84" => D.wgs84
    | "grs80" => D.grs80
    | "clrk66" => D.clarke1866
    | "bessel" => D.bessel1841
    | "airy" => D.airy1830
    | "intl" => D.intl1924
    | "krass" => D.krassowsky1940
    | "evrst30" => D.everest1830
    | "sphere" => D.sphere
    | "wgs72" => Epsg.ellWgs72
    | "clrk80ign" => Epsg.ellClarke1880Ign
    | _ => failCrsDet ("unknown PROJ ellipsoid", name)

  fun lookupProjDatum name =
    case Ascii.toLower name of
      "wgs84" => wgs84Datum
    | "etrs89" => etrs89Datum
    | "nad83" => nad83Datum
    | "nad27" => nad27Datum
    | "osgb36" => osgb36Datum
    | "potsdam" => dhdnDatum
    | "carthage" => ntfDatum
    | _ => failCrsDet ("unknown PROJ datum", name)

  fun lookupProjPm name =
    case Ascii.toLower name of
      "greenwich" => greenwich
    | "paris" => paris
    | "ferro" => ferro
    | "rome" => rome
    | "madrid" => madrid
    | "lisbon" => lisbon
    | "stockholm" => stockholm
    | _ =>
        (case parseRealStr name of
          SOME lon => {name = "custom", lonDeg = lon, epsg = NONE}
        | NONE => failCrsDet ("unknown PROJ prime meridian", name))

  fun lookupProjUnit name =
    case Ascii.toLower name of
      "m" => metre
    | "meter" => metre
    | "metre" => metre
    | "km" => kilometre
    | "ft" => foot
    | "us-ft" => usSurveyFoot
    | "deg" => degree
    | "rad" => radian
    | "grad" => grad
    | _ => failCrsDet ("unknown PROJ unit", name)

  fun parseDmsOrReal s =
    case parseRealStr s of
      SOME v => v
    | NONE =>
        let
          val t = Ascii.trim s
          val n = String.size t
          val _ = if n = 0 then failCrs "empty numeric value in PROJ string" else ()
          val (leadSign, body0) =
            if String.sub (t, 0) = #"-" then (~1.0, String.extract (t, 1, NONE))
            else if String.sub (t, 0) = #"+" then (1.0, String.extract (t, 1, NONE))
            else (1.0, t)
          val n0 = String.size body0
          val _ = if n0 = 0 then failCrsDet ("invalid DMS value in PROJ", s) else ()
          val last = Ascii.toUpperChar (String.sub (body0, n0 - 1))
          val (hemiSign, body) =
            if last = #"S" orelse last = #"W" then (~1.0, String.substring (body0, 0, n0 - 1))
            else if last = #"N" orelse last = #"E" then (1.0, String.substring (body0, 0, n0 - 1))
            else (1.0, body0)
          val sign = leadSign * hemiSign
          val parts = String.tokens (fn c => c = #"d" orelse c = #"'" orelse c = #"\"") body
          val vals = List.map (fn p =>
            case parseRealStr p of
              SOME v => if v < 0.0 then failCrsDet ("negative DMS component in PROJ", s) else v
            | NONE => failCrsDet ("bad angle in PROJ", s)) parts
        in
          case vals of
            [d] => sign * d
          | [d, m] => sign * (d + m / 60.0)
          | [d, m, sec] => sign * (d + m / 60.0 + sec / 3600.0)
          | _ => failCrsDet ("invalid DMS value in PROJ", s)
        end

  fun fromProjString src =
    let
      val _ = L.checkInputBytes (L.defaults, IntInf.fromInt (String.size src))
      val trimmed = Ascii.trim src
      val _ = if trimmed = "" then failCrs "empty PROJ string" else ()
      val toks = String.tokens Ascii.isSpace trimmed
      fun splitKv tok =
        let
          val s = if String.isPrefix "+" tok then String.extract (tok, 1, NONE) else tok
        in
          case CharVector.findi (fn (_, c) => c = #"=") s of
            SOME (idx, _) =>
              (Ascii.toLower (String.substring (s, 0, idx)),
               SOME (String.extract (s, idx + 1, NONE)))
          | NONE => (Ascii.toLower s, NONE)
        end
      val kvs = List.map splitKv toks
      fun get k =
        case List.find (fn (key, _) => key = k) kvs of
          SOME (_, v) => v
        | NONE => NONE
      fun hasFlag k = List.exists (fn (key, _) => key = k) kvs
    in
      case get "init" of
        SOME iv =>
          if Ascii.startsWith {prefix = "epsg:", text = Ascii.toLower iv} then
            (case parseStrictInt (String.extract (iv, 5, NONE)) of
              SOME code => fromEpsg code
            | NONE => failCrsDet ("invalid +init code", iv))
          else failCrsDet ("unsupported +init target", iv)
      | NONE =>
          let
            val projName =
              case get "proj" of
                SOME p => Ascii.toLower p
              | NONE => failCrs "PROJ string missing +proj="
            val baseDatum0 =
              case get "datum" of
                SOME d => lookupProjDatum d
              | NONE => wgs84Datum
            val ell =
              case get "ellps" of
                SOME e => lookupEllps e
              | NONE =>
                  (case get "r" of
                    SOME rStr =>
                      D.customEllipsoid {name = "Sphere", a = parseDmsOrReal rStr, invF = 0.0}
                  | NONE =>
                      (case get "a" of
                        SOME aStr =>
                          let
                            val a = parseDmsOrReal aStr
                            val invF =
                              case get "rf" of
                                SOME rfStr => parseDmsOrReal rfStr
                              | NONE =>
                                  (case get "f" of
                                    SOME fStr =>
                                      let val fv = parseDmsOrReal fStr in
                                        if realClose (fv, 0.0) then 0.0 else 1.0 / fv
                                      end
                                  | NONE =>
                                      (case get "b" of
                                        SOME bStr =>
                                          let val b = parseDmsOrReal bStr in
                                            if realClose (a, b) then 0.0 else a / (a - b)
                                          end
                                      | NONE => #invF (#ellipsoid baseDatum0)))
                          in
                            D.customEllipsoid {name = "Custom", a = a, invF = invF}
                          end
                      | NONE => #ellipsoid baseDatum0))
            val pm =
              case get "pm" of
                SOME p => lookupProjPm p
              | NONE => #primeMeridian baseDatum0
            val shift =
              case get "towgs84" of
                SOME ts =>
                  let
                    val nums = List.map parseDmsOrReal (String.fields (fn c => c = #",") ts)
                  in
                    case nums of
                      [dx, dy, dz] => Helmert3 {dx = dx, dy = dy, dz = dz}
                    | [dx, dy, dz, rx, ry, rz, ds] =>
                        Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
                    | _ => failCrsDet ("+towgs84 expects 3 or 7 values", ts)
                  end
              | NONE =>
                  (case get "nadgrids" of
                    SOME "@null" => NoShift
                  | SOME g => GridShift g
                  | NONE => #shift baseDatum0)
            val dat : datum = {
              name = #name baseDatum0, ellipsoid = ell, primeMeridian = pm,
              shift = shift, gridHint = #gridHint baseDatum0, epsg = NONE
            }
            val u =
              case get "units" of
                SOME un => lookupProjUnit un
              | NONE =>
                  (case get "to_meter" of
                    SOME tm => customUnit {name = "custom", kind = Linear, toBaseFactor = parseDmsOrReal tm, epsg = NONE}
                  | NONE => if projName = "longlat" orelse projName = "latlong" then degree else metre)
            val ord =
              case get "axis" of
                SOME "neu" => if projName = "longlat" orelse projName = "latlong" then LatLon else NorthEast
              | SOME "enu" => if projName = "longlat" orelse projName = "latlong" then LonLat else EastNorth
              | _ => if projName = "longlat" orelse projName = "latlong" then LonLat else EastNorth
          in
            if projName = "longlat" orelse projName = "latlong" then
              make {name = "PROJ geographic", kind = Geographic2D {datum = dat, unit = degree, axisOrder = ord},
                    authority = NONE, scope = NONE, area = NONE}
            else if projName = "geocent" then
              make {name = "PROJ geocentric", kind = Geocentric {datum = dat, unit = u, axisOrder = GeocentricXYZ},
                    authority = NONE, scope = NONE, area = NONE}
            else if projName = "utm" then
              let
                val z =
                  case get "zone" of
                    SOME zs =>
                      (case parseStrictInt zs of
                        SOME zn => if zn >= 1 andalso zn <= 60 then zn else failCrs "UTM +zone out of 1..60"
                      | NONE => failCrsDet ("invalid +zone", zs))
                  | NONE => failCrs "+proj=utm requires +zone="
                val isSouth = hasFlag "south"
                val params = {
                  lat0Deg = 0.0, lon0Deg = Real.fromInt (z * 6 - 183),
                  lat1Deg = 0.0, lat2Deg = 0.0, k0 = 0.9996,
                  x0 = 500000.0, y0 = if isSouth then 10000000.0 else 0.0,
                  aziDeg = 0.0, rectifiedGridAngleDeg = 0.0, heightMeters = 0.0,
                  south = isSouth, zone = SOME z, noUoff = false, sweep = NONE
                }
              in
                make {
                  name = "UTM zone " ^ Int.toString z ^ (if isSouth then "S" else "N"),
                  kind = Projected {baseCrs = dat, method = TransverseMercator, params = params, unit = u, axisOrder = ord},
                  authority = NONE, scope = NONE, area = NONE
                }
              end
            else
              let
                val meth =
                  case projMethodFromName projName of
                    SOME m => m
                  | NONE => failCrsDet ("unsupported +proj method", projName)
                val lat0 = Option.getOpt (Option.map parseDmsOrReal (get "lat_0"), 0.0)
                val lon0 = Option.getOpt (Option.map parseDmsOrReal (get "lon_0"), 0.0)
                val lat1 =
                  case get "lat_1" of
                    SOME v => parseDmsOrReal v
                  | NONE => Option.getOpt (Option.map parseDmsOrReal (get "lat_ts"),
                      if meth = WinkelTripel then 50.467 else 0.0)
                val lat2 = Option.getOpt (Option.map parseDmsOrReal (get "lat_2"), 0.0)
                val k0 =
                  case get "k_0" of
                    SOME v => parseDmsOrReal v
                  | NONE => Option.getOpt (Option.map parseDmsOrReal (get "k"), 1.0)
                val x0 = Option.getOpt (Option.map parseDmsOrReal (get "x_0"), 0.0)
                val y0 = Option.getOpt (Option.map parseDmsOrReal (get "y_0"), 0.0)
                val azi =
                  case get "azi" of
                    SOME v => parseDmsOrReal v
                  | NONE => Option.getOpt (Option.map parseDmsOrReal (get "alpha"), 0.0)
                val gamma = Option.getOpt (Option.map parseDmsOrReal (get "gamma"), azi)
                val h = Option.getOpt (Option.map parseDmsOrReal (get "h"), 0.0)
                val south = hasFlag "south"
                val noUoff = hasFlag "no_uoff" orelse hasFlag "no_rot"
                val sweep = get "sweep"
                val params = {
                  lat0Deg = lat0, lon0Deg = lon0, lat1Deg = lat1, lat2Deg = lat2,
                  k0 = k0, x0 = x0, y0 = y0, aziDeg = azi, rectifiedGridAngleDeg = gamma,
                  heightMeters = h, south = south, zone = NONE, noUoff = noUoff, sweep = sweep
                }
              in
                make {
                  name = "PROJ " ^ projName,
                  kind = Projected {baseCrs = dat, method = meth, params = params, unit = u, axisOrder = ord},
                  authority = NONE, scope = NONE, area = NONE
                }
              end
          end
    end

  fun projEllpsPart (e : D.ellipsoid) =
    if realClose (#a e, #a D.wgs84) andalso realClose (#invF e, #invF D.wgs84) then ["+ellps=WGS84"]
    else if realClose (#a e, #a D.grs80) andalso realClose (#invF e, #invF D.grs80) then ["+ellps=GRS80"]
    else if realClose (#invF e, 0.0) then ["+a=" ^ fmtNum (#a e), "+b=" ^ fmtNum (#a e)]
    else ["+a=" ^ fmtNum (#a e), "+rf=" ^ fmtNum (#invF e)]

  fun projShiftPart (d : datum) =
    case #shift d of
      NoShift => []
    | Helmert3 {dx, dy, dz} =>
        ["+towgs84=" ^ fmtNum dx ^ "," ^ fmtNum dy ^ "," ^ fmtNum dz ^ ",0,0,0,0"]
    | Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
        ["+towgs84=" ^ String.concatWith "," (List.map fmtNum [dx, dy, dz, rx, ry, rz, ds])]
    | Helmert14 {dx, dy, dz, rx, ry, rz, ds, ...} =>
        ["+towgs84=" ^ String.concatWith "," (List.map fmtNum [dx, dy, dz, rx, ry, rz, ds])]
    | GridShift g => ["+nadgrids=" ^ g]

  fun projPmPart (pm : prime_meridian) =
    if realClose (#lonDeg pm, 0.0) then []
    else if realClose (#lonDeg pm, #lonDeg paris) then ["+pm=paris"]
    else if realClose (#lonDeg pm, #lonDeg ferro) then ["+pm=ferro"]
    else if realClose (#lonDeg pm, #lonDeg rome) then ["+pm=rome"]
    else if realClose (#lonDeg pm, #lonDeg madrid) then ["+pm=madrid"]
    else if realClose (#lonDeg pm, #lonDeg lisbon) then ["+pm=lisbon"]
    else if realClose (#lonDeg pm, #lonDeg stockholm) then ["+pm=stockholm"]
    else ["+pm=" ^ fmtNum (#lonDeg pm)]

  fun projUnitPart (u : crs_unit) =
    if realClose (#toBaseFactor u, 1.0) then ["+units=m"]
    else if realClose (#toBaseFactor u, 0.3048) then ["+units=ft"]
    else if realClose (#toBaseFactor u, 1200.0 / 3937.0) then ["+units=us-ft"]
    else if realClose (#toBaseFactor u, 1000.0) then ["+units=km"]
    else ["+to_meter=" ^ fmtNum (#toBaseFactor u)]

  fun toProjString crs =
    case kind crs of
      Geographic2D {datum = d, axisOrder = ord, ...} =>
        String.concatWith " " (
          ["+proj=longlat"] @ projEllpsPart (#ellipsoid d) @ projPmPart (#primeMeridian d) @ projShiftPart d @
          (if isLatLonOrder ord then ["+axis=neu"] else []) @ ["+no_defs"])
    | Geographic3D {datum = d, axisOrder = ord, ...} =>
        String.concatWith " " (
          ["+proj=longlat"] @ projEllpsPart (#ellipsoid d) @ projPmPart (#primeMeridian d) @ projShiftPart d @
          (if isLatLonOrder ord then ["+axis=neu"] else []) @ ["+no_defs"])
    | Geocentric {datum = d, unit = u, ...} =>
        String.concatWith " " (
          ["+proj=geocent"] @ projEllpsPart (#ellipsoid d) @ projPmPart (#primeMeridian d) @ projShiftPart d @
          projUnitPart u @ ["+no_defs"])
    | Projected {baseCrs = d, method, params, unit = u, axisOrder = ord} =>
        let
          val mname = if method = WebMercator then "merc" else projMethodName method
          val ellPart =
            if method = WebMercator then ["+a=" ^ fmtNum (#a (#ellipsoid d)), "+b=" ^ fmtNum (#a (#ellipsoid d))]
            else projEllpsPart (#ellipsoid d)
          val pPart =
            ["+lat_0=" ^ fmtNum (#lat0Deg params),
             "+lon_0=" ^ fmtNum (#lon0Deg params)] @
            (if not (realClose (#lat1Deg params, 0.0)) then ["+lat_1=" ^ fmtNum (#lat1Deg params)] else []) @
            (if not (realClose (#lat2Deg params, 0.0)) then ["+lat_2=" ^ fmtNum (#lat2Deg params)] else []) @
            (if not (realClose (#k0 params, 1.0)) then ["+k_0=" ^ fmtNum (#k0 params)] else []) @
            (if not (realClose (#x0 params, 0.0)) then ["+x_0=" ^ fmtNum (#x0 params)] else []) @
            (if not (realClose (#y0 params, 0.0)) then ["+y_0=" ^ fmtNum (#y0 params)] else []) @
            (if not (realClose (#aziDeg params, 0.0)) then ["+alpha=" ^ fmtNum (#aziDeg params)] else []) @
            (if not (realClose (#rectifiedGridAngleDeg params, #aziDeg params))
             then ["+gamma=" ^ fmtNum (#rectifiedGridAngleDeg params)] else []) @
            (if not (realClose (#heightMeters params, 0.0)) then ["+h=" ^ fmtNum (#heightMeters params)] else []) @
            (case #sweep params of SOME sw => ["+sweep=" ^ sw] | NONE => []) @
            (if #south params then ["+south"] else []) @
            (if #noUoff params then ["+no_uoff"] else [])
          val shPart = if method = WebMercator then ["+nadgrids=@null"] else projShiftPart d
        in
          String.concatWith " " (
            ["+proj=" ^ mname] @ pPart @ ellPart @ projPmPart (#primeMeridian d) @ shPart @ projUnitPart u @
            (if isLatLonOrder ord then ["+axis=neu"] else []) @ ["+no_defs"])
        end
    | Compound {horizontal, ...} => toProjString horizontal
    | Vertical _ => failCrs "standalone vertical CRS has no single +proj string"
    | Engineering _ => failCrs "engineering CRS has no +proj string"

  (* ---- Auto-detecting parser ---- *)

  fun parse src =
    let
      val s = Ascii.trim src
      val up = Ascii.toUpper s
    in
      if s = "" then failCrs "empty CRS string"
      else if Ascii.startsWith {prefix = "EPSG:", text = up} then
        (case parseStrictInt (String.extract (s, 5, NONE)) of
          SOME code => fromEpsg code
        | NONE => failCrsDet ("invalid EPSG code", s))
      else if up = "OGC:CRS84" orelse up = "CRS:84" orelse up = "CRS84" then crs84
      else if String.isSubstring "+" s andalso String.isSubstring "proj=" s then fromProjString s
      else if String.isPrefix "+init=" (Ascii.toLower s) then fromProjString s
      else if Ascii.startsWith {prefix = "GEOGCRS", text = up}
              orelse Ascii.startsWith {prefix = "GEODCRS", text = up}
              orelse Ascii.startsWith {prefix = "PROJCRS", text = up}
              orelse Ascii.startsWith {prefix = "VERTCRS", text = up}
              orelse Ascii.startsWith {prefix = "ENGCRS", text = up}
              orelse Ascii.startsWith {prefix = "COMPOUNDCRS", text = up}
              orelse Ascii.startsWith {prefix = "BOUNDCRS", text = up}
      then fromWkt2 s
      else if Ascii.startsWith {prefix = "GEOGCS", text = up}
              orelse Ascii.startsWith {prefix = "PROJCS", text = up}
              orelse Ascii.startsWith {prefix = "GEOCCS", text = up}
              orelse Ascii.startsWith {prefix = "VERT_CS", text = up}
              orelse Ascii.startsWith {prefix = "LOCAL_CS", text = up}
              orelse Ascii.startsWith {prefix = "COMPD_CS", text = up}
      then fromWkt1 s
      else failCrsDet ("unrecognized CRS string format", s)
    end
end
