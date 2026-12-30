(* Polymorphic statistical cartography combinators: classified choropleths,
   graduated bubbles, geodesic flow arcs, H3 hexagonal spatial binning, and
   VizFigure faceting (docs/plans/lib/gis.md, M18).

   Implements: GEO_MAP_STAT *)
structure GeoMapStat :> GEO_MAP_STAT =
struct
  structure E = GisError
  structure G = GeoGeom
  structure G2 = Geom2d

  datatype class_method =
      ClassEqual
    | ClassQuantile
    | ClassJenks
    | ClassStdDev
    | ClassHeadTail
    | ClassManual of real vector
    | ClassContinuous

  datatype bin_agg =
      AggCount
    | AggSum
    | AggMean
    | AggMin
    | AggMax

  fun finiteValues (xs : real vector) : real list =
    Vector.foldr (fn (x, acc) => if Real.isFinite x then x :: acc else acc) [] xs

  fun domainOfList (xs : real list) : real * real =
    case xs of
      [] => (0.0, 1.0)
    | x0 :: rest =>
        List.foldl (fn (x, (lo, hi)) => (Real.min (lo, x), Real.max (hi, x))) (x0, x0) rest

  fun sampleBinColors (k : int, palette : Color.t vector, colormap : (real * Color.t) list) : Color.t vector =
    let
      val kk = Int.max (1, k)
    in
      if not (List.null colormap) then
        Vector.fromList (ColorPalette.sample ColorPalette.InterpOklab colormap kk)
      else if Vector.length palette > 0 then
        let val np = Vector.length palette
        in Vector.tabulate (kk, fn i => Vector.sub (palette, i mod np)) end
      else
        Vector.fromList (ColorPalette.sample ColorPalette.InterpOklab ColorPalette.viridis kk)
    end

  fun normalizeBreaks (bs : real vector) : real vector =
    let
      val fin = ListSort.sort Real.compare (finiteValues bs)
    in
      if List.length fin < 2 then Vector.fromList [0.0, 1.0]
      else Vector.fromList fin
    end

  fun classifyScale {values : real vector,
                     method : class_method,
                     numClasses : int,
                     palette : Color.t vector,
                     colormap : (real * Color.t) list} =
    let
      val fin = finiteValues values
      val dom = domainOfList fin
      val k = Int.max (1, numClasses)
      val stops = if List.null colormap then ColorPalette.viridis else colormap
    in
      case method of
        ClassContinuous =>
          {
            colorScale = VizScale.Sequential stops,
            domain = dom,
            breaks = NONE
          }
      | ClassManual rawBs =>
          let
            val bs = normalizeBreaks rawBs
            val nb = Vector.length bs - 1
            val cols = sampleBinColors (nb, palette, colormap)
          in
            {
              colorScale = VizScale.Binned {breaks = bs, colors = cols},
              domain = (Vector.sub (bs, 0), Vector.sub (bs, nb)),
              breaks = SOME bs
            }
          end
      | _ =>
          let
            val bs =
              case method of
                ClassEqual => VizScale.classifyEqual (values, k)
              | ClassQuantile => VizScale.classifyQuantile (values, k)
              | ClassJenks => VizScale.classifyJenks (values, k)
              | ClassStdDev => VizScale.classifyStdDev (values, k)
              | ClassHeadTail => VizScale.classifyHeadTail (values, k)
              | ClassManual _ => Vector.fromList [0.0, 1.0]
              | ClassContinuous => Vector.fromList [0.0, 1.0]
            val nb = Int.max (1, Vector.length bs - 1)
            val cols = sampleBinColors (nb, palette, colormap)
          in
            {
              colorScale = VizScale.Binned {breaks = bs, colors = cols},
              domain = dom,
              breaks = SOME bs
            }
          end
    end

  fun choroplethBy cfg (rows : 'row vector) (m : GeoMap.t) : GeoMap.t =
    let
      val vals = Vector.fromList (Vector.foldr (fn (r, acc) =>
        case #value cfg r of
          SOME v => if Real.isFinite v then v :: acc else acc
        | NONE => acc) [] rows)
      val cmap = if List.null (#colormap cfg) then ColorPalette.viridis else #colormap cfg
      val sc = classifyScale {
        values = vals,
        method = #method cfg,
        numClasses = #numClasses cfg,
        palette = Vector.fromList [],
        colormap = cmap
      }
      val feats = Vector.foldr (fn (r, acc) =>
        {
          id = #featureId cfg r,
          geometry = #geometry cfg r,
          value = #value cfg r
        } :: acc) [] rows
      val ndCol = Option.getOpt (#noDataColor cfg, Color.fromRgb8 (212, 216, 222))
    in
      GeoMap.addChoropleth {
        id = #layerId cfg,
        features = feats,
        colorScale = #colorScale sc,
        domain = #domain sc,
        noDataColor = ndCol,
        noDataLabel = #noDataLabel cfg,
        legendTitle = #legendTitle cfg,
        precision = #precision cfg,
        stroke = #stroke cfg,
        strokeWidthPt = #strokeWidthPt cfg
      } m
    end

  fun bubblesBy cfg (rows : 'row vector) (m : GeoMap.t) : GeoMap.t =
    let
      val (_, featsRev) = Vector.foldl (fn (r, (idx, acc)) =>
        let
          val (lon, lat) = #lonLat cfg r
          val v = #value cfg r
        in
          if Real.isFinite lon andalso Real.isFinite lat andalso Real.isFinite v then
            (idx + 1, {id = Int.toString idx, lonLat = (lon, lat), value = v} :: acc)
          else (idx, acc)
        end) (0, []) rows
      val feats = List.rev featsRev
      val vals = List.map #value feats
      val (lo, hi) = domainOfList vals
      val legVals =
        if List.null vals then []
        else if Real.abs (hi - lo) < 1.0e~12 then [lo]
        else
          let
            val mid = 0.5 * lo + 0.5 * hi
          in
            [lo, mid, hi]
          end
    in
      GeoMap.addBubbles {
        id = #layerId cfg,
        features = feats,
        sizeScale = #sizeScale cfg,
        domain = (lo, hi),
        radiusRangePt = #radiusRangePt cfg,
        fill = #fill cfg,
        stroke = #stroke cfg,
        strokeWidthPt = #strokeWidthPt cfg,
        legendTitle = #legendTitle cfg,
        legendValues = legVals
      } m
    end

  fun arcsBy cfg (rows : 'row vector) (m : GeoMap.t) : GeoMap.t =
    let
      val feats = Vector.foldr (fn (r, acc) =>
        {
          id = #arcId cfg r,
          fromLonLat = #fromLonLat cfg r,
          toLonLat = #toLonLat cfg r,
          value = #value cfg r
        } :: acc) [] rows
      val vals = List.mapPartial (fn f =>
        case #value f of
          SOME v => if Real.isFinite v then SOME v else NONE
        | NONE => NONE) feats
      val dom = domainOfList vals
      val csOpt =
        case #colormap cfg of
          NONE => NONE
        | SOME [] => SOME (VizScale.Sequential ColorPalette.viridis)
        | SOME stops => SOME (VizScale.Sequential stops)
    in
      GeoMap.addGeodesicArcs {
        id = #layerId cfg,
        arcs = feats,
        colorScale = csOpt,
        domain = dom,
        defaultColor = #defaultColor cfg,
        widthPt = #widthPt cfg,
        arrow = #arrow cfg,
        arrowSizePt = #arrowSizePt cfg,
        segments = #segments cfg
      } m
    end

  fun h3BinBy cfg (rows : 'row vector) (m : GeoMap.t) : GeoMap.t =
    let
      val res = #resolution cfg
      (* Validate resolution even on empty input *)
      val _ = H3.latLngToCell ({latDeg = 0.0, lonDeg = 0.0}, res)

      type acc_state = {
        cell : H3.t,
        count : int,
        sum : real,
        minV : real,
        maxV : real
      }

      fun step (r, mapAcc : acc_state StringMap.map) : acc_state StringMap.map =
        let
          val (lon, lat) = #lonLat cfg r
        in
          if not (Real.isFinite lon andalso Real.isFinite lat) orelse Real.abs lat > 90.0 then
            mapAcc
          else
            let
              val w =
                case #weight cfg of
                  NONE => 1.0
                | SOME wf => wf r
            in
              if not (Real.isFinite w) then mapAcc
              else
                let
                  val cell = H3.latLngToCell ({latDeg = lat, lonDeg = lon}, res)
                  val key = H3.toString cell
                in
                  case StringMap.find (mapAcc, key) of
                    NONE =>
                      StringMap.insert (mapAcc, key, {
                        cell = cell, count = 1, sum = w, minV = w, maxV = w
                      })
                  | SOME st =>
                      StringMap.insert (mapAcc, key, {
                        cell = cell,
                        count = #count st + 1,
                        sum = #sum st + w,
                        minV = Real.min (#minV st, w),
                        maxV = Real.max (#maxV st, w)
                      })
                end
            end
        end

      val buckets = Vector.foldl step StringMap.empty rows
      val cellVals = StringMap.foldr (fn (st, acc) =>
        let
          val v =
            case #agg cfg of
              AggCount => Real.fromInt (#count st)
            | AggSum => #sum st
            | AggMean => #sum st / Real.fromInt (Int.max (1, #count st))
            | AggMin => #minV st
            | AggMax => #maxV st
        in
          if Real.isFinite v then {cell = #cell st, value = v} :: acc
          else acc
        end) [] buckets
    in
      if List.null cellVals then m
      else
        let
          val vals = Vector.fromList (List.map #value cellVals)
          val cmap = if List.null (#colormap cfg) then ColorPalette.viridis else #colormap cfg
          val sc = classifyScale {
            values = vals,
            method = #method cfg,
            numClasses = #numClasses cfg,
            palette = Vector.fromList [],
            colormap = cmap
          }
        in
          GeoMap.addH3Cells {
            id = #layerId cfg,
            cells = cellVals,
            colorScale = #colorScale sc,
            domain = #domain sc,
            stroke = #stroke cfg,
            strokeWidthPt = #strokeWidthPt cfg,
            legendTitle = #legendTitle cfg
          } m
        end
    end

  fun facetMaps cfg (rows : 'row vector) (baseMap : GeoMap.t) : VizFigure.t =
    let
      (* Group rows by facetBy preserving first-seen key order *)
      val orderRev = ref ([] : string list)
      val groups = ref (StringMap.empty : 'row list StringMap.map)
      val () = Vector.app (fn r =>
        let val k = #facetBy cfg r in
          case StringMap.find (!groups, k) of
            NONE =>
              (orderRev := k :: !orderRev;
               groups := StringMap.insert (!groups, k, [r]))
          | SOME xs =>
              groups := StringMap.insert (!groups, k, r :: xs)
        end) rows
      val keys = List.rev (!orderRev)
    in
      if List.null keys then
        let
          val m0 =
            case #panelSize cfg of
              SOME sz => GeoMap.withSize sz baseMap
            | NONE => baseMap
          val fig0 = VizFigure.single (GeoMap.toPanel m0)
          val fig1 = case #title cfg of SOME t => VizFigure.withTitle t fig0 | NONE => fig0
        in
          case #theme cfg of SOME th => VizFigure.withTheme th fig1 | NONE => fig1
        end
      else
        let
          val baseSized =
            case #panelSize cfg of
              SOME sz => GeoMap.withSize sz baseMap
            | NONE => baseMap
          val facetMapsRaw = List.map (fn k =>
            let
              val rs = Vector.fromList (List.rev (Option.valOf (StringMap.find (!groups, k))))
              val m1 = #buildMap cfg (k, rs, baseSized)
              val m2 = GeoMap.withTitle k m1
            in
              m2
            end) keys

          (* If sharedExtent = true, compute union screen/geographic extent across facets *)
          val finalMaps =
            if not (#sharedExtent cfg) then facetMapsRaw
            else
              let
                val cms = List.map GeoMap.compile facetMapsRaw
                fun collectLonLatBbox (cm : GeoMap.compiled_map, acc : G.bbox option) : G.bbox option =
                  let
                    val vp = GeoMap.viewport cm
                    val corners = [
                      G2.pt (#minX vp, #minY vp),
                      G2.pt (#maxX vp, #minY vp),
                      G2.pt (#maxX vp, #maxY vp),
                      G2.pt (#minX vp, #maxY vp),
                      G2.pt (0.5 * (#minX vp + #maxX vp), 0.5 * (#minY vp + #maxY vp))
                    ]
                    val lls = List.mapPartial (GeoMap.screenToLonLat cm) corners
                  in
                    List.foldl (fn ((lo, la), bAcc) =>
                      if not (Real.isFinite lo andalso Real.isFinite la) then bAcc
                      else
                        let val c = G.xy (lo, la) in
                          case bAcc of
                            NONE => SOME {minX = lo, minY = la, maxX = lo, maxY = la}
                          | SOME b => SOME (G.bboxExpand (b, c))
                        end) acc lls
                  end
                val unionBb = List.foldl collectLonLatBbox NONE cms
              in
                case unionBb of
                  NONE => facetMapsRaw
                | SOME bb =>
                    if Real.isFinite (#minX bb) andalso Real.isFinite (#minY bb)
                       andalso Real.isFinite (#maxX bb) andalso Real.isFinite (#maxY bb)
                       andalso #maxX bb > #minX bb andalso #maxY bb > #minY bb
                       andalso (#maxX bb - #minX bb) < 220.0
                    then List.map (GeoMap.withExtent bb) facetMapsRaw
                    else facetMapsRaw
              end

          val figs = List.map (fn m => VizFigure.single (GeoMap.toPanel m)) finalMaps
          val cols = Int.max (1, #cols cfg)
          val nPanels = List.length figs
          val nRows = 1 + (nPanels - 1) div cols
          val gap = if Real.isFinite (#gapPt cfg) then Real.max (0.0, #gapPt cfg) else 8.0
          val gridFig = VizFigure.grid {rows = nRows, cols = cols, gapPt = gap} figs
          val withT =
            case #title cfg of
              NONE => gridFig
            | SOME t => VizFigure.withTitle t gridFig
        in
          case #theme cfg of
            NONE => withT
          | SOME th => VizFigure.withTheme th withT
        end
    end
end
