(* Compact public-domain Natural-Earth-110m-scale world continent and country
   outlines, major cities, and synthetic terrain/choropleth fixtures
   (docs/plans/lib/gis.md, M17).

   Implements: GEO_WORLD *)
structure GeoWorld :> GEO_WORLD =
struct
  structure E = GisError
  structure G = GeoGeom
  structure S2 = GeoSphere

  type continent = {
    name : string,
    geometry : G.t
  }

  type country = {
    iso3 : string,
    name : string,
    continent : string,
    populationM : real,
    gdpPerCapitaK : real,
    geometry : G.t
  }

  type city = {
    name : string,
    countryIso : string,
    lonDeg : real,
    latDeg : real,
    populationM : real
  }

  type dem_grid = {
    width : int,
    height : int,
    lonMinDeg : real,
    latMinDeg : real,
    dLonDeg : real,
    dLatDeg : real,
    elevationsMeters : real vector
  }

  type choropleth_datum = {
    iso3 : string,
    name : string,
    continent : string,
    value : real,
    category : string
  }

  (* Ensure ring is closed and CCW in planar lon/lat coordinates *)
  fun signedArea (pts : (real * real) list) : real =
    case pts of
      [] => 0.0
    | p0 :: _ =>
        let
          fun loop ([], sum) = 0.5 * sum
            | loop ([last], sum) =
                let val (x1, y1) = last val (x2, y2) = p0
                in 0.5 * (sum + (x1 * y2 - x2 * y1)) end
            | loop ((x1, y1) :: (rest as ((x2, y2) :: _)), sum) =
                loop (rest, sum + (x1 * y2 - x2 * y1))
        in
          loop (pts, 0.0)
        end

  fun mkRing (pts : (real * real) list) : G.coord vector =
    let
      val oriented = if signedArea pts < 0.0 then List.rev pts else pts
      val closed =
        case oriented of
          [] => []
        | (x0, y0) :: _ =>
            let val (xl, yl) = List.last oriented in
              if Real.abs (x0 - xl) < 1.0e~12 andalso Real.abs (y0 - yl) < 1.0e~12
              then oriented
              else oriented @ [(x0, y0)]
            end
    in
      Vector.fromList (List.map G.xy closed)
    end

  fun mkPoly (pts : (real * real) list) : G.t =
    G.make (SOME 4326) G.XY (G.Polygon (SOME {
      exterior = mkRing pts,
      holes = Vector.fromList []
    }))

  fun mkMultiPoly (rings : (real * real) list list) : G.t =
    G.make (SOME 4326) G.XY (G.MultiPolygon (Vector.fromList (List.map (fn r => {
      exterior = mkRing r,
      holes = Vector.fromList []
    }) rings)))

  (* ---- Natural Earth 110m-scale continent outlines ---- *)

  val naMain = [
    (~168.0, 65.5), (~162.0, 55.0), (~150.0, 60.0), (~136.0, 58.0),
    (~125.0, 49.0), (~124.0, 40.0), (~117.0, 32.5), (~110.0, 23.0),
    (~105.0, 20.0), (~92.0, 15.0), (~83.0, 10.0), (~78.0, 8.5),
    (~83.5, 11.0), (~87.0, 21.0), (~97.0, 22.0), (~96.0, 26.0),
    (~90.0, 29.0), (~82.0, 25.0), (~80.0, 26.0), (~81.5, 31.0),
    (~75.5, 35.5), (~70.0, 42.0), (~66.0, 44.5), (~60.0, 46.5),
    (~64.0, 50.0), (~56.0, 52.0), (~64.0, 60.0), (~78.0, 62.0),
    (~80.0, 52.0), (~93.0, 58.0), (~90.0, 64.0), (~82.0, 69.0),
    (~95.0, 72.0), (~112.0, 70.0), (~135.0, 69.5), (~156.0, 71.0),
    (~166.0, 68.5)
  ]

  val greenland = [
    (~52.0, 60.5), (~44.0, 60.0), (~35.0, 66.0), (~22.0, 70.5),
    (~18.0, 76.5), (~22.0, 82.0), (~40.0, 83.0), (~60.0, 81.5),
    (~72.0, 77.0), (~55.0, 71.0), (~52.0, 65.0)
  ]

  val baffin = [
    (~76.0, 65.5), (~66.0, 63.0), (~62.0, 66.5), (~72.0, 71.5),
    (~82.0, 72.5), (~82.0, 69.5)
  ]

  val cuba = [
    (~84.8, 21.8), (~80.0, 21.5), (~74.2, 20.1), (~76.5, 21.2), (~82.0, 23.1)
  ]

  val saMain = [
    (~78.0, 8.5), (~80.5, 1.0), (~81.3, ~4.7), (~77.0, ~12.0),
    (~71.5, ~18.0), (~71.5, ~30.0), (~74.0, ~42.0), (~74.5, ~52.0),
    (~68.0, ~55.0), (~64.0, ~54.5), (~67.5, ~46.0), (~63.0, ~41.0),
    (~57.0, ~38.0), (~53.0, ~33.5), (~48.0, ~25.5), (~41.0, ~22.0),
    (~35.0, ~8.0), (~35.5, ~5.0), (~49.0, 0.0), (~52.0, 4.5),
    (~61.0, 10.0), (~71.5, 12.0), (~75.5, 10.5)
  ]

  val europeMain = [
    (~9.3, 38.7), (~9.0, 37.0), (~5.5, 36.0), (~0.5, 38.5),
    (3.2, 42.4), (5.5, 43.3), (10.0, 44.0), (15.5, 38.0),
    (18.5, 40.2), (14.0, 45.2), (19.0, 41.5), (22.5, 36.5),
    (24.0, 38.0), (26.5, 41.0), (29.0, 41.2), (28.0, 45.0),
    (33.5, 44.5), (37.0, 45.0), (39.5, 47.0), (47.0, 46.0),
    (53.0, 52.0), (59.0, 62.0), (60.0, 68.5), (44.0, 67.0),
    (33.0, 69.0), (28.0, 71.0), (18.0, 69.5), (12.0, 65.0),
    (5.0, 61.0), (6.0, 58.5), (10.5, 59.5), (12.5, 56.0),
    (18.5, 59.5), (22.0, 65.5), (21.5, 60.5), (28.0, 60.0),
    (24.5, 57.5), (21.0, 56.0), (19.0, 54.5), (12.0, 54.0),
    (8.5, 57.0), (8.5, 54.0), (4.5, 52.5), (1.5, 50.8),
    (~4.5, 48.3), (~1.5, 43.5), (~9.0, 43.0)
  ]

  val greatBritain = [
    (~5.5, 50.1), (~1.0, 50.8), (1.7, 52.5), (~0.5, 54.5),
    (~2.0, 57.6), (~5.0, 58.6), (~6.0, 56.0), (~3.0, 53.5), (~4.8, 51.8)
  ]

  val ireland = [
    (~10.2, 51.6), (~7.0, 52.0), (~6.0, 53.4), (~6.2, 55.2), (~9.8, 54.2)
  ]

  val iceland = [
    (~24.0, 65.5), (~19.0, 63.5), (~14.0, 65.0), (~16.0, 66.4), (~22.5, 66.3)
  ]

  val africaMain = [
    (~17.5, 14.7), (~13.5, 9.0), (~5.0, 5.0), (3.0, 6.4),
    (9.5, 4.0), (9.0, ~1.0), (13.0, ~12.0), (14.5, ~23.0),
    (18.5, ~34.4), (26.0, ~33.8), (32.5, ~26.0), (35.5, ~20.0),
    (40.5, ~11.0), (41.0, ~2.0), (51.3, 11.9), (43.0, 11.8),
    (38.0, 20.0), (32.5, 29.9), (30.0, 31.3), (22.0, 32.8),
    (11.0, 36.8), (3.0, 36.8), (~5.5, 35.8), (~9.5, 30.0), (~16.5, 21.0)
  ]

  val madagascar = [
    (44.0, ~25.2), (47.5, ~25.0), (50.2, ~15.5), (49.2, ~12.0),
    (46.0, ~15.5), (43.4, ~21.0)
  ]

  val asiaMain = [
    (26.5, 40.5), (27.5, 36.5), (36.0, 36.0), (34.5, 31.5),
    (35.0, 29.5), (43.7, 12.8), (52.0, 15.5), (59.8, 22.5),
    (56.0, 25.0), (50.0, 29.5), (56.5, 26.8), (62.0, 25.2), (67.0, 24.8),
    (73.0, 19.0), (77.5, 8.1), (80.3, 13.0), (88.0, 22.0),
    (93.0, 20.0), (97.5, 16.0), (100.0, 13.5), (103.8, 1.3),
    (104.5, 9.0), (109.0, 12.5), (107.0, 20.5), (114.0, 22.3),
    (120.0, 25.5), (122.0, 31.0), (120.0, 35.0), (122.5, 37.5),
    (118.0, 39.0), (124.5, 40.0), (126.5, 35.0), (129.3, 35.1),
    (129.0, 41.0), (135.5, 44.0), (141.0, 53.0), (138.0, 56.5),
    (155.0, 60.0), (162.0, 59.5), (156.5, 51.0), (163.0, 56.0),
    (175.0, 64.0), (179.9, 65.5), (179.9, 67.5), (170.0, 69.5),
    (140.0, 72.5), (115.0, 73.5), (104.0, 77.5), (86.0, 73.5),
    (70.0, 72.5), (60.0, 68.5), (59.0, 62.0), (53.0, 52.0),
    (47.0, 46.0), (41.0, 43.0), (37.0, 45.0), (36.0, 41.5), (29.0, 41.2)
  ]

  val japan = [
    (130.5, 31.5), (135.5, 34.0), (140.0, 35.5), (141.5, 41.0),
    (145.5, 43.5), (141.5, 45.4), (139.5, 41.0), (136.5, 37.0), (131.0, 34.0)
  ]

  val sumatra = [
    (95.5, 5.5), (102.0, ~1.5), (105.8, ~5.8), (104.5, ~1.0), (98.5, 3.8)
  ]

  val borneo = [
    (109.5, 1.5), (114.0, ~3.2), (117.5, ~1.5), (118.5, 5.5),
    (116.5, 6.8), (111.5, 3.0)
  ]

  val javaIsland = [
    (105.5, ~6.7), (114.4, ~8.4), (114.0, ~7.6), (106.0, ~6.0)
  ]

  val philippines = [
    (120.2, 14.5), (121.0, 12.5), (124.0, 6.5), (126.0, 7.5),
    (122.5, 13.5), (122.2, 18.0), (120.5, 18.2)
  ]

  val sriLanka = [
    (80.0, 9.6), (81.8, 7.5), (80.5, 6.0), (79.7, 7.8)
  ]

  val australia = [
    (113.5, ~22.0), (114.5, ~28.0), (115.2, ~34.0), (122.0, ~33.9),
    (131.0, ~31.6), (138.5, ~35.5), (145.0, ~38.5), (150.0, ~37.5),
    (153.5, ~28.0), (150.0, ~22.0), (145.5, ~15.0), (142.5, ~10.8),
    (140.5, ~17.5), (136.5, ~14.5), (135.0, ~12.0), (130.5, ~12.5),
    (122.5, ~17.5), (117.0, ~20.5)
  ]

  val tasmania = [
    (144.8, ~41.0), (146.5, ~43.5), (148.3, ~42.5), (148.0, ~40.8)
  ]

  val papuaNewGuinea = [
    (131.0, ~1.5), (138.0, ~5.5), (144.0, ~8.0), (150.5, ~10.5),
    (147.0, ~6.5), (141.0, ~2.6), (134.0, ~1.0)
  ]

  val newZealand = [
    (166.5, ~46.2), (170.5, ~45.8), (174.0, ~41.5), (177.5, ~37.7),
    (174.5, ~35.2), (173.0, ~39.0), (169.0, ~43.5)
  ]

  val fijiWest = [
    (177.2, ~18.2), (178.6, ~18.1), (178.7, ~17.3), (177.4, ~17.5)
  ]

  val antarcticaCoastPts = [
    (~179.9, ~77.5), (~160.0, ~77.5), (~135.0, ~74.0), (~100.0, ~72.5),
    (~75.0, ~73.0), (~62.0, ~64.0), (~55.0, ~76.0), (~35.0, ~77.5),
    (~10.0, ~70.5), (15.0, ~70.0), (45.0, ~68.0), (75.0, ~69.0),
    (110.0, ~66.5), (140.0, ~67.0), (168.0, ~71.5), (179.9, ~77.5)
  ]

  val antarcticaPlanar =
    [(~179.9, ~85.0), (179.9, ~85.0)] @ List.rev antarcticaCoastPts

  val worldContinents : continent list = [
    {name = "North America", geometry = mkMultiPoly [naMain, greenland, baffin, cuba]},
    {name = "South America", geometry = mkPoly saMain},
    {name = "Europe", geometry = mkMultiPoly [europeMain, greatBritain, ireland, iceland]},
    {name = "Africa", geometry = mkMultiPoly [africaMain, madagascar]},
    {name = "Asia", geometry = mkMultiPoly [asiaMain, japan, sumatra, borneo, javaIsland, philippines, sriLanka]},
    {name = "Oceania", geometry = mkMultiPoly [australia, tasmania, papuaNewGuinea, newZealand, fijiWest]},
    {name = "Antarctica", geometry = mkPoly antarcticaPlanar}
  ]

  (* Unified Eurasia mainland for worldOutline without internal Ural seam *)
  val eurasiaMain = [
    (~9.3, 38.7), (~9.0, 37.0), (~5.5, 36.0), (~0.5, 38.5),
    (3.2, 42.4), (5.5, 43.3), (10.0, 44.0), (15.5, 38.0),
    (18.5, 40.2), (14.0, 45.2), (19.0, 41.5), (22.5, 36.5),
    (24.0, 38.0), (26.5, 40.5), (27.5, 36.5), (36.0, 36.0),
    (34.5, 31.5), (35.0, 29.5), (43.3, 12.7), (52.0, 15.5),
    (59.8, 22.5), (56.0, 25.0), (50.0, 29.5), (56.5, 26.8),
    (62.0, 25.2), (67.0, 24.8), (73.0, 19.0), (77.5, 8.1),
    (80.3, 13.0), (88.0, 22.0), (93.0, 20.0), (97.5, 16.0),
    (100.0, 13.5), (103.8, 1.3), (104.5, 9.0), (109.0, 12.5),
    (107.0, 20.5), (114.0, 22.3), (120.0, 25.5), (122.0, 31.0),
    (120.0, 35.0), (122.5, 37.5), (118.0, 39.0), (124.5, 40.0),
    (126.5, 35.0), (129.3, 35.1), (129.0, 41.0), (135.5, 44.0),
    (141.0, 53.0), (138.0, 56.5), (155.0, 60.0), (162.0, 59.5),
    (156.5, 51.0), (163.0, 56.0), (175.0, 64.0), (179.9, 65.5),
    (179.9, 67.5), (170.0, 69.5), (140.0, 72.5), (115.0, 73.5),
    (104.0, 77.5), (86.0, 73.5), (70.0, 72.5), (60.0, 68.5),
    (44.0, 67.0), (33.0, 69.0), (28.0, 71.0), (18.0, 69.5),
    (12.0, 65.0), (5.0, 61.0), (6.0, 58.5), (10.5, 59.5),
    (12.5, 56.0), (18.5, 59.5), (22.0, 65.5), (21.5, 60.5),
    (28.0, 60.0), (24.5, 57.5), (21.0, 56.0), (19.0, 54.5),
    (12.0, 54.0), (8.5, 57.0), (8.5, 54.0), (4.5, 52.5),
    (1.5, 50.8), (~4.5, 48.3), (~1.5, 43.5), (~9.0, 43.0)
  ]

  val worldOutline : G.t =
    let
      val allRings = [
        naMain, greenland, baffin, cuba,
        saMain,
        eurasiaMain, greatBritain, ireland, iceland,
        africaMain, madagascar,
        japan, sumatra, borneo, javaIsland, philippines, sriLanka,
        australia, tasmania, papuaNewGuinea, newZealand, fijiWest,
        antarcticaPlanar
      ]
    in
      mkMultiPoly allRings
    end

  (* Build true S^2 worldSphere with polar Antarctica loop *)
  val worldSphere : S2.s2_polygon =
    let
      fun polyFromOpen (pts : (real * real) list) : S2.s2_polygon =
        let
          val s2Pts = Vector.fromList (List.map S2.fromLonLatDeg pts)
          val lp = S2.loopNormalize (S2.loopFromPoints s2Pts)
        in
          S2.fromLoops (Vector.fromList [lp])
        end
      val nonPolar = [
        naMain, greenland, baffin, cuba,
        saMain,
        eurasiaMain, greatBritain, ireland, iceland,
        africaMain, madagascar,
        japan, sumatra, borneo, javaIsland, philippines, sriLanka,
        australia, tasmania, papuaNewGuinea, newZealand, fijiWest
      ]
      (* Antarctica coast without duplicate closing endpoint *)
      val antOpen = [
        (170.0, ~71.5), (140.0, ~67.0), (110.0, ~66.5), (75.0, ~69.0),
        (45.0, ~68.0), (15.0, ~70.0), (~10.0, ~70.5), (~35.0, ~77.5),
        (~55.0, ~76.0), (~62.0, ~64.0), (~75.0, ~73.0), (~100.0, ~72.5),
        (~135.0, ~74.0), (~160.0, ~77.5), (~178.0, ~77.5)
      ]
      val loops = Vector.fromList (List.map (fn pts =>
        S2.loopNormalize (S2.loopFromPoints (Vector.fromList (List.map S2.fromLonLatDeg pts))))
        (antOpen :: nonPolar))
      val _ = polyFromOpen
    in
      S2.fromLoops loops
    end

  fun worldSphereClipped {lon0Deg, lat0Deg, radiusDeg} : G.t =
    GisVizClip.clipSphereToCap {
      lon0Deg = lon0Deg,
      lat0Deg = lat0Deg,
      radiusDeg = radiusDeg
    } worldSphere

  (* ---- Compact Natural-Earth-110m-scale major country outlines ---- *)

  fun mkCountry (iso3, name, cont, popM, gdpK, geom) : country = {
    iso3 = iso3,
    name = name,
    continent = cont,
    populationM = popM,
    gdpPerCapitaK = gdpK,
    geometry = geom
  }

  val worldCountries : country list = [
    mkCountry ("CAN", "Canada", "North America", 40.1, 53.2,
      mkMultiPoly [
        [(~141.0, 60.0), (~141.0, 69.5), (~120.0, 70.0), (~95.0, 72.0),
         (~82.0, 68.0), (~93.0, 58.0), (~80.0, 52.0), (~78.0, 62.0),
         (~64.0, 60.0), (~56.0, 52.0), (~64.0, 46.5), (~68.0, 47.0),
         (~75.0, 45.0), (~83.0, 42.5), (~95.0, 49.0), (~123.0, 49.0),
         (~130.0, 54.5)],
        baffin
      ]),
    mkCountry ("USA", "United States", "North America", 334.9, 81.6,
      mkMultiPoly [
        [(~124.7, 48.5), (~124.0, 40.0), (~117.1, 32.5), (~111.0, 31.3),
         (~105.0, 29.8), (~97.2, 26.0), (~90.0, 29.0), (~82.0, 25.2),
         (~80.2, 26.0), (~81.4, 30.8), (~75.5, 35.5), (~70.0, 41.8),
         (~67.0, 45.0), (~71.5, 45.0), (~76.0, 44.0), (~83.0, 42.5),
         (~95.0, 49.0), (~122.8, 49.0)],
        [(~166.0, 65.5), (~161.0, 55.5), (~148.0, 60.0), (~136.0, 58.0),
         (~141.0, 60.0), (~141.0, 69.5), (~156.0, 71.0)]
      ]),
    mkCountry ("MEX", "Mexico", "North America", 128.5, 13.8,
      mkPoly [(~117.1, 32.5), (~110.0, 23.0), (~105.5, 20.5), (~92.2, 14.6),
              (~88.2, 18.5), (~87.0, 21.4), (~96.5, 19.2), (~97.2, 26.0),
              (~105.0, 29.8), (~111.0, 31.3)]),
    mkCountry ("GRL", "Greenland", "North America", 0.056, 57.1, mkPoly greenland),
    mkCountry ("CUB", "Cuba", "North America", 11.2, 9.5, mkPoly cuba),

    mkCountry ("COL", "Colombia", "South America", 52.2, 7.0,
      mkPoly [(~78.0, 8.5), (~79.0, 1.5), (~75.0, ~0.2), (~70.0, ~4.0),
              (~67.0, 1.5), (~70.5, 7.0), (~71.5, 12.0), (~75.5, 10.5)]),
    mkCountry ("VEN", "Venezuela", "South America", 28.8, 3.6,
      mkPoly [(~71.5, 12.0), (~70.5, 7.0), (~67.0, 1.5), (~61.0, 5.0),
              (~61.0, 10.0)]),
    mkCountry ("PER", "Peru", "South America", 34.4, 7.8,
      mkPoly [(~81.3, ~4.7), (~77.0, ~12.0), (~70.5, ~18.3), (~69.0, ~11.0),
              (~70.0, ~4.0), (~75.0, ~0.2), (~79.0, ~3.5)]),
    mkCountry ("BRA", "Brazil", "South America", 216.4, 10.2,
      mkPoly [(~70.0, ~4.0), (~69.0, ~11.0), (~60.0, ~14.0), (~57.5, ~21.0),
              (~53.5, ~33.5), (~48.0, ~25.5), (~41.0, ~22.0), (~35.0, ~8.0),
              (~35.5, ~5.0), (~49.0, 0.0), (~52.0, 4.3), (~61.0, 5.0),
              (~67.0, 1.5)]),
    mkCountry ("CHL", "Chile", "South America", 19.6, 17.1,
      mkPoly [(~70.5, ~18.3), (~71.5, ~30.0), (~74.0, ~42.0), (~74.5, ~52.0),
              (~68.0, ~55.0), (~67.5, ~52.0), (~70.0, ~42.0), (~69.5, ~30.0),
              (~68.0, ~20.0)]),
    mkCountry ("ARG", "Argentina", "South America", 46.6, 13.7,
      mkPoly [(~68.0, ~22.0), (~69.5, ~30.0), (~70.0, ~42.0), (~67.5, ~52.0),
              (~65.0, ~54.5), (~67.5, ~46.0), (~63.0, ~41.0), (~57.0, ~38.0),
              (~58.0, ~33.0), (~54.0, ~26.0), (~62.0, ~22.0)]),

    mkCountry ("ISL", "Iceland", "Europe", 0.39, 79.0, mkPoly iceland),
    mkCountry ("GBR", "United Kingdom", "Europe", 67.7, 49.4, mkPoly greatBritain),
    mkCountry ("IRL", "Ireland", "Europe", 5.2, 103.6, mkPoly ireland),
    mkCountry ("NOR", "Norway", "Europe", 5.5, 87.9,
      mkPoly [(5.0, 61.0), (6.0, 58.5), (10.5, 59.5), (12.0, 62.0),
              (18.0, 68.0), (29.0, 69.5), (28.0, 71.0), (19.0, 69.5),
              (11.0, 64.5)]),
    mkCountry ("SWE", "Sweden", "Europe", 10.5, 56.3,
      mkPoly [(11.5, 58.0), (13.0, 55.5), (18.5, 59.5), (22.0, 65.5),
              (24.0, 66.0), (20.5, 69.0), (15.0, 64.0), (12.0, 60.5)]),
    mkCountry ("FIN", "Finland", "Europe", 5.6, 53.7,
      mkPoly [(21.5, 60.5), (28.0, 60.0), (30.5, 64.0), (28.5, 70.0),
              (21.0, 69.0), (24.0, 65.8)]),
    mkCountry ("ESP", "Spain", "Europe", 48.3, 33.1,
      mkPoly [(~9.3, 42.0), (~9.0, 37.0), (~5.5, 36.0), (~0.5, 38.5),
              (3.2, 42.4), (~1.8, 43.3), (~9.0, 43.0)]),
    mkCountry ("FRA", "France", "Europe", 68.2, 44.7,
      mkPoly [(~4.5, 48.3), (~1.5, 43.5), (3.2, 42.4), (7.5, 43.8),
              (8.0, 49.0), (2.5, 51.0)]),
    mkCountry ("DEU", "Germany", "Europe", 84.5, 52.8,
      mkPoly [(6.0, 51.0), (8.0, 47.6), (13.5, 48.5), (14.5, 54.0),
              (8.5, 54.8), (6.8, 53.2)]),
    mkCountry ("ITA", "Italy", "Europe", 58.8, 38.4,
      mkPoly [(7.5, 43.8), (12.5, 41.8), (15.5, 38.0), (18.5, 40.2),
              (13.8, 45.6), (11.0, 46.8), (7.2, 45.8)]),
    mkCountry ("POL", "Poland", "Europe", 36.7, 22.1,
      mkPoly [(14.5, 54.0), (14.8, 50.8), (22.5, 49.2), (24.0, 52.0),
              (23.0, 54.4), (19.0, 54.5)]),
    mkCountry ("UKR", "Ukraine", "Europe", 37.0, 5.2,
      mkPoly [(22.5, 48.5), (28.5, 45.5), (36.5, 46.0), (40.0, 49.5),
              (33.5, 52.3), (24.0, 51.8)]),

    mkCountry ("MAR", "Morocco", "Africa", 37.8, 3.8,
      mkPoly [(~13.0, 27.7), (~9.5, 29.0), (~2.0, 32.0), (~2.2, 35.2),
              (~5.5, 35.8), (~9.5, 30.0)]),
    mkCountry ("DZA", "Algeria", "Africa", 45.6, 5.3,
      mkPoly [(~8.5, 27.0), (~2.0, 22.0), (11.5, 23.5), (8.5, 36.8),
              (~2.2, 35.2), (~2.0, 32.0)]),
    mkCountry ("EGY", "Egypt", "Africa", 112.7, 3.5,
      mkPoly [(25.0, 31.6), (25.0, 22.0), (36.8, 22.0), (34.5, 29.5),
              (32.5, 31.2)]),
    mkCountry ("NGA", "Nigeria", "Africa", 223.8, 1.6,
      mkPoly [(2.8, 6.4), (8.5, 4.5), (14.0, 12.5), (10.0, 13.5), (3.6, 11.8)]),
    mkCountry ("ETH", "Ethiopia", "Africa", 126.5, 1.3,
      mkPoly [(34.0, 8.0), (36.0, 4.2), (48.0, 8.0), (42.5, 12.0), (36.5, 14.5)]),
    mkCountry ("KEN", "Kenya", "Africa", 55.1, 2.0,
      mkPoly [(34.0, 0.0), (39.5, ~4.6), (41.5, ~1.5), (41.0, 3.8), (35.0, 4.5)]),
    mkCountry ("COD", "DR Congo", "Africa", 102.3, 0.65,
      mkPoly [(12.2, ~5.8), (22.0, ~11.0), (29.5, ~12.0), (30.5, 3.5),
              (19.0, 5.0), (15.5, ~4.2)]),
    mkCountry ("ZAF", "South Africa", "Africa", 60.4, 6.2,
      mkPoly [(16.5, ~28.6), (18.5, ~34.4), (26.0, ~33.8), (32.8, ~26.8),
              (30.5, ~22.5), (22.0, ~25.0)]),
    mkCountry ("MDG", "Madagascar", "Africa", 30.3, 0.53, mkPoly madagascar),

    mkCountry ("TUR", "Turkey", "Asia", 85.3, 13.0,
      mkPoly [(26.5, 40.5), (27.5, 36.5), (36.0, 36.0), (44.5, 37.5),
              (41.5, 41.5), (29.0, 41.2)]),
    mkCountry ("SAU", "Saudi Arabia", "Asia", 36.9, 28.9,
      mkPoly [(34.8, 29.0), (43.0, 16.5), (52.0, 19.0), (55.0, 24.0),
              (48.5, 29.2), (38.0, 32.0)]),
    mkCountry ("IRN", "Iran", "Asia", 89.2, 4.5,
      mkPoly [(44.5, 39.0), (48.5, 30.0), (61.0, 25.2), (61.5, 34.0),
              (54.0, 37.5)]),
    mkCountry ("RUS", "Russia", "Asia", 144.4, 13.8,
      mkPoly [(28.0, 59.5), (32.0, 52.0), (40.0, 47.0), (48.0, 46.0),
              (56.0, 51.0), (80.0, 54.0), (115.0, 50.0), (135.0, 44.0),
              (141.0, 53.0), (156.5, 51.0), (163.0, 56.0), (179.9, 65.5),
              (179.9, 67.5), (140.0, 72.5), (104.0, 77.5), (70.0, 72.5),
              (44.0, 67.0), (31.0, 69.0)]),
    mkCountry ("IND", "India", "Asia", 1428.6, 2.5,
      mkPoly [(68.2, 23.8), (73.0, 19.0), (77.5, 8.1), (80.3, 13.0),
              (88.5, 22.0), (96.0, 27.5), (89.0, 27.0), (78.0, 34.0),
              (74.0, 32.0), (70.5, 27.0)]),
    mkCountry ("CHN", "China", "Asia", 1410.7, 12.6,
      mkPoly [(74.0, 39.5), (80.0, 32.0), (96.0, 28.0), (101.0, 21.5),
              (108.5, 21.5), (114.0, 22.3), (120.0, 25.5), (122.0, 31.0),
              (122.5, 37.5), (118.0, 39.0), (124.5, 40.5), (134.0, 48.0),
              (121.0, 53.0), (115.0, 49.5), (90.0, 48.0), (80.0, 44.5)]),
    mkCountry ("THA", "Thailand", "Asia", 71.8, 7.2,
      mkPoly [(98.5, 19.5), (99.5, 8.0), (102.0, 7.0), (105.5, 15.0),
              (101.0, 20.0)]),
    mkCountry ("IDN", "Indonesia", "Asia", 277.5, 4.9,
      mkMultiPoly [sumatra, borneo, javaIsland]),
    mkCountry ("JPN", "Japan", "Asia", 124.5, 33.8, mkPoly japan),
    mkCountry ("KOR", "South Korea", "Asia", 51.7, 33.1,
      mkPoly [(126.2, 34.5), (129.3, 35.1), (128.6, 38.4), (126.3, 37.8)]),

    mkCountry ("AUS", "Australia", "Oceania", 26.6, 64.7, mkMultiPoly [australia, tasmania]),
    mkCountry ("PNG", "Papua New Guinea", "Oceania", 10.3, 3.0, mkPoly papuaNewGuinea),
    mkCountry ("NZL", "New Zealand", "Oceania", 5.2, 48.5, mkPoly newZealand),
    mkCountry ("FJI", "Fiji", "Oceania", 0.93, 5.9, mkPoly fijiWest),

    mkCountry ("ATA", "Antarctica", "Antarctica", 0.004, 0.0, mkPoly antarcticaPlanar)
  ]

  fun toUpperAscii (s : string) : string =
    String.map (fn c =>
      if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32) else c) s

  fun countryByIso (iso : string) : country option =
    let
      val key = toUpperAscii iso
    in
      List.find (fn c => #iso3 c = key) worldCountries
    end

  val majorCities : city list = [
    {name = "London", countryIso = "GBR", lonDeg = ~0.1276, latDeg = 51.5072, populationM = 9.6},
    {name = "Paris", countryIso = "FRA", lonDeg = 2.3522, latDeg = 48.8566, populationM = 11.2},
    {name = "Reykjavik", countryIso = "ISL", lonDeg = ~21.9426, latDeg = 64.1466, populationM = 0.24},
    {name = "Moscow", countryIso = "RUS", lonDeg = 37.6173, latDeg = 55.7558, populationM = 12.7},
    {name = "Cairo", countryIso = "EGY", lonDeg = 31.2357, latDeg = 30.0444, populationM = 22.2},
    {name = "Nairobi", countryIso = "KEN", lonDeg = 36.8219, latDeg = ~1.2921, populationM = 5.3},
    {name = "Cape Town", countryIso = "ZAF", lonDeg = 18.4241, latDeg = ~33.9249, populationM = 4.9},
    {name = "Lagos", countryIso = "NGA", lonDeg = 3.3792, latDeg = 6.5244, populationM = 15.9},
    {name = "Mumbai", countryIso = "IND", lonDeg = 72.8777, latDeg = 19.0760, populationM = 21.3},
    {name = "Beijing", countryIso = "CHN", lonDeg = 116.4074, latDeg = 39.9042, populationM = 21.8},
    {name = "Tokyo", countryIso = "JPN", lonDeg = 139.6917, latDeg = 35.6895, populationM = 37.2},
    {name = "Jakarta", countryIso = "IDN", lonDeg = 106.8456, latDeg = ~6.2088, populationM = 11.2},
    {name = "Sydney", countryIso = "AUS", lonDeg = 151.2093, latDeg = ~33.8688, populationM = 5.1},
    {name = "Auckland", countryIso = "NZL", lonDeg = 174.7633, latDeg = ~36.8485, populationM = 1.7},
    {name = "New York", countryIso = "USA", lonDeg = ~74.0060, latDeg = 40.7128, populationM = 18.9},
    {name = "Los Angeles", countryIso = "USA", lonDeg = ~118.2437, latDeg = 34.0522, populationM = 12.5},
    {name = "Anchorage", countryIso = "USA", lonDeg = ~149.9003, latDeg = 61.2181, populationM = 0.29},
    {name = "Mexico City", countryIso = "MEX", lonDeg = ~99.1332, latDeg = 19.4326, populationM = 22.3},
    {name = "Bogota", countryIso = "COL", lonDeg = ~74.0721, latDeg = 4.7110, populationM = 11.5},
    {name = "Sao Paulo", countryIso = "BRA", lonDeg = ~46.6333, latDeg = ~23.5505, populationM = 22.6},
    {name = "Buenos Aires", countryIso = "ARG", lonDeg = ~58.3816, latDeg = ~34.6037, populationM = 15.5},
    {name = "Santiago", countryIso = "CHL", lonDeg = ~70.6693, latDeg = ~33.4489, populationM = 6.9}
  ]

  (* ---- Synthetic DEM and choropleth fixtures ---- *)

  val maxDemCells : IntInf.int = 16777216

  fun makeSyntheticDem {cols, rows, bounds : G.bbox} : dem_grid =
    let
      val cellCount = IntInf.* (IntInf.fromInt cols, IntInf.fromInt rows)
      val _ =
        if cols < 2 orelse rows < 2 then
          E.fail (E.InvalidGeometry, "GeoWorld.makeSyntheticDem: cols and rows must be >= 2")
        else if IntInf.> (cellCount, maxDemCells) then
          E.fail (E.InvalidGeometry, "GeoWorld.makeSyntheticDem: grid size exceeds memory safety limit")
        else if not (Real.isFinite (#minX bounds) andalso Real.isFinite (#minY bounds)
                     andalso Real.isFinite (#maxX bounds) andalso Real.isFinite (#maxY bounds))
                orelse #maxX bounds <= #minX bounds orelse #maxY bounds <= #minY bounds
        then
          E.fail (E.InvalidGeometry, "GeoWorld.makeSyntheticDem: invalid bounds")
        else ()
      val dLon = (#maxX bounds - #minX bounds) / Real.fromInt (cols - 1)
      val dLat = (#maxY bounds - #minY bounds) / Real.fromInt (rows - 1)
      val _ =
        if not (Real.isFinite dLon andalso Real.isFinite dLat) then
          E.fail (E.InvalidGeometry, "GeoWorld.makeSyntheticDem: bounds span overflow")
        else ()
      val elevs = Vector.tabulate (cols * rows, fn idx =>
        let
          val r = idx div cols
          val c = idx mod cols
          val u = Real.fromInt c / Real.fromInt (cols - 1)
          val v = Real.fromInt r / Real.fromInt (rows - 1)
          val dx1 = u - 0.35
          val dy1 = v - 0.60
          val peak1 = 2650.0 * Math.exp (~18.0 * (dx1 * dx1 + dy1 * dy1))
          val dx2 = u - 0.72
          val dy2 = v - 0.42
          val peak2 = 1950.0 * Math.exp (~22.0 * (dx2 * dx2 + dy2 * dy2))
          val ridge = 720.0 * Math.sin (3.141592653589793 * u) * Math.sin (3.141592653589793 * v)
          val valley = 180.0 * Math.cos (8.0 * u + 3.0 * v) * Math.sin (6.0 * v)
        in
          Real.max (0.0, peak1 + peak2 + ridge + valley)
        end)
    in
      {
        width = cols,
        height = rows,
        lonMinDeg = #minX bounds,
        latMinDeg = #minY bounds,
        dLonDeg = dLon,
        dLatDeg = dLat,
        elevationsMeters = elevs
      }
    end

  val syntheticDem : dem_grid =
    makeSyntheticDem {
      cols = 60,
      rows = 40,
      bounds = {minX = ~10.0, minY = 35.0, maxX = 20.0, maxY = 55.0}
    }

  val syntheticChoroplethData : choropleth_datum list =
    List.map (fn c =>
      let
        val v = #gdpPerCapitaK c
        val cat =
          if v >= 45.0 then "High"
          else if v >= 12.0 then "Upper-Middle"
          else if v >= 3.5 then "Lower-Middle"
          else "Developing"
      in
        {
          iso3 = #iso3 c,
          name = #name c,
          continent = #continent c,
          value = v,
          category = cat
        }
      end) worldCountries
end
