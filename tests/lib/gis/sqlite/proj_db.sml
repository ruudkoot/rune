(* libraries: test/unit gis sqlite gis/sqlite *)
(* Unit tests for ProjDb (PROJ proj.db SQLite catalog reader: crs_view,
   geodetic_crs, projected_crs, ellipsoid, geodetic_datum, helmert_transformation,
   conversion, conversion_param, axis, unit_of_measure, registry population,
   and coordinate transformation accuracy) (docs/plans/lib/gis.md, M12). *)
structure GisProjDbTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  val projDbSchemaSql : string =
    String.concatWith "\n" [
      "CREATE TABLE unit_of_measure (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  type TEXT NOT NULL,",
      "  conv_factor REAL NOT NULL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE ellipsoid (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  semi_major_axis REAL NOT NULL,",
      "  uom_auth_name TEXT NOT NULL,",
      "  uom_code INTEGER NOT NULL,",
      "  inv_flattening REAL,",
      "  semi_minor_axis REAL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE prime_meridian (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  longitude REAL NOT NULL,",
      "  uom_auth_name TEXT NOT NULL,",
      "  uom_code INTEGER NOT NULL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE geodetic_datum (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  ellipsoid_auth_name TEXT NOT NULL,",
      "  ellipsoid_code INTEGER NOT NULL,",
      "  prime_meridian_auth_name TEXT NOT NULL,",
      "  prime_meridian_code INTEGER NOT NULL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE axis (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  abbrev TEXT NOT NULL,",
      "  orientation TEXT NOT NULL,",
      "  axis_order INTEGER NOT NULL,",
      "  coordinate_system_auth_name TEXT NOT NULL,",
      "  coordinate_system_code INTEGER NOT NULL,",
      "  uom_auth_name TEXT NOT NULL,",
      "  uom_code INTEGER NOT NULL,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE geodetic_crs (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  type TEXT NOT NULL,",
      "  datum_auth_name TEXT NOT NULL,",
      "  datum_code INTEGER NOT NULL,",
      "  coordinate_system_auth_name TEXT NOT NULL,",
      "  coordinate_system_code INTEGER NOT NULL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE conversion (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  method_auth_name TEXT NOT NULL,",
      "  method_code INTEGER NOT NULL,",
      "  method_name TEXT NOT NULL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE conversion_param (",
      "  conversion_auth_name TEXT NOT NULL,",
      "  conversion_code INTEGER NOT NULL,",
      "  param_auth_name TEXT NOT NULL,",
      "  param_code INTEGER NOT NULL,",
      "  param_name TEXT NOT NULL,",
      "  param_value REAL NOT NULL,",
      "  uom_auth_name TEXT NOT NULL,",
      "  uom_code INTEGER NOT NULL",
      ");",
      "CREATE TABLE projected_crs (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  geodetic_crs_auth_name TEXT NOT NULL,",
      "  geodetic_crs_code INTEGER NOT NULL,",
      "  conversion_auth_name TEXT NOT NULL,",
      "  conversion_code INTEGER NOT NULL,",
      "  coordinate_system_auth_name TEXT NOT NULL,",
      "  coordinate_system_code INTEGER NOT NULL,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE TABLE helmert_transformation (",
      "  auth_name TEXT NOT NULL,",
      "  code INTEGER NOT NULL,",
      "  name TEXT NOT NULL,",
      "  method_auth_name TEXT NOT NULL,",
      "  method_code INTEGER NOT NULL,",
      "  method_name TEXT NOT NULL,",
      "  source_crs_auth_name TEXT NOT NULL,",
      "  source_crs_code INTEGER NOT NULL,",
      "  target_crs_auth_name TEXT NOT NULL,",
      "  target_crs_code INTEGER NOT NULL,",
      "  tx REAL,",
      "  ty REAL,",
      "  tz REAL,",
      "  rx REAL,",
      "  ry REAL,",
      "  rz REAL,",
      "  scale_difference REAL,",
      "  rate_tx REAL,",
      "  rate_ty REAL,",
      "  rate_tz REAL,",
      "  rate_rx REAL,",
      "  rate_ry REAL,",
      "  rate_rz REAL,",
      "  rate_scale_difference REAL,",
      "  epoch REAL,",
      "  uom_auth_name TEXT,",
      "  uom_code INTEGER,",
      "  deprecated INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (auth_name, code)",
      ");",
      "CREATE VIEW crs_view AS",
      "  SELECT auth_name, code, name, type, deprecated FROM geodetic_crs",
      "  UNION ALL",
      "  SELECT auth_name, code, name, 'projected' AS type, deprecated FROM projected_crs;"
    ]

  val projDbSeedSql : string =
    String.concatWith "\n" [
      (* Units *)
      "INSERT INTO unit_of_measure VALUES ('EPSG', 9001, 'metre', 'linear', 1.0, 0);",
      "INSERT INTO unit_of_measure VALUES ('EPSG', 9003, 'US survey foot', 'linear', 0.3048006096012192, 0);",
      "INSERT INTO unit_of_measure VALUES ('EPSG', 9122, 'degree', 'angular', 0.017453292519943295, 0);",
      "INSERT INTO unit_of_measure VALUES ('EPSG', 9201, 'unity', 'scale', 1.0, 0);",

      (* Ellipsoids: WGS84, Bessel 1841 (semi_minor_axis fallback!), Airy 1830, Mars sphere *)
      "INSERT INTO ellipsoid VALUES ('EPSG', 7030, 'WGS 84', 6378137.0, 'EPSG', 9001, 298.257223563, NULL, 0);",
      "INSERT INTO ellipsoid VALUES ('EPSG', 7004, 'Bessel 1841', 6377397.155, 'EPSG', 9001, NULL, 6356078.962818189, 0);",
      "INSERT INTO ellipsoid VALUES ('EPSG', 7001, 'Airy 1830', 6377563.396, 'EPSG', 9001, 299.3249646, NULL, 0);",
      "INSERT INTO ellipsoid VALUES ('IAU', 49900, 'Mars 2000', 3396190.0, 'EPSG', 9001, 169.8944472236118, NULL, 0);",

      (* Prime Meridians *)
      "INSERT INTO prime_meridian VALUES ('EPSG', 8901, 'Greenwich', 0.0, 'EPSG', 9122, 0);",
      "INSERT INTO prime_meridian VALUES ('EPSG', 8903, 'Paris', 2.33722917, 'EPSG', 9122, 0);",

      (* Datums *)
      "INSERT INTO geodetic_datum VALUES ('EPSG', 6326, 'World Geodetic System 1984', 'EPSG', 7030, 'EPSG', 8901, 0);",
      "INSERT INTO geodetic_datum VALUES ('EPSG', 6289, 'Amersfoort', 'EPSG', 7004, 'EPSG', 8901, 0);",
      "INSERT INTO geodetic_datum VALUES ('EPSG', 6277, 'Ordnance Survey of Great Britain 1936', 'EPSG', 7001, 'EPSG', 8901, 0);",
      "INSERT INTO geodetic_datum VALUES ('IAU', 49900, 'Mars 2000', 'IAU', 49900, 'EPSG', 8901, 0);",

      (* Axes & Coordinate Systems *)
      (* CS 6422: Geographic 2D Lat/Lon *)
      "INSERT INTO axis VALUES ('EPSG', 106, 'Geodetic latitude', 'Lat', 'north', 1, 'EPSG', 6422, 'EPSG', 9122);",
      "INSERT INTO axis VALUES ('EPSG', 107, 'Geodetic longitude', 'Lon', 'east', 2, 'EPSG', 6422, 'EPSG', 9122);",
      (* CS 6423: Geographic 3D Lat/Lon/h *)
      "INSERT INTO axis VALUES ('EPSG', 108, 'Geodetic latitude', 'Lat', 'north', 1, 'EPSG', 6423, 'EPSG', 9122);",
      "INSERT INTO axis VALUES ('EPSG', 109, 'Geodetic longitude', 'Lon', 'east', 2, 'EPSG', 6423, 'EPSG', 9122);",
      "INSERT INTO axis VALUES ('EPSG', 110, 'Ellipsoidal height', 'h', 'up', 3, 'EPSG', 6423, 'EPSG', 9001);",
      (* CS 6500: Geocentric X/Y/Z *)
      "INSERT INTO axis VALUES ('EPSG', 115, 'Geocentric X', 'X', 'geocentricX', 1, 'EPSG', 6500, 'EPSG', 9001);",
      "INSERT INTO axis VALUES ('EPSG', 116, 'Geocentric Y', 'Y', 'geocentricY', 2, 'EPSG', 6500, 'EPSG', 9001);",
      "INSERT INTO axis VALUES ('EPSG', 117, 'Geocentric Z', 'Z', 'geocentricZ', 3, 'EPSG', 6500, 'EPSG', 9001);",
      (* CS 4400: Cartesian East/North m *)
      "INSERT INTO axis VALUES ('EPSG', 1, 'Easting', 'E', 'east', 1, 'EPSG', 4400, 'EPSG', 9001);",
      "INSERT INTO axis VALUES ('EPSG', 2, 'Northing', 'N', 'north', 2, 'EPSG', 4400, 'EPSG', 9001);",

      (* Geodetic CRSs *)
      "INSERT INTO geodetic_crs VALUES ('EPSG', 4326, 'WGS 84', 'geographic 2D', 'EPSG', 6326, 'EPSG', 6422, 0);",
      "INSERT INTO geodetic_crs VALUES ('EPSG', 4979, 'WGS 84', 'geographic 3D', 'EPSG', 6326, 'EPSG', 6423, 0);",
      "INSERT INTO geodetic_crs VALUES ('EPSG', 4978, 'WGS 84', 'geocentric', 'EPSG', 6326, 'EPSG', 6500, 0);",
      "INSERT INTO geodetic_crs VALUES ('EPSG', 4289, 'Amersfoort', 'geographic 2D', 'EPSG', 6289, 'EPSG', 6422, 0);",
      "INSERT INTO geodetic_crs VALUES ('EPSG', 4277, 'OSGB36', 'geographic 2D', 'EPSG', 6277, 'EPSG', 6422, 0);",
      "INSERT INTO geodetic_crs VALUES ('IAU', 49900, 'Mars (2015) - Sphere / Ocentric', 'geographic 2D', 'IAU', 49900, 'EPSG', 6422, 0);",

      (* Helmert transformations: Position Vector (9606) for Amersfoort, Coordinate Frame (9607) for OSGB36 *)
      "INSERT INTO helmert_transformation VALUES ('EPSG', 15934, 'Amersfoort to WGS 84', 'EPSG', 9606, 'Position Vector transformation', 'EPSG', 4289, 'EPSG', 4326, 565.417, 50.3319, 465.552, -0.398957, 0.343988, -1.8774, 4.0725, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'EPSG', 9001, 0);",
      "INSERT INTO helmert_transformation VALUES ('EPSG', 1314, 'OSGB36 to WGS 84', 'EPSG', 9607, 'Coordinate Frame rotation', 'EPSG', 4277, 'EPSG', 4326, 446.448, -125.157, 542.060, -0.150, -0.247, -0.842, -20.489, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'EPSG', 9001, 0);",

      (* Conversions & params *)
      "INSERT INTO conversion VALUES ('EPSG', 3856, 'Popular Visualisation Pseudo-Mercator', 'EPSG', 1024, 'Popular Visualisation Pseudo Mercator', 0);",
      "INSERT INTO conversion VALUES ('EPSG', 19914, 'RD New', 'EPSG', 9809, 'Oblique Stereographic', 0);",
      "INSERT INTO conversion_param VALUES ('EPSG', 19914, 'EPSG', 8801, 'Latitude of natural origin', 52.15616055555555, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('EPSG', 19914, 'EPSG', 8802, 'Longitude of natural origin', 5.38763888888889, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('EPSG', 19914, 'EPSG', 8805, 'Scale factor at natural origin', 0.9999079, 'EPSG', 9201);",
      "INSERT INTO conversion_param VALUES ('EPSG', 19914, 'EPSG', 8806, 'False easting', 155000.0, 'EPSG', 9001);",
      "INSERT INTO conversion_param VALUES ('EPSG', 19914, 'EPSG', 8807, 'False northing', 463000.0, 'EPSG', 9001);",

      "INSERT INTO conversion VALUES ('EPSG', 16032, 'UTM zone 32N', 'EPSG', 9807, 'Transverse Mercator', 0);",
      "INSERT INTO conversion_param VALUES ('EPSG', 16032, 'EPSG', 8801, 'Latitude of natural origin', 0.0, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('EPSG', 16032, 'EPSG', 8802, 'Longitude of natural origin', 9.0, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('EPSG', 16032, 'EPSG', 8805, 'Scale factor at natural origin', 0.9996, 'EPSG', 9201);",
      "INSERT INTO conversion_param VALUES ('EPSG', 16032, 'EPSG', 8806, 'False easting', 500000.0, 'EPSG', 9001);",
      "INSERT INTO conversion_param VALUES ('EPSG', 16032, 'EPSG', 8807, 'False northing', 0.0, 'EPSG', 9001);",

      "INSERT INTO conversion VALUES ('ESRI', 102003, 'USA_Contiguous_Albers_Equal_Area_Conic', 'EPSG', 9822, 'Albers Equal Area', 0);",
      "INSERT INTO conversion_param VALUES ('ESRI', 102003, 'EPSG', 8821, 'Latitude of false origin', 37.5, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('ESRI', 102003, 'EPSG', 8822, 'Longitude of false origin', -96.0, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('ESRI', 102003, 'EPSG', 8823, 'Latitude of 1st standard parallel', 29.5, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('ESRI', 102003, 'EPSG', 8824, 'Latitude of 2nd standard parallel', 45.5, 'EPSG', 9122);",
      "INSERT INTO conversion_param VALUES ('ESRI', 102003, 'EPSG', 8826, 'Easting at false origin', 0.0, 'EPSG', 9001);",
      "INSERT INTO conversion_param VALUES ('ESRI', 102003, 'EPSG', 8827, 'Northing at false origin', 0.0, 'EPSG', 9001);",

      (* Projected CRSs *)
      "INSERT INTO projected_crs VALUES ('EPSG', 3857, 'WGS 84 / Pseudo-Mercator', 'EPSG', 4326, 'EPSG', 3856, 'EPSG', 4400, 0);",
      "INSERT INTO projected_crs VALUES ('EPSG', 28992, 'Amersfoort / RD New', 'EPSG', 4289, 'EPSG', 19914, 'EPSG', 4400, 0);",
      "INSERT INTO projected_crs VALUES ('EPSG', 32632, 'WGS 84 / UTM zone 32N', 'EPSG', 4326, 'EPSG', 16032, 'EPSG', 4400, 0);",
      "INSERT INTO projected_crs VALUES ('ESRI', 102003, 'USA_Contiguous_Albers_Equal_Area_Conic', 'EPSG', 4326, 'ESRI', 102003, 'EPSG', 4400, 0);",
      "INSERT INTO projected_crs VALUES ('EPSG', 99999, 'Deprecated Dummy CRS', 'EPSG', 4326, 'EPSG', 3856, 'EPSG', 4400, 1);"
    ]

  fun buildSyntheticProjDb () : Sqlite.db =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn c =>
        (Sqlite.exec (c, projDbSchemaSql);
         Sqlite.exec (c, projDbSeedSql)))
    in
      db
    end

  fun testQueriesAndLoading () =
    let
      val db = buildSyntheticProjDb ()
      val pdb = ProjDb.fromDb db
      val auths = ProjDb.listAuthorities pdb
      val hits = ProjDb.searchByName (pdb, "amersfoort")
      val esriOnly = ProjDb.listCrs (pdb, {authority = SOME "ESRI", includeDeprecated = false, limit = NONE})
      val epsgAllWithDepr = ProjDb.listCrs (pdb, {authority = SOME "EPSG", includeDeprecated = true, limit = NONE})

      val c4326 = Option.valOf (ProjDb.loadEpsg (pdb, 4326))
      val c4979 = Option.valOf (ProjDb.loadEpsg (pdb, 4979))
      val c4978 = Option.valOf (ProjDb.loadEpsg (pdb, 4978))
      val c28992 = Option.valOf (ProjDb.loadEpsg (pdb, 28992))
      val c4277 = Option.valOf (ProjDb.loadEpsg (pdb, 4277))
      val cEsri = Option.valOf (ProjDb.loadCrs (pdb, "ESRI", 102003))
      val cIau = Option.valOf (ProjDb.loadCrs (pdb, "IAU", 49900))

      (* Verify Coordinate Frame sign negation on OSGB36 (EPSG:4277) *)
      val osgbShift = #shift (Option.valOf (Crs.datum c4277))

      (* Verify RD New (28992) -> WGS84 (4326) transform accuracy *)
      val tr = Proj.create (c28992, c4326)
      val amsterdam = Proj.transformCoord tr (G.xy (121397.0, 487334.0))

      val reg = ProjDb.loadAllIntoRegistry (pdb, Crs.emptyRegistry)
      val esriReg = ProjDb.loadAllWithOptions {includeDeprecated = false, authorities = SOME ["ESRI"]}
        (pdb, Crs.emptyRegistry)
    in
      check ("listAuthorities returns EPSG=8, ESRI=1, IAU=1",
        auths = [{authority = "EPSG", crsCount = 8},
                 {authority = "ESRI", crsCount = 1},
                 {authority = "IAU", crsCount = 1}]);
      check ("searchByName finds Amersfoort CRSs", List.length hits = 2);
      check ("listCrs filters ESRI non-deprecated", List.length esriOnly = 1);
      check ("listCrs includeDeprecated includes 99999",
        List.exists (fn r => #code r = 99999 andalso #deprecated r) epsgAllWithDepr);
      check ("4326 is Geographic2D LatLon",
        Crs.isGeographic c4326 andalso
        (case Crs.axisOrder c4326 of Crs.LatLon => true | _ => false));
      check ("4979 is Geographic3D LatLonH",
        case Crs.kind c4979 of Crs.Geographic3D _ => true | _ => false);
      check ("4978 is GeocentricXYZ",
        Crs.isGeocentric c4978 andalso
        (case Crs.axisOrder c4978 of Crs.GeocentricXYZ => true | _ => false));
      check ("OSGB36 Coordinate Frame rotations negated to Position Vector",
        case osgbShift of
          Crs.Helmert7 {rx, ry, rz, ...} =>
            Real.abs (rx - 0.150) < 1.0e~6 andalso Real.abs (ry - 0.247) < 1.0e~6 andalso Real.abs (rz - 0.842) < 1.0e~6
        | _ => false);
      check ("28992 -> 4326 via ProjDb-loaded CRS lands in Amsterdam",
        Real.abs (#x amsterdam - 4.897) < 0.01 andalso Real.abs (#y amsterdam - 52.371) < 0.01);
      check ("ESRI:102003 loaded as AlbersEqualArea",
        case Crs.kind cEsri of
          Crs.Projected {method = Crs.AlbersEqualArea, ...} => true
        | _ => false);
      check ("IAU:49900 loaded with Mars ellipsoid",
        case Crs.ellipsoid cIau of
          SOME ell => Real.abs (#a ell - 3396190.0) < 1.0e~3
        | NONE => false);
      check ("loadAllIntoRegistry loads 10 active CRSs",
        Crs.registrySize reg = 10 andalso not (isSome (Crs.lookupEpsg reg 99999)));
      check ("loadAllWithOptions filters by authority",
        Crs.registrySize esriReg = 1 andalso isSome (Crs.lookupCode esriReg ("ESRI", 102003)));
      check ("searchByName escapes SQL LIKE wildcard % literally",
        List.null (ProjDb.searchByName (pdb, "%")));
      check ("searchByName escapes SQL LIKE wildcard _ literally",
        List.length (ProjDb.searchByName (pdb, "USA_Contiguous")) = 1
        andalso List.null (ProjDb.searchByName (pdb, "USAXContiguous")));
      let
        val tinyLim : GisLimits.limits = {
          maxCoords = 100, maxRings = 10, maxParts = 2, maxNestingDepth = 8,
          maxInputBytes = IntInf.fromInt 65536, maxGridCells = 100,
          maxBufferSegments = 100, maxOverlayNodes = 100
        }
        val tinyPdb = ProjDb.fromDbWithLimits tinyLim db
      in
        raises ("listCrs without explicit limit enforces GisLimits maxParts",
          isCode E.LimitExceeded, fn () =>
            ignore (ProjDb.listCrs (tinyPdb, {authority = NONE, includeDeprecated = false, limit = NONE})))
      end;
      ProjDb.close pdb;
      Sqlite.close db
    end

  fun testHelmertUomConversion () =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db, String.concatWith "\n" [
        "CREATE TABLE unit_of_measure (auth_name TEXT, code INTEGER, name TEXT, type TEXT, conv_factor REAL);",
        "CREATE TABLE ellipsoid (auth_name TEXT, code INTEGER, name TEXT, semi_major_axis REAL, uom_auth_name TEXT, uom_code INTEGER, inv_flattening REAL, semi_minor_axis REAL);",
        "CREATE TABLE geodetic_datum (auth_name TEXT, code INTEGER, name TEXT, ellipsoid_auth_name TEXT, ellipsoid_code INTEGER, prime_meridian_auth_name TEXT, prime_meridian_code INTEGER);",
        "CREATE TABLE geodetic_crs (auth_name TEXT, code INTEGER, name TEXT, type TEXT, datum_auth_name TEXT, datum_code INTEGER, coordinate_system_auth_name TEXT, coordinate_system_code INTEGER, deprecated INTEGER DEFAULT 0);",
        "CREATE TABLE projected_crs (auth_name TEXT, code INTEGER, name TEXT, geodetic_crs_auth_name TEXT, geodetic_crs_code INTEGER, conversion_auth_name TEXT, conversion_code INTEGER, coordinate_system_auth_name TEXT, coordinate_system_code INTEGER, deprecated INTEGER DEFAULT 0);",
        "CREATE TABLE helmert_transformation (auth_name TEXT, code INTEGER, name TEXT, method_auth_name TEXT, method_code INTEGER, method_name TEXT, source_crs_auth_name TEXT, source_crs_code INTEGER, target_crs_auth_name TEXT, target_crs_code INTEGER, tx REAL, ty REAL, tz REAL, rx REAL, ry REAL, rz REAL, scale_difference REAL, translation_uom_auth_name TEXT, translation_uom_code INTEGER, rotation_uom_auth_name TEXT, rotation_uom_code INTEGER, scale_difference_uom_auth_name TEXT, scale_difference_uom_code INTEGER, deprecated INTEGER DEFAULT 0);",
        "INSERT INTO unit_of_measure VALUES ('EPSG', 9001, 'metre', 'linear', 1.0);",
        "INSERT INTO unit_of_measure VALUES ('EPSG', 1025, 'millimetre', 'linear', 0.001);",
        "INSERT INTO unit_of_measure VALUES ('EPSG', 1031, 'milliarc-second', 'angular', 4.84813681109536e-9);",
        "INSERT INTO unit_of_measure VALUES ('EPSG', 1028, 'parts per billion', 'scale', 1.0e-9);",
        "INSERT INTO ellipsoid VALUES ('EPSG', 7019, 'GRS 1980', 6378137.0, 'EPSG', 9001, 298.257222101, NULL);",
        "INSERT INTO geodetic_datum VALUES ('EPSG', 6258, 'ETRS89', 'EPSG', 7019, 'EPSG', 8901);",
        "INSERT INTO geodetic_crs VALUES ('EPSG', 4258, 'ETRS89', 'geographic 2D', 'EPSG', 6258, 'EPSG', 6422, 0);",
        (* 500 mm -> 0.5 m, 1000 mas -> 1.0 arcsec, 2500 ppb -> 2.5 ppm *)
        "INSERT INTO helmert_transformation VALUES ('EPSG', 9901, 'ETRS89 mm/mas/ppb', 'EPSG', 9606, 'Position Vector', 'EPSG', 4258, 'EPSG', 4326, 500.0, -250.0, 100.0, 1000.0, -2000.0, 500.0, 2500.0, 'EPSG', 1025, 'EPSG', 1031, 'EPSG', 1028, 0);"
      ])
      val pdb = ProjDb.fromDb db
      val crs = Option.valOf (ProjDb.loadEpsg (pdb, 4258))
      val shift = #shift (Option.valOf (Crs.datum crs))
    in
      check ("Helmert mm/mas/ppb converted accurately to m/arcsec/ppm",
        case shift of
          Crs.Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
            Real.abs (dx - 0.5) < 1.0e~9
            andalso Real.abs (dy + 0.25) < 1.0e~9
            andalso Real.abs (dz - 0.1) < 1.0e~9
            andalso Real.abs (rx - 1.0) < 1.0e~6
            andalso Real.abs (ry + 2.0) < 1.0e~6
            andalso Real.abs (rz - 0.5) < 1.0e~6
            andalso Real.abs (ds - 2.5) < 1.0e~9
        | _ => false);
      ProjDb.close pdb;
      Sqlite.close db
    end

  fun testInlineParamsAndErrorResistance () =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db, String.concatWith "\n" [
        "CREATE TABLE unit_of_measure (auth_name TEXT, code INTEGER, name TEXT, type TEXT, conv_factor REAL);",
        "CREATE TABLE ellipsoid (auth_name TEXT, code INTEGER, name TEXT, semi_major_axis REAL, uom_auth_name TEXT, uom_code INTEGER, inv_flattening REAL, semi_minor_axis REAL);",
        "CREATE TABLE geodetic_datum (auth_name TEXT, code INTEGER, name TEXT, ellipsoid_auth_name TEXT, ellipsoid_code INTEGER, prime_meridian_auth_name TEXT, prime_meridian_code INTEGER);",
        "CREATE TABLE geodetic_crs (auth_name TEXT, code INTEGER, name TEXT, type TEXT, datum_auth_name TEXT, datum_code INTEGER, coordinate_system_auth_name TEXT, coordinate_system_code INTEGER, deprecated INTEGER DEFAULT 0);",
        "CREATE TABLE conversion (auth_name TEXT, code INTEGER, name TEXT, method_name TEXT, param_1_name TEXT, param_1_value REAL, param_1_uom_auth_name TEXT, param_1_uom_code INTEGER, param_2_name TEXT, param_2_value REAL, param_2_uom_auth_name TEXT, param_2_uom_code INTEGER, param_3_name TEXT, param_3_value REAL, param_3_uom_auth_name TEXT, param_3_uom_code INTEGER, param_4_name TEXT, param_4_value REAL, param_4_uom_auth_name TEXT, param_4_uom_code INTEGER, param_5_name TEXT, param_5_value REAL, param_5_uom_auth_name TEXT, param_5_uom_code INTEGER, param_6_name TEXT, param_6_value REAL, param_6_uom_auth_name TEXT, param_6_uom_code INTEGER, param_7_name TEXT, param_7_value REAL, param_7_uom_auth_name TEXT, param_7_uom_code INTEGER);",
        "CREATE TABLE projected_crs (auth_name TEXT, code INTEGER, name TEXT, geodetic_crs_auth_name TEXT, geodetic_crs_code INTEGER, conversion_auth_name TEXT, conversion_code INTEGER, coordinate_system_auth_name TEXT, coordinate_system_code INTEGER, deprecated INTEGER DEFAULT 0);",
        "INSERT INTO unit_of_measure VALUES ('EPSG', 9001, 'metre', 'linear', 1.0);",
        "INSERT INTO ellipsoid VALUES ('EPSG', 7030, 'WGS 84', 6378137.0, 'EPSG', 9001, 298.257223563, NULL);",
        "INSERT INTO geodetic_datum VALUES ('EPSG', 6326, 'WGS 84', 'EPSG', 7030, 'EPSG', 8901);",
        "INSERT INTO geodetic_crs VALUES ('EPSG', 4326, 'WGS 84', 'geographic 2D', 'EPSG', 6326, 'EPSG', 6422, 0);",
        "INSERT INTO conversion VALUES ('EPSG', 16031, 'UTM zone 31N', 'Transverse Mercator', 'Longitude of natural origin', 3.0, 'EPSG', 9122, 'Scale factor at natural origin', 0.9996, 'EPSG', 9201, 'False easting', 500000.0, 'EPSG', 9001, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);",
        "INSERT INTO projected_crs VALUES ('EPSG', 32631, 'WGS 84 / UTM zone 31N', 'EPSG', 4326, 'EPSG', 16031, 'EPSG', 4400, 0);"
      ])
      val pdb = ProjDb.fromDb db
      val utm31 = Option.valOf (ProjDb.loadEpsg (pdb, 32631))
      val emptyDb = Sqlite.openMemory ()
    in
      check ("inline conversion param_1..param_7 parsed for EPSG:32631",
        case Crs.kind utm31 of
          Crs.Projected {method = Crs.TransverseMercator, params, ...} =>
            Real.abs (#lon0Deg params - 3.0) < 1.0e~9 andalso Real.abs (#x0 params - 500000.0) < 1.0e~6
        | _ => false);
      raises ("missing proj.db schema rejected with FormatError",
        isCode E.FormatError, fn () => ignore (ProjDb.fromDb emptyDb));
      Sqlite.close emptyDb;
      ProjDb.close pdb;
      Sqlite.close db
    end

  val tests =
    Test.describe "gis-sqlite-proj-db"
      [Test.it "queries-and-loading" testQueriesAndLoading,
       Test.it "helmert-uom-conversion" testHelmertUomConversion,
       Test.it "inline-params-and-error-resistance" testInlineParamsAndErrorResistance]
end

structure GisProjDbMain = Main (struct val name = "gis-sqlite-proj-db" val tests = GisProjDbTests.tests end)
val () = GisProjDbMain.main ()
