(* Polymorphic typed-record Grammar-of-Graphics aesthetics and small-multiple
   faceting (facetWrap, facetGrid) over arbitrary SML row datasets
   (docs/plans/lib/plot.md, M14, D7, D8). *)

(* Implements: PLOT_STAT *)
structure PlotStat :> PLOT_STAT =
struct
  type 'row dataset = 'row vector

  val maxFacetsWrap : int = 64
  val maxFacetGridDim : int = 8

  val markerCycle : Plot.marker vector = Vector.fromList [
    Plot.MarkerCircle,
    Plot.MarkerSquare,
    Plot.MarkerTriangle,
    Plot.MarkerDiamond,
    Plot.MarkerPlus,
    Plot.MarkerCross
  ]

  fun cycleColor (idx : int) : Color.t =
    let val n = Vector.length ColorPalette.okabeIto
    in Vector.sub (ColorPalette.okabeIto, idx mod n) end

  fun cycleMarker (idx : int) : Plot.marker =
    Vector.sub (markerCycle, idx mod Vector.length markerCycle)

  fun mapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (y :: ys, i, acc) = go (ys, i + 1, f (i, y) :: acc)
    in
      go (xs, 0, [])
    end

  (* Stable first-seen grouping of rows by string key, bounded by maxGroups. *)
  fun groupRows (maxGroups : int, keyFn : 'row -> string, ds : 'row dataset)
                : (string * 'row dataset) list =
    let
      val n = Vector.length ds
      val keysRev = ref ([] : string list)
      val buckets = ref (StringMap.empty : 'row list ref StringMap.map)
      val countR = ref 0

      fun addRow (i : int) : unit =
        if i >= n then ()
        else
          let
            val row = Vector.sub (ds, i)
            val k = keyFn row
          in
            case StringMap.find (!buckets, k) of
              SOME br => br := row :: !br
            | NONE =>
                if !countR < maxGroups then (
                  countR := !countR + 1;
                  keysRev := k :: !keysRev;
                  buckets := StringMap.insert (!buckets, k, ref [row])
                ) else ();
            addRow (i + 1)
          end

      val () = addRow 0
    in
      List.map (fn k =>
        case StringMap.find (!buckets, k) of
          SOME br => (k, Vector.fromList (List.rev (!br)))
        | NONE => (k, Vector.fromList [])) (List.rev (!keysRev))
    end

  fun partitionOpt (groupByOpt : ('row -> string) option, ds : 'row dataset)
                   : (string option * 'row dataset) list =
    case groupByOpt of
      NONE => [(NONE, ds)]
    | SOME gFn =>
        List.map (fn (k, sub) => (SOME k, sub)) (groupRows (64, gFn, ds))

  fun cmpPairX ((x1 : real, _), (x2 : real, _)) : order =
    if x1 < x2 then LESS
    else if x1 > x2 then GREATER
    else if Real.isNan x1 then (if Real.isNan x2 then EQUAL else GREATER)
    else if Real.isNan x2 then LESS
    else EQUAL

  fun sortPairsByX (pts : (real * real) vector) : (real * real) vector =
    VectorSort.sort cmpPairX pts

  fun applyOptLabel (NONE, lay) = lay
    | applyOptLabel (SOME s, lay) = Plot.withLabel s lay

  fun scatterBy {x, y, colorBy, sizeBy} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (colorBy, ds)
    in
      mapi (fn (gi, (lblOpt, sub)) =>
        let
          val col = cycleColor gi
          val mk = cycleMarker gi
          val base =
            case sizeBy of
              SOME sFn =>
                Plot.bubble (Vector.map (fn r => (x r, y r, sFn r)) sub)
            | NONE =>
                Plot.withMarker (mk, 3.2) (Plot.scatter (Vector.map (fn r => (x r, y r)) sub))
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col base))
        end) groups
    end

  fun lineBy {x, y, groupBy} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      mapi (fn (gi, (lblOpt, sub)) =>
        let
          val col = cycleColor gi
          val pts = sortPairsByX (Vector.map (fn r => (x r, y r)) sub)
        in
          applyOptLabel (lblOpt, Plot.withColor col (Plot.line pts))
        end) groups
    end

  fun histogramBy {x, groupBy, bins, density} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
      val multi =
        case groups of
          _ :: _ :: _ => true
        | _ => false
    in
      mapi (fn (gi, (lblOpt, sub)) =>
        let
          val col = cycleColor gi
          val base = Plot.histogram {bins = bins, density = density} (Vector.map x sub)
          val styled = Plot.withFillColor col (Plot.withColor col base)
          val styled' = if multi then Plot.withOpacity 0.62 styled else styled
        in
          applyOptLabel (lblOpt, styled')
        end) groups
    end

  fun kdeBy {x, groupBy, bandwidth, filled} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      mapi (fn (gi, (lblOpt, sub)) =>
        let
          val col = cycleColor gi
          val base = Plot.kde {bandwidth = bandwidth, filled = filled} (Vector.map x sub)
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col base))
        end) groups
    end

  fun boxplotBy {group, y, notched} (ds : 'row dataset) : Plot.layer2d =
    let
      val groups = groupRows (64, group, ds)
    in
      Plot.boxplot {notched = notched} (List.map (fn (k, sub) => (k, Vector.map y sub)) groups)
    end

  fun violinBy {group, y, showBoxplot} (ds : 'row dataset) : Plot.layer2d =
    let
      val groups = groupRows (64, group, ds)
    in
      Plot.violin {showBoxplot = showBoxplot} (List.map (fn (k, sub) => (k, Vector.map y sub)) groups)
    end

  fun ridgelineBy {group, x, overlap} (ds : 'row dataset) : Plot.layer2d =
    let
      val groups = groupRows (64, group, ds)
    in
      Plot.ridgeline {overlap = overlap} (List.map (fn (k, sub) => (k, Vector.map x sub)) groups)
    end

  fun smoothOlsBy {x, y, groupBy, showCi95} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      mapi (fn (gi, (lblOpt, sub)) =>
        let
          val col = cycleColor gi
          val pts = Vector.map (fn r => (x r, y r)) sub
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col (Plot.smoothOls {showCi95 = showCi95} pts)))
        end) groups
    end

  fun smoothLoessBy {x, y, groupBy, span, showCi95} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      mapi (fn (gi, (lblOpt, sub)) =>
        let
          val col = cycleColor gi
          val pts = Vector.map (fn r => (x r, y r)) sub
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col (Plot.smoothLoess {span = span, degree = 1, showCi95 = showCi95} pts)))
        end) groups
    end

  (* ---- Small-Multiple Faceting Helpers ---- *)

  fun hasTitleNode (n : Draw.node) : bool =
    case n of
      Draw.Tagged {role, child, ...} => role = "title" orelse hasTitleNode child
    | Draw.Group ns => List.exists hasTitleNode ns
    | Draw.Transform (_, c) => hasTitleNode c
    | Draw.Clip {child, ...} => hasTitleNode child
    | Draw.Mask {child, ...} => hasTitleNode child
    | Draw.Opacity (_, c) => hasTitleNode c
    | Draw.Blend (_, c) => hasTitleNode c
    | Draw.DropShadow {child, ...} => hasTitleNode child
    | _ => false

  fun hasDrawPrimitive (n : Draw.node) : bool =
    case n of
      Draw.Empty => false
    | Draw.Fill {contours, ...} => List.exists (fn cs => not (List.null cs)) contours
    | Draw.Stroke {contours, ...} => List.exists (fn cs => not (List.null cs)) contours
    | Draw.FillAndStroke {contours, ...} => List.exists (fn cs => not (List.null cs)) contours
    | Draw.GlyphRun {glyphs, ...} => not (List.null glyphs)
    | Draw.Paragraph _ => true
    | Draw.Math _ => true
    | Draw.Raster _ => true
    | Draw.Tagged {child, ...} => hasDrawPrimitive child
    | Draw.Group ns => List.exists hasDrawPrimitive ns
    | Draw.Transform (_, c) => hasDrawPrimitive c
    | Draw.Clip {child, ...} => hasDrawPrimitive child
    | Draw.Mask {child, ...} => hasDrawPrimitive child
    | Draw.Opacity (_, c) => hasDrawPrimitive c
    | Draw.Blend (_, c) => hasDrawPrimitive c
    | Draw.DropShadow {child, ...} => hasDrawPrimitive child

  fun hasClippedData (n : Draw.node) : bool =
    case n of
      Draw.Clip {child, ...} => hasDrawPrimitive child
    | Draw.Tagged {child, ...} => hasClippedData child
    | Draw.Group ns => List.exists hasClippedData ns
    | Draw.Transform (_, c) => hasClippedData c
    | Draw.Mask {child, ...} => hasClippedData child
    | Draw.Opacity (_, c) => hasClippedData c
    | Draw.Blend (_, c) => hasClippedData c
    | Draw.DropShadow {child, ...} => hasClippedData child
    | _ => false

  fun finalizeFacets (freeScales : bool,
                      labeledPlots : (string * Plot.plot2d * bool) list) : Plot.figure list =
    let
      val book = FontBook.default ()
      val probed = List.map (fn (stripLbl, p, hasRows) =>
        let
          val cf = Plot.compile book (Plot.single p)
          val root = #root (#scene cf)
          val pTitled =
            if hasTitleNode root then p
            else Plot.withTitle stripLbl p
          val hasData = hasClippedData root
          val limsOpt =
            if Vector.length (#panels2d cf) > 0 then
              let val pv = Vector.sub (#panels2d cf, 0)
              in SOME (#xLim pv, #yLim pv) end
            else NONE
        in
          (pTitled, limsOpt, hasRows, hasData)
        end) labeledPlots
    in
      if freeScales then
        List.map (fn (p, _, _, _) => Plot.single p) probed
      else
        let
          fun mergeBy (pred : bool * bool -> bool) : ((real * real) * (real * real)) option =
            let
              val xMinR = ref (1.0 / 0.0)
              val xMaxR = ref (~1.0 / 0.0)
              val yMinR = ref (1.0 / 0.0)
              val yMaxR = ref (~1.0 / 0.0)
              val anyR = ref false
              val () = List.app (fn (_, limsOpt, hasRows, hasData) =>
                if not (pred (hasRows, hasData)) then ()
                else
                  case limsOpt of
                    NONE => ()
                  | SOME ((x0, x1), (y0, y1)) =>
                      if Real.isFinite x0 andalso Real.isFinite x1
                         andalso Real.isFinite y0 andalso Real.isFinite y1 then
                        let
                          val lx0 = Real.min (x0, x1)
                          val lx1 = Real.max (x0, x1)
                          val ly0 = Real.min (y0, y1)
                          val ly1 = Real.max (y0, y1)
                        in
                          if not (!anyR) then (
                            anyR := true;
                            xMinR := lx0; xMaxR := lx1;
                            yMinR := ly0; yMaxR := ly1
                          ) else (
                            if lx0 < !xMinR then xMinR := lx0 else ();
                            if lx1 > !xMaxR then xMaxR := lx1 else ();
                            if ly0 < !yMinR then yMinR := ly0 else ();
                            if ly1 > !yMaxR then yMaxR := ly1 else ()
                          )
                        end
                      else ()) probed
            in
              if !anyR then SOME ((!xMinR, !xMaxR), (!yMinR, !yMaxR)) else NONE
            end

          val mergedOpt =
            case mergeBy (fn (hasRows, hasData) => hasRows andalso hasData) of
              SOME lims => SOME lims
            | NONE =>
                (case mergeBy (fn (_, hasData) => hasData) of
                   SOME lims => SOME lims
                 | NONE => mergeBy (fn _ => true))
        in
          case mergedOpt of
            SOME (gx, gy) =>
              List.map (fn (p, _, _, _) => Plot.single (Plot.withXLim gx (Plot.withYLim gy p))) probed
          | NONE =>
              List.map (fn (p, _, _, _) => Plot.single p) probed
        end
    end

  fun facetWrap {by, cols, freeScales}
                (mkPlot : string * 'row dataset -> Plot.plot2d)
                (ds : 'row dataset) : Plot.figure =
    let
      val groups = groupRows (maxFacetsWrap, by, ds)
    in
      if List.null groups then Plot.single (Plot.plot2d [])
      else
        let
          val n = List.length groups
          val cN = Int.max (1, Int.min (8, Int.min (cols, n)))
          val rN = (n + cN - 1) div cN
          val cellW = Real.max (160.0, Real.min (280.0, 680.0 / Real.fromInt cN))
          val cellH = Real.max (130.0, cellW * 0.72)
          val labeled = List.map (fn (k, sub) =>
            (k, Plot.withSizePt (cellW, cellH) (mkPlot (k, sub)), Vector.length sub > 0)) groups
          val figs = finalizeFacets (freeScales, labeled)
        in
          Plot.grid {rows = rN, cols = cN, gapPt = 8.0} figs
        end
    end

  fun facetGrid {rowBy, colBy, freeScales}
                (mkPlot : string * string * 'row dataset -> Plot.plot2d)
                (ds : 'row dataset) : Plot.figure =
    let
      val nTotal = Vector.length ds
      val rowKeysRev = ref ([] : string list)
      val colKeysRev = ref ([] : string list)
      val rowIdxMap = ref (StringMap.empty : int StringMap.map)
      val colIdxMap = ref (StringMap.empty : int StringMap.map)
      val nRowR = ref 0
      val nColR = ref 0
      val buckets = Array.array (maxFacetGridDim * maxFacetGridDim, [] : 'row list)

      fun indexRows (i : int) : unit =
        if i >= nTotal then ()
        else
          let
            val r = Vector.sub (ds, i)
            val rk = rowBy r
            val ck = colBy r
            val rIdxOpt =
              case StringMap.find (!rowIdxMap, rk) of
                SOME idx => SOME idx
              | NONE =>
                  let val idx = !nRowR
                  in
                    if idx < maxFacetGridDim then (
                      nRowR := idx + 1;
                      rowKeysRev := rk :: !rowKeysRev;
                      rowIdxMap := StringMap.insert (!rowIdxMap, rk, idx);
                      SOME idx
                    ) else NONE
                  end
            val cIdxOpt =
              case StringMap.find (!colIdxMap, ck) of
                SOME idx => SOME idx
              | NONE =>
                  let val idx = !nColR
                  in
                    if idx < maxFacetGridDim then (
                      nColR := idx + 1;
                      colKeysRev := ck :: !colKeysRev;
                      colIdxMap := StringMap.insert (!colIdxMap, ck, idx);
                      SOME idx
                    ) else NONE
                  end
          in
            (case (rIdxOpt, cIdxOpt) of
               (SOME ri, SOME ci) =>
                 let val slot = ri * maxFacetGridDim + ci
                 in Array.update (buckets, slot, r :: Array.sub (buckets, slot)) end
             | _ => ());
            indexRows (i + 1)
          end

      val () = indexRows 0
      val rowKeys = List.rev (!rowKeysRev)
      val colKeys = List.rev (!colKeysRev)
      val nR = !nRowR
      val nC = !nColR
    in
      if nR = 0 orelse nC = 0 then Plot.single (Plot.plot2d [])
      else
        let
          val cellW = Real.max (150.0, Real.min (260.0, 680.0 / Real.fromInt nC))
          val cellH = Real.max (125.0, cellW * 0.74)
          val labeled = List.concat (mapi (fn (ri, rk) =>
            mapi (fn (ci, ck) =>
              let
                val rowsList = List.rev (Array.sub (buckets, ri * maxFacetGridDim + ci))
                val sub = Vector.fromList rowsList
                val strip = rk ^ " | " ^ ck
              in
                (strip, Plot.withSizePt (cellW, cellH) (mkPlot (rk, ck, sub)), Vector.length sub > 0)
              end) colKeys) rowKeys)
          val figs = finalizeFacets (freeScales, labeled)
        in
          Plot.grid {rows = nR, cols = nC, gapPt = 8.0} figs
        end
    end
end
