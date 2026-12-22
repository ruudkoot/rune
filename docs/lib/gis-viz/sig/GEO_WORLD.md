# signature GEO_WORLD

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_WORLD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_world\_sig.sml](../../../../lib/gis/viz/geo_world_sig.sml) |

## Synopsis

```sml
signature GEO_WORLD
structure GeoWorld :> GEO_WORLD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoWorld`](../str/GeoWorld.md) | Compact public-domain Natural-Earth-110m-scale world continent and country outlines, major cities, and synthetic terrain/choropleth fixtures (docs/plans/lib/gis.md, M17). | [lib/gis/viz/geo\_world.sml](../../../../lib/gis/viz/geo_world.sml) |

Compact public-domain Natural-Earth-110m-scale world continent and country
outlines, major cities, and synthetic terrain/choropleth fixtures for
offline cartographic rendering and `runedoc` galleries.

## Contents

[Types](#types) &middot;
[World outlines and country lookup](#world-outlines-and-country-lookup) &middot;
[Cities and synthetic fixtures](#cities-and-synthetic-fixtures)

## Interface

<pre>
signature GEO_WORLD =
sig
  type <a href="#type-continent">continent</a> = {
    <a href="#fld-continent.name">name</a> : string,
    <a href="#fld-continent.geometry">geometry</a> : GeoGeom.t
  }
  type <a href="#type-country">country</a> = {
    <a href="#fld-country.iso3">iso3</a> : string,
    <a href="#fld-country.name">name</a> : string,
    <a href="#fld-country.continent">continent</a> : string,
    <a href="#fld-country.populationm">populationM</a> : real,
    <a href="#fld-country.gdppercapitak">gdpPerCapitaK</a> : real,
    <a href="#fld-country.geometry">geometry</a> : GeoGeom.t
  }
  type <a href="#type-city">city</a> = {
    <a href="#fld-city.name">name</a> : string,
    <a href="#fld-city.countryiso">countryIso</a> : string,
    <a href="#fld-city.londeg">lonDeg</a> : real,
    <a href="#fld-city.latdeg">latDeg</a> : real,
    <a href="#fld-city.populationm">populationM</a> : real
  }
  type <a href="#type-dem_grid">dem_grid</a> = {
    <a href="#fld-dem_grid.width">width</a> : int,
    <a href="#fld-dem_grid.height">height</a> : int,
    <a href="#fld-dem_grid.lonmindeg">lonMinDeg</a> : real,
    <a href="#fld-dem_grid.latmindeg">latMinDeg</a> : real,
    <a href="#fld-dem_grid.dlondeg">dLonDeg</a> : real,
    <a href="#fld-dem_grid.dlatdeg">dLatDeg</a> : real,
    <a href="#fld-dem_grid.elevationsmeters">elevationsMeters</a> : real vector
  }
  type <a href="#type-choropleth_datum">choropleth_datum</a> = {
    <a href="#fld-choropleth_datum.iso3">iso3</a> : string,
    <a href="#fld-choropleth_datum.name">name</a> : string,
    <a href="#fld-choropleth_datum.continent">continent</a> : string,
    <a href="#fld-choropleth_datum.value">value</a> : real,
    <a href="#fld-choropleth_datum.category">category</a> : string
  }
  val <a href="#val-worldcontinents">worldContinents</a> : continent list
  val <a href="#val-worldcountries">worldCountries</a> : country list
  val <a href="#val-countrybyiso">countryByIso</a> : string -&gt; country option
  val <a href="#val-worldoutline">worldOutline</a> : GeoGeom.t
  val <a href="#val-worldsphere">worldSphere</a> : GeoSphere.s2_polygon
  val <a href="#val-worldsphereclipped">worldSphereClipped</a> : {
    <a href="#fld-worldsphereclipped.lon0deg">lon0Deg</a> : real,
    <a href="#fld-worldsphereclipped.lat0deg">lat0Deg</a> : real,
    <a href="#fld-worldsphereclipped.radiusdeg">radiusDeg</a> : real
  } -&gt; GeoGeom.t
  val <a href="#val-majorcities">majorCities</a> : city list
  val <a href="#val-syntheticdem">syntheticDem</a> : dem_grid
  val <a href="#val-makesyntheticdem">makeSyntheticDem</a> : {
    <a href="#fld-makesyntheticdem.cols">cols</a> : int,
    <a href="#fld-makesyntheticdem.rows">rows</a> : int,
    <a href="#fld-makesyntheticdem.bounds">bounds</a> : GeoGeom.bbox
  } -&gt; dem_grid
  val <a href="#val-syntheticchoroplethdata">syntheticChoroplethData</a> : choropleth_datum list
end
</pre>

## Types

### <a name="type-continent"></a>`continent`

```sml
type continent = {
  name : string,
  geometry : GeoGeom.t
}
```

Named continental landmass outline in WGS 84 degrees (`SRID = SOME 4326`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-continent.name"></a>`name` | `string` |  |
| <a name="fld-continent.geometry"></a>`geometry` | `GeoGeom.t` |  |

### <a name="type-country"></a>`country`

```sml
type country = {
  iso3 : string,
  name : string,
  continent : string,
  populationM : real,
  gdpPerCapitaK : real,
  geometry : GeoGeom.t
}
```

Simplified country outline with ISO 3166-1 alpha-3 code and summary metrics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-country.iso3"></a>`iso3` | `string` |  |
| <a name="fld-country.name"></a>`name` | `string` |  |
| <a name="fld-country.continent"></a>`continent` | `string` |  |
| <a name="fld-country.populationm"></a>`populationM` | `real` |  |
| <a name="fld-country.gdppercapitak"></a>`gdpPerCapitaK` | `real` |  |
| <a name="fld-country.geometry"></a>`geometry` | `GeoGeom.t` |  |

### <a name="type-city"></a>`city`

```sml
type city = {
  name : string,
  countryIso : string,
  lonDeg : real,
  latDeg : real,
  populationM : real
}
```

Major world city with WGS 84 coordinates and metro population in millions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-city.name"></a>`name` | `string` |  |
| <a name="fld-city.countryiso"></a>`countryIso` | `string` |  |
| <a name="fld-city.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-city.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-city.populationm"></a>`populationM` | `real` |  |

### <a name="type-dem_grid"></a>`dem_grid`

```sml
type dem_grid = {
  width : int,
  height : int,
  lonMinDeg : real,
  latMinDeg : real,
  dLonDeg : real,
  dLatDeg : real,
  elevationsMeters : real vector
}
```

Regular synthetic digital elevation model grid in WGS 84 degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dem_grid.width"></a>`width` | `int` |  |
| <a name="fld-dem_grid.height"></a>`height` | `int` |  |
| <a name="fld-dem_grid.lonmindeg"></a>`lonMinDeg` | `real` |  |
| <a name="fld-dem_grid.latmindeg"></a>`latMinDeg` | `real` |  |
| <a name="fld-dem_grid.dlondeg"></a>`dLonDeg` | `real` |  |
| <a name="fld-dem_grid.dlatdeg"></a>`dLatDeg` | `real` |  |
| <a name="fld-dem_grid.elevationsmeters"></a>`elevationsMeters` | `real vector` |  |

### <a name="type-choropleth_datum"></a>`choropleth_datum`

```sml
type choropleth_datum = {
  iso3 : string,
  name : string,
  continent : string,
  value : real,
  category : string
}
```

Thematic choropleth datum keyed by ISO 3166-1 alpha-3 country code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-choropleth_datum.iso3"></a>`iso3` | `string` |  |
| <a name="fld-choropleth_datum.name"></a>`name` | `string` |  |
| <a name="fld-choropleth_datum.continent"></a>`continent` | `string` |  |
| <a name="fld-choropleth_datum.value"></a>`value` | `real` |  |
| <a name="fld-choropleth_datum.category"></a>`category` | `string` |  |

## World outlines and country lookup

### <a name="val-worldcontinents"></a>`worldContinents`

```sml
val worldContinents : continent list
```

Seven continental landmasses (`North America`, `South America`, `Europe`, `Africa`, `Asia`, `Oceania`, `Antarctica`).

![Natural Earth 110m-scale continental outlines projected in Equal Earth with graticule.](../fig/GEO_WORLD-val-worldcontinents.svg)

<details><summary>Code</summary>

```sml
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
```

</details>

**Example** `List.length GeoWorld.worldContinents = 7`

### <a name="val-worldcountries"></a>`worldCountries`

```sml
val worldCountries : country list
```

Compact catalog of major world countries in WGS 84 (`SRID = SOME 4326`).

![World country outlines shaded by synthetic GDP per capita (ColorPalette.viridis).](../fig/GEO_WORLD-val-worldcountries.svg)

<details><summary>Code</summary>

```sml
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
```

</details>

**Example** `List.length GeoWorld.worldCountries >= 30`

### <a name="val-countrybyiso"></a>`countryByIso`

```sml
val countryByIso : string -> country option
```

`countryByIso iso` looks up a country by case-insensitive ISO 3166-1 alpha-3 code.

**Example** `case GeoWorld.countryByIso "jpn" of SOME c => #iso3 c = "JPN" | NONE => false`

### <a name="val-worldoutline"></a>`worldOutline`

```sml
val worldOutline : GeoGeom.t
```

Combined world landmass `MultiPolygon` in WGS 84 (`SRID = SOME 4326`).

**Example** `GeoGeom.geomTypeName GeoWorld.worldOutline = "MultiPolygon"`

### <a name="val-worldsphere"></a>`worldSphere`

```sml
val worldSphere : GeoSphere.s2_polygon
```

Unit-sphere `S^2` world landmass polygon handling poles and the antimeridian without seams.

**Example** `not (GeoSphere.polygonIsEmpty GeoWorld.worldSphere)`

### <a name="val-worldsphereclipped"></a>`worldSphereClipped`

```sml
val worldSphereClipped : {
  lon0Deg : real,
  lat0Deg : real,
  radiusDeg : real
} -> GeoGeom.t
```

`worldSphereClipped cfg` clips [`worldSphere`](#val-worldsphere) to a spherical cap of `radiusDeg` centered at `(lon0Deg, lat0Deg)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if inputs are non-finite or `|lat0Deg| > 90.0`.

**Example** `not (GeoGeom.isEmpty (GeoWorld.worldSphereClipped {lon0Deg = 0.0, lat0Deg = 20.0, radiusDeg = 89.5}))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-worldsphereclipped.lon0deg"></a>`lon0Deg` | `real` |  |
| <a name="fld-worldsphereclipped.lat0deg"></a>`lat0Deg` | `real` |  |
| <a name="fld-worldsphereclipped.radiusdeg"></a>`radiusDeg` | `real` |  |

## Cities and synthetic fixtures

### <a name="val-majorcities"></a>`majorCities`

```sml
val majorCities : city list
```

Representative global cities spanning all inhabited continents.

![Major world cities overlaid on worldOutline sized by metro population.](../fig/GEO_WORLD-val-majorcities.svg)

<details><summary>Code</summary>

```sml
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
```

</details>

**Example** `List.length GeoWorld.majorCities >= 20`

### <a name="val-syntheticdem"></a>`syntheticDem`

```sml
val syntheticDem : dem_grid
```

Default 60 x 40 synthetic alpine-coastal DEM grid (`[-10, 20] x [35, 55]` deg).

![Synthetic alpine-coastal DEM relief (60 x 40 grid) rendered with perceptual terrain shading.](../fig/GEO_WORLD-val-syntheticdem.svg)

<details><summary>Code</summary>

```sml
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
```

</details>

**Example** `#width GeoWorld.syntheticDem = 60 andalso #height GeoWorld.syntheticDem = 40`

### <a name="val-makesyntheticdem"></a>`makeSyntheticDem`

```sml
val makeSyntheticDem : {
  cols : int,
  rows : int,
  bounds : GeoGeom.bbox
} -> dem_grid
```

`makeSyntheticDem cfg` generates a deterministic `cols x rows` synthetic elevation grid over `bounds`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `cols < 2`, `rows < 2`, or `bounds` is invalid.

**Example** `let val d = GeoWorld.makeSyntheticDem {cols = 12, rows = 8, bounds = {minX = 0.0, minY = 0.0, maxX = 6.0, maxY = 4.0}} in Vector.length (#elevationsMeters d) = 96 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makesyntheticdem.cols"></a>`cols` | `int` |  |
| <a name="fld-makesyntheticdem.rows"></a>`rows` | `int` |  |
| <a name="fld-makesyntheticdem.bounds"></a>`bounds` | `GeoGeom.bbox` |  |

### <a name="val-syntheticchoroplethdata"></a>`syntheticChoroplethData`

```sml
val syntheticChoroplethData : choropleth_datum list
```

Deterministic synthetic choropleth dataset matching [`worldCountries`](#val-worldcountries) ISO3 codes.

**Example** `List.length GeoWorld.syntheticChoroplethData = List.length GeoWorld.worldCountries`

## See also

`GEO_GEOM`, `GEO_SPHERE`, [`GEO_LABEL`](../sig/GEO_LABEL.md)

---

<sub>Generated by runedoc from lib/gis/viz/geo\_world\_sig.sml; do not edit.</sub>
