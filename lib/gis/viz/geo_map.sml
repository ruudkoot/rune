(* Declarative publication cartography builder with D3-geo adaptive spherical
   clipping, thematic layers, map furniture, spatial-indexed picking,
   coordinate inversion, and VizFigure panel composition
   (docs/plans/lib/gis.md, M18).

   Implements: GEO_MAP *)
structure GeoMap :> GEO_MAP =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure S2 = GeoSphere
  structure D = Geodesy
  structure C = Crs
  structure P = Proj
  structure G2 = Geom2d
  structure G2M = Geom2dMesh
  structure G2S = Geom2dSpatial
  structure DP = DrawPath
  structure Clip = GisVizClip
  structure Furn = GisVizFurniture

  val pi = Math.pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi

  type padding = {
    top : real,
    right : real,
    bottom : real,
    left : real
  }

  datatype legend_pos = datatype VizText.legend_pos

  datatype scale_units =
      Metric
    | Imperial

  datatype north_style =
      SimpleArrow
    | ClassicSplit
    | CompassRose

  type polygon_style = {
    fill : Color.t option,
    stroke : Color.t option,
    strokeWidthPt : real,
    dash : real list
  }

  type line_style = {
    color : Color.t,
    widthPt : real,
    dash : real list,
    cap : DP.line_cap,
    join : DP.line_join
  }

  type point_style = {
    marker : VizLegend.marker_shape,
    radiusPt : real,
    fill : Color.t,
    stroke : Color.t option,
    strokeWidthPt : real
  }

  type graticule_options = {
    lonStepDeg : real,
    latStepDeg : real,
    lonRangeDeg : real * real,
    latRangeDeg : real * real,
    minorDivisions : int,
    majorWidthPt : real,
    majorColor : Color.t,
    minorColor : Color.t option,
    showLabels : bool,
    labelSizePt : real,
    drawBorder : bool,
    borderColor : Color.t option
  }

  type tissot_options = {
    lonStepDeg : real,
    latStepDeg : real,
    lonRangeDeg : real * real,
    latRangeDeg : real * real,
    radiusMeters : real,
    fillColor : Color.t,
    strokeColor : Color.t,
    strokeWidthPt : real,
    useAnalytical : bool
  }

  type scale_bar_options = {
    units : scale_units,
    position : legend_pos,
    maxWidthPt : real,
    barHeightPt : real,
    segments : int,
    fontSizePt : real
  }

  type north_arrow_options = {
    style : north_style,
    position : legend_pos,
    sizePt : real,
    anchorLonLat : (real * real) option,
    fontSizePt : real
  }

  type hit_result = {
    layerId : string,
    featureId : string,
    distancePt : real
  }

  type region_hit = {
    layerId : string,
    featureId : string
  }

  datatype legend_item =
      LegBinned of VizLegend.binned_legend_spec
    | LegColorbar of VizLegend.colorbar_spec
    | LegSize of VizLegend.size_legend_spec

  datatype map_layer =
      PolygonsLayer of {
        id : string,
        features : {id : string, geometry : G.t, style : polygon_style option} list,
        defaultStyle : polygon_style
      }
    | SpherePolygonsLayer of {
        id : string,
        features : {id : string, polygon : S2.s2_polygon, style : polygon_style option} list,
        defaultStyle : polygon_style
      }
    | ChoroplethLayer of {
        id : string,
        features : {id : string, geometry : G.t, value : real option} list,
        colorScale : VizScale.color_scale,
        domain : real * real,
        noDataColor : Color.t,
        noDataLabel : string option,
        legendTitle : string option,
        precision : int option,
        stroke : Color.t option,
        strokeWidthPt : real
      }
    | LinesLayer of {
        id : string,
        features : {id : string, geometry : G.t, style : line_style option} list,
        defaultStyle : line_style
      }
    | PointsLayer of {
        id : string,
        features : {id : string, lonLat : real * real, style : point_style option} list,
        defaultStyle : point_style
      }
    | BubblesLayer of {
        id : string,
        features : {id : string, lonLat : real * real, value : real} list,
        sizeScale : VizScale.size_scale,
        domain : real * real,
        radiusRangePt : real * real,
        fill : Color.t,
        stroke : Color.t,
        strokeWidthPt : real,
        legendTitle : string option,
        legendValues : real list
      }
    | DotDensityLayer of {
        id : string,
        features : {id : string, geometry : G.t, count : int} list,
        dotRadiusPt : real,
        color : Color.t,
        seed : Word64.word
      }
    | H3CellsLayer of {
        id : string,
        cells : {cell : H3.t, value : real} list,
        colorScale : VizScale.color_scale,
        domain : real * real,
        stroke : Color.t option,
        strokeWidthPt : real,
        legendTitle : string option
      }
    | S2CellsLayer of {
        id : string,
        cells : {cell : S2Cell.t, value : real} list,
        colorScale : VizScale.color_scale,
        domain : real * real,
        stroke : Color.t option,
        strokeWidthPt : real,
        legendTitle : string option
      }
    | IsolinesLayer of {
        id : string,
        lines : {id : string, geometry : G.t, value : real, label : string option} list,
        colorScale : VizScale.color_scale,
        domain : real * real,
        widthPt : real,
        showLabels : bool
      }
    | GeodesicArcsLayer of {
        id : string,
        arcs : {id : string, fromLonLat : real * real, toLonLat : real * real, value : real option} list,
        colorScale : VizScale.color_scale option,
        domain : real * real,
        defaultColor : Color.t,
        widthPt : real,
        arrow : DrawArrow.spec option,
        arrowSizePt : real,
        segments : int
      }
    | RasterOverlayLayer of {
        id : string,
        image : Image.t,
        bounds : G.bbox,
        crs : C.t option,
        opacity : real
      }
    | PointLabelsLayer of {
        id : string,
        features : {
          id : string,
          text : string,
          lonLat : real * real,
          priority : real,
          offsetPt : real,
          style : GeoLabel.label_style option
        } list,
        defaultStyle : GeoLabel.label_style option,
        annealIterations : int,
        seed : Word64.word
      }
    | PolygonLabelsLayer of {
        id : string,
        features : {
          id : string,
          text : string,
          geometry : G.t,
          priority : real,
          style : GeoLabel.label_style option
        } list,
        tolerancePt : real,
        defaultStyle : GeoLabel.label_style option,
        annealIterations : int,
        seed : Word64.word
      }
    | PathLabelsLayer of {
        id : string,
        features : {
          id : string,
          text : string,
          geometry : G.t,
          style : GeoLabel.label_style option
        } list,
        defaultStyle : GeoLabel.label_style option,
        align : FontLayout.align,
        normalOffsetPt : real,
        upright : bool
      }

  datatype map = Map of {
    crs : C.t,
    extent : G.bbox option,
    sizePt : real * real,
    theme : VizTheme.t,
    background : Color.t option option, (* NONE => use theme background; SOME x => explicit *)
    padding : padding,
    title : string,
    subtitle : string,
    legendPos : legend_pos,
    legendEntries : VizLegend.entry list,
    globeRotation : {lon0Deg : real, lat0Deg : real, rollDeg : real} option,
    fontBook : FontBook.t option,
    layers : map_layer list, (* stored in reverse add order *)
    graticule : graticule_options option,
    tissot : tissot_options option,
    scaleBar : scale_bar_options option,
    northArrow : north_arrow_options option,
    inset : {
      overlay : map,
      rectFrac : G2.box,
      borderColor : Color.t option,
      borderWidthPt : real
    } option
  }

  type t = map

  datatype hit_geom =
      HitPt of G2.point
    | HitPolys of {exterior : G2.point vector, holes : G2.point vector vector} list
    | HitLines of G2.point vector list
    | HitBox of G2.box

  type hit_record = {
    tagId : int,
    layerId : string,
    featureId : string,
    bbox : G2.box,
    geom : hit_geom,
    hash : Word64.word
  }

  type compiled_map = {
    scene : Draw.scene,
    viewport : G2.box,
    toScreenFn : real * real -> G2.point option,
    toLonLatFn : G2.point -> (real * real) option,
    hits : hit_record vector,
    spatialIndex : G2S.rtree,
    viewHash : Word64.word
  }

  (* ---- Hashing & numerical utilities ---- *)

  fun mix64 (h : Word64.word, x : Word64.word) : Word64.word =
    let
      val h1 = Word64.xorb (h, x)
      val h2 = Word64.* (h1, 0wx9E3779B97F4A7C15)
    in
      Word64.xorb (h2, Word64.>> (h2, 0w30))
    end

  fun hashString (s : string) : Word64.word =
    let
      val n = String.size s
      fun lp (i, h) =
        if i >= n then h
        else lp (i + 1, mix64 (h, Word64.fromInt (Char.ord (String.sub (s, i)))))
    in
      lp (0, 0wxCBF29CE484222325)
    end

  fun hashReal (x : real) : Word64.word =
    if not (Real.isFinite x) then 0wxDEAD
    else
      let
        val scaled = x * 1.0e6
      in
        if not (Real.isFinite scaled) then 0wxBEEF
        else Word64.fromInt (Real.round scaled) handle Overflow => 0wxBEEF
      end

  fun hashColor (c : Color.t) : Word64.word =
    let
      val {r, g, b, a} = Color.toSrgb c
    in
      mix64 (mix64 (hashReal r, hashReal g), mix64 (hashReal b, hashReal a))
    end

  fun clamp (lo : real, hi : real, x : real) : real =
    if not (Real.isFinite x) then lo
    else if x < lo then lo else if x > hi then hi else x

  fun wrapLonDeg (lon : real) : real =
    Clip.wrapLonDeg lon

  (* ---- Defaults ---- *)

  val defaultCrs =
    C.fromProjString "+proj=eqearth +datum=WGS84 +units=m +no_defs"

  val empty : map = Map {
    crs = defaultCrs,
    extent = NONE,
    sizePt = (480.0, 280.0),
    theme = VizTheme.publication,
    background = NONE,
    padding = {top = 16.0, right = 16.0, bottom = 16.0, left = 16.0},
    title = "",
    subtitle = "",
    legendPos = LegendAuto,
    legendEntries = [],
    globeRotation = NONE,
    fontBook = NONE,
    layers = [],
    graticule = NONE,
    tissot = NONE,
    scaleBar = NONE,
    northArrow = NONE,
    inset = NONE
  }

  val defaultGraticuleOptions : graticule_options = {
    lonStepDeg = 30.0,
    latStepDeg = 30.0,
    lonRangeDeg = (~180.0, 180.0),
    latRangeDeg = (~80.0, 80.0),
    minorDivisions = 1,
    majorWidthPt = 0.55,
    majorColor = Color.fromRgb8 (190, 200, 210),
    minorColor = NONE,
    showLabels = true,
    labelSizePt = 7.0,
    drawBorder = true,
    borderColor = SOME (Color.fromRgb8 (120, 130, 145))
  }

  val defaultTissotOptions : tissot_options = {
    lonStepDeg = 60.0,
    latStepDeg = 30.0,
    lonRangeDeg = (~120.0, 120.0),
    latRangeDeg = (~60.0, 60.0),
    radiusMeters = 500000.0,
    fillColor = Color.withAlpha 0.25 (Color.fromRgb8 (200, 75, 55)),
    strokeColor = Color.fromRgb8 (190, 55, 40),
    strokeWidthPt = 0.75,
    useAnalytical = true
  }

  val defaultScaleBarOptions : scale_bar_options = {
    units = Metric,
    position = LegendBottomLeft,
    maxWidthPt = 90.0,
    barHeightPt = 4.5,
    segments = 4,
    fontSizePt = 7.5
  }

  val defaultNorthArrowOptions : north_arrow_options = {
    style = ClassicSplit,
    position = LegendTopRight,
    sizePt = 13.0,
    anchorLonLat = NONE,
    fontSizePt = 7.5
  }

  (* ---- Builder modifiers ---- *)

  fun withCrs crs (Map m) : map = Map {
    crs = crs, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withExtent (bb : G.bbox) (Map m) : map =
    if not (Real.isFinite (#minX bb) andalso Real.isFinite (#minY bb)
            andalso Real.isFinite (#maxX bb) andalso Real.isFinite (#maxY bb))
       orelse #maxX bb <= #minX bb orelse #maxY bb <= #minY bb
    then E.fail (E.InvalidGeometry, "GeoMap.withExtent: invalid bounding box")
    else Map {
      crs = #crs m, extent = SOME bb, sizePt = #sizePt m, theme = #theme m,
      background = #background m, padding = #padding m, title = #title m,
      subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
      globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
      graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
      northArrow = #northArrow m, inset = #inset m
    }

  fun withSize (w, h) (Map m) : map =
    if not (Real.isFinite w andalso Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
      E.fail (E.InvalidGeometry, "GeoMap.withSize: width and height must be positive and finite")
    else Map {
      crs = #crs m, extent = #extent m, sizePt = (w, h), theme = #theme m,
      background = #background m, padding = #padding m, title = #title m,
      subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
      globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
      graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
      northArrow = #northArrow m, inset = #inset m
    }

  fun withTheme th (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = th,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withBackground bg (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = SOME bg, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withPadding (pad : padding) (Map m) : map =
    if not (Real.isFinite (#top pad) andalso Real.isFinite (#right pad)
            andalso Real.isFinite (#bottom pad) andalso Real.isFinite (#left pad))
       orelse #top pad < 0.0 orelse #right pad < 0.0
       orelse #bottom pad < 0.0 orelse #left pad < 0.0
    then E.fail (E.InvalidGeometry, "GeoMap.withPadding: padding values must be non-negative and finite")
    else Map {
      crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
      background = #background m, padding = pad, title = #title m,
      subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
      globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
      graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
      northArrow = #northArrow m, inset = #inset m
    }

  fun withTitle txt (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = txt,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withSubtitle sub (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = sub, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withLegend pos (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = pos, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withLegendEntries ents (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m @ ents,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withGlobeRotation (rot as {lon0Deg, lat0Deg, rollDeg}) (Map m) : map =
    if not (Real.isFinite lon0Deg andalso Real.isFinite lat0Deg andalso Real.isFinite rollDeg)
       orelse Real.abs lat0Deg > 90.0
    then E.fail (E.InvalidGeometry, "GeoMap.withGlobeRotation: invalid rotation angles")
    else Map {
      crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
      background = #background m, padding = #padding m, title = #title m,
      subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
      globeRotation = SOME rot, fontBook = #fontBook m, layers = #layers m,
      graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
      northArrow = #northArrow m, inset = #inset m
    }

  fun withFontBook book (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = SOME book, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun pushLayer (lay : map_layer) (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = lay :: #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun addPolygons cfg m = pushLayer (PolygonsLayer cfg) m
  fun addSpherePolygons cfg m = pushLayer (SpherePolygonsLayer cfg) m
  fun addChoropleth cfg m = pushLayer (ChoroplethLayer cfg) m
  fun addLines cfg m = pushLayer (LinesLayer cfg) m
  fun addPoints cfg m = pushLayer (PointsLayer cfg) m
  fun addBubbles cfg m = pushLayer (BubblesLayer cfg) m
  fun addDotDensity cfg m = pushLayer (DotDensityLayer cfg) m
  fun addH3Cells cfg m = pushLayer (H3CellsLayer cfg) m
  fun addS2Cells cfg m = pushLayer (S2CellsLayer cfg) m
  fun addIsolines cfg m = pushLayer (IsolinesLayer cfg) m
  fun addGeodesicArcs cfg m = pushLayer (GeodesicArcsLayer cfg) m
  fun addRasterOverlay cfg m = pushLayer (RasterOverlayLayer cfg) m
  fun addLabels cfg m = pushLayer (PointLabelsLayer cfg) m
  fun addPolygonLabels cfg m = pushLayer (PolygonLabelsLayer cfg) m
  fun addPathLabels cfg m = pushLayer (PathLabelsLayer cfg) m

  fun withGraticule opts (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = SOME opts, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withTissot opts (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = SOME opts, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withScaleBar opts (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = SOME opts,
    northArrow = #northArrow m, inset = #inset m
  }

  fun withNorthArrow opts (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = SOME opts, inset = #inset m
  }

  fun withInsetLocator cfg (Map m) : map = Map {
    crs = #crs m, extent = #extent m, sizePt = #sizePt m, theme = #theme m,
    background = #background m, padding = #padding m, title = #title m,
    subtitle = #subtitle m, legendPos = #legendPos m, legendEntries = #legendEntries m,
    globeRotation = #globeRotation m, fontBook = #fontBook m, layers = #layers m,
    graticule = #graticule m, tissot = #tissot m, scaleBar = #scaleBar m,
    northArrow = #northArrow m, inset = SOME cfg
  }

  (* ---- Projection resolution & rotation helpers ---- *)

  fun extractHoriz (crs : C.t) : C.t =
    case C.kind crs of
      C.Compound {horizontal, ...} => extractHoriz horizontal
    | _ => crs

  fun applyGlobeRotToCrs (crs : C.t, rotOpt : {lon0Deg : real, lat0Deg : real, rollDeg : real} option) : C.t =
    case rotOpt of
      NONE => crs
    | SOME {lon0Deg, lat0Deg, ...} =>
        (case C.kind (extractHoriz crs) of
           C.Projected {baseCrs, method, params, unit, axisOrder} =>
             let
               val params' : C.proj_params = {
                 lat0Deg = lat0Deg,
                 lon0Deg = wrapLonDeg lon0Deg,
                 lat1Deg = #lat1Deg params,
                 lat2Deg = #lat2Deg params,
                 k0 = #k0 params,
                 x0 = #x0 params,
                 y0 = #y0 params,
                 aziDeg = #aziDeg params,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg params,
                 heightMeters = #heightMeters params,
                 south = #south params,
                 zone = #zone params,
                 noUoff = #noUoff params,
                 sweep = #sweep params
               }
             in
               C.make {
                 name = C.name crs,
                 kind = C.Projected {
                   baseCrs = baseCrs,
                   method = method,
                   params = params',
                   unit = unit,
                   axisOrder = axisOrder
                 },
                 authority = NONE,
                 scope = C.scope crs,
                 area = C.area crs
               }
             end
         | _ => crs)

  fun makeExactFwdInv (crs : C.t, rollDeg : real)
      : (real * real -> (real * real) option) * (real * real -> (real * real) option) =
    let
      val hc = extractHoriz crs
      val rollRad = rollDeg * degToRad
      val cosR = Math.cos rollRad
      val sinR = Math.sin rollRad
      fun rotFwd (x, y) =
        if Real.== (rollDeg, 0.0) then (x, y)
        else (x * cosR - y * sinR, x * sinR + y * cosR)
      fun rotInv (x, y) =
        if Real.== (rollDeg, 0.0) then (x, y)
        else (x * cosR + y * sinR, ~x * sinR + y * cosR)
    in
      case C.kind hc of
        C.Projected {baseCrs, method, params, ...} =>
          let
            val ell = #ellipsoid baseCrs
            val pmShift = #lonDeg (#primeMeridian baseCrs)
            val clipK = Clip.clipKindForCrs hc
            fun inClip (lon, lat) =
              case clipK of
                Clip.ClipSmallCircle {lon0Deg, lat0Deg, radiusDeg} =>
                  let
                    val p = S2.fromLonLatDeg (lon, clamp (~90.0, 90.0, lat))
                    val ax = S2.fromLonLatDeg (lon0Deg, lat0Deg)
                  in
                    S2.angleRad (p, ax) <= (radiusDeg + 0.15) * degToRad
                  end
              | _ => true
            fun fwd (lon, lat) =
              if not (Real.isFinite lon andalso Real.isFinite lat) orelse Real.abs lat > 90.0 then NONE
              else if not (inClip (lon, lat)) then NONE
              else
                let
                  val (x0, y0) = P.forward (ell, method, params) (lon - pmShift, lat)
                in
                  if Real.isFinite x0 andalso Real.isFinite y0 then SOME (rotFwd (x0, y0))
                  else NONE
                end
                handle E.GisError _ => NONE
            fun inv (mx, my) =
              if not (Real.isFinite mx andalso Real.isFinite my) then NONE
              else
                let
                  val (x0, y0) = rotInv (mx, my)
                  val (lon0, lat) = P.inverseProj (ell, method, params) (x0, y0)
                  val lon = wrapLonDeg (lon0 + pmShift)
                in
                  if Real.isFinite lon andalso Real.isFinite lat
                     andalso Real.abs lat <= 90.0 + 1.0e~9
                     andalso inClip (lon, clamp (~90.0, 90.0, lat))
                  then SOME (lon, clamp (~90.0, 90.0, lat))
                  else NONE
                end
                handle E.GisError _ => NONE
          in
            (fwd, inv)
          end
      | _ =>
          let
            fun fwd (lon, lat) =
              if not (Real.isFinite lon andalso Real.isFinite lat) orelse Real.abs lat > 90.0 then NONE
              else SOME (rotFwd (lon, lat))
            fun inv (mx, my) =
              if not (Real.isFinite mx andalso Real.isFinite my) then NONE
              else
                let
                  val (lon0, lat) = rotInv (mx, my)
                  val lon = wrapLonDeg lon0
                in
                  if Real.abs lat <= 90.0 + 1.0e~9 then SOME (lon, clamp (~90.0, 90.0, lat))
                  else NONE
                end
          in
            (fwd, inv)
          end
    end

  (* ---- Extent & Map Bounding Box Inference ---- *)

  fun isFiniteBbox (bb : G.bbox) : bool =
    Real.isFinite (#minX bb) andalso Real.isFinite (#minY bb)
    andalso Real.isFinite (#maxX bb) andalso Real.isFinite (#maxY bb)

  fun sanitizeBboxOpt (NONE) = NONE
    | sanitizeBboxOpt (SOME bb) = if isFiniteBbox bb then SOME bb else NONE

  fun unionBboxOpt (a, b) =
    case (sanitizeBboxOpt a, sanitizeBboxOpt b) of
      (NONE, y) => y
    | (x, NONE) => x
    | (SOME x, SOME y) => SOME (G.bboxUnion (x, y))

  fun finiteCoordsFromLonLats (pts : (real * real) list) : G.coord vector =
    Vector.fromList (List.mapPartial (fn (lo, la) =>
      if Real.isFinite lo andalso Real.isFinite la then SOME (G.xy (lo, la)) else NONE) pts)

  fun layerGeoBbox (lay : map_layer) : G.bbox option * bool =
    case lay of
      PolygonsLayer {features, ...} =>
        (List.foldl (fn (f, acc) => unionBboxOpt (acc, G.envelope (#geometry f))) NONE features, false)
    | SpherePolygonsLayer _ => (NONE, true)
    | ChoroplethLayer {features, ...} =>
        (List.foldl (fn (f, acc) => unionBboxOpt (acc, G.envelope (#geometry f))) NONE features, false)
    | LinesLayer {features, ...} =>
        (List.foldl (fn (f, acc) => unionBboxOpt (acc, G.envelope (#geometry f))) NONE features, false)
    | PointsLayer {features, ...} =>
        (G.bboxFromCoords (finiteCoordsFromLonLats (List.map #lonLat features)), false)
    | BubblesLayer {features, ...} =>
        (G.bboxFromCoords (finiteCoordsFromLonLats (List.map #lonLat features)), false)
    | DotDensityLayer {features, ...} =>
        (List.foldl (fn (f, acc) => unionBboxOpt (acc, G.envelope (#geometry f))) NONE features, false)
    | H3CellsLayer {cells, ...} =>
        let
          val bb = List.foldl (fn ({cell, ...}, acc) =>
            unionBboxOpt (acc, G.envelope (H3.cellToPolygon cell))) NONE cells
        in
          (bb, false)
        end
    | S2CellsLayer {cells, ...} =>
        let
          val bb = List.foldl (fn ({cell, ...}, acc) =>
            let val r = S2.rectBoundsDeg (S2Cell.cellBound cell)
            in
              if S2.rectIsInverted (S2Cell.cellBound cell) then acc
              else unionBboxOpt (acc, SOME {minX = #loLon r, minY = #loLat r, maxX = #hiLon r, maxY = #hiLat r})
            end) NONE cells
        in
          (bb, false)
        end
    | IsolinesLayer {lines, ...} =>
        (List.foldl (fn (l, acc) => unionBboxOpt (acc, G.envelope (#geometry l))) NONE lines, false)
    | GeodesicArcsLayer {arcs, ...} =>
        let
          val cs = finiteCoordsFromLonLats (List.concat (List.map (fn a =>
            [#fromLonLat a, #toLonLat a]) arcs))
        in
          (G.bboxFromCoords cs, false)
        end
    | RasterOverlayLayer {bounds, crs, ...} =>
        if not (isFiniteBbox bounds) orelse #maxX bounds <= #minX bounds orelse #maxY bounds <= #minY bounds then
          (NONE, false)
        else
          let
            val rc = Option.getOpt (crs, C.crs84)
          in
            if C.isGeographic rc then (SOME bounds, false)
            else
              (let
                 val tr = P.create (rc, C.crs84)
                 val p1 = P.transformCoord tr (G.xy (#minX bounds, #minY bounds))
                 val p2 = P.transformCoord tr (G.xy (#maxX bounds, #minY bounds))
                 val p3 = P.transformCoord tr (G.xy (#maxX bounds, #maxY bounds))
                 val p4 = P.transformCoord tr (G.xy (#minX bounds, #maxY bounds))
               in
                 (sanitizeBboxOpt (G.bboxFromCoords (Vector.fromList [p1, p2, p3, p4])), false)
               end
               handle E.GisError _ => (NONE, false))
          end
    | PointLabelsLayer {features, ...} =>
        (G.bboxFromCoords (finiteCoordsFromLonLats (List.map #lonLat features)), false)
    | PolygonLabelsLayer {features, ...} =>
        (List.foldl (fn (f, acc) => unionBboxOpt (acc, G.envelope (#geometry f))) NONE features, false)
    | PathLabelsLayer {features, ...} =>
        (List.foldl (fn (f, acc) => unionBboxOpt (acc, G.envelope (#geometry f))) NONE features, false)

  fun padBboxFrac (frac : real, bb : G.bbox) : G.bbox =
    if not (isFiniteBbox bb) then
      {minX = ~180.0, minY = ~89.9, maxX = 180.0, maxY = 89.9}
    else
      let
        val dx = #maxX bb - #minX bb
        val dy = #maxY bb - #minY bb
        val px = if not (Real.isFinite dx) orelse dx < 1.0e~6 then 0.5 else frac * dx
        val py = if not (Real.isFinite dy) orelse dy < 1.0e~6 then 0.5 else frac * dy
      in
        {
          minX = Real.max (~180.0, #minX bb - px),
          minY = Real.max (~89.9, #minY bb - py),
          maxX = Real.min (180.0, #maxX bb + px),
          maxY = Real.min (89.9, #maxY bb + py)
        }
      end

  fun sampleGridBox (proj : real * real -> (real * real) option,
                     lonMin : real, lonMax : real,
                     latMin : real, latMax : real,
                     steps : int) : G2.box option =
    let
      val n = Int.max (4, steps)
      val pts = ref ([] : G2.point list)
      fun loopI i =
        if i > n then ()
        else
          let
            val lon = lonMin + (lonMax - lonMin) * (Real.fromInt i / Real.fromInt n)
            fun loopJ j =
              if j > n then ()
              else
                let
                  val lat = latMin + (latMax - latMin) * (Real.fromInt j / Real.fromInt n)
                in
                  (case proj (wrapLonDeg lon, clamp (~89.99, 89.99, lat)) of
                     SOME (mx, my) =>
                       if Real.isFinite mx andalso Real.isFinite my then
                         pts := G2.pt (mx, my) :: !pts
                       else ()
                   | NONE => ());
                  loopJ (j + 1)
                end
          in
            loopJ 0;
            loopI (i + 1)
          end
      val () = loopI 0
    in
      case G2.boxFromPoints (!pts) of
        G2.EmptyBox => NONE
      | G2.Box b => SOME b
    end

  fun computeMapBox (crs : C.t, rollDeg : real, extentOpt : G.bbox option, layers : map_layer list) : G2.box =
    let
      val hc = extractHoriz crs
      val (fwd, _) = makeExactFwdInv (hc, rollDeg)
      (* Clip-aware projector for global sampling (clamping Mercator lat at 85) *)
      val clipRaw = Clip.makeProjector hc
      val rollRad = rollDeg * degToRad
      val cosR = Math.cos rollRad
      val sinR = Math.sin rollRad
      fun projWithRoll pt =
        case clipRaw pt of
          NONE => NONE
        | SOME (x0, y0) =>
            if Real.== (rollDeg, 0.0) then SOME (x0, y0)
            else SOME (x0 * cosR - y0 * sinR, x0 * sinR + y0 * cosR)

      fun globalBox () : G2.box =
        case Clip.clipKindForCrs hc of
          Clip.ClipSmallCircle {lon0Deg, lat0Deg, radiusDeg} =>
            let
              val axis = S2.fromLonLatDeg (lon0Deg, lat0Deg)
              val rRad = clamp (1.0, 179.0, radiusDeg) * degToRad
              val cosCap = Math.cos rRad
              val sinCap = Math.sin rRad
              val refV = if Real.abs (#z axis) < 0.9 then {x = 0.0, y = 0.0, z = 1.0} else {x = 1.0, y = 0.0, z = 0.0}
              val u = S2.normalize (S2.cross (refV, axis))
              val v = S2.normalize (S2.cross (axis, u))
              val pts = ref ([] : G2.point list)
              fun addPt (lon, lat) =
                case projWithRoll (lon, lat) of
                  SOME (mx, my) =>
                    if Real.isFinite mx andalso Real.isFinite my then
                      pts := G2.pt (mx, my) :: !pts
                    else ()
                | NONE => ()
              val () = addPt (lon0Deg, lat0Deg)
              val nRing = 64
              fun addRing k =
                if k >= nRing then ()
                else
                  let
                    val th = 2.0 * pi * Real.fromInt k / Real.fromInt nRing
                    val ct = Math.cos th
                    val st = Math.sin th
                    val p = S2.normalize {
                      x = cosCap * #x axis + sinCap * (ct * #x u + st * #x v),
                      y = cosCap * #y axis + sinCap * (ct * #y u + st * #y v),
                      z = cosCap * #z axis + sinCap * (ct * #z u + st * #z v)
                    }
                  in
                    addPt (S2.toLonLatDeg p);
                    addRing (k + 1)
                  end
              val () = addRing 0
              (* Also sample inner rings *)
              fun addInner frac =
                let
                  val rI = frac * rRad
                  val cI = Math.cos rI
                  val sI = Math.sin rI
                  fun lp k =
                    if k >= 24 then ()
                    else
                      let
                        val th = 2.0 * pi * Real.fromInt k / 24.0
                        val p = S2.normalize {
                          x = cI * #x axis + sI * (Math.cos th * #x u + Math.sin th * #x v),
                          y = cI * #y axis + sI * (Math.cos th * #y u + Math.sin th * #y v),
                          z = cI * #z axis + sI * (Math.cos th * #z u + Math.sin th * #z v)
                        }
                      in
                        addPt (S2.toLonLatDeg p);
                        lp (k + 1)
                      end
                in
                  lp 0
                end
              val () = (addInner 0.35; addInner 0.70)
            in
              case G2.boxFromPoints (!pts) of
                G2.Box b => b
              | G2.EmptyBox => {minX = ~6400000.0, minY = ~6400000.0, maxX = 6400000.0, maxY = 6400000.0}
            end
        | Clip.ClipAntimeridian lon0 =>
            let
              val latMax =
                case C.kind hc of
                  C.Projected {method = C.WebMercator, ...} => 85.05112878
                | C.Projected {method = C.Mercator, ...} => 85.0
                | _ => 89.9
              val pts = ref ([] : G2.point list)
              val nLon = 36
              val nLat = 18
              fun lpI i =
                if i > nLon then ()
                else
                  let
                    val dlon = ~179.999 + 359.998 * (Real.fromInt i / Real.fromInt nLon)
                    val lon = wrapLonDeg (lon0 + dlon)
                    fun lpJ j =
                      if j > nLat then ()
                      else
                        let
                          val lat = ~latMax + 2.0 * latMax * (Real.fromInt j / Real.fromInt nLat)
                        in
                          (case projWithRoll (lon, lat) of
                             SOME (mx, my) =>
                               if Real.isFinite mx andalso Real.isFinite my then
                                 pts := G2.pt (mx, my) :: !pts
                               else ()
                           | NONE => ());
                          lpJ (j + 1)
                        end
                  in
                    lpJ 0;
                    lpI (i + 1)
                  end
              val () = lpI 0
            in
              case G2.boxFromPoints (!pts) of
                G2.Box b => b
              | G2.EmptyBox => {minX = ~180.0, minY = ~90.0, maxX = 180.0, maxY = 90.0}
            end
        | Clip.ClipNone => {minX = ~180.0, minY = ~90.0, maxX = 180.0, maxY = 90.0}

      val _ = fwd
    in
      case extentOpt of
        SOME bb =>
          (case sampleGridBox (projWithRoll, #minX bb, #maxX bb, #minY bb, #maxY bb, 16) of
             SOME b => b
           | NONE => globalBox ())
      | NONE =>
          let
            val forceGlobalByMethod =
              case C.kind hc of
                C.Projected {method = C.Orthographic, ...} => true
              | C.Projected {method = C.Gnomonic, ...} => true
              | C.Projected {method = C.VerticalPerspective, ...} => true
              | C.Projected {method = C.Geostationary, ...} => true
              | _ => false
            val (aggBb, hasSphere) =
              List.foldl (fn (lay, (bAcc, sAcc)) =>
                let val (lb, ls) = layerGeoBbox lay
                in (unionBboxOpt (bAcc, lb), sAcc orelse ls) end) (NONE, false) layers
          in
            if forceGlobalByMethod orelse hasSphere then globalBox ()
            else
              case aggBb of
                NONE => globalBox ()
              | SOME bb =>
                  if (#maxX bb - #minX bb) > 200.0 orelse (#maxY bb - #minY bb) > 130.0 then
                    globalBox ()
                  else
                    let val padded = padBboxFrac (0.06, bb)
                    in
                      case sampleGridBox (projWithRoll, #minX padded, #maxX padded, #minY padded, #maxY padded, 16) of
                        SOME b => b
                      | NONE => globalBox ()
                    end
          end
    end

  (* ---- Geometry & rendering helpers ---- *)

  fun mkStroke (widthPt : real, dash : real list, cap : DP.line_cap, join : DP.line_join) : DP.stroke_style = {
    widthPt = Real.max (0.1, if Real.isFinite widthPt then widthPt else 0.8),
    cap = cap,
    join = join,
    dash = dash,
    dashOffset = 0.0
  }

  fun hashPts (pts : G2.point vector) : Word64.word =
    Vector.foldl (fn (p, h) => mix64 (mix64 (h, hashReal (#x p)), hashReal (#y p))) 0wx1234 pts

  fun bboxOfPtsList (ps : G2.point vector list) : G2.box option =
    let
      val boxes = List.mapPartial (fn pts =>
        case G2.boxFromPoints (Vector.foldr (op ::) [] pts) of
          G2.EmptyBox => NONE
        | G2.Box b => SOME b) ps
    in
      case boxes of
        [] => NONE
      | b0 :: rest => SOME (List.foldl (fn (a, b) => G2.unionBox (a, b)) b0 rest)
    end

  fun renderPolygons (contours : G2.segment list list, st : polygon_style) : Draw.node =
    if List.null contours then Draw.Empty
    else
      let
        val sw = mkStroke (#strokeWidthPt st, #dash st, DP.CapRound, DP.JoinRound)
      in
        case (#fill st, #stroke st) of
          (SOME fc, SOME sc) =>
            Draw.FillAndStroke {
              contours = contours,
              rule = Draw.EvenOdd,
              fill = Draw.Solid fc,
              style = sw,
              stroke = Draw.Solid sc
            }
        | (SOME fc, NONE) =>
            Draw.Fill {
              contours = contours,
              rule = Draw.EvenOdd,
              paint = Draw.Solid fc
            }
        | (NONE, SOME sc) =>
            Draw.Stroke {
              contours = contours,
              style = sw,
              paint = Draw.Solid sc
            }
        | (NONE, NONE) => Draw.Empty
      end

  fun projPolygonsToContours (polys : {exterior : G2.point vector, holes : G2.point vector vector} list)
      : G2.segment list list * G2.point vector list =
    let
      val segs = List.concat (List.map (fn {exterior, holes} =>
        let
          val extC = DP.polygon exterior
          val holeCs = Vector.foldr (fn (h, acc) => DP.polygon h @ acc) [] holes
        in
          extC @ holeCs
        end) polys)
      val rings = List.map #exterior polys
    in
      (segs, rings)
    end

  (* ---- Distance queries for hitTestMap ---- *)

  fun minDistToSegments (pt : G2.point, runs : G2.point vector list) : real =
    let
      fun scanPts (pts : G2.point vector, best : real) =
        let
          val n = Vector.length pts
          fun lp (i, b) =
            if i >= n - 1 then b
            else
              let
                val d = Math.sqrt (G2.pointToSegDistSq (pt, Vector.sub (pts, i), Vector.sub (pts, i + 1)))
              in
                lp (i + 1, Real.min (b, d))
              end
        in
          if n = 1 then Real.min (best, G2.dist (pt, Vector.sub (pts, 0)))
          else lp (0, best)
        end
    in
      List.foldl scanPts 1.0e300 runs
    end

  fun minDistToClosedRings (pt : G2.point, rings : G2.point vector list) : real =
    let
      fun scanRing (pts : G2.point vector, best : real) =
        let
          val n = Vector.length pts
          fun lp (i, b) =
            if i >= n then b
            else
              let
                val a = Vector.sub (pts, i)
                val c = Vector.sub (pts, if i + 1 < n then i + 1 else 0)
                val d = Math.sqrt (G2.pointToSegDistSq (pt, a, c))
              in
                lp (i + 1, Real.min (b, d))
              end
        in
          if n = 0 then best
          else if n = 1 then Real.min (best, G2.dist (pt, Vector.sub (pts, 0)))
          else lp (0, best)
        end
    in
      List.foldl scanRing 1.0e300 rings
    end

  fun minDistToPolys (pt : G2.point,
                      polys : {exterior : G2.point vector, holes : G2.point vector vector} list) : real =
    let
      val insideAny = List.exists (fn {exterior, holes} =>
        if Vector.length exterior < 3 then false
        else
          let
            val validHoles = Vector.fromList (Vector.foldr (fn (h, acc) =>
              if Vector.length h >= 3 then h :: acc else acc) [] holes)
          in
            case G2M.pointInPolygonWithHoles ({exterior = exterior, holes = validHoles}, pt) of
              G2M.Outside => false
            | _ => true
          end) polys
    in
      if insideAny then 0.0
      else
        let
          val allRings = List.concat (List.map (fn {exterior, holes} =>
            exterior :: Vector.foldr (op ::) [] holes) polys)
        in
          minDistToClosedRings (pt, allRings)
        end
    end

  fun distForHit (pt : G2.point, gm : hit_geom) : real =
    case gm of
      HitPt c => G2.dist (pt, c)
    | HitPolys polys => minDistToPolys (pt, polys)
    | HitLines runs => minDistToSegments (pt, runs)
    | HitBox bx =>
        if G2.containsPoint (bx, pt) then 0.0
        else
          let
            val dx = if #x pt < #minX bx then #minX bx - #x pt else if #x pt > #maxX bx then #x pt - #maxX bx else 0.0
            val dy = if #y pt < #minY bx then #minY bx - #y pt else if #y pt > #maxY bx then #y pt - #maxY bx else 0.0
          in
            Math.sqrt (dx * dx + dy * dy)
          end

  (* ---- Dot-density deterministic sampling ---- *)

  fun polyRingSignedArea (cs : G.coord vector) : real =
    let
      val n = Vector.length cs
      fun lp (i, s) =
        if i >= n then 0.5 * s
        else
          let
            val a = Vector.sub (cs, i)
            val b = Vector.sub (cs, (i + 1) mod n)
          in
            lp (i + 1, s + (#x a * #y b - #x b * #y a))
          end
    in
      if n < 3 then 0.0 else lp (0, 0.0)
    end

  val maxDotsPerFeature = 50000

  fun sampleDotsInPolygon (seed : Word64.word, g : G.t, rawCount : int) : (real * real) list =
    let
      val count = Int.min (maxDotsPerFeature, rawCount)
    in
      if count <= 0 then []
      else
        let
          val parts : {exterior : G.coord vector, holes : G.coord vector vector} list =
            case #geom g of
              G.Polygon (SOME p) => [p]
            | G.MultiPolygon ps => Vector.foldr (op ::) [] ps
            | _ => []
          fun finiteCoord (c : G.coord) = Real.isFinite (#x c) andalso Real.isFinite (#y c)
          val validParts = List.filter (fn p =>
            Vector.length (#exterior p) >= 3 andalso Vector.all finiteCoord (#exterior p)) parts
          val partAreas = List.map (fn p =>
            let
              val extA = Real.abs (polyRingSignedArea (#exterior p))
              val holeA = Vector.foldl (fn (h, a) =>
                if Vector.length h >= 3 andalso Vector.all finiteCoord h then
                  a + Real.abs (polyRingSignedArea h)
                else a) 0.0 (#holes p)
              val net = extA - holeA
            in
              (p, if Real.isFinite net andalso net > 0.0 then net else 0.0)
            end) validParts
          val totalArea = List.foldl (fn ((_, a), s) => s + a) 0.0 partAreas
          val nParts = List.length partAreas
        in
          if nParts = 0 orelse not (Real.isFinite totalArea) orelse totalArea <= 0.0 then []
          else
            let
              fun toMeshPoly ({exterior, holes} : {exterior : G.coord vector, holes : G.coord vector vector})
                  : G2M.polygon_with_holes = {
                exterior = Vector.map G.toGeom2dPoint exterior,
                holes = Vector.fromList (Vector.foldr (fn (h, acc) =>
                  if Vector.length h >= 3 andalso Vector.all finiteCoord h then
                    Vector.map G.toGeom2dPoint h :: acc
                  else acc) [] holes)
              }
              fun samplePart (idx, (p, area), (rng, accLen, acc)) =
                let
                  val remTotal = count - accLen
                  val share =
                    if idx = nParts - 1 then remTotal
                    else
                      let val frac = Real.fromInt count * (area / totalArea)
                      in
                        if Real.isFinite frac then Real.round frac handle Overflow => remTotal
                        else 0
                      end
                  val target = Int.max (0, Int.min (remTotal, share))
                in
                  if target = 0 then (rng, accLen, acc)
                  else
                    let
                      val meshPoly = toMeshPoly p
                      val bb =
                        case G.bboxFromCoords (#exterior p) of
                          SOME b => b
                        | NONE => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
                      val dx = #maxX bb - #minX bb
                      val dy = #maxY bb - #minY bb
                    in
                      if not (isFiniteBbox bb andalso Real.isFinite dx andalso Real.isFinite dy
                              andalso dx > 0.0 andalso dy > 0.0)
                      then (rng, accLen, acc)
                      else
                        let
                          val maxAttempts = Int.max (64, target * 64)
                          fun loop (rem, attempts, g0, nAdded, ptsAcc) =
                            if rem <= 0 then (g0, accLen + nAdded, ptsAcc)
                            else if attempts <= 0 then
                              (* Fallback to polylabel / pointOnSurface *)
                              let
                                val pg = G.polygon p
                                val anchorOpt =
                                  case GT.polylabel (Real.max (1.0e~4, 0.02 * Real.min (dx, dy)), pg) of
                                    SOME c => SOME c
                                  | NONE => GT.pointOnSurface pg
                              in
                                case anchorOpt of
                                  NONE => (g0, accLen + nAdded, ptsAcc)
                                | SOME ac =>
                                    if not (finiteCoord ac) then (g0, accLen + nAdded, ptsAcc)
                                    else
                                      let
                                        fun addFall (0, kAdded, a1) = (g0, accLen + nAdded + kAdded, a1)
                                          | addFall (k, kAdded, a1) =
                                              addFall (k - 1, kAdded + 1, (#x ac, #y ac) :: a1)
                                      in
                                        addFall (rem, 0, ptsAcc)
                                      end
                              end
                            else
                              let
                                val (u, g1) = Random.real g0
                                val (v, g2) = Random.real g1
                                val px = #minX bb + u * dx
                                val py = #minY bb + v * dy
                              in
                                case G2M.pointInPolygonWithHoles (meshPoly, G2.pt (px, py)) of
                                  G2M.Inside => loop (rem - 1, attempts - 1, g2, nAdded + 1, (px, py) :: ptsAcc)
                                | _ => loop (rem, attempts - 1, g2, nAdded, ptsAcc)
                              end
                        in
                          loop (target, maxAttempts, rng, 0, acc)
                        end
                    end
                end
              fun foldIdx (_, [], _, _, acc) = acc
                | foldIdx (i, x :: xs, r, accLen, acc) =
                    let val (r', accLen', acc') = samplePart (i, x, (r, accLen, acc))
                    in foldIdx (i + 1, xs, r', accLen', acc') end
            in
              foldIdx (0, partAreas, Random.fromSeed seed, 0, [])
            end
        end
    end

  (* ---- Cross-projection raster overlay reprojection ---- *)

  fun buildRasterNode {image : Image.t,
                       bounds : G.bbox,
                       crs : C.t option,
                       opacity : real,
                       mapCrs : C.t,
                       rollDeg : real,
                       viewport : G2.box,
                       lonLatToScreen : real * real -> G2.point option,
                       screenToLonLat : G2.point -> (real * real) option} : Draw.node =
    let
      val opClamped = clamp (0.0, 1.0, if Real.isFinite opacity then opacity else 1.0)
      val imgW = Image.width image
      val imgH = Image.height image
      val rasterCrs = Option.getOpt (crs, C.crs84)
      val dx = #maxX bounds - #minX bounds
      val dy = #maxY bounds - #minY bounds
      val boundsValid =
        isFiniteBbox bounds andalso Real.isFinite dx andalso Real.isFinite dy
        andalso dx > 0.0 andalso dy > 0.0
    in
      if not boundsValid orelse opClamped <= 0.0 orelse imgW < 1 orelse imgH < 1 then Draw.Empty
      else if C.isGeographic rasterCrs andalso C.isGeographic (extractHoriz mapCrs)
              andalso Real.== (rollDeg, 0.0) then
        (case (lonLatToScreen (#minX bounds, #maxY bounds), lonLatToScreen (#maxX bounds, #minY bounds)) of
           (SOME pTL, SOME pBR) =>
             let
               val dest : G2.box = {
                 minX = Real.min (#x pTL, #x pBR),
                 minY = Real.min (#y pTL, #y pBR),
                 maxX = Real.max (#x pTL, #x pBR),
                 maxY = Real.max (#y pTL, #y pBR)
               }
             in
               if not (Real.isFinite (#minX dest) andalso Real.isFinite (#minY dest)
                       andalso Real.isFinite (#maxX dest) andalso Real.isFinite (#maxY dest))
                  orelse #maxX dest <= #minX dest orelse #maxY dest <= #minY dest
               then Draw.Empty
               else
                 let
                   val node = Draw.Raster {image = image, dest = dest, bilinear = true}
                 in
                   if opClamped >= 0.9999 then node else Draw.Opacity (opClamped, node)
                 end
             end
         | _ => Draw.Empty)
      else
        let
          val fwdProjOpt =
            if C.isGeographic rasterCrs then NONE
            else SOME (P.create (rasterCrs, C.crs84))
            handle E.GisError _ => NONE
          val invProjOpt =
            if C.isGeographic rasterCrs then NONE
            else SOME (P.create (C.crs84, rasterCrs))
            handle E.GisError _ => NONE

          fun rasterToLonLat (rx, ry) : (real * real) option =
            case fwdProjOpt of
              NONE => SOME (rx, ry)
            | SOME tr =>
                let val c = P.transformCoord tr (G.xy (rx, ry))
                in SOME (#x c, #y c) end
                handle E.GisError _ => NONE

          fun lonLatToRaster (lon, lat) : (real * real) option =
            case invProjOpt of
              NONE => SOME (lon, lat)
            | SOME tr =>
                let val c = P.transformCoord tr (G.xy (lon, lat))
                in SOME (#x c, #y c) end
                handle E.GisError _ => NONE

          (* Find screen bounding box by sampling 11x11 grid in raster bounds *)
          val scrPts = ref ([] : G2.point list)
          fun sampleI i =
            if i > 10 then ()
            else
              let
                val rx = #minX bounds + dx * (Real.fromInt i / 10.0)
                fun sampleJ j =
                  if j > 10 then ()
                  else
                    let val ry = #minY bounds + dy * (Real.fromInt j / 10.0)
                    in
                      (case rasterToLonLat (rx, ry) of
                         SOME ll =>
                           (case lonLatToScreen ll of
                              SOME sp => scrPts := sp :: !scrPts
                            | NONE => ())
                       | NONE => ());
                      sampleJ (j + 1)
                    end
              in
                sampleJ 0;
                sampleI (i + 1)
              end
          val () = sampleI 0
        in
          case G2.boxFromPoints (!scrPts) of
            G2.EmptyBox => Draw.Empty
          | G2.Box scrBox =>
              let
                val clBox : G2.box = {
                  minX = Real.max (#minX viewport, #minX scrBox),
                  minY = Real.max (#minY viewport, #minY scrBox),
                  maxX = Real.min (#maxX viewport, #maxX scrBox),
                  maxY = Real.min (#maxY viewport, #maxY scrBox)
                }
              in
                if #maxX clBox <= #minX clBox + 0.5 orelse #maxY clBox <= #minY clBox + 0.5 then Draw.Empty
                else
                  let
                    val boxW = #maxX clBox - #minX clBox
                    val boxH = #maxY clBox - #minY clBox
                    val outW =
                      if not (Real.isFinite boxW) orelse boxW >= 320.0 then 320
                      else Int.max (2, Real.ceil boxW)
                    val outH =
                      if not (Real.isFinite boxH) orelse boxH >= 320.0 then 320
                      else Int.max (2, Real.ceil boxH)
                    val maxU = Real.fromInt (imgW - 1)
                    val maxV = Real.fromInt (imgH - 1)
                    fun sampleBilinear (u0, v0) =
                      if not (Real.isFinite u0 andalso Real.isFinite v0) then (0.0, 0.0, 0.0, 0.0)
                      else
                        let
                          val u = clamp (0.0, maxU, u0)
                          val v = clamp (0.0, maxV, v0)
                          val x0 = Int.max (0, Int.min (imgW - 1, Real.floor u))
                          val y0 = Int.max (0, Int.min (imgH - 1, Real.floor v))
                          val x1 = Int.min (imgW - 1, x0 + 1)
                          val y1 = Int.min (imgH - 1, y0 + 1)
                          val fx = u - Real.fromInt x0
                          val fy = v - Real.fromInt y0
                          fun pxCh (px, py) =
                            let val (r, g, b, a) = Image.getRgba8 (image, px, py)
                            in
                              (Real.fromInt (Word8.toInt r) / 255.0,
                               Real.fromInt (Word8.toInt g) / 255.0,
                               Real.fromInt (Word8.toInt b) / 255.0,
                               Real.fromInt (Word8.toInt a) / 255.0)
                            end
                          val (r00, g00, b00, a00) = pxCh (x0, y0)
                          val (r10, g10, b10, a10) = pxCh (x1, y0)
                          val (r01, g01, b01, a01) = pxCh (x0, y1)
                          val (r11, g11, b11, a11) = pxCh (x1, y1)
                          fun bilerp (c00, c10, c01, c11) =
                            (1.0 - fy) * ((1.0 - fx) * c00 + fx * c10)
                            + fy * ((1.0 - fx) * c01 + fx * c11)
                        in
                          (bilerp (r00, r10, r01, r11),
                           bilerp (g00, g10, g01, g11),
                           bilerp (b00, b10, b01, b11),
                           bilerp (a00, a10, a01, a11))
                        end
                    val warped = Image.tabulate {
                      width = outW,
                      height = outH,
                      layout = Image.Rgba8,
                      colorSpace = Image.SRgb,
                      alpha = Image.Unassociated
                    } (fn (px, py) =>
                      let
                        val sx = #minX clBox + (Real.fromInt px + 0.5) / Real.fromInt outW * boxW
                        val sy = #minY clBox + (Real.fromInt py + 0.5) / Real.fromInt outH * boxH
                      in
                        case screenToLonLat (G2.pt (sx, sy)) of
                          NONE => (0.0, 0.0, 0.0, 0.0)
                        | SOME (lon, lat) =>
                            (case lonLatToRaster (lon, lat) of
                               NONE => (0.0, 0.0, 0.0, 0.0)
                             | SOME (rx, ry) =>
                                 if not (Real.isFinite rx andalso Real.isFinite ry)
                                    orelse rx < #minX bounds orelse rx > #maxX bounds
                                    orelse ry < #minY bounds orelse ry > #maxY bounds
                                 then (0.0, 0.0, 0.0, 0.0)
                                 else
                                   let
                                     val u = ((rx - #minX bounds) / dx) * maxU
                                     val v = ((#maxY bounds - ry) / dy) * maxV
                                   in
                                     sampleBilinear (u, v)
                                   end)
                      end)
                    val node = Draw.Raster {image = warped, dest = clBox, bilinear = true}
                  in
                    if opClamped >= 0.9999 then node else Draw.Opacity (opClamped, node)
                  end
              end
        end
    end

  (* ---- Legend queue collection & rendering ---- *)

  fun safeDomain (lo : real, hi : real) : real * real =
    if Real.isFinite lo andalso Real.isFinite hi then (lo, hi) else (0.0, 1.0)

  fun collectAutoLegends (layers : map_layer list) : legend_item list =
    List.concat (List.map (fn lay =>
      case lay of
        ChoroplethLayer cfg =>
          let
            val (dLo, dHi) = safeDomain (#domain cfg)
          in
            case #colorScale cfg of
              VizScale.Binned {breaks, colors} =>
                let
                  val anyMissing = List.exists (fn f =>
                    case #value f of
                      NONE => true
                    | SOME v => not (Real.isFinite v)) (#features cfg)
                  val ndCol =
                    if anyMissing orelse isSome (#noDataLabel cfg) then SOME (#noDataColor cfg)
                    else NONE
                in
                  [LegBinned {
                    breaks = breaks,
                    colors = colors,
                    title = #legendTitle cfg,
                    noDataColor = ndCol,
                    noDataLabel = #noDataLabel cfg,
                    precision = #precision cfg
                  }]
                end
            | VizScale.Sequential _ =>
                [LegColorbar {
                  colorScale = #colorScale cfg,
                  minVal = dLo,
                  maxVal = dHi,
                  label = #legendTitle cfg,
                  orientation = VizLegend.Vertical
                }]
            | VizScale.Diverging _ =>
                [LegColorbar {
                  colorScale = #colorScale cfg,
                  minVal = dLo,
                  maxVal = dHi,
                  label = #legendTitle cfg,
                  orientation = VizLegend.Vertical
                }]
            | VizScale.Categorical _ => []
          end
      | H3CellsLayer cfg =>
          let
            val (dLo, dHi) = safeDomain (#domain cfg)
          in
            case #colorScale cfg of
              VizScale.Binned {breaks, colors} =>
                [LegBinned {
                  breaks = breaks,
                  colors = colors,
                  title = #legendTitle cfg,
                  noDataColor = NONE,
                  noDataLabel = NONE,
                  precision = SOME 1
                }]
            | _ =>
                if isSome (#legendTitle cfg) then
                  [LegColorbar {
                    colorScale = #colorScale cfg,
                    minVal = dLo,
                    maxVal = dHi,
                    label = #legendTitle cfg,
                    orientation = VizLegend.Vertical
                  }]
                else []
          end
      | S2CellsLayer cfg =>
          let
            val (dLo, dHi) = safeDomain (#domain cfg)
          in
            case #colorScale cfg of
              VizScale.Binned {breaks, colors} =>
                [LegBinned {
                  breaks = breaks,
                  colors = colors,
                  title = #legendTitle cfg,
                  noDataColor = NONE,
                  noDataLabel = NONE,
                  precision = SOME 1
                }]
            | _ =>
                if isSome (#legendTitle cfg) then
                  [LegColorbar {
                    colorScale = #colorScale cfg,
                    minVal = dLo,
                    maxVal = dHi,
                    label = #legendTitle cfg,
                    orientation = VizLegend.Vertical
                  }]
                else []
          end
      | BubblesLayer cfg =>
          let
            val (lo, hi) = safeDomain (#domain cfg)
            val vals =
              if not (List.null (#legendValues cfg)) then
                List.filter Real.isFinite (#legendValues cfg)
              else if isSome (#legendTitle cfg) then
                let
                  val mid = 0.5 * lo + 0.5 * hi
                in
                  if Real.abs (hi - lo) < 1.0e~12 then [lo] else [lo, mid, hi]
                end
              else []
          in
            if List.null vals then []
            else
              [LegSize {
                sizeScale = #sizeScale cfg,
                domain = (lo, hi),
                radiusRangePt = #radiusRangePt cfg,
                values = vals,
                title = #legendTitle cfg,
                fillColor = #fill cfg,
                strokeColor = #stroke cfg
              }]
          end
      | _ => []) layers)

  (* ---- Core compiler ---- *)

  val maxInsetDepth = 8

  fun compileInternal (bookOverrideOpt : FontBook.t option, insetDepth : int) (Map m0 : map)
      : compiled_map * (int * G2.box) vector =
    let
      val book =
        case bookOverrideOpt of
          SOME b => b
        | NONE =>
            (case #fontBook m0 of
               SOME b => b
             | NONE => FontBook.default ())
      val theme = #theme m0
      val (canvasW, canvasH) = #sizePt m0
      val pad = #padding m0
      val bgOpt =
        case #background m0 of
          NONE => SOME (#background theme)
        | SOME opt => opt

      val crs = applyGlobeRotToCrs (#crs m0, #globeRotation m0)
      val hc = extractHoriz crs
      val rollDeg =
        case #globeRotation m0 of
          NONE => 0.0
        | SOME r => #rollDeg r
      val rollRad = rollDeg * degToRad
      val cosR = Math.cos rollRad
      val sinR = Math.sin rollRad

      val layers = List.rev (#layers m0)

      (* Title & Subtitle layout *)
      val topCursor = ref (#top pad)
      val titleNode =
        if String.size (#title m0) = 0 then Draw.Empty
        else
          let
            val tp = VizText.layoutText {
              book = book,
              theme = theme,
              sizePt = #titleSizePt theme,
              maxWidthPt = NONE,
              align = FontLayout.AlignCenter,
              tabularNums = true
            } (#title m0)
            val y = !topCursor
            val x = 0.5 * (canvasW - #widthPt tp)
            val () = topCursor := y + #heightPt tp + 4.0
          in
            Draw.Paragraph {origin = G2.pt (x, y), paragraph = tp, paint = Draw.Solid (#foreground theme)}
          end
      val subNode =
        if String.size (#subtitle m0) = 0 then Draw.Empty
        else
          let
            val sp = VizText.layoutText {
              book = book,
              theme = theme,
              sizePt = #subtitleSizePt theme,
              maxWidthPt = NONE,
              align = FontLayout.AlignCenter,
              tabularNums = true
            } (#subtitle m0)
            val y = !topCursor
            val x = 0.5 * (canvasW - #widthPt sp)
            val () = topCursor := y + #heightPt sp + 6.0
          in
            Draw.Paragraph {origin = G2.pt (x, y), paragraph = sp, paint = Draw.Solid (#mutedForeground theme)}
          end

      (* Legend pre-measurement to reserve right margin when needed *)
      val autoLegends = collectAutoLegends layers
      val customEntries = #legendEntries m0
      val hasAnyLegend =
        #legendPos m0 <> LegendNone
        andalso (not (List.null autoLegends) orelse not (List.null customEntries))

      val smallFs = #smallSizePt theme
      val customMeasuredOpt =
        if List.null customEntries orelse #legendPos m0 = LegendNone then NONE
        else
          SOME (VizLegend.measure {
            book = book, theme = theme, fontSizePt = smallFs, entries = customEntries
          })

      fun measureLegItem (LegBinned spec) =
            let val r = VizLegend.buildBinnedLegend {
                  book = book, theme = theme, origin = G2.origin, fontSizePt = smallFs, spec = spec
                }
            in (#widthPt r, #heightPt r) end
        | measureLegItem (LegColorbar spec) =
            (58.0, 96.0)
        | measureLegItem (LegSize spec) =
            let val r = VizLegend.buildSizeLegend {
                  book = book, theme = theme, origin = G2.origin, fontSizePt = smallFs, spec = spec
                }
            in (#widthPt r, #heightPt r) end

      val autoDims = List.map measureLegItem autoLegends
      val custW = case customMeasuredOpt of NONE => 0.0 | SOME cm => #widthPt cm
      val custH = case customMeasuredOpt of NONE => 0.0 | SOME cm => #heightPt cm
      val maxLegW = List.foldl (fn ((w, _), mx) => Real.max (mx, w)) custW autoDims
      val totalLegH =
        List.foldl (fn ((_, h), s) => s + h + 8.0) (if custH > 0.0 then custH + 8.0 else 0.0) autoDims

      val effectiveLegPos =
        if not hasAnyLegend then LegendNone
        else
          case #legendPos m0 of
            LegendAuto =>
              if canvasW >= 300.0 andalso maxLegW > 0.0 andalso maxLegW <= 0.34 * canvasW then
                LegendOutsideRight
              else LegendBottomRight
          | p => p

      val rightReserved =
        case effectiveLegPos of
          LegendOutsideRight => maxLegW + 12.0
        | _ => 0.0
      val bottomReserved =
        case effectiveLegPos of
          LegendOutsideBottom => totalLegH + 12.0
        | _ => 0.0

      val vpMinX = #left pad
      val vpMinY = Real.min (canvasH - 12.0, !topCursor)
      val vpMaxX = Real.max (vpMinX + 16.0, canvasW - #right pad - rightReserved)
      val vpMaxY = Real.max (vpMinY + 16.0, canvasH - #bottom pad - bottomReserved)
      val viewport : G2.box = {minX = vpMinX, minY = vpMinY, maxX = vpMaxX, maxY = vpMaxY}

      (* Map bounds -> screen affine transform *)
      val mapBox = computeMapBox (crs, rollDeg, #extent m0, layers)
      val mapW = Real.max (1.0e~9, #maxX mapBox - #minX mapBox)
      val mapH = Real.max (1.0e~9, #maxY mapBox - #minY mapBox)
      val vpW = vpMaxX - vpMinX
      val vpH = vpMaxY - vpMinY
      val rawScale = Real.min (vpW / mapW, vpH / mapH)
      val scale = if Real.isFinite rawScale andalso rawScale > 1.0e~18 then rawScale else 1.0
      val mapMidX = 0.5 * #minX mapBox + 0.5 * #maxX mapBox
      val mapMidY = 0.5 * #minY mapBox + 0.5 * #maxY mapBox
      val vpMidX = 0.5 * (vpMinX + vpMaxX)
      val vpMidY = 0.5 * (vpMinY + vpMaxY)

      (* Map-meter (unrolled) -> screen point for GisVizClip / GisVizFurniture *)
      fun mapToScreen (mx0 : real, my0 : real) : G2.point =
        let
          val (mx, my) =
            if Real.== (rollDeg, 0.0) then (mx0, my0)
            else (mx0 * cosR - my0 * sinR, mx0 * sinR + my0 * cosR)
        in
          G2.pt (vpMidX + (mx - mapMidX) * scale, vpMidY - (my - mapMidY) * scale)
        end

      val (exactFwd, exactInv) = makeExactFwdInv (hc, rollDeg)

      fun lonLatToScreen (lonDeg : real, latDeg : real) : G2.point option =
        case exactFwd (lonDeg, latDeg) of
          NONE => NONE
        | SOME (mx, my) =>
            let val sp = G2.pt (vpMidX + (mx - mapMidX) * scale, vpMidY - (my - mapMidY) * scale)
            in if G2.isFinitePoint sp then SOME sp else NONE end

      fun screenToLonLat (sp : G2.point) : (real * real) option =
        if not (G2.isFinitePoint sp) then NONE
        else
          let
            val mx = mapMidX + (#x sp - vpMidX) / scale
            val my = mapMidY + (vpMidY - #y sp) / scale
          in
            exactInv (mx, my)
          end

      val centerLonLat =
        case screenToLonLat (G2.pt (vpMidX, vpMidY)) of
          SOME ll => ll
        | NONE =>
            (case #globeRotation m0 of
               SOME r => (#lon0Deg r, #lat0Deg r)
             | NONE => (0.0, 0.0))

      (* Hit & R-tree accumulators *)
      val nextTagRef = ref 1
      val hitsRev = ref ([] : hit_record list)
      val rtreeRev = ref ([] : (int * G2.box) list)

      fun registerFeature (layerId : string, featureId : string,
                           bxOpt : G2.box option, gm : hit_geom,
                           hash : Word64.word, node : Draw.node) : Draw.node =
        let
          val tid = !nextTagRef
          val () = nextTagRef := tid + 1
          val bx =
            case bxOpt of
              SOME b => b
            | NONE =>
                (case Draw.bounds node of
                   G2.Box b => b
                 | G2.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0})
          val rec0 : hit_record = {
            tagId = tid,
            layerId = layerId,
            featureId = featureId,
            bbox = bx,
            geom = gm,
            hash = hash
          }
        in
          hitsRev := rec0 :: !hitsRev;
          rtreeRev := (tid, bx) :: !rtreeRev;
          Draw.Tagged {id = tid, role = layerId, child = node}
        end

      val tolPt = 0.5
      val maxDepth = 7

      (* ---- Render Graticule (behind data layers) ---- *)
      val (gratNode, borderNode) =
        case #graticule m0 of
          NONE => (Draw.Empty, Draw.Empty)
        | SOME gs =>
            let
              val majSt = mkStroke (#majorWidthPt gs, [], DP.CapButt, DP.JoinRound)
              val gnRaw = Furn.graticuleNode {
                book = book, theme = theme, crs = crs, toScreen = mapToScreen,
                viewport = viewport, tolerancePt = tolPt
              } {
                lonStepDeg = #lonStepDeg gs,
                latStepDeg = #latStepDeg gs,
                lonRangeDeg = #lonRangeDeg gs,
                latRangeDeg = #latRangeDeg gs,
                minorDivisions = #minorDivisions gs,
                majorStroke = majSt,
                majorColor = #majorColor gs,
                minorStroke = NONE,
                minorColor = #minorColor gs,
                clipExtent = SOME viewport,
                showLabels = #showLabels gs,
                labelColor = #mutedForeground theme,
                labelSizePt = #labelSizePt gs,
                haloColor = SOME (Color.withAlpha 0.85 (#background theme))
              }
              val gn = Draw.Tagged {id = ~10, role = "graticule", child = gnRaw}
              val bn =
                if not (#drawBorder gs) then Draw.Empty
                else
                  let
                    val cs = Furn.sphereBoundaryContours {
                      crs = crs, toScreen = mapToScreen, tolerancePt = tolPt
                    }
                    val bCol = Option.getOpt (#borderColor gs, #borderColor theme)
                  in
                    if List.null cs then Draw.Empty
                    else Draw.Tagged {
                      id = ~11,
                      role = "sphere_border",
                      child = Draw.Stroke {
                        contours = cs,
                        style = mkStroke (0.85, [], DP.CapRound, DP.JoinRound),
                        paint = Draw.Solid bCol
                      }
                    }
                  end
            in
              (gn, bn)
            end

      (* ---- Render Map Layers ---- *)
      val layerNodes = List.map (fn lay =>
        case lay of
          PolygonsLayer {id, features, defaultStyle} =>
            let
              val featNodes = List.mapPartial (fn f =>
                let
                  val st = Option.getOpt (#style f, defaultStyle)
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#geometry f)
                  val polys = #polygons res
                  val (contours, rings) = projPolygonsToContours polys
                  val nd = renderPolygons (contours, st)
                in
                  if List.null contours then NONE
                  else
                    let
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashString id, hashString (#id f))) rings
                      val hStyle =
                        mix64 (case #fill st of NONE => 0w0 | SOME c => hashColor c,
                               case #stroke st of NONE => 0w1 | SOME c => hashColor c)
                    in
                      SOME (registerFeature (id, #id f, bboxOfPtsList rings,
                        HitPolys polys, mix64 (h, hStyle), nd))
                    end
                end) features
            in
              Draw.Group featNodes
            end
        | SpherePolygonsLayer {id, features, defaultStyle} =>
            let
              val featNodes = List.mapPartial (fn f =>
                let
                  val st = Option.getOpt (#style f, defaultStyle)
                  val polys = Clip.projectSphere {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#polygon f)
                  val (contours, rings) = projPolygonsToContours polys
                  val nd = renderPolygons (contours, st)
                in
                  if List.null contours then NONE
                  else
                    let
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashString id, hashString (#id f))) rings
                    in
                      SOME (registerFeature (id, #id f, bboxOfPtsList rings, HitPolys polys, h, nd))
                    end
                end) features
            in
              Draw.Group featNodes
            end
        | ChoroplethLayer cfg =>
            let
              val id = #id cfg
              val featNodes = List.mapPartial (fn f =>
                let
                  val fillCol =
                    case #value f of
                      NONE => #noDataColor cfg
                    | SOME v =>
                        if Real.isFinite v then
                          VizScale.sampleColor (#colorScale cfg, #domain cfg) v
                        else #noDataColor cfg
                  val st : polygon_style = {
                    fill = SOME fillCol,
                    stroke = #stroke cfg,
                    strokeWidthPt = #strokeWidthPt cfg,
                    dash = []
                  }
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#geometry f)
                  val polys = #polygons res
                  val (contours, rings) = projPolygonsToContours polys
                  val nd = renderPolygons (contours, st)
                in
                  if List.null contours then NONE
                  else
                    let
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashColor fillCol, hashString (#id f))) rings
                    in
                      SOME (registerFeature (id, #id f, bboxOfPtsList rings, HitPolys polys, h, nd))
                    end
                end) (#features cfg)
            in
              Draw.Group featNodes
            end
        | LinesLayer {id, features, defaultStyle} =>
            let
              val featNodes = List.mapPartial (fn f =>
                let
                  val st = Option.getOpt (#style f, defaultStyle)
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#geometry f)
                  val runs = #lines res
                  val contours = List.concat (List.map DP.polyline runs)
                in
                  if List.null contours then NONE
                  else
                    let
                      val nd = Draw.Stroke {
                        contours = contours,
                        style = mkStroke (#widthPt st, #dash st, #cap st, #join st),
                        paint = Draw.Solid (#color st)
                      }
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashColor (#color st), hashString (#id f))) runs
                    in
                      SOME (registerFeature (id, #id f, bboxOfPtsList runs, HitLines runs, h, nd))
                    end
                end) features
            in
              Draw.Group featNodes
            end
        | PointsLayer {id, features, defaultStyle} =>
            let
              val featNodes = List.mapPartial (fn f =>
                let
                  val st = Option.getOpt (#style f, defaultStyle)
                in
                  case lonLatToScreen (#lonLat f) of
                    NONE => NONE
                  | SOME sp =>
                      let
                        val r = if Real.isFinite (#radiusPt st) then Real.max (0.5, #radiusPt st) else 3.0
                        val sc = Option.getOpt (#stroke st, Color.transparent)
                        val sw =
                          if isSome (#stroke st) andalso Real.isFinite (#strokeWidthPt st) then
                            Real.max (0.0, #strokeWidthPt st)
                          else 0.0
                        val nd = VizLegend.markerNode (#marker st, sp, r, #fill st, sc, sw)
                        val bx : G2.box = {minX = #x sp - r, minY = #y sp - r, maxX = #x sp + r, maxY = #y sp + r}
                        val h = mix64 (mix64 (hashReal (#x sp), hashReal (#y sp)), hashColor (#fill st))
                      in
                        SOME (registerFeature (id, #id f, SOME bx, HitPt sp, h, nd))
                      end
                end) features
            in
              Draw.Group featNodes
            end
        | BubblesLayer cfg =>
            let
              val id = #id cfg
              val featNodes = List.mapPartial (fn f =>
                if not (Real.isFinite (#value f)) then NONE
                else
                  case lonLatToScreen (#lonLat f) of
                    NONE => NONE
                  | SOME sp =>
                      let
                        val r = VizScale.sampleSize (#sizeScale cfg, #domain cfg, #radiusRangePt cfg) (#value f)
                      in
                        if not (Real.isFinite r) orelse r <= 0.0 then NONE
                        else
                          let
                            val nd = Draw.FillAndStroke {
                              contours = DP.circle (sp, r),
                              rule = Draw.NonZero,
                              fill = Draw.Solid (#fill cfg),
                              style = mkStroke (#strokeWidthPt cfg, [], DP.CapRound, DP.JoinRound),
                              stroke = Draw.Solid (#stroke cfg)
                            }
                            val bx : G2.box = {minX = #x sp - r, minY = #y sp - r, maxX = #x sp + r, maxY = #y sp + r}
                            val h = mix64 (mix64 (hashReal (#x sp), hashReal (#y sp)), hashReal r)
                          in
                            SOME (registerFeature (id, #id f, SOME bx, HitPt sp, h, nd))
                          end
                      end) (#features cfg)
            in
              Draw.Group featNodes
            end
        | DotDensityLayer cfg =>
            let
              val id = #id cfg
              val r = Real.max (0.4, if Real.isFinite (#dotRadiusPt cfg) then #dotRadiusPt cfg else 1.2)
              fun foldFeat (idx, f, acc) =
                let
                  val s = Word64.+ (#seed cfg, Word64.* (Word64.fromInt idx, 0wx9E3779B1))
                  val ptsGeo = sampleDotsInPolygon (s, #geometry f, #count f)
                  val ptsScr = List.mapPartial lonLatToScreen ptsGeo
                  val contours = List.concat (List.map (fn p => DP.circle (p, r)) ptsScr)
                in
                  if List.null contours then acc
                  else
                    let
                      val nd = Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid (#color cfg)}
                      val bxOpt = bboxOfPtsList [Vector.fromList ptsScr]
                      val h = mix64 (hashString (#id f), hashPts (Vector.fromList ptsScr))
                    in
                      registerFeature (id, #id f, bxOpt, HitLines [Vector.fromList ptsScr], h, nd) :: acc
                    end
                end
              fun lp (_, [], acc) = List.rev acc
                | lp (i, x :: xs, acc) = lp (i + 1, xs, foldFeat (i, x, acc))
            in
              Draw.Group (lp (0, #features cfg, []))
            end
        | H3CellsLayer cfg =>
            let
              val id = #id cfg
              val featNodes = List.mapPartial (fn {cell, value} =>
                let
                  val polyG = H3.cellToPolygon cell
                  val col = VizScale.sampleColor (#colorScale cfg, #domain cfg) value
                  val st : polygon_style = {
                    fill = SOME col,
                    stroke = #stroke cfg,
                    strokeWidthPt = #strokeWidthPt cfg,
                    dash = []
                  }
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } polyG
                  val polys = #polygons res
                  val (contours, rings) = projPolygonsToContours polys
                  val nd = renderPolygons (contours, st)
                in
                  if List.null contours then NONE
                  else
                    let
                      val cid = H3.toString cell
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashColor col, hashString cid)) rings
                    in
                      SOME (registerFeature (id, cid, bboxOfPtsList rings, HitPolys polys, h, nd))
                    end
                end) (#cells cfg)
            in
              Draw.Group featNodes
            end
        | S2CellsLayer cfg =>
            let
              val id = #id cfg
              val featNodes = List.mapPartial (fn {cell, value} =>
                let
                  val s2p = S2Cell.cellPolygon cell
                  val col = VizScale.sampleColor (#colorScale cfg, #domain cfg) value
                  val st : polygon_style = {
                    fill = SOME col,
                    stroke = #stroke cfg,
                    strokeWidthPt = #strokeWidthPt cfg,
                    dash = []
                  }
                  val polys = Clip.projectSphere {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } s2p
                  val (contours, rings) = projPolygonsToContours polys
                  val nd = renderPolygons (contours, st)
                in
                  if List.null contours then NONE
                  else
                    let
                      val cid = S2Cell.toToken cell
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashColor col, hashString cid)) rings
                    in
                      SOME (registerFeature (id, cid, bboxOfPtsList rings, HitPolys polys, h, nd))
                    end
                end) (#cells cfg)
            in
              Draw.Group featNodes
            end
        | IsolinesLayer cfg =>
            let
              val id = #id cfg
              val lblSty = GeoLabel.defaultStyle theme
              val featNodes = List.mapPartial (fn ln =>
                let
                  val col = VizScale.sampleColor (#colorScale cfg, #domain cfg) (#value ln)
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#geometry ln)
                  val runs = #lines res
                  val contours = List.concat (List.map DP.polyline runs)
                in
                  if List.null contours then NONE
                  else
                    let
                      val strokeNd = Draw.Stroke {
                        contours = contours,
                        style = mkStroke (#widthPt cfg, [], DP.CapRound, DP.JoinRound),
                        paint = Draw.Solid col
                      }
                      val lblNd =
                        if not (#showLabels cfg) then Draw.Empty
                        else
                          case (#label ln, runs) of
                            (SOME txt, r0 :: _) =>
                              if String.size txt > 0 andalso Vector.length r0 >= 2 then
                                GeoLabel.placeAlongPoints {
                                  book = book, theme = theme, points = r0, text = txt,
                                  style = {
                                    fontSizePt = #smallSizePt theme * 0.9,
                                    color = col,
                                    haloColor = #haloColor lblSty,
                                    haloWidthPt = 1.2,
                                    typeface = #typeface lblSty,
                                    paddingPt = 1.0
                                  },
                                  align = FontLayout.AlignCenter,
                                  normalOffsetPt = 0.0,
                                  upright = true
                                }
                              else Draw.Empty
                          | _ => Draw.Empty
                      val combined = Draw.Group [strokeNd, lblNd]
                      val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                (mix64 (hashColor col, hashString (#id ln))) runs
                    in
                      SOME (registerFeature (id, #id ln, bboxOfPtsList runs, HitLines runs, h, combined))
                    end
                end) (#lines cfg)
            in
              Draw.Group featNodes
            end
        | GeodesicArcsLayer cfg =>
            let
              val id = #id cfg
              val nSeg = Int.max (2, Int.min (128, #segments cfg))
              val sw = if Real.isFinite (#widthPt cfg) then Real.max (0.1, #widthPt cfg) else 1.0
              val arSz = if Real.isFinite (#arrowSizePt cfg) then Real.max (1.0, #arrowSizePt cfg) else 6.0
              val featNodes = List.mapPartial (fn arc =>
                let
                  val (lon1, lat1) = #fromLonLat arc
                  val (lon2, lat2) = #toLonLat arc
                in
                  if not (Real.isFinite lon1 andalso Real.isFinite lat1
                          andalso Real.isFinite lon2 andalso Real.isFinite lat2)
                  then NONE
                  else
                    let
                      val coords =
                        D.geodesicLine D.wgs84 {
                          lat1Deg = clamp (~89.9, 89.9, lat1),
                          lon1Deg = wrapLonDeg lon1,
                          lat2Deg = clamp (~89.9, 89.9, lat2),
                          lon2Deg = wrapLonDeg lon2,
                          nSegments = nSeg
                        }
                        handle E.GisError _ =>
                          let
                            val p1 = S2.fromLonLatDeg (wrapLonDeg lon1, clamp (~89.9, 89.9, lat1))
                            val p2 = S2.fromLonLatDeg (wrapLonDeg lon2, clamp (~89.9, 89.9, lat2))
                          in
                            Vector.tabulate (nSeg + 1, fn i =>
                              let
                                val t = Real.fromInt i / Real.fromInt nSeg
                                val (lo, la) = S2.toLonLatDeg (S2.interpolate t (p1, p2))
                              in G.xy (lo, la) end)
                          end
                      val lineG = G.lineString coords
                      val res = Clip.projectGeom {
                        crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                      } lineG
                      val runs = #lines res
                      val col =
                        case (#colorScale cfg, #value arc) of
                          (SOME cs, SOME v) =>
                            if Real.isFinite v then VizScale.sampleColor (cs, #domain cfg) v
                            else #defaultColor cfg
                        | _ => #defaultColor cfg
                    in
                      if List.null runs then NONE
                      else
                        let
                          val (trimmedRuns, arrowNd) =
                            case #arrow cfg of
                              NONE => (runs, Draw.Empty)
                            | SOME spec =>
                                let
                                  val lastRun = List.last runs
                                  val nPts = Vector.length lastRun
                                in
                                  if nPts < 2 then (runs, Draw.Empty)
                                  else
                                    let
                                      val pTip = Vector.sub (lastRun, nPts - 1)
                                      val pPrev = Vector.sub (lastRun, nPts - 2)
                                      val dx = #x pTip - #x pPrev
                                      val dy = #y pTip - #y pPrev
                                      val len = Math.sqrt (dx * dx + dy * dy)
                                    in
                                      if not (Real.isFinite len) orelse len <= 1.0e~6 then (runs, Draw.Empty)
                                      else
                                        let
                                          val ang = Math.atan2 (dy, dx)
                                          val ar = DrawArrow.placeArrow {
                                            spec = spec,
                                            tip = pTip,
                                            tangentAngleRad = ang,
                                            sizePt = arSz,
                                            strokeWidthPt = sw,
                                            color = col
                                          }
                                          val trim = Real.min (0.75 * len, #trimDistPt ar)
                                          val pNewTip = G2.pt (#x pTip - (dx / len) * trim, #y pTip - (dy / len) * trim)
                                          val newLast = Vector.tabulate (nPts, fn i =>
                                            if i = nPts - 1 then pNewTip else Vector.sub (lastRun, i))
                                          val prefix = List.take (runs, List.length runs - 1)
                                        in
                                          (prefix @ [newLast], #node ar)
                                        end
                                    end
                                end
                          val contours = List.concat (List.map DP.polyline trimmedRuns)
                          val strokeNd = Draw.Stroke {
                            contours = contours,
                            style = mkStroke (sw, [], DP.CapRound, DP.JoinRound),
                            paint = Draw.Solid col
                          }
                          val combined = Draw.Group [strokeNd, arrowNd]
                          val h = List.foldl (fn (r, a) => mix64 (a, hashPts r))
                                    (mix64 (hashColor col, hashString (#id arc))) runs
                        in
                          SOME (registerFeature (id, #id arc, bboxOfPtsList runs, HitLines runs, h, combined))
                        end
                    end
                end) (#arcs cfg)
            in
              Draw.Group featNodes
            end
        | RasterOverlayLayer cfg =>
            buildRasterNode {
              image = #image cfg,
              bounds = #bounds cfg,
              crs = #crs cfg,
              opacity = #opacity cfg,
              mapCrs = crs,
              rollDeg = rollDeg,
              viewport = viewport,
              lonLatToScreen = lonLatToScreen,
              screenToLonLat = screenToLonLat
            }
        | PointLabelsLayer cfg =>
            let
              val defSty = Option.getOpt (#defaultStyle cfg, GeoLabel.defaultStyle theme)
              val opts0 = GeoLabel.defaultLayoutOptions {book = book, theme = theme}
              val opts : GeoLabel.layout_options = {
                book = #book opts0,
                theme = #theme opts0,
                defaultStyle = defSty,
                bounds = SOME viewport,
                annealIterations = #annealIterations cfg,
                seed = #seed cfg
              }
              val reqsAndIds = List.mapPartial (fn f =>
                case lonLatToScreen (#lonLat f) of
                  NONE => NONE
                | SOME sp =>
                    if not (G2.containsPoint (viewport, sp)) then NONE
                    else
                      SOME (#id f, {
                        text = #text f,
                        anchor = sp,
                        priority = #priority f,
                        offsetPt = #offsetPt f,
                        style = #style f
                      } : GeoLabel.point_label_req)) (#features cfg)
              val placedRes = GeoLabel.placeLabels opts (List.map #2 reqsAndIds)
              val idNodes = List.map (fn pl : GeoLabel.placed_label =>
                let
                  val fid =
                    case List.find (fn (_, r) =>
                           #text r = #text pl andalso G2.dist (#anchor r, #anchor pl) < 1.0e~6) reqsAndIds of
                      SOME (k, _) => k
                    | NONE => #text pl
                  val h = mix64 (hashString (#text pl), hashReal (#x (#origin pl)))
                in
                  registerFeature (#id cfg, fid, SOME (#bbox pl), HitBox (#bbox pl), h, #node pl)
                end) (#placed placedRes)
            in
              Draw.Group idNodes
            end
        | PolygonLabelsLayer cfg =>
            let
              val defSty = Option.getOpt (#defaultStyle cfg, GeoLabel.defaultStyle theme)
              val opts0 = GeoLabel.defaultLayoutOptions {book = book, theme = theme}
              val opts : GeoLabel.layout_options = {
                book = #book opts0,
                theme = #theme opts0,
                defaultStyle = defSty,
                bounds = SOME viewport,
                annealIterations = #annealIterations cfg,
                seed = #seed cfg
              }
              val reqsAndIds = List.mapPartial (fn f =>
                let
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#geometry f)
                  (* Pick largest polygon part by screen bounding area *)
                  fun areaApprox (pts : G2.point vector) =
                    case G2.boxFromPoints (Vector.foldr (op ::) [] pts) of
                      G2.EmptyBox => 0.0
                    | G2.Box b => (#maxX b - #minX b) * (#maxY b - #minY b)
                  val bestPoly =
                    List.foldl (fn (p, acc) =>
                      case acc of
                        NONE => SOME p
                      | SOME q =>
                          if areaApprox (#exterior p) > areaApprox (#exterior q) then SOME p else acc)
                      NONE (#polygons res)
                in
                  case bestPoly of
                    NONE => NONE
                  | SOME p =>
                      let
                        val polyTol =
                          if Real.isFinite (#tolerancePt cfg) then Real.max (0.5, #tolerancePt cfg)
                          else 1.0
                      in
                        case GeoLabel.screenPolygonAnchor {
                          tolerancePt = polyTol,
                          exterior = #exterior p,
                          holes = #holes p
                        } of
                          NONE => NONE
                        | SOME sp =>
                            if not (G2.containsPoint (viewport, sp)) then NONE
                            else
                              SOME (#id f, {
                                text = #text f,
                                anchor = sp,
                                priority = #priority f,
                                offsetPt = 0.0,
                                style = #style f
                              } : GeoLabel.point_label_req)
                      end
                end) (#features cfg)
              val placedRes = GeoLabel.placeLabels opts (List.map #2 reqsAndIds)
              val idNodes = List.map (fn pl : GeoLabel.placed_label =>
                let
                  val fid =
                    case List.find (fn (_, r) =>
                           #text r = #text pl andalso G2.dist (#anchor r, #anchor pl) < 1.0e~6) reqsAndIds of
                      SOME (k, _) => k
                    | NONE => #text pl
                  val h = mix64 (hashString (#text pl), hashReal (#x (#origin pl)))
                in
                  registerFeature (#id cfg, fid, SOME (#bbox pl), HitBox (#bbox pl), h, #node pl)
                end) (#placed placedRes)
            in
              Draw.Group idNodes
            end
        | PathLabelsLayer cfg =>
            let
              val defSty = Option.getOpt (#defaultStyle cfg, GeoLabel.defaultStyle theme)
              val nodes = List.mapPartial (fn f =>
                let
                  val sty = Option.getOpt (#style f, defSty)
                  val res = Clip.projectGeom {
                    crs = crs, toScreen = mapToScreen, tolerancePt = tolPt, maxDepth = maxDepth
                  } (#geometry f)
                in
                  case #lines res of
                    [] => NONE
                  | pts :: _ =>
                      let
                        val nd = GeoLabel.placeAlongPoints {
                          book = book, theme = theme, points = pts, text = #text f,
                          style = sty, align = #align cfg,
                          normalOffsetPt = #normalOffsetPt cfg, upright = #upright cfg
                        }
                        val h = mix64 (hashString (#text f), hashPts pts)
                      in
                        SOME (registerFeature (#id cfg, #id f, bboxOfPtsList [pts], HitLines [pts], h, nd))
                      end
                end) (#features cfg)
            in
              Draw.Group nodes
            end) layers

      (* ---- Tissot Indicatrices ---- *)
      val tissotNode =
        case #tissot m0 of
          NONE => Draw.Empty
        | SOME ts =>
            let
              val tn = Furn.tissotIndicatrices {
                crs = crs, toScreen = mapToScreen, tolerancePt = tolPt
              } {
                lonStepDeg = #lonStepDeg ts,
                latStepDeg = #latStepDeg ts,
                lonRangeDeg = #lonRangeDeg ts,
                latRangeDeg = #latRangeDeg ts,
                radiusMeters = #radiusMeters ts,
                fillColor = #fillColor ts,
                strokeColor = #strokeColor ts,
                strokeWidthPt = #strokeWidthPt ts,
                useAnalytical = #useAnalytical ts
              }
            in
              Draw.Tagged {id = ~12, role = "tissot", child = tn}
            end

      val clippedMapContent =
        Draw.Clip {
          contours = DP.rect viewport,
          rule = Draw.NonZero,
          child = Draw.Group ([gratNode] @ layerNodes @ [tissotNode, borderNode])
        }

      (* ---- Corner helpers for scale bar & north arrow ---- *)
      fun cornerAnchor (pos : legend_pos, w : real, h : real, margin : real) : G2.point =
        case pos of
          LegendTopLeft => G2.pt (vpMinX + margin, vpMinY + margin)
        | LegendTopRight => G2.pt (vpMaxX - margin - w, vpMinY + margin)
        | LegendBottomRight => G2.pt (vpMaxX - margin - w, vpMaxY - margin - h)
        | LegendBottomLeft => G2.pt (vpMinX + margin, vpMaxY - margin - h)
        | LegendOutsideRight => G2.pt (vpMaxX + 10.0, vpMaxY - margin - h)
        | LegendOutsideBottom => G2.pt (vpMinX + margin, vpMaxY + 10.0)
        | LegendAuto => G2.pt (vpMinX + margin, vpMaxY - margin - h)
        | LegendNone => G2.pt (vpMinX + margin, vpMaxY - margin - h)

      val scaleBarNode =
        case #scaleBar m0 of
          NONE => Draw.Empty
        | SOME sb =>
            let
              val sbMaxW = if Real.isFinite (#maxWidthPt sb) then clamp (10.0, 10000.0, #maxWidthPt sb) else 90.0
              val sbBarH = if Real.isFinite (#barHeightPt sb) then Real.max (2.0, #barHeightPt sb) else 4.5
              val sbFs = if Real.isFinite (#fontSizePt sb) then clamp (4.0, 72.0, #fontSizePt sb) else 7.5
              val org = cornerAnchor (#position sb, sbMaxW, sbBarH + 10.0, 12.0)
              val orgAdj = G2.pt (#x org, #y org + sbFs + 2.0)
              val u = case #units sb of Metric => Furn.Metric | Imperial => Furn.Imperial
              val sn = Furn.scaleBarNode {
                book = book,
                theme = theme,
                centerLonDeg = #1 centerLonLat,
                centerLatDeg = #2 centerLonLat,
                centerScreen = G2.pt (vpMidX, vpMidY),
                screenToLonLat = screenToLonLat
              } {
                units = u,
                origin = orgAdj,
                maxWidthPt = sbMaxW,
                barHeightPt = sbBarH,
                segments = #segments sb,
                fontSizePt = sbFs,
                color = #foreground theme,
                secondaryColor = #surface theme,
                haloColor = SOME (Color.withAlpha 0.85 (#background theme))
              }
            in
              Draw.Tagged {id = ~13, role = "scale_bar", child = sn}
            end

      val northArrowNode =
        case #northArrow m0 of
          NONE => Draw.Empty
        | SOME na =>
            let
              val sz = if Real.isFinite (#sizePt na) then Real.max (6.0, #sizePt na) else 13.0
              val naFs = if Real.isFinite (#fontSizePt na) then clamp (4.0, 72.0, #fontSizePt na) else 7.5
              val pos = cornerAnchor (#position na, 2.0 * sz, 2.0 * sz, 12.0)
              val centerPt = G2.pt (#x pos + sz, #y pos + sz + 4.0)
              val st =
                case #style na of
                  SimpleArrow => Furn.SimpleArrow
                | ClassicSplit => Furn.ClassicSplit
                | CompassRose => Furn.CompassRose
              val nn = Furn.northArrowNode {
                book = book,
                theme = theme,
                crs = crs,
                toScreen = mapToScreen,
                centerLonLat = centerLonLat
              } {
                style = st,
                center = centerPt,
                sizePt = sz,
                anchorLonLat = #anchorLonLat na,
                primaryColor = #foreground theme,
                secondaryColor = #surface theme,
                labelColor = #foreground theme,
                fontSizePt = naFs,
                haloColor = SOME (Color.withAlpha 0.85 (#background theme))
              }
            in
              Draw.Tagged {id = ~14, role = "north_arrow", child = nn}
            end

      (* ---- Inset Locator ---- *)
      val insetNode =
        if insetDepth >= maxInsetDepth then Draw.Empty
        else
          case #inset m0 of
            NONE => Draw.Empty
          | SOME ins =>
              let
                val rf = #rectFrac ins
                val fx0 = clamp (0.0, 1.0, #minX rf)
                val fy0 = clamp (0.0, 1.0, #minY rf)
                val fx1 = clamp (0.0, 1.0, #maxX rf)
                val fy1 = clamp (0.0, 1.0, #maxY rf)
                val x0 = vpMinX + Real.min (fx0, fx1) * vpW
                val y0 = vpMinY + Real.min (fy0, fy1) * vpH
                val x1 = vpMinX + Real.max (fx0, fx1) * vpW
                val y1 = vpMinY + Real.max (fy0, fy1) * vpH
                val iw = Real.max (12.0, x1 - x0)
                val ih = Real.max (12.0, y1 - y0)
                val ovMap = withSize (iw, ih) (withFontBook book (#overlay ins))
                val ovScene = #scene (#1 (compileInternal (SOME book, insetDepth + 1) ovMap))
                val bgN =
                  case #background ovScene of
                    NONE => Draw.Empty
                  | SOME c => Draw.Fill {
                      contours = DP.rect {minX = 0.0, minY = 0.0, maxX = iw, maxY = ih},
                      rule = Draw.NonZero,
                      paint = Draw.Solid c
                    }
                val borderN =
                  case #borderColor ins of
                    NONE => Draw.Empty
                  | SOME bc => Draw.Stroke {
                      contours = DP.rect {minX = 0.0, minY = 0.0, maxX = iw, maxY = ih},
                      style = mkStroke (#borderWidthPt ins, [], DP.CapButt, DP.JoinMiter 4.0),
                      paint = Draw.Solid bc
                    }
                val inner = Draw.Clip {
                  contours = DP.rect {minX = 0.0, minY = 0.0, maxX = iw, maxY = ih},
                  rule = Draw.NonZero,
                  child = Draw.Group [bgN, #root ovScene, borderN]
                }
              in
                Draw.Tagged {id = ~15, role = "inset", child = Draw.translate (x0, y0) inner}
              end

      (* ---- Legends ---- *)
      val legendNode =
        if effectiveLegPos = LegendNone then Draw.Empty
        else
          let
            val legX =
              case effectiveLegPos of
                LegendOutsideRight => vpMaxX + 10.0
              | LegendOutsideBottom => vpMinX + 8.0
              | LegendTopLeft => vpMinX + 8.0
              | LegendBottomLeft => vpMinX + 8.0
              | LegendTopRight => Real.max (vpMinX + 4.0, vpMaxX - maxLegW - 8.0)
              | _ => Real.max (vpMinX + 4.0, vpMaxX - maxLegW - 8.0)
            val startY =
              case effectiveLegPos of
                LegendOutsideBottom => vpMaxY + 10.0
              | LegendBottomLeft => Real.max (vpMinY + 6.0, vpMaxY - totalLegH - 6.0)
              | LegendBottomRight => Real.max (vpMinY + 6.0, vpMaxY - totalLegH - 6.0)
              | _ => vpMinY + 6.0
            val yCur = ref startY
            val acc = ref ([] : Draw.node list)

            val () =
              case customMeasuredOpt of
                NONE => ()
              | SOME cm =>
                  let
                    val y0 = !yCur
                    val ln = VizLegend.build {
                      theme = theme, origin = G2.pt (legX, y0), fontSizePt = smallFs, measured = cm
                    }
                  in
                    acc := ln :: !acc;
                    yCur := y0 + #heightPt cm + 8.0
                  end

            val () = List.app (fn item =>
              let val y0 = !yCur in
                case item of
                  LegBinned spec =>
                    let
                      val res = VizLegend.buildBinnedLegend {
                        book = book, theme = theme, origin = G2.pt (legX, y0), fontSizePt = smallFs, spec = spec
                      }
                    in
                      acc := #node res :: !acc;
                      yCur := y0 + #heightPt res + 8.0
                    end
                | LegColorbar spec =>
                    let
                      val availBot =
                        if effectiveLegPos = LegendOutsideBottom then canvasH - #bottom pad
                        else vpMaxY
                      val cbH = Real.min (96.0, Real.max (44.0, availBot - y0 - 16.0))
                      val rect : G2.box = {minX = legX + 4.0, minY = y0 + 14.0, maxX = legX + 16.0, maxY = y0 + 14.0 + cbH}
                      val cbN = VizLegend.buildColorbar {
                        book = book, theme = theme, rect = rect, fontSizePt = smallFs, spec = spec
                      }
                    in
                      acc := cbN :: !acc;
                      yCur := y0 + cbH + 22.0
                    end
                | LegSize spec =>
                    let
                      val res = VizLegend.buildSizeLegend {
                        book = book, theme = theme, origin = G2.pt (legX, y0), fontSizePt = smallFs, spec = spec
                      }
                    in
                      acc := #node res :: !acc;
                      yCur := y0 + #heightPt res + 8.0
                    end
              end) autoLegends
          in
            Draw.Tagged {id = ~16, role = "legend", child = Draw.Group (List.rev (!acc))}
          end

      val scene : Draw.scene = {
        widthPt = canvasW,
        heightPt = canvasH,
        background = bgOpt,
        root = Draw.Group [
          clippedMapContent,
          insetNode,
          scaleBarNode,
          northArrowNode,
          legendNode,
          titleNode,
          subNode
        ]
      }

      val hitsVec = VectorSort.sort (fn (a : hit_record, b : hit_record) => Int.compare (#tagId a, #tagId b))
        (Vector.fromList (List.rev (!hitsRev)))
      val rtEntries = Vector.fromList (List.rev (!rtreeRev))
      val spatialIndex = G2S.bulkLoadRtree rtEntries
      val viewHash =
        mix64 (mix64 (hashReal canvasW, hashReal canvasH),
               mix64 (mix64 (hashReal (#minX mapBox), hashReal (#maxX mapBox)),
                      mix64 (mix64 (hashReal (#minY mapBox), hashReal (#maxY mapBox)),
                             mix64 (hashString (C.name crs), hashReal rollDeg))))
      val cm : compiled_map = {
        scene = scene,
        viewport = viewport,
        toScreenFn = lonLatToScreen,
        toLonLatFn = screenToLonLat,
        hits = hitsVec,
        spatialIndex = spatialIndex,
        viewHash = viewHash
      }
    in
      (cm, rtEntries)
    end

  fun compile (m : map) : compiled_map =
    #1 (compileInternal (NONE, 0) m)

  fun scene (cm : compiled_map) : Draw.scene = #scene cm
  fun viewport (cm : compiled_map) : G2.box = #viewport cm
  fun screenToLonLat (cm : compiled_map) (pt : G2.point) = #toLonLatFn cm pt
  fun lonLatToScreen (cm : compiled_map) (ll : real * real) = #toScreenFn cm ll

  fun lookupHitRecord (hitsVec : hit_record vector, tid : int) : hit_record option =
    case BinarySearch.find (fn (r : hit_record, k : int) => Int.compare (#tagId r, k)) (hitsVec, tid) of
      SOME i => SOME (Vector.sub (hitsVec, i))
    | NONE => NONE

  fun featureKey (layerId : string, featureId : string) : string =
    Int.toString (String.size layerId) ^ ":" ^ layerId ^ ":" ^ featureId

  fun hitTestMap (cm : compiled_map) (pt : G2.point) : hit_result list =
    if not (G2.isFinitePoint pt) then []
    else
      let
        val ids = Draw.hitTest (#scene cm, pt, 4.0)
        val hitsVec = #hits cm
        fun dedup ([], _, acc) = List.rev acc
          | dedup (tid :: rest, seen, acc) =
              if tid <= 0 then dedup (rest, seen, acc)
              else
                case lookupHitRecord (hitsVec, tid) of
                  NONE => dedup (rest, seen, acc)
                | SOME hr =>
                    let
                      val key = featureKey (#layerId hr, #featureId hr)
                    in
                      if StringSet.member (seen, key) then dedup (rest, seen, acc)
                      else
                        let val d = distForHit (pt, #geom hr)
                        in
                          dedup (rest, StringSet.add (seen, key),
                            {layerId = #layerId hr, featureId = #featureId hr, distancePt = d} :: acc)
                        end
                    end
      in
        dedup (ids, StringSet.empty, [])
      end

  fun regionQuery (cm : compiled_map) (bx : G2.box) : region_hit list =
    if not (Real.isFinite (#minX bx) andalso Real.isFinite (#minY bx)
            andalso Real.isFinite (#maxX bx) andalso Real.isFinite (#maxY bx))
    then []
    else
      let
        val normB : G2.box = {
          minX = Real.min (#minX bx, #maxX bx),
          minY = Real.min (#minY bx, #maxY bx),
          maxX = Real.max (#minX bx, #maxX bx),
          maxY = Real.max (#minY bx, #maxY bx)
        }
        val tids = G2S.queryRtreeBox (#spatialIndex cm, normB)
        val hitsVec = #hits cm
        fun dedup ([], _, acc) = List.rev acc
          | dedup (tid :: rest, seen, acc) =
              case lookupHitRecord (hitsVec, tid) of
                NONE => dedup (rest, seen, acc)
              | SOME hr =>
                  let
                    val key = featureKey (#layerId hr, #featureId hr)
                  in
                    if StringSet.member (seen, key) then dedup (rest, seen, acc)
                    else
                      dedup (rest, StringSet.add (seen, key),
                        {layerId = #layerId hr, featureId = #featureId hr} :: acc)
                  end
      in
        dedup (tids, StringSet.empty, [])
      end

  fun featureSnapshots (cm : compiled_map) =
    Vector.foldr (fn (hr : hit_record, acc) =>
      {
        layerId = #layerId hr,
        featureId = #featureId hr,
        bbox = #bbox hr,
        hash = #hash hr
      } :: acc) [] (#hits cm)

  fun mapViewMeta (cm : compiled_map) = {
    widthPt = #widthPt (#scene cm),
    heightPt = #heightPt (#scene cm),
    viewHash = #viewHash cm
  }

  fun toDraw (m : map) : Draw.scene = #scene (compile m)

  val maxImageDimPx = 16384
  val maxImagePixels = IntInf.fromInt 64000000

  fun toImage {widthPx : int, heightPx : int} (m as Map mr : map) : Image.t =
    if widthPx <= 0 orelse heightPx <= 0 then
      E.fail (E.InvalidGeometry, "GeoMap.toImage: widthPx and heightPx must be positive")
    else if widthPx > maxImageDimPx orelse heightPx > maxImageDimPx
            orelse IntInf.> (IntInf.* (IntInf.fromInt widthPx, IntInf.fromInt heightPx), maxImagePixels)
    then E.fail (E.InvalidGeometry, "GeoMap.toImage: image dimensions exceed limit")
    else
      let
        val (wPt, hPt) = #sizePt mr
        val rw = Real.fromInt widthPx
        val rh = Real.fromInt heightPx
        val aspectMatch = Real.abs ((rw / wPt) - (rh / hPt)) < 1.0e~3
        val (sc, dpi) =
          if aspectMatch then (toDraw m, 72.0 * (rw / wPt))
          else (toDraw (withSize (rw, rh) m), 72.0)
        val opts : DrawRaster.options = {
          dpi = dpi,
          tolerancePx = 0.05,
          hintText = FontRaster.HintNone,
          lcdText = false,
          clipRectPx = NONE,
          limits = DrawRaster.defaultLimits
        }
      in
        DrawRaster.rasterize opts sc
      end

  (* ---- VizFigure Panel Bridge ---- *)

  exception GeoMapPanelPayload of compiled_map * (int * G2.box) vector

  fun shiftCompiled (dx : real, dy : real, cm : compiled_map,
                     rtEntries : (int * G2.box) vector) : compiled_map =
    if Real.abs dx <= 1.0e~12 andalso Real.abs dy <= 1.0e~12 then cm
    else
      let
        val vp0 = #viewport cm
        val vp1 : G2.box = {
          minX = #minX vp0 + dx, minY = #minY vp0 + dy,
          maxX = #maxX vp0 + dx, maxY = #maxY vp0 + dy
        }
        val f0 = #toScreenFn cm
        val i0 = #toLonLatFn cm
        fun f1 ll = Option.map (fn p => G2.pt (#x p + dx, #y p + dy)) (f0 ll)
        fun i1 pt = i0 (G2.pt (#x pt - dx, #y pt - dy))
        fun shiftBox b = {
          minX = #minX b + dx, minY = #minY b + dy,
          maxX = #maxX b + dx, maxY = #maxY b + dy
        }
        fun shiftGeom (HitPt p) = HitPt (G2.pt (#x p + dx, #y p + dy))
          | shiftGeom (HitPolys ps) =
              HitPolys (List.map (fn {exterior, holes} => {
                exterior = Vector.map (fn p => G2.pt (#x p + dx, #y p + dy)) exterior,
                holes = Vector.map (Vector.map (fn p => G2.pt (#x p + dx, #y p + dy))) holes
              }) ps)
          | shiftGeom (HitLines ls) = HitLines (List.map (Vector.map (fn p => G2.pt (#x p + dx, #y p + dy))) ls)
          | shiftGeom (HitBox b) = HitBox (shiftBox b)
        val hits1 = Vector.map (fn hr : hit_record => {
          tagId = #tagId hr,
          layerId = #layerId hr,
          featureId = #featureId hr,
          bbox = shiftBox (#bbox hr),
          geom = shiftGeom (#geom hr),
          hash = #hash hr
        }) (#hits cm)
        val rt1 = Vector.map (fn (tid, b) => (tid, shiftBox b)) rtEntries
        val sc0 = #scene cm
        val sc1 : Draw.scene = {
          widthPt = #widthPt sc0,
          heightPt = #heightPt sc0,
          background = #background sc0,
          root = Draw.translate (dx, dy) (#root sc0)
        }
      in
        {
          scene = sc1,
          viewport = vp1,
          toScreenFn = f1,
          toLonLatFn = i1,
          hits = hits1,
          spatialIndex = G2S.bulkLoadRtree rt1,
          viewHash = #viewHash cm
        }
      end

  fun toPanel (m as Map mr : map) : VizFigure.panel =
    VizFigure.makePanel {
      sizePt = #sizePt mr,
      render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
        let
          val mUse =
            case overrideSizePt of
              SOME sz => withSize sz m
            | NONE => m
          val (cm0, rtEntries) = compileInternal (SOME book, 0) mUse
          val tagOff = nextTag - 1
          fun shiftNodeTags (n : Draw.node) : Draw.node =
            case n of
              Draw.Tagged {id, role, child} =>
                Draw.Tagged {
                  id = if id > 0 then id + tagOff else id,
                  role = role,
                  child = shiftNodeTags child
                }
            | Draw.Group ns => Draw.Group (List.map shiftNodeTags ns)
            | Draw.Transform (mat, c) => Draw.Transform (mat, shiftNodeTags c)
            | Draw.Clip {contours, rule, child} =>
                Draw.Clip {contours = contours, rule = rule, child = shiftNodeTags child}
            | Draw.Mask {mode, mask, child} =>
                Draw.Mask {mode = mode, mask = shiftNodeTags mask, child = shiftNodeTags child}
            | Draw.Opacity (a, c) => Draw.Opacity (a, shiftNodeTags c)
            | Draw.Blend (b, c) => Draw.Blend (b, shiftNodeTags c)
            | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
                Draw.DropShadow {
                  dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
                  color = color, child = shiftNodeTags child
                }
            | _ => n
          val sc0 = #scene cm0
          val sc1 =
            if tagOff = 0 then sc0
            else {
              widthPt = #widthPt sc0,
              heightPt = #heightPt sc0,
              background = #background sc0,
              root = shiftNodeTags (#root sc0)
            }
          val hits1 =
            if tagOff = 0 then #hits cm0
            else Vector.map (fn hr : hit_record => {
              tagId = #tagId hr + tagOff,
              layerId = #layerId hr,
              featureId = #featureId hr,
              bbox = #bbox hr,
              geom = #geom hr,
              hash = #hash hr
            }) (#hits cm0)
          val rt1 =
            if tagOff = 0 then rtEntries
            else Vector.map (fn (tid, bx) => (tid + tagOff, bx)) rtEntries
          val spatialIdx1 =
            if tagOff = 0 then #spatialIndex cm0
            else G2S.bulkLoadRtree rt1
          val cm1 : compiled_map = {
            scene = sc1,
            viewport = #viewport cm0,
            toScreenFn = #toScreenFn cm0,
            toLonLatFn = #toLonLatFn cm0,
            hits = hits1,
            spatialIndex = spatialIdx1,
            viewHash = #viewHash cm0
          }
          val maxUsed = Vector.foldl (fn (hr : hit_record, mx) => Int.max (#tagId hr, mx))
            (nextTag - 1) hits1
        in
          {
            scene = sc1,
            nextTag = maxUsed + 1,
            payload = SOME (GeoMapPanelPayload (cm1, rt1))
          }
        end
    }

  fun extractPanels (comp : VizFigure.compiled) : compiled_map list =
    Vector.foldr (fn (cp : VizFigure.compiled_panel, acc) =>
      case #payload cp of
        SOME (GeoMapPanelPayload (cm, rtEntries)) =>
          let
            val r = #screenRectPt cp
            val cmShifted = shiftCompiled (#minX r, #minY r, cm, rtEntries)
            val cmWithScene : compiled_map = {
              scene = #scene comp,
              viewport = #viewport cmShifted,
              toScreenFn = #toScreenFn cmShifted,
              toLonLatFn = #toLonLatFn cmShifted,
              hits = #hits cmShifted,
              spatialIndex = #spatialIndex cmShifted,
              viewHash = #viewHash cmShifted
            }
          in
            cmWithScene :: acc
          end
      | _ => acc) [] (#panels comp)
end
