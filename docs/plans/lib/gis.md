# Roadmap: Pure Standard ML Geospatial & GIS Suite (`lib/gis`, `lib/gis/io`, `lib/gis/raster`, `lib/gis/sqlite`, `lib/gis/viz`, `lib/gis/geoip`, `lib/gis/network`)

Rune already provides a rich pure-Standard ML '97 foundation across binary
codecs (`lib/binary`, `lib/checksum`, `lib/compress`), text and structured
formats (`lib/unicode`, `lib/encoding`, `lib/json`, `lib/xml`, `lib/zip`,
`lib/pretty`, `lib/source`, `lib/calendar`), networking (`lib/net/addr`),
databases (`lib/sqlite` with `SqliteRtree`), numerical mathematics and graph
algorithms (`lib/math`, `lib/graph`), and graphics and visualization
(`lib/geom2d` with `Geom2dSpatial` and `Geom2dMesh`, `lib/geom3d`, `lib/color`,
`lib/exif`, `lib/image`, `lib/tiff`, `lib/font`, `lib/draw`, `lib/viz`,
`lib/plot`, `lib/svg/draw`, `lib/pdf/draw`).

Originating from `CAP-A078` (`lib/gis`) in `docs/plans/lib/missing1.md` and
refined through a comprehensive architectural design review (`D1`–`D11`), this
roadmap plans **seven strictly acyclic, `RuneOnly` pure-SML '97 libraries**
under `lib/gis/*` alongside **four targeted lower-layer cross-library refactors**
in `lib/geom2d`, `lib/tiff`, `lib/exif`, and `lib/viz`, with **zero C FFI**
(`no _prim`), compiled, tested, and documented exclusively by Rune (`bin/rune`
on `bin/runevm`):

- **Pure-Native Core Geospatial Geometry, Planar & Spherical $S^2$ Topology,
  Geodesy, CRS/PROJ, Spatial Indexing & Full DGGS Suite (`lib/gis`,
  `Area: Geospatial and GIS`):**
  Zero dependency on external container, database, raster, network, or graphics
  libraries (`requires binary collections unicode source pretty geom2d math end`).
  Synthesizes the architectures and algorithms of **GEOS / JTS / Shapely**,
  **Google S2Geometry**, **GeographicLib (Karney)**, **PROJ**, **Uber H3**, and
  **PostGIS**:
  - **OGC Simple Features 1.2.1 & Text/Binary Wire Codecs (`GeoGeom`, `Wkt`,
    `Wkb`, `Polyline`):** All 7 linear geometry types (`Point`, `LineString`,
    `Polygon`, `MultiPoint`, `MultiLineString`, `MultiPolygon`,
    `GeometryCollection`) across `XY`, `XYZ`, `XYM`, and `XYZM` coordinate
    dimensions, `EMPTY` geometries, optional integer `SRID`, ISO curve-type
    linearization on WKT/WKB import, full WKT/EWKT, ISO/PostGIS EWKB/GeoPackage
    WKB, and Google Polyline5 / Valhalla Polyline6 encoding.
  - **Planar GEOS/JTS Topology & Constructive Engine (`GeoTopo`, `GeoPrepared`,
    `GeoOverlay`, `GeoBuffer`, `GeoValid`):** Complete DE-9IM (`relate` matrix
    and all 11 OGC named predicates), indexed `PreparedGeometry` for fast
    1-to-many queries, robust snap-rounded sweep-line boolean overlays
    (`union`, `unaryUnion`/`cascadedUnion`, `intersection`, `difference`,
    `symDifference`, `polygonize`, `lineMerge`, `node`), full `buffer`
    (positive/negative, `CapRound`/`CapFlat`/`CapSquare`,
    `JoinRound`/`JoinMitre`/`JoinBevel`, single-sided), `isValid`/`isValidDetail`
    with exact invalidity reason & witness point plus `makeValid` ring/linework
    repair, Douglas-Peucker / Visvalingam-Whyatt / topology-preserving
    simplification, `polylabel` (Garcia-Castellanos / Mapbox pole of
    inaccessibility), Hausdorff & discrete Fréchet distance, linear referencing
    (`lineInterpolatePoint`, `lineLocatePoint`, `lineSubstring`), concave hull
    / Delaunay / Voronoi over `Geom2dMesh`, and RFC 7946 antimeridian
    cutting/wrapping.
  - **Full Unit-Sphere $S^2$ Spherical Geometry & Boolean Algebra Engine
    (`GeoSphere`):** True spherical great-circle geometry on $S^2 \subset
    \mathbb{R}^3$ with adaptive-filtered exact `IntInf` 3D orientation
    predicates (`s2Sign` with Simulation-of-Simplicity symbolic perturbation),
    spherical caps, lat-lng rects, loops, and polygons handling the
    antimeridian and both poles natively with zero projection distortion —
    spherical point-in-polygon, exact Girard/Huilier spherical area,
    edge/polygon distance, spherical densification/buffering, and full
    spherical boolean algebra (`union`, `intersection`, `difference`,
    `symDifference`, `centroid`).
  - **Exact Ellipsoidal Geodesy & 3D Reference Frames (`Geodesy`):** Standard
    and custom reference ellipsoids (WGS84, GRS80, Clarke 1866, Bessel 1841,
    Airy 1830, International 1924, Krassowsky 1940, Everest, Sphere), **Karney
    (2013) *Algorithms for Geodesics*** direct, inverse, waypoint, and
    ellipsoidal polygon area accurate to $\sim 15\text{ nm}$ globally
    (including near-antipodal pairs), rhumb lines (loxodromes), fast
    Haversine/Vincenty helpers, and 3D Geodetic $\leftrightarrow$ ECEF
    $\leftrightarrow$ local ENU/NED frame transforms.
  - **Coordinate Reference Systems & Pure-SML PROJ Engine (`Crs`, `Proj`):**
    ISO 19162:2019 WKT2, OGC/ESRI WKT1, and `+proj=` parsers and emitters;
    curated offline built-in EPSG registry (~300–500 major global/regional CRSs
    plus parametric WGS84/ETRS89/NAD83 UTM zones 1–60 N/S and UPS polar zones)
    with runtime CRS registration; composable PROJ-style transform pipelines
    (axis swaps, unit conversions, 3/7/14-parameter time-dependent Helmert,
    Molodensky / Abridged Molodensky, and pure-SML NTv2 `.gsb` binary shift-grid
    evaluation); and ~38 forward/inverse engineering and cartographic map
    projections (Krüger 6th-order Transverse Mercator / UTM, Mercator, Web
    Mercator, Lambert Conformal Conic 1SP/2SP, Albers Equal Area, Stereographic
    & Polar UPS, Lambert Azimuthal Equal Area, Cylindrical Equal Area,
    Oblique Mercator, Cassini-Soldner, Polyconic, Equidistant Conic, Krovak,
    Sinusoidal, Plate Carrée / Equirectangular, Equal Earth, Natural Earth,
    Robinson, Winkel Tripel, Mollweide, Eckert IV/VI, Wagner IV/VII, Hammer,
    Aitoff, Kavrayskiy VII, Bonne, Van der Grinten, Orthographic, Gnomonic,
    Azimuthal Equidistant, Vertical Perspective, Geostationary Satellite,
    Gall-Peters, Behrmann, Goode Homolosine) with local scale-factor,
    meridian-convergence, and Tissot-indicatrix computation.
  - **Spatial Indexing & Full DGGS Suite (`GeoIndex`, `Geohash`, `H3`,
    `S2Cell`, `TileGrid`):** Polymorphic `'a GeoIndex.t` filter-and-refine
    R-tree over `Geom2dSpatial` with spatial joins, kNN, Hilbert/Morton
    Z-order sorting, and spherical $S^2$ spatial index; Geohash (base32 and
    64-bit integer); **bit-exact Uber H3 v4** (resolutions 0–15, 122 icosahedral
    base cells & 12 pentagons, FaceIJK aperture-7 math, `gridDisk`/`gridRing`/
    `gridDistance`/`gridPath`, `compactCells`/`uncompactCells`,
    `polygonToCells`/`cellsToMultiPolygon`, directed edges & vertices);
    **bit-exact Google S2 Cell hierarchy** (64-bit Hilbert `S2CellId` levels
    0–30 + `S2RegionCoverer` integrated with `GeoSphere`); plus Slippy Map
    XYZ/TMS/Quadkey, Open Location Code (Plus Codes), and MGRS.
- **Vector, Tile & Cloud-Native Format Codecs (`lib/gis/io`,
  `Area: Geospatial and GIS`):**
  Pure-SML readers, writers, and $O(1)$-memory streaming codecs built over
  `lib/gis`, `lib/json`, `lib/xml`, `lib/zip`, `lib/compress`, `lib/encoding`,
  `lib/calendar`, and `lib/io`: RFC 7946 `GeoJson` + RFC 8142 GeoJSONSeq/NDJSON
  streaming; `TopoJson` v1 (quantization, arc-sharing topology builder,
  `neighbors`, `merge`, `mesh`); `ProjJson`; `Dbf` (dBase III/IV/V with
  codepages) + ESRI `Shapefile` (`.shp`/`.shx`/`.dbf`/`.prj`/`.cpg` + zipped
  `.shp.zip`); `Gpx` 1.0/1.1; `Kml` 2.2 / `.kmz`; `GeoGml` (OGC GML 3.2 Simple
  Features — named `GeoGml` to avoid colliding with `lib/graphio`'s `Gml`);
  internal lean `GisProtoWire` over `Leb128` + `BinaryFloat` powering streaming
  `Osm` (`.osm.pbf` + `.osm` XML) and `Mvt` (Mapbox Vector Tiles v2.1 encode &
  decode with tile clipping & simplification); cloud-native `FlatGeobuf`
  (`.fgb` with packed Hilbert R-tree spatial bbox range queries); and `PmTiles`
  v3 single-file Hilbert-indexed tile archives.
- **Geospatial SQLite Containers & PROJ Authority Database (`lib/gis/sqlite`,
  `Area: Geospatial and GIS`):**
  Built over `lib/gis` and `lib/sqlite` (`SqliteRtree`): OGC `GeoPackage` 1.4
  (`.gpkg` vector features + `rtree_*` spatial index + tile pyramids + metadata),
  `MbTiles` 1.3 (raster and vector MVT tile stores), `SpatiaLite` binary
  geometry blob & R-tree interop, and `ProjDb` direct reader for standard
  PROJ `proj.db` SQLite databases (unlocking full 10,000+ EPSG/ESRI/IAU
  authorities on demand without bloating `lib/gis`).
- **Raster GIS, GeoTIFF 1.1 / COG & DEM Terrain/Hydrology (`lib/gis/raster`,
  `Area: Geospatial and GIS`):**
  Built over `lib/gis`, `lib/image`, `lib/tiff` (refactored with $O(1)$ tiled
  windowed random-access decoding and arbitrary $N$-band raw sample codecs),
  and `lib/math`: multi-band `GeoRaster` with explicit `NoData` mask and affine
  geotransform; `GeoTiff` 1.1 (OGC 19-008r4 GeoKey $\leftrightarrow$ `Crs.t`,
  `ModelTiepoint`/`ModelPixelScale`/`ModelTransformation`/`GDAL_NODATA`/
  `GDAL_METADATA`/RPC tags, Cloud-Optimized GeoTIFF pyramid validation/writing,
  $O(1)$ windowed tile reads, and PROJ GeoTIFF shift-grid loading); `AsciiGrid`
  (`.asc`), World files (`.tfw`/`.pgw`/`.jgw`), and SRTM `.hgt`; `RasterWarp`
  (Nearest/Bilinear/Bicubic/Lanczos/Average/Mode CRS warping & mosaicking);
  `RasterOps` (analytical `rasterize`, connected-region `polygonize`,
  `zonalStats`, `sample`, band & focal map algebra); and `RasterDem`
  (Horn/Zevenbergen-Thorne slope & aspect, standard & multi-directional
  hillshade, TRI/TPI/roughness, Marching Squares elevation contours,
  line-of-sight viewshed, and D8 flow direction / flow accumulation /
  watersheds).
- **Pure-Native Publication Cartography & Thematic Mapping (`lib/gis/viz`,
  `Area: Geospatial and GIS`):**
  Third sibling alongside `lib/plot` and `lib/graphviz` over `lib/draw`,
  `lib/font`, and `lib/viz` (`VizScale`, `VizTheme`, `VizLegend`, `VizFigure`)
  with zero external file-format dependencies: choropleths with exact
  Fisher-Jenks DP / Quantile / Equal-Interval / Head-Tail / StdDev / Manual /
  Continuous scales, graduated symbols, dot-density, H3/S2 hex & cell maps,
  isolines, geodesic flow arcs (`DrawArrow`), DEM hillshade + hypsometric
  vector compositing, D3-geo adaptive midpoint resampling + $S^2$ antimeridian
  and horizon clipping, projected graticules, Tissot's indicatrices, automatic
  geodesic scale bar, north arrow, collision-free `polylabel` + haloed +
  `DrawTextPath` curved river/road/contour labels (`GeoLabel`), typed
  polymorphic `GeoMapStat` faceting in `VizFigure`, interaction-ready
  `GeoMap.compile` -> `compiled_map` (`screenToLonLat`, `lonLatToScreen`,
  `hitTestMap`, `regionQuery`), `GeoAnim` smooth projection/globe/temporal
  frame interpolation, tiny embedded public-domain low-res world outline
  (`GeoWorld`) for self-contained offline `Figure:` galleries, and registration
  in `ARTIFACT_LIBS` (`runedoc` deterministic SVG galleries).
- **MaxMind DB v2 & GeoIP2 (`lib/gis/geoip`, `Area: Geospatial and GIS`):**
  Pure-SML MaxMind DB (`.mmdb`) v2 binary search tree + pointer-deduplicating
  data-section **reader and writer** over `lib/net/addr` (`IpAddr`, `IpPrefix`,
  `IpTrie`), cycle-safe pointer resolution, IPv4-in-IPv6 lookup semantics,
  bidirectional `IpTrie` conversion, and typed `GeoIp` City/Country/ASN/ISP/
  Enterprise record codecs.
- **Geospatial Network Routing & GPS Map-Matching (`lib/gis/network`,
  `Area: Geospatial and GIS`):**
  Built over `lib/gis`, `lib/gis/io`, and `lib/graph` (`GraphCsr`): topological
  road/waterway network extraction from OSM PBF/XML or generic `LineString`
  layers (`GeoNetwork`), geodesic A* & edge-expanded turn-restricted routing
  plus OD travel-time matrices (`GeoRoute`), travel-time isochrone polygons
  (`GeoIsochrone`), and Newson-Krumm Hidden Markov Model (HMM) Viterbi
  map-matching snapping noisy GPX/GPS traces onto road networks
  (`GeoMapMatch`).
- **Cross-Library Refactors (`D3`, `M1`–`M2`):**
  1. `lib/geom2d`: add planar polygon boolean operations (`union`, `intersection`,
     `difference`, `xor`), Bentley-Ottmann segment-intersection sweep,
     Douglas-Peucker & Visvalingam-Whyatt polyline simplification, point-in-
     polygon with holes, minimum bounding circle (Welzl), and minimum rotated
     oriented bounding box (rotating calipers) to `Geom2dMesh`.
  2. `lib/exif`: add typed WGS84 `gpsCoord` / `setGpsCoord` DMS/rational
     latitude, longitude, and altitude helpers over `GpsIfd` (`0x8825`).
  3. `lib/tiff`: add $O(1)$ tiled/multi-IFD windowed sub-region reading and
     tiled writing plus arbitrary $N$-band raw sample decoding/encoding
     (uint/int 8/16/32, float32/64) to `TiffStream` / `Tiff` for Cloud-Optimized
     GeoTIFFs (COGs) and multispectral/DEM rasters.
  4. `lib/viz`: add classified/binned choropleth scales (`Binned` in `VizScale`)
     and discrete-bin choropleth legends (`buildBinnedLegend` in `VizLegend`)
     so `lib/gis/viz` maps compose natively beside `Plot` and `GraphViz` panels
     in `VizFigure` without coupling `lib/plot` to `lib/gis`.
- **Explicit non-goals (with future-roadmap readiness):**
  C FFI bindings to `libgdal`, `libgeos`, `libproj`, `libmaxminddb`, or
  `libosmium2` (`D1` — 100% pure SML, using external binaries/libraries strictly
  as optional differential test oracles); interactive GUI map canvases, slippy
  tile HTTP servers, mouse/touch pan-zoom event loops, and live GPS hardware
  streaming (deferred to future GUI/networking roadmaps, while `GeoMap.compile`
  and `GeoAnim` embed full picking, coordinate-inversion, dirty-rect, and
  frame-interpolation hooks); a standalone GIS CLI binary (`bin/rgis`, `D11`);
  and compilation on non-Rune SML '97 hosts (`RuneOnly`, matching `lib/math`,
  `lib/graph`, `lib/sqlite`, `lib/rdf`, `lib/plot`, `lib/graphviz`).

### Acyclic Dependency Architecture

```text
   lib/collections   lib/binary   lib/unicode   lib/math   lib/geom2d (+M1 booleans/sweep/simplify/OBB)
          \              |            |            |           /
           +-------------+------------+------------+----------+
                                      |
                                   lib/gis  (pure native core: GeoGeom, GeoTopo, GeoOverlay,
                                      |      GeoBuffer, GeoValid, GeoPrepared, GeoSphere S^2,
                                      |      Geodesy, Crs, Proj, GeoIndex, Geohash, H3, S2Cell,
                                      |      TileGrid, Wkt, Wkb, Polyline)
       +------------+-----------------+-----------------+--------------------+----------------+
       |            |                 |                 |                    |                |
  lib/gis/io   lib/gis/sqlite    lib/gis/raster    lib/gis/viz          lib/gis/geoip    lib/gis/network
  (+json,xml,  (+sqlite)         (+tiff[+M2],      (+draw,font,         (+net/addr,      (+graph,
   zip,compress,                  image,math,io)    color,viz[+M2],      binary,io)       gis/io)
   encoding,                                        math)
   calendar,io)
```

Callers compose external vector/raster export at the boundary via existing
`lib/svg/draw` (`SvgDraw.fromDraw`), `lib/pdf/draw` (`PdfDraw.fromDraw`),
`lib/png` (`Png.encode` / `Png.encodeAnimation`), and `lib/tiff` (`Tiff.encode`),
keeping `lib/gis` and `lib/gis/viz` 100% free of external file-format
dependencies.

Written on 2026-12-21 in the `gis_roadmap_plan` worktree. All eleven
architectural decisions (`D1`–`D11`) were reviewed and approved during the
2026-12-21 `/grill-me` design interview.

What it rests on:

- **The codebase.** Inspection of `CAP-A078` (`lib/gis`), `CAP-B088`
  (`lib/geom2d`), `CAP-B097` (`lib/plot`), and `CAP-B101` (`lib/tiff`) in
  `docs/plans/lib/missing1.md`, plus sealed interfaces across
  [geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml),
  [geom2d_spatial_sig.sml](../../../lib/geom2d/geom2d_spatial_sig.sml),
  [geom2d_mesh_sig.sml](../../../lib/geom2d/geom2d_mesh_sig.sml),
  [exif_sig.sml](../../../lib/exif/exif_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [tiff_sig.sml](../../../lib/tiff/tiff_sig.sml),
  [tiff_stream_sig.sml](../../../lib/tiff/tiff_stream_sig.sml),
  [tiff_ifd.sml](../../../lib/tiff/tiff_ifd.sml),
  [viz_scale_sig.sml](../../../lib/viz/viz_scale_sig.sml),
  [viz_legend_sig.sml](../../../lib/viz/viz_legend_sig.sml),
  [viz_figure_sig.sml](../../../lib/viz/viz_figure_sig.sml),
  [sqlite_rtree_sig.sml](../../../lib/sqlite/sqlite_rtree_sig.sml),
  [leb128_sig.sml](../../../lib/binary/leb128_sig.sml),
  [ip_trie_sig.sml](../../../lib/net/addr/ip_trie_sig.sml),
  [graph/library.build](../../../lib/graph/library.build),
  [Makefile](../../../Makefile),
  [components.tsv](../../../tests/runner/components.tsv),
  [libhosts.sml](../../../tests/runner/libhosts.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **Namespace collision audit (2026-12-21).** Verified all proposed structure
  and signature exports across all 131+ existing `lib/**/library.build` files.
  Caught and resolved one collision: `Gml` is already exported by `lib/graphio`
  (Graph Modelling Language), so OGC Geography Markup Language 3.2 is named
  `GeoGml` (`GEO_GML`) in `lib/gis/io`; all 53 public structures and their
  53 signatures have zero collisions.
- **Host oracle probe (2026-12-21).** Confirmed `python3` and `node` are
  installed locally while `proj`, `gdalinfo`, `ogr2ogr`, `sqlite3`,
  `libgeos-dev`, `libproj-dev`, `libgdal-dev`, and `libmaxminddb-dev` are not
  installed by default; therefore `bin/rune-external gisconf` embeds complete
  offline normative KAT corpora and auto-detects live external tools whenever
  present.
- **Specifications & foundational literature.** OGC Simple Features 1.2.1 /
  ISO 13249-3, ISO 19162:2019 (WKT2), IETF RFC 7946 (GeoJSON) & RFC 8142
  (GeoJSONSeq), TopoJSON v1, ESRI Shapefile Technical Description (1998),
  GPX 1.1, OGC KML 2.2, OGC GML 3.2 Simple Features, OSM PBF, Mapbox Vector
  Tile Spec v2.1, FlatGeobuf, PMTiles v3, OGC GeoPackage 1.4, MBTiles 1.3,
  OGC GeoTIFF 1.1 (19-008r4) & COG, MaxMind DB Format v2.0, Uber H3 v4,
  Google S2Geometry, PROJ 9, Karney (2013), and Snyder (1987).

---

## Status & Milestone DAG (`M0`–`M22`)

| Milestone | Phase | Scope | Depends on | State |
|---|---|---|---|---|
| **M0** | Plan | This roadmap (`docs/plans/lib/gis.md`), `D1`–`D11` owner approval | `lib/geom2d`, `lib/tiff`, `lib/exif`, `lib/viz`, `lib/sqlite`, `lib/graph` | **Done (2026-12-21)** |
| **M1** | A | Lower-layer refactors Part 1: `lib/geom2d` (`Geom2dMesh` planar polygon booleans, Bentley-Ottmann sweep, Douglas-Peucker & Visvalingam-Whyatt simplification, PIP with holes, Welzl MBC & rotating-calipers OBB) & `lib/exif` (typed WGS84 `gpsCoord`/`setGpsCoord`) | M0 | **Done (2026-12-21)** |
| **M2** | A | Lower-layer refactors Part 2: `lib/tiff` ($O(1)$ tiled/multi-IFD windowed sub-region reader, tiled writer, arbitrary $N$-band raw sample codec) & `lib/viz` (`VizScale.Binned` choropleth scales & `VizLegend.buildBinnedLegend`) | M0 | **Done (2026-12-21)** |
| **M3** | A | `lib/gis` Part 1 (Core Geometry & Wire Codecs): `GisError`, `GisLimits`, `GeoGeom` (OGC SF 1.2.1 7 types, XY/XYZ/XYM/XYZM, EMPTY, SRID, curve linearization), `Wkt` (WKT/EWKT), `Wkb` (ISO/EWKB/GPKG WKB), `Polyline` (Google5/Valhalla6) | M1 | **Done (2026-12-21)** |
| **M4** | A | `lib/gis` Part 2 (Planar GEOS/JTS Topology & Overlays): `GeoTopo` (full DE-9IM + 11 predicates), `GeoPrepared` (indexed 1-to-many predicates), `GeoOverlay` (snap-rounded union/cascadedUnion/intersection/difference/symDifference/polygonize/lineMerge/node), `GeoBuffer`, `GeoValid` (`isValid`/`isValidDetail`/`makeValid`), topology-preserving simplification, `polylabel`, Hausdorff/Fréchet, linear referencing, antimeridian cut/wrap | M1, M3 | **Done (2026-12-21)** |
| **M5** | A | `lib/gis` Part 3 (Unit-Sphere $S^2$ Spherical Geometry & Boolean Algebra Engine): `GeoSphere` (adaptive + exact `IntInf` `s2Sign` with SoS, spherical caps/rects/loops/polygons, antimeridian & polar-cap native, spherical PIP/area/distance/buffer/densify, full spherical union/intersection/difference/symDifference/centroid) | M3 | **Done (2026-12-21)** |
| **M6** | A | `lib/gis` Part 4 (Ellipsoidal Geodesy & 3D Reference Frames): `Geodesy` (ellipsoid catalog, Karney 2013 exact direct/inverse/waypoints/polygon-area to $\sim 15\text{ nm}$ incl. near-antipodal, rhumb lines, Haversine/Vincenty, Geodetic $\leftrightarrow$ ECEF $\leftrightarrow$ ENU/NED) | M3 | **Done (2026-12-21)** |
| **M7** | A | `lib/gis` Part 5 (CRS, Datum Shifts & PROJ Map Projections): `Crs` (ISO 19162 WKT2, WKT1, `+proj=`, curated ~300–500 offline EPSG table + parametric UTM/UPS, runtime registration) & `Proj` (composable PROJ pipelines, 3/7/14-param time-dependent Helmert, Molodensky, NTv2 `.gsb` shift-grid reader, ~38 forward/inverse engineering & cartographic projections + scale/convergence/Tissot metrics) | M6 | **Done (2026-12-21)** |
| **M8** | A | `lib/gis` Part 6 (Spatial Indexing & Full DGGS Suite): `GeoIndex` (polymorphic filter-and-refine R-tree over `Geom2dSpatial`, spatial joins, kNN, Hilbert/Morton Z-order sorting, spherical $S^2$ index), `Geohash` (base32 & int64), `TileGrid` (Slippy XYZ/TMS/Quadkey, Plus Codes/OLC, MGRS), `S2Cell` (bit-exact 64-bit Hilbert levels 0–30 + `S2RegionCoverer`), `H3` (bit-exact Uber H3 v4 res 0–15, pentagons, `gridDisk`/`Path`, `compact`/`uncompact`, `polygonToCells`, directed edges/vertices) | M4, M5, M7 | **Done (2026-12-21)** |
| **M9** | B | `lib/gis/io` Part 1 (JSON & Shapefile Codecs): `GeoJson` (RFC 7946 + RFC 8142 GeoJSONSeq/NDJSON $O(1)$ streaming), `TopoJson` (quantization, topology builder, `neighbors`/`merge`/`mesh`), `ProjJson`, `Dbf` (dBase III/IV/V with `lib/encoding` codepages), `Shapefile` (`.shp`/`.shx`/`.dbf`/`.prj`/`.cpg` + `.shp.zip` streaming reader & writer) | M4, M7 | **Done (2026-12-21)** |
| **M10** | B | `lib/gis/io` Part 2 (XML Geospatial Formats): `Gpx` (1.0/1.1 tracks/routes/waypoints over `lib/xml` + `lib/calendar`), `Kml` (KML 2.2 + `.kmz` over `lib/xml` + `lib/zip`), `GeoGml` (OGC GML 3.2 Simple Features profile) | M3, M7 | **Done (2026-12-21)** |
| **M11** | B | `lib/gis/io` Part 3 (Binary & Cloud-Native Vector/Tile Formats): internal `GisProtoWire` over `Leb128`+`BinaryFloat`, `Osm` (streaming `.osm.pbf` + `.osm` XML over `lib/compress`), `Mvt` (Mapbox Vector Tiles v2.1 encode/decode + tile clipping/simplification), `FlatGeobuf` (`.fgb` streaming binary + packed Hilbert R-tree bbox range queries), `PmTiles` (v3 Hilbert-indexed single-file tile archive) | M4, M8 | **Done (2026-12-21)** |
| **M12** | B | `lib/gis/sqlite` (Geospatial SQLite Containers & PROJ Authority DB): `GeoPackage` (OGC 1.4 vector features + `SqliteRtree` spatial index + tile pyramids + metadata), `MbTiles` (1.3 raster & MVT tiles), `SpatiaLite` (binary geometry blob & R-tree interop), `ProjDb` (direct reader for PROJ `proj.db` SQLite catalog) | M7, M8 | **Done (2026-12-21)** |
| **M13** | B | `lib/gis/raster` Part 1 (GeoTIFF 1.1, COG & Raster Model): `GeoRaster` (multi-band NoData grid + affine geotransform + `Image.t` bridge), `GeoTiff` (GeoKey $\leftrightarrow$ `Crs.t`, COG pyramid writer/validator, $O(1)$ windowed tiled reader over `lib/tiff`, PROJ GeoTIFF shift-grid loader), `AsciiGrid` (`.asc`), World files (`.tfw`/`.pgw`/`.jgw`), SRTM `.hgt` | M2, M7 | **Done (2026-12-21)** |
| **M14** | B | `lib/gis/raster` Part 2 (Warping, Vector-Raster Bridges, Map Algebra & DEM Terrain/Hydrology): `RasterWarp` (Nearest/Bilinear/Bicubic/Lanczos/Average/Mode CRS warping & mosaicking), `RasterOps` (analytical `rasterize`, `polygonize`, `zonalStats`, `sample`, band & focal map algebra), `RasterDem` (Horn/Zevenbergen-Thorne slope & aspect, standard & multi-directional hillshade, TRI/TPI/roughness, Marching Squares contours, viewshed, D8 flow direction / accumulation / watersheds) | M4, M13 | **Done (2026-12-21)** |
| **M15** | B | `lib/gis/geoip` (MaxMind DB v2 & GeoIP2): `Mmdb` (v2 binary search tree + pointer-deduplicating data section reader & writer + cycle-safe pointer resolution + IPv4-in-IPv6 lookup + `IpTrie` bridge over `lib/net/addr`), `GeoIp` (typed GeoIP2/GeoLite2 City, Country, ASN, ISP, Enterprise codecs) | M3 | **Done (2026-12-21)** |
| **M16** | B | `lib/gis/network` (Geospatial Network Routing & GPS Map-Matching over `lib/graph`): `GeoNetwork` (OSM/LineString topological road graph builder -> `GraphCsr`), `GeoRoute` (geodesic A*, edge-expanded turn-restricted routing, OD travel-time matrices), `GeoIsochrone` (travel-time contour/concave-hull polygons), `GeoMapMatch` (Newson-Krumm HMM Viterbi GPS trace snapping) | M4, M6, M8, M10, M11 | **Done (2026-12-21)** |
| **M17** | C | `lib/gis/viz` Part 1 (Projection Pipeline, Spherical Clipping & Map Furniture): `GeoWorld` (compact public-domain low-res world outline + synthetic DEM fixtures), D3-geo adaptive midpoint resampling + $S^2$ antimeridian & horizon clipping, projected graticules & degree labels, Tissot's indicatrices, automatic geodesic scale bar, north arrow / compass rose, `GeoLabel` (collision-free `polylabel` + haloed + `DrawTextPath` curved river/road/contour labels) | M2, M4, M5, M7 | **Done (2026-12-21)** |
| **M18** | C | `lib/gis/viz` Part 2 (Thematic Layers, `GeoMap`, `GeoMapStat` & `GeoAnim`): Choropleths (exact Fisher-Jenks DP / Quantile / Equal / Head-Tail / StdDev / Manual / Continuous over `VizScale` + `VizLegend`), graduated symbols, dot-density, H3/S2 hex/cell maps, isolines, geodesic flow arcs (`DrawArrow`), DEM hillshade+vector compositing, typed `GeoMapStat` faceting in `VizFigure`, `GeoMap.compile -> compiled_map` (`screenToLonLat`/`lonLatToScreen`/`hitTestMap`/`regionQuery`), `GeoAnim` (globe rotation, projection morph & temporal choropleth frame sampler) | M8, M14, M17 | **Done (2026-12-21)** |
| **M19** | D | External Conformance Runner (`tests/runner/gisconf.sml` in `bin/rune-external`): complete offline normative KAT corpora (Karney `GeodTest`, Snyder/PROJ EPSG, JTS/OGC DE-9IM & overlays, bit-exact Uber H3 v4 & Google S2, RFC 7946 GeoJSON, TopoJSON, Shapefile, OSM PBF, MVT, FlatGeobuf, PMTiles, GeoPackage, GeoTIFF/COG, MaxMind MMDB v2) + auto-detected live external oracles (`proj`/`cs2cs`/`geod`, `gdalinfo`/`ogr2ogr`, `sqlite3`, Python `shapely`/`pyproj`/`h3`/`s2sphere`/`maxminddb`/`rasterio`) | M8–M18 | **Done (2026-12-21)** |
| **M20** | D | Scale Benchmarks & 16 MiB Fixed-Heap Bomb Proofs: `tests/lib/gis/bench.sml` (`-O2 --count` across R-tree/H3/S2/PROJ/overlays/OSM PBF/COG/MMDB/routing) & `tests/runner/gis*-bomb-bound.sml` (`@bomb-bound` under `--heap-size 16777216 --heap-limit 16777216`) | M8–M18 | **Done (2026-12-21)** |
| **M21** | D | Standalone `RuneOnly` Example Projects under `examples/gis/` (7 end-to-end projects covering geometry/S2/geodesy/PROJ, H3/S2/R-tree analytics, vector/tile/GeoPackage ETL, COG/DEM terrain & watersheds, cartography/choropleth `VizFigure` dashboard + rotating-globe APNG, GeoIP2 MMDB builder/lookup, and OSM routing/isochrone/GPX map-matching), registered in `ExampleProjects` | M12, M14, M15, M16, M18 | **Done (2026-12-21)** |
| **M22** | D | Rich `runedoc` `Figure:` Cartographic Galleries (`ARTIFACT_LIBS := viz plot graphviz gis/viz`, 35+ deterministic SVG figures), Full Repo Wiring (`Makefile`, `components.tsv`, `tools.sml`, `docchecks.sml`, `external-main.sml`, `quick.txt`, `AGENTS.md`), `make docs && make check-docs`, `docs-consistency`, `test-lib`, `scenarios/install/rbc`, ASCII/`_prim` audit, and `## Outcome` | M19, M20, M21 | **Done (2026-12-21)** |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D11"]
  M1["M1: lib/geom2d (booleans/sweep/simplify/OBB) & lib/exif (GPS)"]
  M2["M2: lib/tiff (O(1) tiled/N-band) & lib/viz (binned choropleth)"]
  M3["M3: lib/gis Core (GeoGeom, Wkt, Wkb, Polyline)"]
  M4["M4: lib/gis Planar Topology (DE-9IM, Overlays, Buffer, makeValid)"]
  M5["M5: lib/gis S^2 Spherical Geometry & Boolean Engine"]
  M6["M6: lib/gis Karney Geodesy & 3D Frames"]
  M7["M7: lib/gis CRS, Datum Shifts & 38 PROJ Projections"]
  M8["M8: lib/gis Spatial Index & Full DGGS (Geohash, H3, S2, TileGrid)"]
  M9["M9: lib/gis/io JSON & Shapefile"]
  M10["M10: lib/gis/io GPX, KML/KMZ, GeoGml"]
  M11["M11: lib/gis/io OSM PBF, MVT, FlatGeobuf, PMTiles"]
  M12["M12: lib/gis/sqlite GeoPackage, MBTiles, SpatiaLite, ProjDb"]
  M13["M13: lib/gis/raster GeoTIFF 1.1 / COG, ASCII Grid, HGT"]
  M14["M14: lib/gis/raster Warp, Ops, DEM Terrain & Hydrology"]
  M15["M15: lib/gis/geoip MaxMind MMDB v2 & GeoIP2"]
  M16["M16: lib/gis/network OSM/Graph Routing, Isochrones & MapMatch"]
  M17["M17: lib/gis/viz Adaptive S^2 Clipping, Graticules, Furniture, Labels"]
  M18["M18: lib/gis/viz Choropleths, GeoMap, GeoMapStat, GeoAnim"]
  M19["M19: bin/rune-external gisconf"]
  M20["M20: Scale Benchmarks & 16 MiB @bomb-bound Proofs"]
  M21["M21: 7 RuneOnly Example Projects"]
  M22["M22: runedoc Figure: Galleries, Repo Wiring & Final Sign-Off"]

  M0 --> M1 --> M3
  M0 --> M2
  M3 --> M4
  M3 --> M5
  M3 --> M6 --> M7
  M4 --> M8
  M5 --> M8
  M7 --> M8
  M4 --> M9
  M7 --> M9
  M3 --> M10
  M7 --> M10
  M4 --> M11
  M8 --> M11
  M7 --> M12
  M8 --> M12
  M2 --> M13
  M7 --> M13
  M4 --> M14
  M13 --> M14
  M3 --> M15
  M4 --> M16
  M6 --> M16
  M8 --> M16
  M10 --> M16
  M11 --> M16
  M2 --> M17
  M4 --> M17
  M5 --> M17
  M7 --> M17
  M8 --> M18
  M14 --> M18
  M17 --> M18
  M9 --> M19
  M10 --> M19
  M11 --> M19
  M12 --> M19
  M14 --> M19
  M15 --> M19
  M16 --> M19
  M18 --> M19
  M19 --> M22
  M11 --> M20
  M12 --> M20
  M14 --> M20
  M15 --> M20
  M16 --> M20
  M18 --> M20
  M20 --> M22
  M12 --> M21
  M14 --> M21
  M15 --> M21
  M16 --> M21
  M18 --> M21
  M21 --> M22
```

### Parallelism in the Execution DAG

- **Day-one 2-way parallelism:** `M1` (`lib/geom2d` + `lib/exif`) and `M2`
  (`lib/tiff` + `lib/viz`) have zero mutual dependencies and run concurrently.
- **After `M3` (`lib/gis` Core):** Four tracks fan out in parallel — `M4`
  (Planar GEOS Topology), `M5` ($S^2$ Spherical Booleans), `M6` -> `M7`
  (Karney Geodesy & PROJ CRS), and `M15` (`lib/gis/geoip` MaxMind MMDB v2).
- **After `M7`/`M8`:** All format, database, raster, and cartography tracks run
  concurrently — `M9` (GeoJSON/TopoJSON/Shapefile), `M10` (GPX/KML/GeoGml),
  `M11` (OSM PBF/MVT/FlatGeobuf/PMTiles), `M12` (`lib/gis/sqlite`), `M13` ->
  `M14` (`lib/gis/raster`), and `M17` -> `M18` (`lib/gis/viz`), with `M16`
  (`lib/gis/network`) joining once `M10`/`M11` land.
- **Verification wave:** `M19` (`gisconf`), `M20` (Benchmarks + 16 MiB Bomb
  Proofs), and `M21` (7 Example Projects) run in parallel before converging on
  `M22` (`runedoc` galleries, full repo wiring & sign-off).

---

## Owner-Confirmed Architectural Decisions (`D1`–`D11`)

1. **D1 (100% Pure Standard ML '97, `RuneOnly`, zero C FFI):**
   While `missing1.md` originally sketched `lib/gis` as Hybrid (pure-SML formats
   plus `libgdal`/`libgeos`/`libproj` FFI), every other Rune domain library
   (`lib/sqlite`, `lib/pdf`, `lib/rdf`, `lib/plot`, `lib/graphviz`, `lib/finance`,
   `lib/crypto`, `lib/tls`, `lib/http`, `lib/tiff`) is 100% pure SML '97 with
   zero `_prim` and zero C dependencies. Implementing the entire geospatial
   stack in pure SML guarantees deterministic cross-platform execution,
   16 MiB bomb-bound safety, and zero external build requirements; external C/Python
   GIS tools (`proj`, `gdal`, `geos`/`shapely`, `h3`, `maxminddb`, `sqlite3`)
   are used strictly as optional differential conformance oracles in
   `bin/rune-external gisconf`. All seven libraries are `RuneOnly` (not added to
   `tests/runner/libhosts.sml`).

2. **D2 (Seven strictly acyclic sub-libraries under `lib/gis/*`, `Area: Geospatial and GIS`):**
   Mirroring `{lib/rdf, lib/rdf/http, lib/rdf/sqlite}` and
   `{lib/graph, lib/graphio, lib/graphviz}`, keep core `lib/gis` pure-native
   (geometry, planar & $S^2$ topology, geodesy, CRS/PROJ, spatial indexing,
   DGGS, WKT/WKB/Polylines) with zero dependency on `json`, `xml`, `zip`,
   `compress`, `tiff`, `image`, `sqlite`, `draw`, `font`, `viz`, `net/addr`, or
   `graph`. Isolate heavier format, container, raster, cartography, GeoIP, and
   network-routing dependencies into six focused sub-libraries: `lib/gis/io`,
   `lib/gis/sqlite`, `lib/gis/raster`, `lib/gis/viz`, `lib/gis/geoip`, and
   `lib/gis/network`. Name OGC GML 3.2 `GeoGml` to avoid colliding with
   `lib/graphio`'s `Gml`.

3. **D3 (Four targeted lower-layer cross-library refactors upfront):**
   Rather than duplicating general geometry, TIFF tiling, Exif GPS decoding, or
   classified color legends privately inside `lib/gis/*`, land four clean
   lower-layer improvements first (`M1`–`M2`):
   - `lib/geom2d`: general planar polygon booleans, Bentley-Ottmann sweep,
     simplification, PIP with holes, MBC & OBB in `Geom2dMesh`.
   - `lib/exif`: typed WGS84 `gpsCoord`/`setGpsCoord` over `GpsIfd` (`0x8825`).
   - `lib/tiff`: $O(1)$ tiled/multi-IFD windowed sub-region reader, tiled
     writer, and arbitrary $N$-band raw sample codecs.
   - `lib/viz`: `VizScale.Binned` choropleth scales and
     `VizLegend.buildBinnedLegend` so `lib/gis/viz` maps compose natively
     alongside `Plot` and `GraphViz` in `VizFigure` without coupling `lib/plot`
     to `lib/gis`.

4. **D4 (Full planar GEOS/JTS engine PLUS full unit-sphere $S^2$ spherical-polygon boolean algebra):**
   Support all 7 OGC Simple Features 1.2.1 types across `XY`/`XYZ`/`XYM`/`XYZM`,
   `EMPTY`, `SRID`, and curve linearization on WKT/WKB import; complete planar
   DE-9IM + `PreparedGeometry`, snap-rounded boolean overlays, full `buffer`,
   `isValid`/`makeValid`, topology-preserving simplification, `polylabel`,
   Hausdorff/Fréchet, linear referencing, and antimeridian cut/wrap — **plus**
   a true $S^2$ spherical geometry engine (`GeoSphere`) with adaptive + exact
   `IntInf` 3D sign predicates (`s2Sign` with Simulation of Simplicity),
   spherical caps/rects/loops/polygons, and full spherical boolean algebra
   (`union`, `intersection`, `difference`, `symDifference`, `centroid`) handling
   global, polar, and antimeridian-crossing geometries natively.

5. **D5 (Karney 2013 geodesy, composable PROJ pipelines, ~38 projections, curated offline EPSG + `proj.db`):**
   Implement Karney (2013) exact ellipsoidal geodesics ($\sim 15\text{ nm}$
   accuracy globally including near-antipodal pairs), rhumb lines, and 3D
   Geodetic $\leftrightarrow$ ECEF $\leftrightarrow$ ENU/NED; ISO 19162 WKT2,
   WKT1, `+proj=`, and PROJJSON codecs; composable PROJ transform pipelines
   with 3/7/14-parameter time-dependent Helmert, Molodensky, and pure-SML NTv2
   `.gsb` & GeoTIFF grid-shift evaluation; ~38 forward/inverse projections with
   scale/convergence/Tissot metrics; a curated built-in offline registry of
   ~300–500 major EPSG CRSs plus parametric UTM/UPS generation; and a direct
   PROJ `proj.db` SQLite catalog reader in `lib/gis/sqlite`.

6. **D6 (Polymorphic spatial indexing & complete DGGS suite):**
   Build polymorphic `'a GeoIndex.t` filter-and-refine R-trees (over
   `Geom2dSpatial`), spatial joins, kNN, Hilbert/Morton Z-order sorting, and
   spherical $S^2$ spatial indexes — paired with the full DGGS suite: Geohash
   (base32 & int64), **bit-exact Uber H3 v4** (res 0–15, FaceIJK, pentagons,
   `gridDisk`/`gridRing`/`gridDistance`/`gridPath`, `compact`/`uncompact`,
   `polygonToCells`/`cellsToMultiPolygon`, directed edges/vertices),
   **bit-exact Google S2 Cell hierarchy** (`S2CellId` levels 0–30 +
   `S2RegionCoverer`), Slippy XYZ/TMS/Quadkey, Plus Codes (OLC), and MGRS.

7. **D7 (Complete modern + classic vector, tile & SQLite container format suite):**
   Core `lib/gis` owns WKT/EWKT, WKB/EWKB (ISO/PostGIS/GPKG), and Google/
   Valhalla Polylines; `lib/gis/io` owns RFC 7946 GeoJSON + RFC 8142
   GeoJSONSeq/NDJSON, TopoJSON v1 (full topology builder + client), ESRI
   Shapefile (`.shp`/`.shx`/`.dbf`/`.prj`/`.cpg` + `.shp.zip`), GPX 1.0/1.1,
   KML 2.2/KMZ, GML 3.2 Simple Features (`GeoGml`), OSM PBF + OSM XML, Mapbox
   Vector Tiles (MVT v2.1 encode/decode), FlatGeobuf (`.fgb` + packed Hilbert
   R-tree), PMTiles v3, and PROJJSON (using a lean internal `GisProtoWire` over
   `Leb128` ready to delegate to future `lib/protobuf`); `lib/gis/sqlite` owns
   OGC GeoPackage 1.4 (vector + `SqliteRtree` + tile pyramids), MBTiles 1.3,
   SpatiaLite blob/R-tree interop, and PROJ `proj.db`.

8. **D8 (Full GeoTIFF 1.1 / COG, raster warping/algebra & DEM terrain + hydrology):**
   `lib/gis/raster` delivers GeoTIFF 1.1 + Cloud-Optimized GeoTIFF (COG)
   validation, pyramid writing, and $O(1)$ windowed tile reading over
   `lib/tiff`; World files, ESRI ASCII Grid (`.asc`), and SRTM `.hgt`;
   multi-band `NoData`-aware raster model; CRS warping & mosaicking
   (Nearest/Bilinear/Bicubic/Lanczos/Average/Mode); analytical `rasterize` &
   `polygonize`, `zonalStats`, `sample`, band & focal map algebra; and full DEM
   terrain & hydrology (Horn/Zevenbergen-Thorne slope & aspect, standard &
   multi-directional hillshade, TRI/TPI/roughness, Marching Squares contours,
   viewshed, and D8 flow direction / flow accumulation / watersheds).

9. **D9 (Publication cartography, D3-geo adaptive spherical clipping, `VizFigure` composition & `runedoc` galleries):**
   `lib/gis/viz` delivers choropleths (exact Fisher-Jenks DP, Quantile,
   Equal-Interval, Head-Tail, StdDev, Manual, Continuous), graduated symbols,
   dot-density, H3/S2 hex/cell maps, isolines, geodesic flow arcs, DEM
   hillshade + vector compositing, D3-geo adaptive midpoint resampling + $S^2$
   antimeridian/horizon clipping, graticules, Tissot's indicatrices, automatic
   geodesic scale bar, north arrow, collision-free `polylabel` + haloed +
   `DrawTextPath` curved labels, typed `GeoMapStat` faceting via `VizFigure`,
   `GeoMap.compile -> compiled_map` picking & coordinate inversion, `GeoAnim`
   frame interpolation, a tiny embedded public-domain low-res world outline
   (`GeoWorld`) for offline `Figure:` galleries, and `ARTIFACT_LIBS`
   registration (`ARTIFACT_LIBS := viz plot graphviz gis/viz`).

10. **D10 (Full MMDB v2 reader+writer in `lib/gis/geoip` & `lib/graph`-backed routing in `lib/gis/network`):**
    `lib/gis/geoip` implements both reading and pointer-deduplicating writing
    of MaxMind DB `.mmdb` v2 files over `lib/net/addr` (`IpAddr`, `IpPrefix`,
    `IpTrie`) plus typed GeoIP2/GeoLite2 City/Country/ASN/ISP/Enterprise codecs.
    `lib/gis/network` bridges OSM PBF/XML and `LineString` road networks onto
    `lib/graph` (`GraphCsr`) for great-circle A*, edge-expanded turn-restricted
    routing, OD matrices, travel-time isochrones, and Newson-Krumm HMM Viterbi
    GPS map-matching.

11. **D11 (Full Rune verification standard, offline KATs + live optional oracles, 16 MiB bomb proofs, scale benchmarks, examples, no CLI binary):**
    Unit + QuickCheck suites, `bin/rune-external gisconf` (normative offline
    KATs + auto-detected live PROJ/GDAL/GEOS/Shapely/H3/S2/MMDB/SQLite
    differential oracles), 16 MiB fixed-heap `@bomb-bound` harnesses for all
    untrusted parsers, `-O2 --count` scale benchmarks, 7 standalone `RuneOnly`
    example projects under `examples/gis/`, and library-only deliverables (no
    standalone `bin/rgis` CLI binary).

---

## Cross-Library Audit & Refactoring Matrix (`M1`–`M2`)

| Target Library | Files Touched / Added | Refactor / Addition | Rationale & Verification Invariant |
|---|---|---|---|
| **`lib/geom2d`** (`M1`) | `geom2d_mesh_sig.sml`, `geom2d_mesh.sml`, `tests/lib/geom2d/mesh.sml` | Add to `Geom2dMesh`: planar polygon boolean ops (`polygonUnion`, `polygonIntersect`, `polygonDiff`, `polygonXor` via Martinez-Rueda-Feito / robust sweep), Bentley-Ottmann `segmentIntersections`, `simplifyDouglasPeucker` & `simplifyVisvalingam`, `pointInPolygonWithHoles` (`Inside`/`Boundary`/`Outside`), Welzl `minBoundingCircle`, and rotating-calipers `minOrientedBox`. | Directly closes `CAP-B088` gaps in `missing1.md` and gives `lib/gis`, `lib/draw`, and future `lib/cad` one shared exact-predicate 2D geometry layer (`lib/geom2d` is `RuneOnly`, zero host-portability tax). Existing `lib/geom2d`, `lib/draw`, `lib/plot`, and `lib/graphviz` tests stay 100% green. |
| **`lib/exif`** (`M1`) | `exif_sig.sml`, `exif.sml`, `tests/lib/exif/exif.sml` | Add `type gps_coord = {latDeg : real, lonDeg : real, altMeters : real option}`, `gpsCoord : t -> gps_coord option`, and `setGpsCoord : t * gps_coord -> t` decoding/encoding `GpsIfd` tags `0x0001`–`0x0006` (`GPSLatitudeRef`, `GPSLatitude`, `GPSLongitudeRef`, `GPSLongitude`, `GPSAltitudeRef`, `GPSAltitude`). | Reuses existing `Exif.GpsIfd` parser/serializer; enables geotagged JPEG/PNG/TIFF round-trips directly into `GeoGeom.point`. |
| **`lib/tiff`** (`M2`) | `tiff_ifd.sml`, `tiff_sample.sml`, `tiff_sig.sml`, `tiff.sml`, `tiff_stream_sig.sml`, `tiff_stream.sml`, `tests/lib/tiff/*` | Add $O(1)$ multi-IFD & tiled random-access reading (`openTiledReader`, `pageCount`, `pageRawTags`, `readTile`, `readWindow`, `readWindowBands`) returning either `Image.t` or raw typed bands (`BandU8`/`BandS8`/`BandU16`/`BandS16`/`BandU32`/`BandS32`/`BandF32`/`BandF64`, arbitrary `samplesPerPixel`), plus tiled streaming writer (`openTiledWriter`, `writeTile`, multi-IFD COG overview ordering). | Directly closes `CAP-B101` gaps in `missing1.md` and solves `Image.pixel_layout`'s 4-channel ceiling for 1-band Float32/Int16 DEMs and 5–12 band multispectral COGs while guaranteeing $O(\text{tiles in window})$ I/O over `ByteSource`. Existing `lib/tiff` and `tiffconf` suites stay 100% green. |
| **`lib/viz`** (`M2`) | `viz_scale_sig.sml`, `viz_scale.sml`, `viz_legend_sig.sml`, `viz_legend.sml`, `tests/lib/viz/*` | Add `Binned of {breaks : real vector, colors : Color.t vector}` to `VizScale.color_scale` (plus `classifyEqual`, `classifyQuantile`, `classifyJenks`, `classifyStdDev`, `classifyHeadTail`) and `buildBinnedLegend` to `VizLegend` (clean interval-range swatch cards with formatted bounds and optional "No Data" swatch). | Lets `lib/gis/viz` choropleths share scales, palettes, themes, legends, and `VizFigure` panels natively with `lib/plot` and `lib/graphviz` without creating any dependency from `lib/plot` onto `lib/gis`. Existing `lib/viz`, `lib/plot`, and `lib/graphviz` `docs-figures` stay byte-identical. |

---

## Comparative Study & Feature-Parity Matrix

| Capability | GEOS / JTS / Shapely | S2Geometry | PROJ / GeographicLib | GDAL / OGR / Rasterio | Uber H3 | Cartopy / D3-geo / tmap | OSRM / Valhalla / MaxMind | Rune `lib/gis/*` Module & Design |
|---|---|---|---|---|---|---|---|---|
| **Vector model & wire codecs** | OGC SF 7 types, WKT/WKB | `S2Point`/`S2Polygon` | — | OGR SF + EWKT/EWKB | — | — | Encoded polylines | `lib/gis`: **`GeoGeom`**, **`Wkt`**, **`Wkb`**, **`Polyline`** |
| **Planar topology & overlays** | DE-9IM, `PreparedGeometry`, snap-rounded overlays, `buffer`, `makeValid`, Hausdorff/Fréchet | — | — | Delegates to GEOS | — | — | — | `lib/gis`: **`GeoTopo`**, **`GeoPrepared`**, **`GeoOverlay`**, **`GeoBuffer`**, **`GeoValid`** |
| **Spherical $S^2$ geometry** | Planar only | Exact `s2Sign`, caps, loops, spherical booleans | — | — | — | D3-geo spherical clipping | — | `lib/gis`: **`GeoSphere`** (exact $S^2$ predicates + full spherical booleans) |
| **Geodesy & CRS / Projections** | — | Sphere only | Karney 2013, WKT2/PROJ pipelines, Helmert, NTv2/GTiff grids, `proj.db`, 35+ projections | Uses PROJ | — | Cartographic projections + Tissot | — | `lib/gis`: **`Geodesy`**, **`Crs`**, **`Proj`** + `lib/gis/sqlite`: **`ProjDb`** |
| **Spatial index & DGGS** | STRtree | 64-bit Hilbert `S2CellId`, `S2RegionCoverer` | — | Hilbert R-tree (FGB) | Bit-exact H3 v4 (res 0–15, pentagons, `polyfill`, `compact`) | — | — | `lib/gis`: **`GeoIndex`**, **`Geohash`**, **`H3`**, **`S2Cell`**, **`TileGrid`** |
| **Vector & tile formats** | WKT/WKB only | — | PROJJSON | GeoJSON, TopoJSON, Shapefile, GPX, KML/KMZ, GML, OSM PBF, MVT, FGB, PMTiles | — | TopoJSON/GeoJSON | OSM PBF | `lib/gis/io`: **`GeoJson`**, **`TopoJson`**, **`Shapefile`**, **`Dbf`**, **`Gpx`**, **`Kml`**, **`GeoGml`**, **`Osm`**, **`Mvt`**, **`FlatGeobuf`**, **`PmTiles`**, **`ProjJson`** |
| **SQLite spatial containers** | — | — | `proj.db` | GeoPackage 1.4, MBTiles, SpatiaLite | — | — | — | `lib/gis/sqlite`: **`GeoPackage`**, **`MbTiles`**, **`SpatiaLite`**, **`ProjDb`** |
| **Raster GIS, COG & DEM** | — | — | GeoTIFF shift grids | GeoTIFF 1.1 / COG, World files, `.asc`, `.hgt`, warp, rasterize, polygonize, zonal stats, DEM slope/hillshade/contours/viewshed/D8 | — | Raster overlay | — | `lib/gis/raster`: **`GeoRaster`**, **`GeoTiff`**, **`AsciiGrid`**, **`RasterWarp`**, **`RasterOps`**, **`RasterDem`** |
| **Cartography & choropleths** | — | — | — | — | H3 hex maps | Choropleths (Jenks/Quantile), D3-geo adaptive spherical clipping, graticules, Tissot, scalebar, curved labels, faceting | — | `lib/gis/viz`: **`GeoMap`**, **`GeoMapStat`**, **`GeoLabel`**, **`GeoWorld`**, **`GeoAnim`** (over `lib/viz` & `lib/draw`) |
| **GeoIP2 / MMDB** | — | — | — | — | — | — | `libmaxminddb` (read) + `mmdbwriter` | `lib/gis/geoip`: **`Mmdb`** (read + write + `IpTrie`), **`GeoIp`** |
| **Road routing & map-matching** | — | — | — | — | — | — | Geodesic A*, turn restrictions, isochrones, HMM Viterbi map-match | `lib/gis/network`: **`GeoNetwork`**, **`GeoRoute`**, **`GeoIsochrone`**, **`GeoMapMatch`** (over `lib/graph`) |

---

## Technical Architecture & Module Inventory

All signatures obey Rune's 7-bit ASCII Standard ML '97 discipline (no `_prim`,
no `withtype` inside `sig ... end`, opaque `structure Foo :> FOO` sealing,
`annotate "demand" in`, full `docs/doc-comments.md` usage heads and `Example:`
claims, plus `Figure:` galleries in `lib/gis/viz`).

### 1. `lib/gis` — Pure-Native Core (`M3`–`M8`)

20 demand-loaded modules (`requires binary collections unicode source pretty geom2d math end`):

| Module | Signature | Purpose & Key Invariants |
|---|---|---|
| `GisError` | `GIS_ERROR` | Structured errors (`InvalidGeometry`, `InvalidWkt`, `InvalidWkb`, `InvalidCrs`, `ProjectionDomain`, `DatumUnsupported`, `InvalidGridCell`, `TopologyError`, `LimitExceeded`, `FormatError`). |
| `GisLimits` | `GIS_LIMITS` | Explicit pre-allocation and recursion bounds (`maxCoords`, `maxRings`, `maxParts`, `maxNestingDepth`, `maxInputBytes`, `maxGridCells`, `maxBufferSegments`, `maxOverlayNodes`). |
| `GeoGeom` | `GEO_GEOM` | Immutable OGC Simple Features 1.2.1 ADT (`coord` supporting `XY`/`XYZ`/`XYM`/`XYZM`, `dim`, `geom`: `Point`, `LineString`, `Polygon`, `MultiPoint`, `MultiLineString`, `MultiPolygon`, `GeometryCollection`, `EMPTY` forms, optional `srid : int option`), envelope/bbox, dimension queries, `transformCoords`, `reverse`, `normalize`, `force2d`/`force3d`, curve linearization helpers, `feature` (`{id, geometry, props}`). |
| `Wkt` | `WKT` | OGC WKT 1.2 / ISO 13249-3 / PostGIS EWKT (`SRID=4326;...`) streaming lexer/parser (accepting curved types via configurable linearization), compact & `Pretty` emitter with precision control. |
| `Wkb` | `WKB` | ISO WKB (Z=1000, M=2000, ZM=3000), PostGIS EWKB (0x80000000/0x40000000/0x20000000 flags), and OGC GeoPackage StandardBinary WKB envelope header (magic `"GP"`, flags, optional bbox), LE/BE, bounds-checked against `GisLimits`. |
| `Polyline` | `POLYLINE` | Google Encoded Polyline (precision 5) and Valhalla / OSRM Polyline6 (precision 6) encoder and decoder for `LineString` / `coord vector`. |
| `GeoTopo` | `GEO_TOPO` | Complete planar DE-9IM 3x3 intersection matrix (`relate : GeoGeom.t * GeoGeom.t -> de9im`, `relateMatch : de9im * string -> bool`) and all 11 OGC predicates (`equals`, `disjoint`, `intersects`, `touches`, `crosses`, `within`, `contains`, `overlaps`, `covers`, `coveredBy`, `equalsExact`), plus planar `area`, `length`, `distance`, `nearestPoints`, `hausdorffDistance`, `frechetDistance`, `centroid`, `pointOnSurface`, `polylabel`, linear referencing (`lineInterpolatePoint`, `lineLocatePoint`, `lineSubstring`), `convexHull`, `concaveHull`, `delaunay`, `voronoi`, `minimumRotatedRectangle`, `minimumBoundingCircle`. |
| `GeoPrepared` | `GEO_PREPARED` | Indexed prepared geometry caching STR R-tree over segment monotone chains + fast ring point-location index for $O(\log n)$ 1-to-many `intersects`, `contains`, `covers`, `within`, `disjoint`, and `distance`. |
| `GeoOverlay` | `GEO_OVERLAY` | Robust snap-rounded planar topology graph & boolean operations: `union`, `unaryUnion` / `cascadedUnion` (R-tree guided), `intersection`, `difference`, `symDifference`, `clipByRect`, `polygonize`, `lineMerge`, `node`, `snap`, `splitByLine`, and RFC 7946 `cutAntimeridian` / `wrapAntimeridian`. |
| `GeoBuffer` | `GEO_BUFFER` | Full offset-curve buffer engine (`buffer`, `bufferWith`): positive & negative (erosion) distances, `CapRound`/`CapFlat`/`CapSquare`, `JoinRound`/`JoinMitre of real`/`JoinBevel`, `quadrantSegments`, and `singleSided` line buffers, noded cleanly through `GeoOverlay`. |
| `GeoValid` | `GEO_VALID` | OGC validity checker (`isValid`, `isValidDetail` returning exact invalidity category + witness coordinate: self-intersection, ring self-intersection, nested shells, hole outside shell, disconnected interior, repeated/too-few points, non-finite coords), `makeValid` (noding & even-odd/winding ring rebuild), `simplifyDouglasPeucker`, `simplifyVisvalingam`, `simplifyPreserveTopology`, `segmentize`. |
| `GeoSphere` | `GEO_SPHERE` | True unit-sphere $S^2$ geometry engine: normalized `s2_point = {x, y, z}` with `fromLonLat`/`toLonLat`; adaptive-filtered exact `IntInf` 3D sign test `s2Sign` with Simulation-of-Simplicity symbolic perturbation (exact on collinear, coincident, and antipodal vertices); `s2_cap`, `s2_lat_lng_rect`, `s2_loop`, `s2_polygon`; exact spherical `containsPoint`, `areaSteradians` / `areaSqMeters`, `lengthRadians`, `distance`, `densify`, `buffer`, `centroid`; and full spherical boolean builder (`union`, `intersection`, `difference`, `symDifference`) with bidirectional `GeoGeom` conversion. |
| `Geodesy` | `GEODESY` | Reference ellipsoids (`wgs84`, `grs80`, `clarke1866`, `bessel1841`, `airy1830`, `intl1924`, `krassowsky1940`, `sphere`, custom); **Karney (2013)** exact ellipsoidal `direct`, `inverse`, `geodesicLine` (interpolated waypoints), and `polygonArea` (exact signed area + perimeter); rhumb line `rhumbDirect`/`rhumbInverse`; fast `haversine` & `vincenty`; 3D `geodeticToEcef`, `ecefToGeodetic` (Bowring/Vermeille exact), `ecefToEnu`/`enuToEcef`, `ecefToNed`/`nedToEcef`. |
| `Crs` | `CRS` | CRS data model (Geographic 2D/3D, Projected, Geocentric, Compound, Vertical, Engineering), ellipsoid/datum/prime-meridian/axis-order/unit definitions, ISO 19162:2019 WKT2 & OGC/ESRI WKT1 & `+proj=` parsers and emitters, curated built-in offline EPSG table (~300–500 key global/national CRSs + parametric WGS84/ETRS89/NAD83 UTM 1–60 N/S and UPS North/South), and extensible `registry` allowing callers or `ProjDb` to register additional authority definitions. |
| `Proj` | `PROJ` | Pure-SML PROJ transformation engine: 38 forward/inverse map projections (spherical & ellipsoidal series, incl. Krüger 6th-order Transverse Mercator); datum transforms (3/7/14-parameter time-dependent Helmert, Molodensky, Abridged Molodensky, pure-SML NTv2 `.gsb` binary grid-shift evaluator, pluggable grid-shift provider for GeoTIFF grids from `lib/gis/raster`); composable `pipeline` steps (`transform`, `transformCoord`, `transformGeom` with adaptive densification); and differential distortion metrics (`scaleFactors`, `meridianConvergence`, `tissotIndicatrix`). |
| `GeoIndex` | `GEO_INDEX` | Polymorphic `'a GeoIndex.t` spatial index wrapping `Geom2dSpatial.rtree`: bulk STR loading, dynamic insert/delete, filter-and-refine `queryBox`, `queryGeom`, `nearestK`, `withinDistance`, `spatialJoin` (R-tree dual-tree join), 2D Hilbert & Morton Z-order `hilbertEncode`/`mortonEncode` spatial sorting, and `sphereIndex` ($S^2$ cell-backed spherical index for global datasets). |
| `Geohash` | `GEOHASH` | Base32 string & 64-bit integer Geohash (`encode`, `decode`, `bounds`, `neighbors`, `parent`, `children`, `coverPolygon`). |
| `H3` | `H3` | **Bit-exact Uber H3 v4** hexagonal discrete global grid: 64-bit `Word64.word` H3 index (resolutions 0–15, 122 base cells, 12 pentagons, exact icosahedral gnomonic FaceIJK Aperture-7 tables), `latLngToCell`, `cellToLatLng`, `cellToBoundary`, `isValidCell`, `getResolution`, `isPentagon`, `cellAreaKm2`, `gridDisk`, `gridRing`, `gridDistance`, `gridPath`, `cellToParent`, `cellToChildren`, `compactCells`, `uncompactCells`, `polygonToCells`, `cellsToMultiPolygon`, `directedEdge`, `cellToVertexes`, `toString`/`fromString`. |
| `S2Cell` | `S2_CELL` | **Bit-exact Google S2 Cell hierarchy**: 64-bit Hilbert `Word64.word` `S2CellId` (faces 0–5, levels 0–30), `fromPoint`/`fromLonLat`, `toPoint`/`toLonLat`, `cellVertices`, `cellBound`, `level`, `parent`, `children`, `edgeNeighbors`, `allNeighbors`, `toToken`/`fromToken`, and `S2RegionCoverer` (`coverCap`, `coverRect`, `coverPolygon` with `minLevel`, `maxLevel`, `maxCells`). |
| `TileGrid` | `TILE_GRID` | Web Mercator Slippy Map `XYZ` / `TMS` / Bing `Quadkey` (`lonLatToTile`, `tileToBounds`, `tileToQuadkey`, `quadkeyToTile`, `tilesForBounds`), Open Location Code / Plus Codes (`encodeOlc`, `decodeOlc`), and Military Grid Reference System (`encodeMgrs`, `decodeMgrs`). |

Key core signature sketches (`GEO_GEOM`, `GEO_SPHERE`, `PROJ`):

```sml
signature GEO_GEOM =
sig
  datatype dim = XY | XYZ | XYM | XYZM

  type coord = {x : real, y : real, z : real option, m : real option}
  type bbox = {minX : real, minY : real, maxX : real, maxY : real}

  datatype geom =
      Point of coord option                                   (* NONE => POINT EMPTY *)
    | LineString of coord vector                              (* empty => LINESTRING EMPTY *)
    | Polygon of {exterior : coord vector, holes : coord vector vector} option
    | MultiPoint of coord vector
    | MultiLineString of coord vector vector
    | MultiPolygon of {exterior : coord vector, holes : coord vector vector} vector
    | GeometryCollection of geom vector

  type t = {srid : int option, dim : dim, geom : geom}

  val empty : dim -> geom -> t
  val envelope : t -> bbox option
  val transformCoords : (coord -> coord) -> t -> t
  val withSrid : int option -> t -> t
  val normalize : t -> t
end

signature GEO_SPHERE =
sig
  type s2_point = {x : real, y : real, z : real} (* unit sphere |p| = 1 *)
  type s2_cap                                    (* spherical cap: axis + height/angle *)
  type s2_rect                                   (* antimeridian-aware lat-lng rectangle *)
  type s2_loop                                   (* CCW non-crossing great-circle ring *)
  type s2_polygon                                (* nested/antimeridian/polar-capable S^2 polygon *)

  val fromLonLatDeg : real * real -> s2_point
  val toLonLatDeg : s2_point -> real * real

  (* Adaptive + exact IntInf 3D orientation with Simulation-of-Simplicity tie-breaking: ~1, 0, or 1. *)
  val s2Sign : s2_point * s2_point * s2_point -> int

  val fromGeoGeom : GeoGeom.t -> s2_polygon
  val toGeoGeom : s2_polygon -> GeoGeom.t
  val containsPoint : s2_polygon * s2_point -> bool
  val areaSteradians : s2_polygon -> real
  val areaSqMeters : Geodesy.ellipsoid -> s2_polygon -> real
  val distanceRad : s2_polygon * s2_polygon -> real
  val union : s2_polygon * s2_polygon -> s2_polygon
  val intersection : s2_polygon * s2_polygon -> s2_polygon
  val difference : s2_polygon * s2_polygon -> s2_polygon
  val symDifference : s2_polygon * s2_polygon -> s2_polygon
  val centroid : s2_polygon -> s2_point option
end
```

### 2. `lib/gis/io` — Vector, Tile & Cloud-Native Formats (`M9`–`M11`)

12 public modules (+ internal `GisProtoWire` over `Leb128` + `BinaryFloat`; `requires gis binary collections unicode encoding compress checksum json xml zip calendar pretty source io end`):

| Module | Signature | Purpose |
|---|---|---|
| `GeoJson` | `GEO_JSON` | RFC 7946 GeoJSON (`Point`..`GeometryCollection`, `Feature`, `FeatureCollection`, bbox, foreign-member preservation, strict right-hand-rule & antimeridian modes) + RFC 8142 GeoJSON Text Sequences (`0x1E`) & NDJSON $O(1)$-memory streaming reader/writer. |
| `TopoJson` | `TOPO_JSON` | TopoJSON v1 parser, serializer, quantization & shared-arc **topology builder** (`fromGeoJson`), `toGeoJson`, `neighbors`, `merge`, and `mesh` (shared/interior/exterior boundary extraction). |
| `ProjJson` | `PROJ_JSON` | OGC PROJJSON 0.7 bidirectional `Json.value <-> Crs.t` codec. |
| `Dbf` | `DBF` | dBase III/IV/V tabular reader & writer with `.cpg`/LDID character encoding via `lib/encoding` (UTF-8, Windows-1252, ISO-8859-1..16, Shift_JIS, GBK), memo/date/numeric/logical types, and streaming row iteration. |
| `Shapefile` | `SHAPEFILE` | ESRI Shapefile reader, streaming iterator, and writer across `.shp`, `.shx`, `.dbf`, `.prj` (WKT1), and `.cpg`, plus direct `.shp.zip` archive reading/writing over `lib/zip`, supporting 2D/Z/M shape types (`Point`/`PolyLine`/`Polygon`/`MultiPoint`/`MultiPatch`). |
| `Gpx` | `GPX` | GPX 1.0 & 1.1 reader/writer over `lib/xml` + `lib/calendar` (waypoints, routes, tracks/segments, elevation, UTC timestamps, bounds, extensions) with direct conversion to `GeoGeom.LineString` / `Point`. |
| `Kml` | `KML` | OGC KML 2.2 & compressed `.kmz` (over `lib/xml` + `lib/zip`) reader & writer (Documents, Folders, Placemarks, Styles, Point/LineString/Polygon/MultiGeometry, ExtendedData). |
| `GeoGml` | `GEO_GML` | OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry & FeatureCollection reader/writer over `lib/xml` (explicitly named `GeoGml` so `lib/graphio`'s `Gml` stays collision-free). |
| `Osm` | `OSM` | OpenStreetMap `.osm.pbf` (FileBlock/BlobHeader/Blob/HeaderBlock/PrimitiveBlock/DenseNodes/Ways/Relations with zlib/lz4/zstd via `lib/compress` and internal `GisProtoWire`) AND `.osm` XML streaming reader & writer, plus geometry assembler resolving node coordinates into ways/multipolygons. |
| `Mvt` | `MVT` | Mapbox Vector Tile v2.1 (`.mvt`/`.pbf`) encoder & decoder (reusing `GisProtoWire` + ZigZag command integers `MoveTo`/`LineTo`/`ClosePath`, tag dictionary deduplication, tile-extent clipping & simplification from `GeoOverlay`/`GeoValid`). |
| `FlatGeobuf` | `FLAT_GEOBUF` | FlatGeobuf (`.fgb`) v3 streaming reader & writer with **packed Hilbert R-tree** spatial index enabling $O(\log n + k)$ bbox range reads over random-access `ByteSource` without scanning full files. |
| `PmTiles` | `PM_TILES` | PMTiles v3 single-file cloud-native tile archive reader & writer (127-byte header, root/leaf Hilbert-indexed directories, gzip/brotli/zstd compression over `lib/compress`, serving MVT or PNG/JPEG tiles via $O(\log n)$ `ByteSource` range reads). |

### 3. `lib/gis/sqlite` — Geospatial SQLite Containers & PROJ Authority DB (`M12`)

4 demand-loaded modules (`requires gis binary collections unicode json sqlite io end`):

| Module | Signature | Purpose |
|---|---|---|
| `GeoPackage` | `GEO_PACKAGE` | OGC GeoPackage 1.3/1.4 (`.gpkg`) full reader & writer over `lib/sqlite`: `gpkg_spatial_ref_sys`, `gpkg_contents`, `gpkg_geometry_columns`, `gpkg_extensions`, GeoPackage WKB blobs, **`rtree_<table_name>_<geom_col>` spatial indexing via `SqliteRtree`** with trigger maintenance, vector feature queries/inserts, and GeoPackage Tile Matrix Set pyramids (`gpkg_tile_matrix_set`, `gpkg_tile_matrix`). |
| `MbTiles` | `MB_TILES` | MBTiles 1.3 (`.mbtiles`) reader & writer (`metadata`, TMS `tiles` table, zoom/bounds helpers for both raster PNG/JPEG and vector MVT tiles). |
| `SpatiaLite` | `SPATIA_LITE` | SpatiaLite binary geometry blob codec (`0x00`..`0xFE` MBR + WKB) and `idx_*` `SqliteRtree` spatial query interop over existing SpatiaLite SQLite databases. |
| `ProjDb` | `PROJ_DB` | Direct read-only query interface over a user-supplied standard PROJ `proj.db` SQLite database (`crs_view`, `geodetic_crs`, `projected_crs`, `ellipsoid`, `geodetic_datum`, `helmert_transformation`, `conversion`), loading any EPSG/ESRI/IAU CRS directly into `Crs.registry`! |

### 4. `lib/gis/raster` — GeoTIFF 1.1 / COG, Raster Processing & DEM Terrain (`M13`–`M14`)

6 demand-loaded modules (`requires gis binary collections unicode math geom2d image tiff io end`):

| Module | Signature | Purpose |
|---|---|---|
| `GeoRaster` | `GEO_RASTER` | Multi-band georeferenced raster model: `band_type` (`U8`/`S8`/`U16`/`S16`/`U32`/`S32`/`F32`/`F64`), arbitrary band count, 6-parameter affine `geotransform` (`pixelToWorld`, `worldToPixel`, `bounds`), `Crs.t`, explicit per-band `noData : real option`, overview pyramid list, and lossless bridges to/from `Image.t` (for 1–4 band rendering/RGB/paletted rasters). |
| `GeoTiff` | `GEO_TIFF` | OGC GeoTIFF 1.1 (19-008r4) & Cloud-Optimized GeoTIFF (COG) over `lib/tiff`: parses/emits tags 33550/33922/34264/34735/34736/34737/42112/42113/50844, bidirectional GeoKey $\leftrightarrow$ `Crs.t`, COG layout validator, COG overview-pyramid writer, **$O(1)$ windowed spatial-bbox tile reader** (selecting the right overview & decoding only intersecting tiles via `TiffStream`), and PROJ GeoTIFF shift-grid provider plugged into `Proj`. |
| `AsciiGrid` | `ASCII_GRID` | ESRI ASCII Grid (`.asc`) reader/writer, ESRI World file (`.tfw`/`.pgw`/`.jgw`/`.wld` + `.prj`) georeferencing reader/writer, and NASA SRTM `.hgt` (1-arcsec & 3-arcsec big-endian Int16) elevation tile reader. |
| `RasterWarp` | `RASTER_WARP` | Resampling kernels (`Nearest`, `Bilinear`, `Bicubic`, `Lanczos3`, `Average`, `Mode`, `Min`, `Max`), CRS-to-CRS `warpToCrs` & `warpToGrid` (inverse-projected with optional tile/chunking and `NoData` propagation), `crop`, `mosaic`, and `buildOverviews`. |
| `RasterOps` | `RASTER_OPS` | Vector $\leftrightarrow$ raster bridges and map algebra: `rasterize` (burning points/lines/polygons with `allTouched` and analytical `Geom2dRaster` coverage), `polygonize` (4/8-connected region extraction to valid `GeoGeom.Polygon`s), `zonalStats` (count, sum, min, max, mean, std, median, quantiles, histogram per polygon zone), `samplePoints` / `sampleProfile`, pointwise band math (`mapBands`, `ndvi`, `ndwi`), focal $k \times k$ convolution kernels, and `fillNoData` (IDW interpolation). |
| `RasterDem` | `RASTER_DEM` | Digital Elevation Model terrain & hydrology analysis: Horn (3x3) & Zevenbergen-Thorne `slope` (deg/rad/percent) and `aspect`, single-azimuth & multi-directional `hillshade`, `tri` (Terrain Ruggedness Index), `tpi` (Topographic Position Index), `roughness`, Marching Squares elevation `contours` (isolines & filled contour bands as `GeoGeom`), line-of-sight `viewshed` (with observer/target height & Earth-curvature correction), and D8 hydrological `fillSinks` (Priority-Flood), `flowDirection`, `flowAccumulation`, `extractStreams`, and `watersheds`. |

### 5. `lib/gis/viz` — Pure-Native Cartography & Thematic Mapping (`M17`–`M18`)

5 demand-loaded modules (`requires gis collections random color geom2d math font image draw viz end`, **zero** external file-format dependencies):

| Module | Signature | Purpose |
|---|---|---|
| `GeoWorld` | `GEO_WORLD` | Compact embedded public-domain low-resolution Natural-Earth-110m-scale world continent/country outlines, major cities, and procedural synthetic DEM/choropleth fixtures so `runedoc` `Figure:` galleries, tests, and examples render rich global & regional maps 100% offline with zero external files. |
| `GeoLabel` | `GEO_LABEL` | Cartographic placement engine: `polylabel` anchor selection for polygons, curved river/road/contour placement via `DrawTextPath`, greedy & simulated-annealing collision-free label layout, and soft text halos via `Draw.labelHalo`. |
| `GeoMap` | `GEO_MAP` | Declarative Tier-1 cartographic builder: map projection (`Proj.t`) + extent/globe rotation + **D3-geo adaptive midpoint resampling & $S^2$ antimeridian/horizon clipping**; layers (`polygons`, `choropleth`, `lines`, `points`, `bubbles`, `dotDensity`, `h3Cells`, `s2Cells`, `isolines`, `geodesicArcs` via `DrawArrow`, `rasterOverlay` taking `Image.t` + affine/CRS, `labels`); furniture (`graticule`, `tissotIndicatrices`, `scaleBar` geodesic metric/imperial, `northArrow`, `insetLocator` via `VizFigure.inset`); `compile -> compiled_map` (invertible `screenToLonLat`/`lonLatToScreen`, `hitTestMap`, `regionQuery` via `Geom2dSpatial.rtree`); `toPanel : map -> VizFigure.panel`, `toDraw`, `toImage`. |
| `GeoMapStat` | `GEO_MAP_STAT` | Polymorphic typed `'row vector` thematic-mapping combinators (`choroplethBy`, `bubblesBy`, `arcsBy`, `h3BinBy`, `facetMaps` via `VizFigure.grid`) over `VizScale` (including exact Fisher-Jenks DP / Quantile / Equal-Interval / Head-Tail / StdDev / Continuous) and `VizLegend` (`buildBinnedLegend`, `buildColorbar`, `buildSizeLegend`). |
| `GeoAnim` | `GEO_ANIM` | Pure animation & camera/time-series helpers: rotating Orthographic globe frames, smooth projection-parameter morphs, temporal choropleth/track frame trajectories, `mapDiff` dirty boxes for `DrawRaster.clipRectPx`, and `Draw.scene vector` frame samplers (composable with `Png.encodeAnimation` for APNG output). |

### 6. `lib/gis/geoip` — MaxMind DB v2 & GeoIP2 (`M15`)

2 demand-loaded modules (`requires gis binary collections unicode net/addr io end`):

| Module | Signature | Purpose |
|---|---|---|
| `Mmdb` | `MMDB` | Pure-SML MaxMind DB format v2.0 reader & writer: EOF metadata marker scan, 24/28/32-bit binary search tree traversal with IPv4-in-IPv6 (`::/96` & `::ffff:0:0/96`) semantics, all 15 MMDB data types with cycle-safe pointer resolution, `lookup : t * IpAddr.t -> value option`, `lookupPrefix`, `foldNetworks`, `toIpTrie : t -> value IpTrie.t`, and pointer-deduplicating **`write` / `fromIpTrie`** encoder. |
| `GeoIp` | `GEO_IP` | Typed GeoIP2 / GeoLite2 schema decoders over `Mmdb`: `lookupCity` (country, subdivisions, city, postal, `GeoGeom.point` lat/lon, accuracy radius, IANA timezone), `lookupCountry`, `lookupAsn`, `lookupIsp`, and `lookupEnterprise`, with localized name selection (`"en"` fallback). |

### 7. `lib/gis/network` — Geospatial Network Routing & Map-Matching (`M16`)

4 demand-loaded modules (`requires gis gis/io graph collections geom2d math end`):

| Module | Signature | Purpose |
|---|---|---|
| `GeoNetwork` | `GEO_NETWORK` | Planar/topological road & waterway network builder converting OSM PBF/XML (highway tags, oneway, maxspeed, access, turn-restriction relations) or generic `GeoGeom.LineString` feature collections into compact `GraphCsr.t` + coordinate/geometry lookup tables + spatial edge index (`GeoIndex`). |
| `GeoRoute` | `GEO_ROUTE` | Geodesic A* (with admissible great-circle / max-speed heuristic), Dijkstra, **edge-expanded turn-restricted routing** (honoring `no_left_turn`/`only_straight_on`/turn penalties), snapped origin/destination projection onto nearest edges, route geometry + turn-by-turn instruction assembly, and multi-source OD travel-time matrices. |
| `GeoIsochrone` | `GEO_ISOCHRONE` | Travel-time / travel-distance reachability polygon extraction via bounded Dijkstra edge-interpolation + Delaunay / alpha-shape concave hull & Marching Squares contour smoothing (`isochrone` returning nested `GeoGeom.Polygon` bands). |
| `GeoMapMatch` | `GEO_MAP_MATCH` | Newson & Krumm (2009) Hidden Markov Model (HMM) Viterbi GPS map-matching: Gaussian GPS emission probabilities + exponential route-vs-great-circle transition probabilities snapping noisy `Gpx` / coordinate sequences onto the most likely road-network path. |

---

## Security, Resource Limits & 16 MiB Bomb-Resistance Contract (`D11`)

Every untrusted parser and geometric kernel enforces explicit `GisLimits` caps
proven inside a 16 MiB fixed-heap VM (`--heap-size 16777216 --heap-limit 16777216`):

| Library | Bomb & Degeneracy Classes Defeated |
|---|---|
| **`lib/gis`** | Deeply nested `GEOMETRYCOLLECTION (GEOMETRYCOLLECTION (...))` WKT/WKB bombs (`maxNestingDepth = 64`); WKB bogus count headers claiming $10^9$ points on a 32-byte buffer; extreme `H3.polygonToCells` / `S2Cell.coverPolygon` cell-count blowups (`maxGridCells`); degenerate buffer/overlay sliver/NaN/infinity vertex explosions (`maxOverlayNodes`, `maxBufferSegments`); `Crs` cyclic/deeply nested WKT2 trees. |
| **`lib/gis/io`** | GeoJSON deeply nested arrays/objects (via `JsonConfig` + `GisLimits`); Shapefile bogus record-length / part-count headers & `.shp.zip` zip-bomb expansion (`Zip` limits); GPX/KML/GeoGml XML entity/depth bombs (`XmlConfig` strict limits); OSM PBF zlib/lz4/zstd decompression bombs (`maxInputBytes` + `Compress` caps) and malformed Protobuf varint/length-delimited overflows; MVT bogus command repeat counts; FlatGeobuf / PMTiles malformed directory/R-tree offsets & cyclic Hilbert ranges. |
| **`lib/gis/raster`** | Malformed GeoTIFF/COG strip/tile byte-count bombs, cyclic IFDs, huge pixel-dimension headers (enforced via `Tiff.limits` before pixel allocation), malicious GeoKey counts, and oversized ASCII Grid headers. |
| **`lib/gis/sqlite`** | Corrupt GeoPackage/MBTiles/ProjDb SQLite pages (bounded by `lib/sqlite` pager limits), malformed GeoPackage WKB envelope flags & oversized tile blobs. |
| **`lib/gis/geoip`** | MaxMind MMDB cyclic data-section pointer loops (`maxPointerDepth = 32`), out-of-bounds search-tree node indices, bogus container sizes claiming millions of map/array entries, and missing/oversized EOF metadata markers. |

---

## Detailed Milestone Plan (`M1`–`M22`)

### Phase A — Lower-Layer Refactors & Pure-Native Core `lib/gis`

#### M1: `lib/geom2d` Planar Computational Geometry & `lib/exif` GPS Helpers
- **Deliverables:** Extend `lib/geom2d/{geom2d_mesh_sig.sml,geom2d_mesh.sml}` (`polygonUnion`, `polygonIntersect`, `polygonDiff`, `polygonXor`, `segmentIntersections`, `simplifyDouglasPeucker`, `simplifyVisvalingam`, `pointInPolygonWithHoles`, `minBoundingCircle`, `minOrientedBox`) and `lib/exif/{exif_sig.sml,exif.sml}` (`gpsCoord`, `setGpsCoord`); add unit & QuickCheck tests in `tests/lib/geom2d/mesh.sml` and `tests/lib/exif/exif.sml`.
- **Acceptance:** Boolean ops satisfy set-algebra laws (commutativity, associativity, absorption, area identity $|A \cup B| + |A \cap B| = |A| + |B|$) across convex, concave, holed, collinear-edge, and shared-vertex polygons; `segmentIntersections` matches $O(n^2)$ brute force 100%; `gpsCoord` round-trips N/S/E/W + above/below-sea-level altitude; all existing `geom2d`, `exif`, `draw`, `plot`, and `graphviz` suites pass.

#### M2: `lib/tiff` $O(1)$ Tiled / $N$-Band Random Access & `lib/viz` Binned Choropleth Scales
- **Deliverables:** Extend `lib/tiff/{tiff_ifd.sml,tiff_sample.sml,tiff_sig.sml,tiff.sml,tiff_stream_sig.sml,tiff_stream.sml}` with multi-IFD inspection, $O(1)$ tiled windowed decoding (`openTiledReader`, `readTile`, `readWindow`, `readWindowBands` supporting arbitrary $N$-band uint/int 8/16/32 and float32/64), and tiled writing (`openTiledWriter`, `writeTile`); extend `lib/viz/{viz_scale_sig.sml,viz_scale.sml,viz_legend_sig.sml,viz_legend.sml}` with `VizScale.Binned`, classification algorithms (`classifyEqual`, `classifyQuantile`, `classifyJenks`, `classifyStdDev`, `classifyHeadTail`), and `VizLegend.buildBinnedLegend`; add tests in `tests/lib/tiff/` and `tests/lib/viz/`.
- **Acceptance:** Windowed tile reads on a 2048x2048 tiled TIFF read only intersecting tile byte ranges (verified via counting `ByteSource` wrapper) and match whole-page decode bit-for-bit; 1-band Float32/Int16 and 6-band Uint16 TIFFs round-trip losslessly; Fisher-Jenks DP minimizes GVF (Goodness of Variance Fit) vs brute-force on small distributions; existing `tiffconf`, `viz`, `plot`, and `graphviz` suites and `docs-figures` remain green.

#### M3: `lib/gis` Core Geometry Model & Text/Binary Wire Codecs
- **Deliverables:** `lib/gis/{library.build,README.md,gis_error*,gis_limits*,geo_geom*,wkt*,wkb*,polyline*}` and `tests/lib/gis/{geom,wkt,wkb,polyline,props}.sml`.
- **Acceptance:** Exact round-trips across all 7 OGC types, `XY`/`XYZ`/`XYM`/`XYZM`, `EMPTY`, and `SRID` in WKT, EWKT, ISO WKB, PostGIS EWKB, and GeoPackage WKB (LE & BE); ISO `CIRCULARSTRING`/`COMPOUNDCURVE`/`CURVEPOLYGON` linearize cleanly on import; Google Polyline5 & Valhalla Polyline6 match official reference strings; malformed count/depth bombs rejected cleanly.

#### M4: `lib/gis` Planar Topology, Predicates, Overlays, Buffering & Validity Repair
- **Deliverables:** `lib/gis/{geo_topo*,geo_prepared*,geo_overlay*,geo_buffer*,geo_valid*}` and `tests/lib/gis/{de9im,prepared,overlay,buffer,valid,metrics,props}.sml`.
- **Acceptance:** All 11 OGC predicates agree with DE-9IM `relate` across JTS/GEOS XML test vectors; `PreparedGeometry` matches unindexed predicates 100% with $10\times+$ speedup on 10k-point queries; snap-rounded overlays handle collinear overlaps, touching corners, bowties, and nested holes without crashing; `makeValid` repairs self-intersecting rings/bowties into valid `GeoValid.isValid` output; `buffer` (positive/negative, all cap/join styles), `polylabel`, Hausdorff/Fréchet, linear referencing, topology-preserving simplification, and RFC 7946 antimeridian cutting verified.

#### M5: `lib/gis` Unit-Sphere $S^2$ Spherical Geometry & Boolean Algebra Engine
- **Deliverables:** `lib/gis/{geo_sphere_sig.sml,geo_sphere.sml}` and `tests/lib/gis/{sphere_predicates,sphere_booleans,sphere_props}.sml`.
- **Acceptance:** `s2Sign` is exact and strictly antisymmetric even on near-collinear, coincident, and antipodal inputs (verified via `IntInf` exact oracle); spherical caps, antimeridian-crossing polygons (e.g. Fiji / Chukotka), and North/South polar caps (Antarctica) have exact Girard/Huilier area and exact PIP; spherical `union`/`intersection`/`difference`/`symDifference` satisfy Boolean algebra laws and spherical area conservation $|A \cup B| + |A \cap B| = |A| + |B|$ to `< 1e-11` steradians.

#### M6: `lib/gis` Ellipsoidal Geodesy & 3D Reference Frames
- **Deliverables:** `lib/gis/{geodesy_sig.sml,geodesy.sml}` and `tests/lib/gis/geodesy.sml`.
- **Acceptance:** Karney (2013) direct and inverse agree with `GeographicLib` `GeodTest` reference vectors (including short $< 1\text{ m}$, trans-oceanic, equatorial, meridional, and near-antipodal pairs) within $< 10^{-8}\text{ m}$ ($10\text{ nm}$); ellipsoidal polygon area matches exact known zones (e.g. whole-ellipsoid WGS84 surface area $510065621724088.5\text{ m}^2$); rhumb lines and Geodetic $\leftrightarrow$ ECEF $\leftrightarrow$ ENU/NED round-trip to `< 1e-10` m.

#### M7: `lib/gis` Coordinate Reference Systems, Datum Shifts & PROJ Engine
- **Deliverables:** `lib/gis/{crs_sig.sml,crs.sml,crs_epsg.sml,proj_sig.sml,proj.sml}` and `tests/lib/gis/{crs,proj_engineering,proj_world,datum_ntv2}.sml`.
- **Acceptance:** WKT2 (ISO 19162), WKT1, and `+proj=` parse and emit losslessly; curated EPSG table + parametric UTM/UPS covers ~300–500 major CRSs (4326, 3857, 4258, 4269, 4267, 27700, 28992, 2154, 3031, 3413, all 120 UTM zones, etc.); all ~38 projections round-trip forward/inverse to `< 1e-9` deg inside their valid domain and match PROJ/Snyder reference vectors; 3/7/14-parameter Helmert, Molodensky, and pure-SML NTv2 `.gsb` binary shift-grid evaluation verified; Tissot distortion & scale factors verified analytically (e.g. conformal $a = b = k$, equal-area $a \cdot b = 1$).

#### M8: `lib/gis` Spatial Indexing & Full DGGS Suite
- **Deliverables:** `lib/gis/{geo_index*,geohash*,h3*,h3_tables.sml,s2_cell*,tile_grid*}` and `tests/lib/gis/{index,geohash,h3,s2_cell,tile_grid,props}.sml`.
- **Acceptance:** `GeoIndex` box/kNN/spatial-join queries match brute-force scan 100%; Hilbert/Morton encoding preserves locality and round-trips; **Uber H3 v4** matches official H3 v4 reference cell hex IDs bit-for-bit across all 16 resolutions (0–15), all 12 pentagons, `gridDisk`/`gridRing`/`gridDistance`/`gridPath`, `compact`/`uncompact` identity, and `polygonToCells`; **Google S2** matches official 64-bit `S2CellId` tokens bit-for-bit across faces 0–5 and levels 0–30, and `S2RegionCoverer` strictly covers input caps/rects/polygons; Geohash, Slippy XYZ/TMS/Quadkey, Plus Codes, and MGRS verified against official vectors.

---

### Phase B — Formats, SQLite Containers, Raster GIS, GeoIP2 & Network Routing

#### M9: `lib/gis/io` Part 1 — GeoJSON, TopoJSON, PROJJSON, DBF & Shapefile
- **Deliverables:** `lib/gis/io/{library.build,README.md,gis_io_error*,geojson*,topojson*,projjson*,dbf*,shapefile*}` and `tests/lib/gis/io/{geojson,topojson,projjson,dbf,shapefile}.sml`.
- **Acceptance:** RFC 7946 GeoJSON + RFC 8142 GeoJSONSeq/NDJSON stream in $O(1)$ memory; `TopoJson.fromGeoJson` deduplicates shared polygon boundaries into exact arc topology and `toGeoJson`/`neighbors`/`merge`/`mesh` match `topojson-client`; `Shapefile` reads/writes `.shp`/`.shx`/`.dbf`/`.prj`/`.cpg` and `.shp.zip` across all shape types & codepages with exact round-trip fidelity.

#### M10: `lib/gis/io` Part 2 — GPX, KML/KMZ & GML 3.2 Simple Features (`GeoGml`)
- **Deliverables:** `lib/gis/io/{gpx*,kml*,geo_gml*}` and `tests/lib/gis/io/{gpx,kml,geo_gml}.sml`.
- **Acceptance:** GPX 1.0/1.1 timestamps, elevations, tracks, routes, and waypoints round-trip cleanly; KML 2.2 and compressed `.kmz` round-trip folders, styles, extended data, and geometries; `GeoGml` parses/emits GML 3.2 SF `posList`/`Polygon`/`MultiSurface`/`FeatureCollection` with zero collision against `lib/graphio`'s `Gml`.

#### M11: `lib/gis/io` Part 3 — OSM PBF/XML, MVT v2.1, FlatGeobuf & PMTiles v3
- **Deliverables:** `lib/gis/io/{gis_proto_wire.sml,osm*,mvt*,flatgeobuf*,pmtiles*}` and `tests/lib/gis/io/{osm,mvt,flatgeobuf,pmtiles}.sml`.
- **Acceptance:** `Osm` streams `.osm.pbf` (zlib/lz4/zstd) and `.osm` XML in bounded memory and resolves dense nodes, ways, and multipolygon relations; `Mvt` encodes/decodes Mapbox Vector Tiles v2.1 passing official MVT fixture checks; `FlatGeobuf` writes/reads packed Hilbert R-tree `.fgb` files and performs bbox range queries reading only matching feature pages; `PmTiles` v3 writes/reads compressed Hilbert-indexed tile archives with $O(\log n)$ lookups.

#### M12: `lib/gis/sqlite` — GeoPackage 1.4, MBTiles 1.3, SpatiaLite & PROJ `proj.db`
- **Deliverables:** `lib/gis/sqlite/{library.build,README.md,geopackage*,mbtiles*,spatialite*,proj_db*}` and `tests/lib/gis/sqlite/{geopackage,mbtiles,spatialite,proj_db}.sml`.
- **Acceptance:** `GeoPackage` creates spec-compliant OGC 1.4 `.gpkg` files with `gpkg_contents`, `gpkg_spatial_ref_sys`, `gpkg_geometry_columns`, `rtree_*` virtual tables (via `SqliteRtree`), vector layers, and tile pyramids, round-tripping byte-compatibly with SQLite 3; `MbTiles` 1.3 reads/writes raster & MVT tiles; `SpatiaLite` decodes/encodes SpatiaLite geometry blobs & queries `idx_*` R-trees; `ProjDb` queries synthetic & standard PROJ `proj.db` schema tables into `Crs.t`.

#### M13: `lib/gis/raster` Part 1 — GeoTIFF 1.1 / COG, ASCII Grid, World Files & SRTM `.hgt`
- **Deliverables:** `lib/gis/raster/{library.build,README.md,geo_raster*,geotiff*,ascii_grid*}` and `tests/lib/gis/raster/{geo_raster,geotiff_cog,ascii_hgt}.sml`.
- **Acceptance:** `GeoTiff` round-trips all GeoTIFF 1.1 GeoKeys, affine/tiepoint transforms, `GDAL_NODATA`, `GDAL_METADATA`, and COG pyramid IFDs; COG validator enforces IFD-before-data & overview ordering; $O(1)$ spatial-bbox windowed reads load only tiles intersecting the requested extent; World files, ESRI `.asc`, SRTM `.hgt`, and GeoTIFF shift-grid loading into `Proj` verified.

#### M14: `lib/gis/raster` Part 2 — Warping, Vector-Raster Bridges, Map Algebra & DEM Terrain/Hydrology
- **Deliverables:** `lib/gis/raster/{raster_warp*,raster_ops*,raster_dem*}` and `tests/lib/gis/raster/{warp,ops,dem_hydro}.sml`.
- **Acceptance:** `RasterWarp` reprojects rasters accurately across CRS pairs (e.g. EPSG:4326 $\leftrightarrow$ EPSG:3857 $\leftrightarrow$ UTM) with all 8 resampling kernels and `NoData` masking; `rasterize` -> `polygonize` preserves region topology & area; `zonalStats` matches analytical sums/means/quantiles; `RasterDem` slope/aspect/hillshade match exact analytical planes & Gaussian mounds; Marching Squares contours close cleanly without crossings; viewshed matches analytical line-of-sight on synthetic ridges; D8 `fillSinks` + `flowDirection` + `flowAccumulation` + `watersheds` preserve total basin area conservation on synthetic drainage terrains.

#### M15: `lib/gis/geoip` — MaxMind DB v2 & GeoIP2
- **Deliverables:** `lib/gis/geoip/{library.build,README.md,mmdb*,geoip*}` and `tests/lib/gis/geoip/{mmdb,geoip,security}.sml`.
- **Acceptance:** `Mmdb` writes and reads 24/28/32-bit search-tree `.mmdb` databases across IPv4 & IPv6 with pointer deduplication, IPv4-in-IPv6 lookups, and lossless `IpTrie` round-trip; `GeoIp` decodes City, Country, ASN, ISP, and Enterprise records with localized fallback and `GeoGeom.point` coordinates; cyclic-pointer & bogus-size MMDB bombs rejected cleanly.

#### M16: `lib/gis/network` — Geospatial Network Routing, Isochrones & GPS Map-Matching
- **Deliverables:** `lib/gis/network/{library.build,README.md,geo_network*,geo_route*,geo_isochrone*,geo_map_match*}` and `tests/lib/gis/network/{network,route_turns,isochrone,map_match}.sml`.
- **Acceptance:** `GeoNetwork` builds compact `GraphCsr` road networks from OSM PBF/XML & `LineString` collections; geodesic A* matches Dijkstra exact shortest-path costs while exploring fewer nodes; edge-expanded turn-restricted routing obeys `no_left_turn`/`only_straight_on` restrictions; `GeoIsochrone` polygons strictly enclose reachable nodes within time cutoffs; `GeoMapMatch` (Newson-Krumm HMM Viterbi) accurately recovers ground-truth routes from noisy synthetic GPX traces with 15 m Gaussian jitter and bridge/parallel-road ambiguities.

---

### Phase C — Pure-Native Cartography & Thematic Mapping (`lib/gis/viz`)

#### M17: `lib/gis/viz` Projection Pipeline, Adaptive $S^2$ Clipping, Map Furniture & `GeoLabel`
- **Deliverables:** `lib/gis/viz/{library.build,README.md,geo_world*,geo_label*}` + projection/clipping/furniture internal modules and `tests/lib/gis/viz/{clipping,furniture,labels}.sml`.
- **Acceptance:** D3-geo adaptive midpoint resampling + $S^2$ antimeridian/horizon clipping renders global Equal Earth, Robinson, Winkel Tripel, Polar Stereographic, and rotated Orthographic globes with **zero** wrap-around streaks; Tissot's indicatrices accurately visualize conformal vs equal-area distortion; geodesic scale bars match Karney ground distance; `GeoLabel` places `polylabel` + haloed + `DrawTextPath` curved labels without overlaps.

#### M18: `lib/gis/viz` Thematic Maps, `GeoMap`, `GeoMapStat` & `GeoAnim`
- **Deliverables:** `lib/gis/viz/{geo_map*,geo_map_stat*,geo_anim*}` and `tests/lib/gis/viz/{choropleth,layers,stat_facet,compile_picking,anim}.sml`.
- **Acceptance:** Choropleths (Fisher-Jenks, Quantile, Equal, Head-Tail, StdDev, Manual, Continuous), graduated symbols, dot-density, H3/S2 hex maps, isolines, geodesic flow arcs, and DEM hillshade+vector composites render deterministically to `Draw.scene` and `Image.t`; `GeoMap.toPanel` composes seamlessly alongside `Plot.toPanel` and `GraphViz.toPanel` inside `VizFigure`; `GeoMap.compile` `screenToLonLat`/`lonLatToScreen` invert to `< 1e-9` and `hitTestMap`/`regionQuery` match exact feature IDs; `GeoAnim` interpolates globe rotations and temporal frames smoothly with accurate `mapDiff` dirty boxes.

---

### Phase D — Conformance Oracles, Benchmarks, Bomb Proofs, Examples & Documentation

#### M19: External Conformance Runner (`bin/rune-external gisconf`)
- **Deliverables:** `tests/runner/gisconf.sml`, golden normative KAT fixtures under `tests/lib/gis/fixtures/`, and wiring in `tests/runner/external-main.sml` & `Makefile`.
- **Acceptance:** `bin/rune-external gisconf --all` passes 100% (0 failures, 0 required skips):
  - **Offline normative KAT suites (always executed):** Karney `GeodTest` geodesic vectors, Snyder/PROJ EPSG projection & Helmert vectors, JTS/OGC DE-9IM/overlay/buffer/`makeValid` vectors, bit-exact Uber H3 v4 & Google S2 cell vectors, RFC 7946 GeoJSON, TopoJSON, Shapefile, GPX 1.1, KML 2.2, OSM PBF, MVT v2.1, FlatGeobuf, PMTiles v3, GeoPackage 1.4, GeoTIFF 1.1 / COG, and MaxMind MMDB v2 official spec test vectors.
  - **Auto-detected live external differential oracles (run automatically when installed, skipped cleanly when absent):** `proj`/`cs2cs`/`geod`, `gdalinfo`/`ogr2ogr`, `sqlite3` (GeoPackage/MBTiles verification), and Python 3 `shapely`, `pyproj`, `h3`, `s2sphere`, `maxminddb`, `rasterio`.

#### M20: Scale Benchmarks & 16 MiB Fixed-Heap Bomb Proofs
- **Deliverables:** `tests/lib/gis/bench.sml`, `tests/runner/gis-bomb-bound.sml`, and registration in `tests/runner/tools.sml`.
- **Acceptance:**
  - Scale benchmarks (`bin/rune -O2` + `bin/runevm --count`): $10^5$ points in `GeoIndex` R-tree, `H3`, `S2Cell`, and `Proj`; $10^4$-vertex polygon overlays & `PreparedGeometry` queries; streaming OSM PBF / FlatGeobuf / GeoJSONSeq throughput; $O(1)$ windowed COG reads; $10^5$ MMDB lookups; and $10^4$-edge `GeoNetwork` A* / isochrone / HMM map-matching.
  - All `@bomb-bound` harnesses (`gis`, `gis/io`, `gis/raster`, `gis/sqlite`, `gis/geoip`) pass cleanly under `--heap-size 16777216 --heap-limit 16777216`.

#### M21: Standalone `RuneOnly` Example Projects (`examples/gis/`)
- **Deliverables:** Registered in `tests/runner/exampleprojects.sml` (`gate = RuneOnly`):
  1. `examples/gis/geometry_s2_and_proj.build` — OGC planar overlays, `makeValid`, `polylabel`, $S^2$ polar/antimeridian spherical booleans, Karney geodesics, and multi-CRS PROJ pipelines.
  2. `examples/gis/dggs_h3_s2_and_index.build` — H3 v4 hexagonal spatial aggregation, Google S2 region coverings, Geohash/MGRS, and R-tree spatial joins.
  3. `examples/gis/formats_etl_and_geopackage.build` — Multi-format ETL across GeoJSON, TopoJSON, Shapefile (`.shp.zip`), GPX, KML/KMZ, OSM PBF, MVT, FlatGeobuf, PMTiles, and OGC GeoPackage 1.4 (`SqliteRtree`).
  4. `examples/gis/cog_dem_terrain_and_hydrology.build` — Cloud-Optimized GeoTIFF creation, $O(1)$ windowed reading, CRS warping, hillshade, Marching Squares contours, viewshed, D8 watersheds, and zonal statistics.
  5. `examples/gis/cartography_dashboard_and_globe.build` — Publication `VizFigure` dashboard pairing a Fisher-Jenks choropleth + DEM hillshade map (`GeoMapStat`) with a `Plot` elevation profile and a `GraphViz` watershed DAG, PLUS a rotating Orthographic globe APNG via `GeoAnim` -> `DrawRaster` -> `Png.encodeAnimation`!
  6. `examples/gis/geoip_mmdb_build_and_lookup.build` — Build a custom pointer-deduplicated `.mmdb` v2 database from `IpTrie`, serialize to disk, reload via `Mmdb`/`GeoIp`, and map IPv4/IPv6 client locations.
  7. `examples/gis/osm_routing_isochrone_and_mapmatch.build` — Ingest an OSM road network into `GeoNetwork`, compute turn-restricted A* routes & travel-time isochrones, snap a noisy GPX trace via HMM Viterbi `GeoMapMatch`, and render the result onto a `GeoMap`.
- **Acceptance:** All 7 examples compile with 0 warnings on `bin/rune`, run deterministically offline on `bin/runevm`, and pass `example-project-inventory` without touching non-Rune SML hosts.

#### M22: `runedoc` `Figure:` Cartographic Galleries, Repo Wiring & Final Sign-Off
- **Deliverables:**
  - Rich `Figure:` doc comments across `lib/viz` (new `Binned` scale & binned choropleth legend) and `lib/gis/viz` (`GEO_WORLD`, `GEO_LABEL`, `GEO_MAP`, `GEO_MAP_STAT`, `GEO_ANIM`) — targeting **35+ deterministic SVG cartographic figures** (world projection comparison across Equal Earth / Winkel Tripel / Robinson / Mollweide / Orthographic / Polar Stereographic, Tissot indicatrices, antimeridian & polar $S^2$ spherical booleans, H3 & S2 global cell coverings, Fisher-Jenks vs Quantile choropleths, geodesic flight arcs, DEM hillshade + contours + D8 watersheds, curved river labels, OSM routing isochrones, and heterogeneous `VizFigure` Map+Plot+Graph dashboards).
  - Wire `ARTIFACT_LIBS := viz plot graphviz gis/viz`, `REPL_LIBS`, `DOCS_DEDICATED_LIBS` (`gis/io`, `gis/raster`, `gis/sqlite`, `gis/viz`, `gis/geoip`, `gis/network`), `--library-docs`, `--library-page`, and `EXTERNAL_SRCS` (`tests/runner/gisconf.sml`) in [Makefile](../../../Makefile); update [components.tsv](../../../tests/runner/components.tsv), [tools.sml](../../../tests/runner/tools.sml), [docchecks.sml](../../../tests/runner/docchecks.sml) (`figuresTree` adding `component:gis/viz`), [quick.txt](../../../tests/lib/quick.txt), and `AGENTS.md` (`RuneOnly` list).
  - Run full verification under the workstation's `systemd-run --user` memory scope with bounded concurrency (`-j 6` / `-j 4`): `make -j 6`, `make docs && make check-docs`, `bin/rune-test run -j 4 --tier docs-consistency`, `bin/rune-test run -j 6 --tier test-lib`, `bin/rune-test run -j 4 'scenarios/install/rbc'`, `bin/rune-test run -j 4 'lib/gis/@bomb-bound'`, `bin/rune-external gisconf --all`, and a 7-bit ASCII + zero-`_prim` + `--basis-check` audit across every new and refactored library.
  - Record final verification counts, benchmarks, and measurements in a `## Outcome` section at the bottom of this roadmap.

---

## References

### Geospatial Standards & Format Specifications
- **OGC Simple Feature Access Part 1 (06-103r4) & ISO/IEC 13249-3 (SQL/MM Spatial):** https://www.ogc.org/standards/sfa
- **ISO 19162:2019 (WKT2 CRS) & OGC PROJJSON:** https://docs.ogc.org/is/18-010r7/18-010r7.html , https://proj.org/specifications/projjson.html
- **IETF RFC 7946 (GeoJSON) & RFC 8142 (GeoJSON Text Sequences):** https://datatracker.ietf.org/doc/html/rfc7946 , https://datatracker.ietf.org/doc/html/rfc8142
- **TopoJSON Format Specification v1.0:** https://github.com/topojson/topojson-specification
- **ESRI Shapefile Technical Description (July 1998):** https://www.esri.com/content/dam/esrisites/sitecore-archive/Files/Pdfs/library/whitepapers/pdfs/shapefile.pdf
- **GPX 1.1 Schema Specification:** https://www.topografix.com/GPX/1/1/
- **OGC KML 2.2 (07-147r2) & OGC GML 3.2 Simple Features (10-100r3):** https://www.ogc.org/standards/kml , https://www.ogc.org/standards/gml
- **OpenStreetMap PBF Format:** https://wiki.openstreetmap.org/wiki/PBF_Format
- **Mapbox Vector Tile Specification v2.1:** https://github.com/mapbox/vector-tile-spec/tree/master/2.1
- **FlatGeobuf & PMTiles v3 Specifications:** https://flatgeobuf.org/ , https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md
- **OGC GeoPackage 1.4 (12-128r19) & MBTiles 1.3:** https://www.geopackage.org/spec140/ , https://github.com/mapbox/mbtiles-spec
- **OGC GeoTIFF 1.1 (19-008r4) & Cloud-Optimized GeoTIFF (COG 21-026):** https://docs.ogc.org/is/19-008r4/19-008r4.html , https://www.cogeo.org/
- **MaxMind DB File Format Specification v2.0:** https://maxmind.github.io/MaxMind-DB/
- **Uber H3 v4 Specification & Google S2Geometry:** https://h3geo.org/docs/ , https://s2geometry.io/

### Foundational Geodesy, Computational Geometry, Raster & Cartography Literature
- **C. F. F. Karney (2013)**, *Algorithms for Geodesics*, J. Geodesy 87(1), 43–55 (and `GeographicLib` `GeodTest`).
- **J. P. Snyder (1987)**, *Map Projections — A Working Manual*, U.S. Geological Survey Professional Paper 1395.
- **L. Krüger (1912) / C. F. F. Karney (2011)**, *Transverse Mercator with an Accuracy of a Few Nanometers*, J. Geodesy 85(8), 475–485.
- **B. Šavrič, T. Patterson & B. Jenny (2019)**, *The Equal Earth Map Projection*, IJGIS 33(3), 454–465.
- **J. R. Shewchuk (1997)**, *Adaptive Precision Floating-Point Arithmetic and Fast Robust Geometric Predicates*, Discrete Comput. Geom. 18(3), 305–363.
- **H. Edelsbrunner & E. P. Mücke (1990)**, *Simulation of Simplicity: A Technique to Cope with Degenerate Cases in Geometric Algorithms*, ACM TOG 9(1), 66–104.
- **F. Martínez, A. J. Rueda & F. R. Feito (2009 / 2013)**, *A New Algorithm for Computing Boolean Operations on Polygons*, Comput. Geosci. 35(6) & Adv. Eng. Softw. 64.
- **D. H. Douglas & T. K. Peucker (1973)**; **M. Visvalingam & J. D. Whyatt (1993)**, *Line Generalisation by Repeated Elimination of Points*, Cartogr. J. 30(1).
- **D. Garcia-Castellanos & U. Lombardo (2007)**, *Poles of Inaccessibility: A Calculation Algorithm for the Remotest Places on Earth*, Scottish Geogr. J. 123(3).
- **W. D. Fisher (1958) / G. F. Jenks (1967)**, *On Grouping for Maximum Homogeneity*, JASA 53(284) (exact Fisher-Jenks natural-breaks DP).
- **B. K. P. Horn (1981)**, *Hill Shading and the Reflectance Map*, Proc. IEEE 69(1); **R. Barnes, C. Lehman & D. Mulla (2014)**, *Priority-Flood: An Optimal Depression-Filling and Watershed-Labeling Algorithm for Digital Elevation Models*, Comput. Geosci. 62.
- **P. Newson & J. Krumm (2009)**, *Hidden Markov Map Matching Through Noise and Sparseness*, ACM SIGSPATIAL GIS 2009, 336–343.
- **E. Welzl (1991)**, *Smallest Enclosing Disks (Balls and Ellipsoids)*, LNCS 555, 359–370.

### Related Rune Documents
- [graphviz.md](graphviz.md) (`lib/graph`, `lib/viz`, `lib/geom2d` `Geom2dSpatial`/`Geom2dMesh`, `lib/draw` `DrawArrow`/`DrawTextPath`, `ARTIFACT_LIBS` gallery pattern)
- [plot.md](plot.md) (`lib/math`, `lib/font`, `lib/draw`, `lib/plot`, `lib/svg/draw`, `lib/pdf/draw`)
- [pdf.md](pdf.md) (`lib/tiff` TIFF 6.0 / BigTIFF)
- [image.md](image.md) (`lib/image`, `lib/exif`, `lib/png` incl. APNG)
- [sqlite.md](sqlite.md) (`lib/sqlite` incl. `SqliteRtree`)
- [rdf.md](rdf.md) (sub-library layering `lib/rdf/{http,sqlite}` and `bin/rune-external` conformance runner pattern)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)

## Outcome

All 23 roadmap milestones (`M0`-`M22`) landed on `2026-12-21`, delivering seven
strictly acyclic, `RuneOnly` pure-SML '97 libraries (`lib/gis`, `lib/gis/io`,
`lib/gis/sqlite`, `lib/gis/raster`, `lib/gis/geoip`, `lib/gis/network`,
`lib/gis/viz`) totaling 53 public modules under `Area: Geospatial and GIS`,
four lower-layer refactors (`lib/geom2d`, `lib/exif`, `lib/tiff`, `lib/viz`),
seven standalone `RuneOnly` example projects under `examples/gis/`, 37 new
deterministic SVG `Figure:` galleries (`45` SVGs total across `docs/lib/gis-viz`
and `docs/lib/viz`, all `<= 131,072` B), offline normative KAT suites in
`bin/rune-external gisconf`, 16 MiB fixed-heap `@bomb-bound` proofs, `-O2 --count`
scale benchmarks, and full repository wiring -- with zero `_prim`/`_overload`/
`allowPrim`/`allowAddress` declarations, zero non-ASCII bytes across all 241
non-fixture source/test/runner/example files, zero standalone CLI binary, and
`/home/ruud/.gemini/antigravity/worktrees/notes/gis_roadmap_plan` left untouched.

### Delivered Artifacts

| Component | Path | Public Signatures / Structures | Notes & Coverage |
|---|---|---|---|
| `lib/geom2d` & `lib/exif` Refactors (`M1`) | `lib/geom2d/`, `lib/exif/` | `Geom2dMesh` additions, `Exif.gpsCoord` / `Exif.setGpsCoord` | Planar polygon booleans (`polygonUnion`/`Intersect`/`Diff`/`Xor`), Bentley-Ottmann `segmentIntersections`, Douglas-Peucker & Visvalingam-Whyatt simplification, `pointInPolygonWithHoles`, Welzl `minBoundingCircle`, rotating-calipers `minOrientedBox`; typed WGS84 `gps_coord` over `GpsIfd` tags `0x0001`-`0x0006`. |
| `lib/tiff` & `lib/viz` Refactors (`M2`) | `lib/tiff/`, `lib/viz/` | `Tiff.band_data`, `TiffStream` tiled reader/writer, `VizScale.Binned`, `VizLegend.buildBinnedLegend` | Lazy multi-IFD & O(1) tiled/strip windowed random-access decoding and COG `ifdsBeforeData` tiled writing across 8/16/32/F32/F64 arbitrary N-band data; `Binned` choropleth scales, Equal/Quantile/Fisher-Jenks/StdDev/HeadTail classifiers, and interval-range swatch legends. |
| `lib/gis` Core (`M3`-`M8`) | `lib/gis/` | `GisError`, `GisLimits`, `GeoGeom`, `Wkt`, `Wkb`, `Polyline`, `GeoTopo`, `GeoPrepared`, `GeoOverlay`, `GeoBuffer`, `GeoValid`, `GeoSphere`, `Geodesy`, `Crs`, `Proj`, `GeoIndex`, `Geohash`, `TileGrid`, `S2Cell`, `H3` (20 sigs / 20 structs) | OGC SF 1.2.1 (`XY`/`XYZ`/`XYM`/`XYZM`, WKT/EWKT, ISO/EWKB/GPKG WKB, Polyline5/6); DE-9IM & 11 predicates, `GeoPrepared`, snap-rounded overlays, buffers, `makeValid`, `polylabel`; exact `IntInf` `s2Sign` + $S^2$ spherical booleans; Karney (2013) geodesics & ECEF/ENU/NED; WKT2/WKT1/`+proj=`, ~38 projections, Helmert/Molodensky/NTv2 `.gsb`; STR R-tree, Geohash, Slippy/OLC/MGRS, bit-exact Google S2 & Uber H3 v4. |
| `lib/gis/io` Codecs (`M9`-`M11`) | `lib/gis/io/` | `GeoJson`, `TopoJson`, `ProjJson`, `Dbf`, `Shapefile`, `Gpx`, `Kml`, `GeoGml`, `Osm`, `Mvt`, `FlatGeobuf`, `PmTiles` (12 sigs / 12 structs) | RFC 7946 GeoJSON + RFC 8142 GeoJSONSeq/NDJSON streaming; TopoJSON topology builder; PROJJSON 0.7; dBase III/IV/V & Shapefile + `.shp.zip`; GPX 1.0/1.1, KML 2.2/KMZ, GML 3.2 SF; `.osm.pbf`/`.osm`, MVT v2.1, FlatGeobuf v3 (Hilbert R-tree range reads), PMTiles v3. |
| `lib/gis/sqlite` Containers (`M12`) | `lib/gis/sqlite/` | `GeoPackage`, `MbTiles`, `SpatiaLite`, `ProjDb` (4 sigs / 4 structs) | OGC GeoPackage 1.4 (`rtree_*` via `SqliteRtree` + `ST_MinX`/`MaxX`/`MinY`/`MaxY`/`IsEmpty`), MBTiles 1.3, SpatiaLite blob/R-tree interop, and PROJ `proj.db` reader. |
| `lib/gis/raster` Terrain & COG (`M13`-`M14`) | `lib/gis/raster/` | `GeoRaster`, `GeoTiff`, `AsciiGrid`, `RasterWarp`, `RasterOps`, `RasterDem` (6 sigs / 6 structs) | Multi-band `NoData` rasters, GeoTIFF 1.1 / COG O(1) windowed reads & pyramid writing, `.asc`/World/`.hgt`, 8-kernel CRS warping, `rasterize`/`polygonize`/`zonalStats`/map algebra, Horn & Zevenbergen-Thorne slope/aspect/hillshade, Marching Squares contours, viewshed, and Priority-Flood D8 hydrology. |
| `lib/gis/geoip` MMDB (`M15`) | `lib/gis/geoip/` | `Mmdb`, `GeoIp` (2 sigs / 2 structs) | MaxMind DB v2.0 24/28/32-bit search-tree reader + pointer-deduplicating writer, IPv4-in-IPv6 lookups, cycle-safe pointer resolution, `IpTrie` bridge, and typed GeoIP2 City/Country/ASN/ISP/Enterprise codecs. |
| `lib/gis/network` Routing (`M16`) | `lib/gis/network/` | `GeoNetwork`, `GeoRoute`, `GeoIsochrone`, `GeoMapMatch` (4 sigs / 4 structs) | OSM/LineString `GraphCsr` topology, geodesic A* & turn-restricted routing, travel-time isochrones, and Newson-Krumm HMM Viterbi GPX map-matching. |
| `lib/gis/viz` Cartography (`M17`-`M18`) | `lib/gis/viz/` | `GeoWorld`, `GeoLabel`, `GeoMap`, `GeoMapStat`, `GeoAnim` (5 sigs / 5 structs) | Natural Earth 110m outlines + synthetic DEM; `polylabel` + haloed + `DrawTextPath` curved labels; D3-geo adaptive $S^2$ clipping, graticules, Tissot, scalebar, north arrow, inset locator, `compile` picking/inversion; thematic combinators & `VizFigure` faceting; globe/morph/temporal animation + `mapDiff`. |
| Conformance, Benchmarks, Examples & Galleries (`M19`-`M22`) | `tests/runner/`, `examples/gis/`, `docs/lib/gis-viz/` | `GisConf`, 5 `@bomb-bound` harnesses, 7 `RuneOnly` examples, 37 new SVG `Figure:` galleries | `bin/rune-external gisconf --all`, 16 MiB fixed-heap bomb proofs, `-O2 --count` benchmarks, 7 `ExampleProjects` entries, `45` total SVGs (`34` in `docs/lib/gis-viz/fig/`, `11` in `docs/lib/viz/fig/`), and full `Makefile`/`components.tsv`/`tools.sml`/`docchecks.sml`/`buildchecks.sml`/`AGENTS.md` wiring. |

### Verification Gates

All final Gate 1 checks ran sequentially inside `systemd-run --user --scope` (`MemoryHigh=18G`, `MemoryMax=22G`, `MemorySwapMax=4G`) with `JOBS=4` / `-j 4`:

| Gate | Command | Result |
|---|---|---|
| Full Build | `make JOBS=4 all rscheme rlisp repl bin/rune-kernel bin/rune-test bin/rune-doc-check bin/rune-external` | **PASS** (`109 s`) |
| Documentation Generation | `make JOBS=4 docs` | **PASS** (`9,126 s`; generated `docs/lib/{gis,gis-io,gis-sqlite,gis-raster,gis-viz,gis-geoip,gis-network}`, `docs/lib/viz`, overview 40 files, palette) |
| Documentation Freshness & Lint | `make JOBS=4 check-docs` | **PASS** (`486 s`; `basis-check: OK (288 files)`, `lint-docs: OK`, all `--check` targets & `--tier docs-consistency` 12/12 PASS) |
| Docs Consistency Suite | `bin/rune-test run -j 4 --tier docs-consistency` | **PASS 12 / 12** (`75.6 s` wall / `92 s` wrapper, `147.6 s` CPU) |
| Runner Components & Example Inventory | `bin/rune-test run -j 4 --strict 'runner/components' 'runner/example-project-inventory'` | **PASS 6 / 6** (`3.3 s` wall, `3.5 s` CPU) |
| Full Library Suite (`RuneOnly` + examples) | `bin/rune-test run -j 4 --tier test-lib` | **PASS 1283 / 1283** (`2923.1 s` wall / `3093 s` wrapper, `11734.6 s` CPU) |
| Bytecode Install Scenario | `bin/rune-test run -j 4 'scenarios/install/rbc'` | **PASS 6 / 6** (`92.4 s` wall / `113 s` wrapper, `57.6 s` CPU) |
| 16 MiB Fixed-Heap `@bomb-bound` Proofs | `bin/rune-test run -j 4 'lib/gis/@bomb-bound' 'lib/gis/io/@bomb-bound' 'lib/gis/raster/@bomb-bound' 'lib/gis/sqlite/@bomb-bound' 'lib/gis/geoip/@bomb-bound'` | **PASS 10 / 10** (`18.2 s` wall / `24 s` wrapper, `49.1 s` CPU under `--heap-size 16777216 --heap-limit 16777216`) |
| Geospatial Conformance (`gisconf`) | `bin/rune-external gisconf --all` | **PASS 7 / 7 offline KAT suites** (`0` fail, `12` skipped optional external CLI/Python oracles absent on host: `proj`, `cs2cs`, `geod`, `gdalinfo`, `ogr2ogr`, `sqlite3`, `python3/{shapely,pyproj,h3,s2sphere,maxminddb,rasterio}`) |
| TIFF Conformance (`tiffconf`) | `bin/rune-external tiffconf --no-oracle` | **PASS 119 / 119** (`0` fail, `0` skipped) |
| Audits (ASCII, `_prim`, `--basis-check`, SVG, notes) | Python byte scan, grep, `bin/rune --library <lib> --basis-check` (`11/11`) | **PASS** (`0` non-ASCII bytes in 241 non-fixture files; `0` `_prim`/`_overload`/`allowPrim`/`allowAddress`; `11/11` `--basis-check`; `34` SVGs in `docs/lib/gis-viz/fig/` max `115,442` B / total `1,991,290` B; `11` SVGs in `docs/lib/viz/fig/` max `22,572` B / total `124,617` B; `notes` worktree untouched) |

### Scale Benchmarks (`tests/lib/gis/bench.sml`, `-O2 --count`)

Compiled with `bin/rune -O2` and executed via `bin/runevm --count ... --bench` (`50 s` total build+run; `17,107,853,159` VM instructions, `5,237,965,656` bytes allocated, `188,927,460` objects allocated):

| Workload | Scale | Time (ms) | Throughput | Details |
|---|---|---:|---:|---|
| `GeoIndex.bulkLoad` (STR R-tree) | 100,000 points | 860.0 | 116,282 pts/s | `size=100000` |
| `GeoIndex.queryBox` | 1,000 box queries | 7,664.1 | 130 q/s | `total hits=44810` |
| `GeoIndex.nearestK (k=5)` | 1,000 kNN queries | 143.6 | 6,963 q/s | `total hits=5000` |
| `H3.latLngToCell (res 9)` | 100,000 points | 275.3 | 363,293 cells/s | `xor=0x172A70F0C0000` |
| `S2Cell.fromLonLatDeg (lvl 30)` | 100,000 points | 149.2 | 670,426 cells/s | `xor=0xEF315D1C1F9555C` |
| `Proj.transform (WGS84 -> EPSG:3857)` | 100,000 points | 248.8 | 401,910 pts/s | `out=100000` |
| `Proj.transform (WGS84 -> UTM 32N)` | 100,000 points | 419.9 | 238,150 pts/s | `out=100000` |
| `GeoOverlay.intersection (2x 10k-vtx)` | 10,000 vertices | 23,931.5 | 418 vtx/s | `area=19590.1` |
| `GeoPrepared.prepare (10k-vtx poly)` | 10,000 vertices | 39.0 | 256,233 vtx/s | `indexed` |
| `GeoPrepared.contains (10k queries)` | 10,000 queries | 225.2 | 44,409 q/s | `inside=5499` |
| `GeoJson.foldStream (NDJSON)` | 10,000 features | 192.5 | 51,952 f/s (5.79 MB/s) | `bytes=1168390` |
| `GeoJson.foldStream (GeoJSONSeq)` | 10,000 features | 216.1 | 46,277 f/s (5.20 MB/s) | `bytes=1178390` |
| `Osm.foldElements (PBF)` | 10,000 nodes | 90.4 | 110,677 f/s (0.37 MB/s) | `bytes=35302` |
| `FlatGeobuf.readAllFeatures` | 10,000 features | 70.9 | 141,099 f/s (20.28 MB/s) | `bytes=1506980` |
| `GeoTiff.readWindowBbox (1024x1024 COG)` | 200 tile windows | 1,038.6 | 193 win/s | `open=0.7ms, px=12700800` |
| `Mmdb.lookup (1024-prefix IPv4 DB)` | 100,000 lookups | 286.8 | 348,696 q/s | `hits=100000` |
| `GeoNetwork.fromGeoms (51x51 grid)` | 10,200 edges | 154.0 | 66,217 edges/s | `nodes=2601` |
| `GeoRoute.routeNodes (A*, 10 runs)` | 10,200 edges | 119.7 | 83.5 routes/s | `dist=10897m` |
| `GeoIsochrone.isochroneNodes (2 bands)` | 10,200 edges | 3,508.6 | 0.6 bands/s | `bands=2` |
| `GeoMapMatch.matchCoords (HMM, 40 pts)` | 10,200 edges | 187.4 | 213 pts/s | `segs=1` |
| **TOTAL** | **All 8 GIS workloads (20 sub-workloads)** | **39,822.1** | - | `all 8 workloads complete` |
