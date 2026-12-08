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

  (* Stable first-seen grouping of rows by string key, bounded by maxGroups. *)
  fun groupRows (maxGroups : int, keyFn : 'row -> string, ds : 'row dataset)
                : (string * 'row dataset) list =
    let
      val n = Vector.length ds
      val keysRev = ref ([] : string list)
      val buckets = ref ([] : (string * 'row list ref) list)
      val countR = ref 0

      fun findBucket (_, []) = NONE
        | findBucket (k, (bk, br) :: rest) =
            if bk = k then SOME br else findBucket (k, rest)

      fun addRow i =
        if i >= n then ()
        else
          let
            val row = Vector.sub (ds, i)
            val k = keyFn row
          in
            case findBucket (k, !buckets) of
              SOME br => br := row :: !br
            | NONE =>
                if !countR < maxGroups then (
                  countR := !countR + 1;
                  keysRev := k :: !keysRev;
                  buckets := (k, ref [row]) :: !buckets
                ) else ();
            addRow (i + 1)
          end

      val () = addRow 0
    in
      List.map (fn k =>
        case findBucket (k, !buckets) of
          SOME br => (k, Vector.fromList (List.rev (!br)))
        | NONE => (k, Vector.fromList [])) (List.rev (!keysRev))
    end

  fun partitionOpt (groupByOpt : ('row -> string) option, ds : 'row dataset)
                   : (string option * 'row dataset) list =
    case groupByOpt of
      NONE => [(NONE, ds)]
    | SOME gFn =>
        List.map (fn (k, sub) => (SOME k, sub)) (groupRows (64, gFn, ds))

  fun sortPairsByX (pts : (real * real) vector) : (real * real) vector =
    let
      val arr = Array.tabulate (Vector.length pts, fn i => Vector.sub (pts, i))
      val n = Array.length arr
      fun ins i =
        if i >= n then ()
        else
          let
            val cur = Array.sub (arr, i)
            val cx = #1 cur
            fun shift j =
              if j > 0 andalso #1 (Array.sub (arr, j - 1)) > cx then (
                Array.update (arr, j, Array.sub (arr, j - 1));
                shift (j - 1)
              ) else Array.update (arr, j, cur)
          in shift i; ins (i + 1) end
    in
      ins 1;
      Array.vector arr
    end

  fun applyOptLabel (NONE, lay) = lay
    | applyOptLabel (SOME s, lay) = Plot.withLabel s lay

  fun scatterBy {x, y, colorBy, sizeBy} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (colorBy, ds)
    in
      List.tabulate (List.length groups, fn gi =>
        let
          val (lblOpt, sub) = List.nth (groups, gi)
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
        end)
    end

  fun lineBy {x, y, groupBy} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      List.tabulate (List.length groups, fn gi =>
        let
          val (lblOpt, sub) = List.nth (groups, gi)
          val col = cycleColor gi
          val pts = sortPairsByX (Vector.map (fn r => (x r, y r)) sub)
        in
          applyOptLabel (lblOpt, Plot.withColor col (Plot.line pts))
        end)
    end

  fun histogramBy {x, groupBy, bins, density} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
      val multi = List.length groups > 1
    in
      List.tabulate (List.length groups, fn gi =>
        let
          val (lblOpt, sub) = List.nth (groups, gi)
          val col = cycleColor gi
          val base = Plot.histogram {bins = bins, density = density} (Vector.map x sub)
          val styled = Plot.withFillColor col (Plot.withColor col base)
          val styled' = if multi then Plot.withOpacity 0.62 styled else styled
        in
          applyOptLabel (lblOpt, styled')
        end)
    end

  fun kdeBy {x, groupBy, bandwidth, filled} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      List.tabulate (List.length groups, fn gi =>
        let
          val (lblOpt, sub) = List.nth (groups, gi)
          val col = cycleColor gi
          val base = Plot.kde {bandwidth = bandwidth, filled = filled} (Vector.map x sub)
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col base))
        end)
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
      List.tabulate (List.length groups, fn gi =>
        let
          val (lblOpt, sub) = List.nth (groups, gi)
          val col = cycleColor gi
          val pts = Vector.map (fn r => (x r, y r)) sub
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col (Plot.smoothOls {showCi95 = showCi95} pts)))
        end)
    end

  fun smoothLoessBy {x, y, groupBy, span, showCi95} (ds : 'row dataset) : Plot.layer2d list =
    let
      val groups = partitionOpt (groupBy, ds)
    in
      List.tabulate (List.length groups, fn gi =>
        let
          val (lblOpt, sub) = List.nth (groups, gi)
          val col = cycleColor gi
          val pts = Vector.map (fn r => (x r, y r)) sub
        in
          applyOptLabel (lblOpt, Plot.withFillColor col (Plot.withColor col (Plot.smoothLoess {span = span, degree = 1, showCi95 = showCi95} pts)))
        end)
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
    | _ => false

  fun finalizeFacets (freeScales : bool,
                      labeledPlots : (string * Plot.plot2d) list) : Plot.figure list =
    let
      val book = FontBook.default ()
      val probed = List.map (fn (stripLbl, p) =>
        let
          val cf = Plot.compile book (Plot.single p)
          val pTitled =
            if hasTitleNode (#root (#scene cf)) then p
            else Plot.withTitle stripLbl p
          val limsOpt =
            if Vector.length (#panels2d cf) > 0 then
              let val pv = Vector.sub (#panels2d cf, 0)
              in SOME (#xLim pv, #yLim pv) end
            else NONE
        in
          (pTitled, limsOpt)
        end) labeledPlots
    in
      if freeScales then
        List.map (fn (p, _) => Plot.single p) probed
      else
        let
          val xMinR = ref (1.0 / 0.0)
          val xMaxR = ref (~1.0 / 0.0)
          val yMinR = ref (1.0 / 0.0)
          val yMaxR = ref (~1.0 / 0.0)
          val anyR = ref false
          val () = List.app (fn (_, limsOpt) =>
            case limsOpt of
              NONE => ()
            | SOME ((x0, x1), (y0, y1)) =>
                if Real.isFinite x0 andalso Real.isFinite x1
                   andalso Real.isFinite y0 andalso Real.isFinite y1 then (
                  if not (!anyR) then (
                    anyR := true;
                    xMinR := x0; xMaxR := x1;
                    yMinR := y0; yMaxR := y1
                  ) else (
                    if x0 < !xMinR then xMinR := x0 else ();
                    if x1 > !xMaxR then xMaxR := x1 else ();
                    if y0 < !yMinR then yMinR := y0 else ();
                    if y1 > !yMaxR then yMaxR := y1 else ()
                  )
                ) else ()) probed
        in
          if !anyR then
            let
              val gx = (!xMinR, !xMaxR)
              val gy = (!yMinR, !yMaxR)
            in
              List.map (fn (p, _) => Plot.single (Plot.withXLim gx (Plot.withYLim gy p))) probed
            end
          else
            List.map (fn (p, _) => Plot.single p) probed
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
            (k, Plot.withSizePt (cellW, cellH) (mkPlot (k, sub)))) groups
          val figs = finalizeFacets (freeScales, labeled)
        in
          Plot.grid {rows = rN, cols = cN, gapPt = 8.0} figs
        end
    end

  fun facetGrid {rowBy, colBy, freeScales}
                (mkPlot : string * string * 'row dataset -> Plot.plot2d)
                (ds : 'row dataset) : Plot.figure =
    let
      val rowKeys = List.map #1 (groupRows (maxFacetGridDim, rowBy, ds))
      val colKeys = List.map #1 (groupRows (maxFacetGridDim, colBy, ds))
      val nR = List.length rowKeys
      val nC = List.length colKeys
    in
      if nR = 0 orelse nC = 0 then Plot.single (Plot.plot2d [])
      else
        let
          val cellW = Real.max (150.0, Real.min (260.0, 680.0 / Real.fromInt nC))
          val cellH = Real.max (125.0, cellW * 0.74)
          val nTotal = Vector.length ds
          fun filterCell (rk, ck) : 'row dataset =
            let
              fun collect (i, acc) =
                if i >= nTotal then Vector.fromList (List.rev acc)
                else
                  let val r = Vector.sub (ds, i)
                  in
                    if rowBy r = rk andalso colBy r = ck then collect (i + 1, r :: acc)
                    else collect (i + 1, acc)
                  end
            in collect (0, []) end
          val labeled = List.concat (List.map (fn rk =>
            List.map (fn ck =>
              let
                val sub = filterCell (rk, ck)
                val strip = rk ^ " | " ^ ck
              in
                (strip, Plot.withSizePt (cellW, cellH) (mkPlot (rk, ck, sub)))
              end) colKeys) rowKeys)
          val figs = finalizeFacets (freeScales, labeled)
        in
          Plot.grid {rows = nR, cols = nC, gapPt = 8.0} figs
        end
    end
end
