(* Compact public-domain Natural-Earth-110m-scale world continent and country
   outlines, major cities, and synthetic terrain/choropleth fixtures for
   offline cartographic rendering and `runedoc` galleries.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_SPHERE`, `GEO_LABEL` *)
signature GEO_WORLD =
sig
  (* ---- Types ---- *)

  (* Named continental landmass outline in WGS 84 degrees (`SRID = SOME 4326`). *)
  type continent = {
    name : string,
    geometry : GeoGeom.t
  }

  (* Simplified country outline with ISO 3166-1 alpha-3 code and summary metrics. *)
  type country = {
    iso3 : string,
    name : string,
    continent : string,
    populationM : real,
    gdpPerCapitaK : real,
    geometry : GeoGeom.t
  }

  (* Major world city with WGS 84 coordinates and metro population in millions. *)
  type city = {
    name : string,
    countryIso : string,
    lonDeg : real,
    latDeg : real,
    populationM : real
  }

  (* Regular synthetic digital elevation model grid in WGS 84 degrees. *)
  type dem_grid = {
    width : int,
    height : int,
    lonMinDeg : real,
    latMinDeg : real,
    dLonDeg : real,
    dLatDeg : real,
    elevationsMeters : real vector
  }

  (* Thematic choropleth datum keyed by ISO 3166-1 alpha-3 country code. *)
  type choropleth_datum = {
    iso3 : string,
    name : string,
    continent : string,
    value : real,
    category : string
  }

  (* ---- World outlines and country lookup ---- *)

  (* Seven continental landmasses (`North America`, `South America`, `Europe`, `Africa`, `Asia`, `Oceania`, `Antarctica`).

     Figure: Natural Earth 110m-scale continental outlines projected in Equal Earth with graticule.

         let
           val book = FontBook.default ()
           val pal = ColorPalette.okabeIto
           val feats = List.tabulate (List.length worldContinents, fn i =>
             let
               val c = List.nth (worldContinents, i)
               val col = Color.withAlpha 0.65 (Vector.sub (pal, i mod Vector.length pal))
             in
               {id = #name c, geometry = #geometry c,
                style = SOME {fill = SOME col, stroke = SOME (Color.fromRgb8 (45, 55, 65)), strokeWidthPt = 0.6, dash = []}}
             end)
           val m = GeoMap.withFontBook book
             (GeoMap.withTitle "Natural Earth Continents (Equal Earth)"
               (GeoMap.withSize (440.0, 240.0)
                 (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                   (GeoMap.addPolygons {
                     id = "continents",
                     features = feats,
                     defaultStyle = {fill = SOME (Color.fromRgb8 (210, 220, 210)), stroke = SOME Color.black, strokeWidthPt = 0.5, dash = []}
                   } GeoMap.empty))))
         in
           GeoMap.toDraw m
         end

     Example: `List.length GeoWorld.worldContinents = 7` *)
  val worldContinents : continent list

  (* Compact catalog of major world countries in WGS 84 (`SRID = SOME 4326`).

     Figure: World country outlines shaded by synthetic GDP per capita (`ColorPalette.viridis`).

         let
           val book = FontBook.default ()
           val feats = List.map (fn c => {id = #iso3 c, geometry = #geometry c, value = SOME (#gdpPerCapitaK c)}) worldCountries
           val m = GeoMap.withFontBook book
             (GeoMap.withTitle "World Countries Choropleth Baseline"
               (GeoMap.withSize (460.0, 240.0)
                 (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                   (GeoMap.addChoropleth {
                     id = "countries",
                     features = feats,
                     colorScale = VizScale.Sequential ColorPalette.viridis,
                     domain = (0.0, 85.0),
                     noDataColor = Color.fromRgb8 (215, 220, 225),
                     noDataLabel = NONE,
                     legendTitle = SOME "GDP/cap ($k)",
                     precision = SOME 0,
                     stroke = SOME Color.white,
                     strokeWidthPt = 0.4
                   } GeoMap.empty))))
         in
           GeoMap.toDraw m
         end

     Example: `List.length GeoWorld.worldCountries >= 30` *)
  val worldCountries : country list

  (* `countryByIso iso` looks up a country by case-insensitive ISO 3166-1 alpha-3 code.

     Example: `case GeoWorld.countryByIso "jpn" of SOME c => #iso3 c = "JPN" | NONE => false` *)
  val countryByIso : string -> country option

  (* Combined world landmass `MultiPolygon` in WGS 84 (`SRID = SOME 4326`).

     Example: `GeoGeom.geomTypeName GeoWorld.worldOutline = "MultiPolygon"` *)
  val worldOutline : GeoGeom.t

  (* Unit-sphere `S^2` world landmass polygon handling poles and the antimeridian without seams.

     Example: `not (GeoSphere.polygonIsEmpty GeoWorld.worldSphere)` *)
  val worldSphere : GeoSphere.s2_polygon

  (* `worldSphereClipped cfg` clips `worldSphere` to a spherical cap of `radiusDeg` centered at `(lon0Deg, lat0Deg)`.

     Raises: `GisError.GisError` with `InvalidGeometry` if inputs are non-finite or `|lat0Deg| > 90.0`.

     Example: `not (GeoGeom.isEmpty (GeoWorld.worldSphereClipped {lon0Deg = 0.0, lat0Deg = 20.0, radiusDeg = 89.5}))` *)
  val worldSphereClipped : {
    lon0Deg : real,
    lat0Deg : real,
    radiusDeg : real
  } -> GeoGeom.t

  (* ---- Cities and synthetic fixtures ---- *)

  (* Representative global cities spanning all inhabited continents.

     Figure: Major world cities overlaid on `worldOutline` sized by metro population.

         let
           val book = FontBook.default ()
           val feats = List.map (fn c => {id = #name c, lonLat = (#lonDeg c, #latDeg c), value = #populationM c}) majorCities
           val m = GeoMap.withFontBook book
             (GeoMap.withTitle "Global Cities & World Outline"
               (GeoMap.withSize (460.0, 240.0)
                 (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                   (GeoMap.addBubbles {
                     id = "cities",
                     features = feats,
                     sizeScale = VizScale.AreaLinear,
                     domain = (0.2, 38.0),
                     radiusRangePt = (2.2, 9.5),
                     fill = Color.withAlpha 0.65 (Vector.sub (ColorPalette.okabeIto, 5)),
                     stroke = Color.black,
                     strokeWidthPt = 0.6,
                     legendTitle = SOME "Pop (M)",
                     legendValues = [5.0, 20.0, 35.0]
                   } (GeoMap.addPolygons {
                     id = "land",
                     features = [{id = "world", geometry = worldOutline, style = NONE}],
                     defaultStyle = {fill = SOME (Color.fromRgb8 (230, 234, 228)), stroke = SOME (Color.fromRgb8 (120, 130, 135)), strokeWidthPt = 0.5, dash = []}
                   } GeoMap.empty)))))
         in
           GeoMap.toDraw m
         end

     Example: `List.length GeoWorld.majorCities >= 20` *)
  val majorCities : city list

  (* Default 60 x 40 synthetic alpine-coastal DEM grid (`[-10, 20] x [35, 55]` deg).

     Figure: Synthetic alpine-coastal DEM relief (`60 x 40` grid) rendered with perceptual terrain shading.

         let
           val book = FontBook.default ()
           val d = syntheticDem
           val w = #width d
           val h = #height d
           val elevs = #elevationsMeters d
           val img = Image.tabulate {
             width = w, height = h, layout = Image.Rgba8,
             colorSpace = Image.SRgb, alpha = Image.Unassociated
           } (fn (x, y) =>
             let
               val r = (h - 1) - y
               val z = Vector.sub (elevs, r * w + x)
               val u = Real.max (0.0, Real.min (1.0, z / 2800.0))
               val {r = cr, g = cg, b = cb, ...} = Color.toSrgb (ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis u)
             in
               (cr, cg, cb, 1.0)
             end)
           val bbox = {
             minX = #lonMinDeg d,
             minY = #latMinDeg d,
             maxX = #lonMinDeg d + Real.fromInt (w - 1) * #dLonDeg d,
             maxY = #latMinDeg d + Real.fromInt (h - 1) * #dLatDeg d
           }
           val m = GeoMap.withFontBook book
             (GeoMap.withTitle "Synthetic Alpine-Coastal DEM Relief"
               (GeoMap.withSize (420.0, 240.0)
                 (GeoMap.withExtent {minX = ~12.0, minY = 33.0, maxX = 22.0, maxY = 57.0}
                   (GeoMap.withCrs Crs.crs84
                     (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                       (GeoMap.addPolygons {
                         id = "europe",
                         features = List.map (fn c => {id = #iso3 c, geometry = #geometry c, style = NONE})
                           (List.filter (fn c => #continent c = "Europe") worldCountries),
                         defaultStyle = {fill = NONE, stroke = SOME (Color.withAlpha 0.75 Color.white), strokeWidthPt = 0.7, dash = []}
                       } (GeoMap.addRasterOverlay {
                         id = "dem",
                         image = img,
                         bounds = bbox,
                         crs = SOME Crs.crs84,
                         opacity = 0.92
                       } GeoMap.empty)))))))
         in
           GeoMap.toDraw m
         end

     Example: `#width GeoWorld.syntheticDem = 60 andalso #height GeoWorld.syntheticDem = 40` *)
  val syntheticDem : dem_grid

  (* `makeSyntheticDem cfg` generates a deterministic `cols x rows` synthetic elevation grid over `bounds`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `cols < 2`, `rows < 2`, or `bounds` is invalid.

     Example: `let val d = GeoWorld.makeSyntheticDem {cols = 12, rows = 8, bounds = {minX = 0.0, minY = 0.0, maxX = 6.0, maxY = 4.0}} in Vector.length (#elevationsMeters d) = 96 end` *)
  val makeSyntheticDem : {
    cols : int,
    rows : int,
    bounds : GeoGeom.bbox
  } -> dem_grid

  (* Deterministic synthetic choropleth dataset matching `worldCountries` ISO3 codes.

     Example: `List.length GeoWorld.syntheticChoroplethData = List.length GeoWorld.worldCountries` *)
  val syntheticChoroplethData : choropleth_datum list
end
