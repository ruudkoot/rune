(* Publication-grade sparse matrix and solver `Plot.figure` builders over
   `lib/plot` and `lib/viz`: sparsity spy plots, ordering fill-in comparisons,
   elimination trees, Krylov convergence traces, spectra, and AMG hierarchies.

   Implements: SPARSE_PLOT *)
structure SparsePlot :> SPARSE_PLOT =
struct
  structure M = SparseMat
  structure O = SparseOrder
  structure P = SparsePrecond
  structure T = Tensor

  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : SparsePlotTheme.t
  }

  val defaultOpts : plot_opts = {
    title = NONE,
    xLabel = NONE,
    yLabel = NONE,
    widthPt = 432.0,
    heightPt = 288.0,
    theme = SparsePlotTheme.publication
  }

  val nan : real = 0.0 / 0.0

  fun paletteColor (th : SparsePlotTheme.t, idx : int) : Color.t =
    let
      val pal = #palette th
      val n = Vector.length pal
    in
      if n = 0 then Color.black
      else Vector.sub (pal, idx mod n)
    end

  fun applyCommon2d (opts : plot_opts) (xDef : string, yDef : string) (p0 : Plot.plot2d) : Plot.plot2d =
    let
      val th = #plotTheme (#theme opts)
      val p1 = Plot.withTheme th p0
      val p2 = Plot.withSizePt (Real.max (60.0, #widthPt opts), Real.max (60.0, #heightPt opts)) p1
      val p3 =
        case #title opts of
          SOME t => Plot.withTitle t p2
        | NONE => p2
      val p4 = Plot.withXLabel (Option.getOpt (#xLabel opts, xDef)) p3
      val p5 = Plot.withYLabel (Option.getOpt (#yLabel opts, yDef)) p4
    in
      p5
    end

  (* ---- 1. spyPlot ---- *)

  fun spyPanel2d (opts : plot_opts) {bins : int option} (a : 'a M.t) : Plot.plot2d =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val nz = M.nnz a
      val th = #theme opts
      val maxDim = Int.max (nrows, ncols)
      val useScatter =
        (not (Option.isSome bins)) andalso maxDim <= 2000 andalso nz <= 50000
    in
      if nrows = 0 orelse ncols = 0 then
        applyCommon2d opts ("Column", "Row") (Plot.plot2d [])
      else if useScatter then
        let
          val coo = M.toCoo a
          val rVec = M.cooRows coo
          val cVec = M.cooCols coo
          val pts = Vector.tabulate (Vector.length rVec, fn i =>
            (Real.fromInt (Vector.sub (cVec, i)), Real.fromInt (Vector.sub (rVec, i))))
          val rad =
            if maxDim <= 32 then 3.2
            else if maxDim <= 128 then 2.0
            else if maxDim <= 512 then 1.2
            else 0.8
          val layer =
            Plot.withColor (#spyColor th)
              (Plot.withMarker (Plot.MarkerSquare, rad) (Plot.scatter pts))
          val aspectOk =
            Real.fromInt (Int.max (nrows, ncols)) / Real.fromInt (Int.max (1, Int.min (nrows, ncols))) <= 6.0
          val p0 =
            Plot.withYScale (VizScale.Reverse VizScale.Linear)
              (Plot.withXLim (~0.5, Real.fromInt ncols - 0.5)
                (Plot.withYLim (~0.5, Real.fromInt nrows - 0.5)
                  (Plot.withAspectEqual aspectOk
                    (Plot.plot2d [layer]))))
        in
          applyCommon2d opts ("Column (0.." ^ Int.toString (ncols - 1) ^ ")",
                              "Row (0.." ^ Int.toString (nrows - 1) ^ ")") p0
        end
      else
        let
          val reqBins =
            case bins of
              SOME b => Int.max (1, Int.min (128, b))
            | NONE => 64
          val bh = Int.min (nrows, reqBins)
          val bw = Int.min (ncols, reqBins)
          val counts = Array.array (bh * bw, 0)
          val coo = M.toCoo a
          val rVec = M.cooRows coo
          val cVec = M.cooCols coo
          val nCoo = Vector.length rVec
          val nrInf = IntInf.fromInt nrows
          val ncInf = IntInf.fromInt ncols
          val bhInf = IntInf.fromInt bh
          val bwInf = IntInf.fromInt bw
          fun binRow r = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt r, bhInf), nrInf))
          fun binCol c = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt c, bwInf), ncInf))
          fun fill i =
            if i >= nCoo then ()
            else
              let
                val br = Int.min (bh - 1, binRow (Vector.sub (rVec, i)))
                val bc = Int.min (bw - 1, binCol (Vector.sub (cVec, i)))
                val idx = br * bw + bc
              in
                Array.update (counts, idx, Array.sub (counts, idx) + 1);
                fill (i + 1)
              end
          val () = fill 0
          val mat = Vector.tabulate (bh, fn r =>
            Vector.tabulate (bw, fn c => Real.fromInt (Array.sub (counts, r * bw + c))))
          val xLabs = Vector.tabulate (bw, fn _ => "")
          val yLabs = Vector.tabulate (bh, fn _ => "")
          fun makeTicks (nBins : int, dimLen : int) : VizScale.tick list =
            let
              val k = Int.min (5, nBins)
            in
              if k <= 1 then [{value = 0.0, label = "0", major = true}]
              else
                List.tabulate (k, fn i =>
                  let
                    val bPos = Real.fromInt (i * (nBins - 1)) / Real.fromInt (k - 1)
                    val idxVal = (i * (dimLen - 1)) div (k - 1)
                  in
                    {value = bPos, label = Int.toString idxVal, major = true}
                  end)
            end
          val layer =
            Plot.withColormap (#densityCmap th)
              (Plot.heatmap {xLabels = xLabs, yLabels = yLabs, annotate = false} mat)
          val p0 =
            Plot.withYScale (VizScale.Reverse VizScale.Linear)
              (Plot.withXTicks (SOME (makeTicks (bw, ncols)))
                (Plot.withYTicks (SOME (makeTicks (bh, nrows)))
                  (Plot.plot2d [layer])))
        in
          applyCommon2d opts ("Column", "Row") p0
        end
    end

  fun spyPlot (opts : plot_opts) (cfg : {bins : int option}) (a : 'a M.t) : Plot.figure =
    Plot.single (spyPanel2d opts cfg a)

  (* ---- 2. orderingComparePlot ---- *)

  fun orderingComparePlot (opts : plot_opts)
                          {orderings : (string * O.ordering) list, showCholFill : bool}
                          (a : 'a M.t) : Plot.figure =
    if List.null orderings then
      Plot.single (applyCommon2d opts ("Column", "Row") (Plot.plot2d []))
    else
      let
        val nOrd = List.length orderings
        val isSq = M.rows a = M.cols a
        val colsG = Int.min (3, nOrd)
        val rowsG = (nOrd + colsG - 1) div colsG
        val subW = Real.max (140.0, (#widthPt opts - Real.fromInt (colsG - 1) * 10.0) / Real.fromInt colsG)
        val subH = Real.max (140.0, (#heightPt opts - Real.fromInt (rowsG - 1) * 10.0) / Real.fromInt rowsG)

        fun buildPanel (label : string, ord : O.ordering) : Plot.figure =
          let
            val p = O.computeOrder ord a
            val aPerm =
              if isSq then M.permute {rowPerm = SOME p, colPerm = SOME p} a
              else M.permute {rowPerm = NONE, colPerm = SOME p} a
            val panelTitle =
              if showCholFill andalso isSq then
                let
                  val sym = O.symbolicCholesky ord a
                  val nnzL = #nnzL sym
                in
                  label ^ " (nnz=" ^ Int.toString (M.nnz aPerm) ^ ", nnzL=" ^ Int.toString nnzL ^ ")"
                end
              else
                label ^ " (nnz=" ^ Int.toString (M.nnz aPerm) ^ ")"
            val pOpts : plot_opts = {
              title = SOME panelTitle,
              xLabel = #xLabel opts,
              yLabel = #yLabel opts,
              widthPt = subW,
              heightPt = subH,
              theme = #theme opts
            }
          in
            Plot.single (spyPanel2d pOpts {bins = NONE} aPerm)
          end

        val figs = List.map buildPanel orderings
        val combined =
          if rowsG = 1 then Plot.row 10.0 figs
          else Plot.grid {rows = rowsG, cols = colsG, gapPt = 10.0} figs
      in
        case #title opts of
          SOME t => VizFigure.withTitle t combined
        | NONE => combined
      end

  (* ---- 3. eliminationTreePlot ---- *)

  fun eliminationTreePlot (opts : plot_opts)
                          {parent : int vector, colCounts : int vector option} : Plot.figure =
    let
      val n = Vector.length parent
      val th = #theme opts
    in
      if n = 0 then
        Plot.single (applyCommon2d opts ("Postorder position", "Tree depth") (Plot.plot2d []))
      else
        let
          val children = Array.array (n, ([] : int list))
          val roots = ref ([] : int list)
          fun collect i =
            if i >= n then ()
            else
              let val p = Vector.sub (parent, i)
              in
                if p < 0 orelse p >= n orelse p = i then roots := i :: !roots
                else Array.update (children, p, i :: Array.sub (children, p));
                collect (i + 1)
              end
          val () = collect 0
          val xPos = Array.array (n, 0.0)
          val depthArr = Array.array (n, 0)
          val leafCursor = ref 0
          val maxDepth = ref 0

          fun layoutDfs (u : int, d : int) : real =
            let
              val () = Array.update (depthArr, u, d)
              val () = if d > !maxDepth then maxDepth := d else ()
              val ch = List.rev (Array.sub (children, u))
            in
              case ch of
                [] =>
                  let
                    val x = Real.fromInt (!leafCursor)
                  in
                    leafCursor := !leafCursor + 1;
                    Array.update (xPos, u, x);
                    x
                  end
              | _ =>
                  let
                    val xs = List.map (fn v => layoutDfs (v, d + 1)) ch
                    val sumX = List.foldl Real.+ 0.0 xs
                    val avgX = sumX / Real.fromInt (List.length xs)
                  in
                    Array.update (xPos, u, avgX);
                    avgX
                  end
            end
          val () = List.app (fn r => ignore (layoutDfs (r, 0))) (List.rev (!roots))

          (* Build edge segments separated by (nan, nan) *)
          fun buildEdges (i, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let val p = Vector.sub (parent, i)
              in
                if p < 0 orelse p >= n orelse p = i then buildEdges (i + 1, acc)
                else
                  let
                    val x0 = Array.sub (xPos, i)
                    val y0 = Real.fromInt (Array.sub (depthArr, i))
                    val x1 = Array.sub (xPos, p)
                    val y1 = Real.fromInt (Array.sub (depthArr, p))
                  in
                    buildEdges (i + 1, (nan, nan) :: (x1, y1) :: (x0, y0) :: acc)
                  end
              end
          val edgePts = buildEdges (0, [])
          val edgeLayer =
            Plot.withColor (Color.withAlpha 0.65 (#foreground (#base (#plotTheme th))))
              (Plot.withLineWidth 1.0 (Plot.line edgePts))

          val nodeLayer =
            case colCounts of
              SOME cc =>
                if Vector.length cc = n then
                  let
                    val pts = Vector.tabulate (n, fn i =>
                      (Array.sub (xPos, i),
                       Real.fromInt (Array.sub (depthArr, i)),
                       Real.fromInt (Int.max (1, Vector.sub (cc, i)))))
                  in
                    Plot.withLabel "Column count"
                      (Plot.withColor (#fillColor th) (Plot.bubble pts))
                  end
                else
                  let
                    val pts = Vector.tabulate (n, fn i =>
                      (Array.sub (xPos, i), Real.fromInt (Array.sub (depthArr, i))))
                  in
                    Plot.withColor (#spyColor th)
                      (Plot.withMarker (Plot.MarkerCircle, 3.0) (Plot.scatter pts))
                  end
            | NONE =>
                let
                  val pts = Vector.tabulate (n, fn i =>
                    (Array.sub (xPos, i), Real.fromInt (Array.sub (depthArr, i))))
                in
                  Plot.withColor (#spyColor th)
                    (Plot.withMarker (Plot.MarkerCircle, 3.0) (Plot.scatter pts))
                end

          val p0 =
            Plot.withYScale (VizScale.Reverse VizScale.Linear)
              (Plot.withYLim (~0.5, Real.fromInt (!maxDepth) + 0.5)
                (Plot.plot2d [edgeLayer, nodeLayer]))
        in
          Plot.single (applyCommon2d opts ("Elimination tree layout", "Depth from root") p0)
        end
    end

  (* ---- 4. krylovConvergencePlot ---- *)

  fun krylovConvergencePlot (opts : plot_opts)
                            {curves : {label : string, history : real vector} list} : Plot.figure =
    let
      val th = #theme opts
      val layers =
        List.tabulate (List.length curves, fn idx =>
          let
            val {label, history} = List.nth (curves, idx)
            val col = paletteColor (th, idx)
            val pts = Vector.tabulate (Vector.length history, fn k =>
              let
                val v = Vector.sub (history, k)
                val safeV =
                  if Real.isFinite v then Real.max (1.0e~16, Real.abs v)
                  else nan
              in
                (Real.fromInt k, safeV)
              end)
          in
            Plot.withLabel label
              (Plot.withColor col
                (Plot.withLineWidth 1.7 (Plot.line pts)))
          end)
      val p0 =
        Plot.withYScale VizScale.Log10
          (Plot.withLegend Plot.LegendTopRight (Plot.plot2d layers))
    in
      Plot.single (applyCommon2d opts ("Iteration", "Residual norm") p0)
    end

  (* ---- 5. spectrumPlot ---- *)

  fun spectrumPlot (opts : plot_opts)
                   {eigenvalues : T.c128 option, singularValues : T.f64 option} : Plot.figure =
    let
      val th = #theme opts
      fun mkEigPanel (ev : T.c128) (wPt : real, hPt : real) : Plot.figure =
        let
          val flat = T.toVector (T.contiguous ev)
          val pts = Vector.map (fn {re, im} => (re, im)) flat
          val refCol = Color.withAlpha 0.45 (#mutedForeground (#base (#plotTheme th)))
          val layers = [
            Plot.withColor refCol (Plot.withDash [3.0, 3.0] (Plot.hline 0.0)),
            Plot.withColor refCol (Plot.withDash [3.0, 3.0] (Plot.vline 0.0)),
            Plot.withLabel "Eigenvalues"
              (Plot.withColor (#spectrumColor th)
                (Plot.withMarker (Plot.MarkerCircle, 3.2) (Plot.scatter pts)))
          ]
          val subOpts : plot_opts = {
            title = if Option.isSome singularValues then SOME "Eigenvalue spectrum" else #title opts,
            xLabel = #xLabel opts,
            yLabel = #yLabel opts,
            widthPt = wPt,
            heightPt = hPt,
            theme = th
          }
        in
          Plot.single (applyCommon2d subOpts ("Re(lambda)", "Im(lambda)")
            (Plot.withAspectEqual true (Plot.plot2d layers)))
        end

      fun mkSvPanel (sv : T.f64) (wPt : real, hPt : real) : Plot.figure =
        let
          val rv = T.toRealVector (T.contiguous sv)
          val pts = Vector.tabulate (RealVector.length rv, fn i =>
            let val v = RealVector.sub (rv, i)
            in (Real.fromInt i, if Real.isFinite v then Real.max (1.0e~16, Real.abs v) else nan) end)
          val layer =
            Plot.withLabel "Singular values"
              (Plot.withColor (#highlightColor th)
                (Plot.withMarker (Plot.MarkerCircle, 2.8)
                  (Plot.withLineWidth 1.5 (Plot.line pts))))
          val subOpts : plot_opts = {
            title = if Option.isSome eigenvalues then SOME "Singular value decay" else #title opts,
            xLabel = if Option.isSome eigenvalues then NONE else #xLabel opts,
            yLabel = if Option.isSome eigenvalues then NONE else #yLabel opts,
            widthPt = wPt,
            heightPt = hPt,
            theme = th
          }
        in
          Plot.single (applyCommon2d subOpts ("Index", "Singular value")
            (Plot.withYScale VizScale.Log10 (Plot.plot2d [layer])))
        end
    in
      case (eigenvalues, singularValues) of
        (SOME ev, SOME sv) =>
          let
            val wSub = Real.max (160.0, (#widthPt opts - 12.0) * 0.5)
            val combined = Plot.row 12.0 [mkEigPanel ev (wSub, #heightPt opts),
                                          mkSvPanel sv (wSub, #heightPt opts)]
          in
            case #title opts of
              SOME t => VizFigure.withTitle t combined
            | NONE => combined
          end
      | (SOME ev, NONE) => mkEigPanel ev (#widthPt opts, #heightPt opts)
      | (NONE, SOME sv) => mkSvPanel sv (#widthPt opts, #heightPt opts)
      | (NONE, NONE) => Plot.single (applyCommon2d opts ("x", "y") (Plot.plot2d []))
    end

  (* ---- 6. amgHierarchyPlot ---- *)

  fun fmt2 (x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME 2)) x)

  fun amgHierarchyPlot (opts : plot_opts) (h : 'a P.amg_hierarchy) : Plot.figure =
    let
      val th = #theme opts
      val sizes = P.amgLevelSizes h
      val gc = P.gridComplexity h
      val oc = P.operatorComplexity h
      val nLev = List.length sizes
      val rowPts = Vector.tabulate (nLev, fn i =>
        (Real.fromInt i, Real.fromInt (Int.max (1, #rows (List.nth (sizes, i))))))
      val nnzPts = Vector.tabulate (nLev, fn i =>
        (Real.fromInt i, Real.fromInt (Int.max (1, #nnz (List.nth (sizes, i))))))
      val lRows =
        Plot.withLabel "Unknowns (rows)"
          (Plot.withColor (paletteColor (th, 0))
            (Plot.withMarker (Plot.MarkerCircle, 3.2)
              (Plot.withLineWidth 1.8 (Plot.line rowPts))))
      val lNnz =
        Plot.withLabel "Nonzeros (nnz)"
          (Plot.withColor (paletteColor (th, 1))
            (Plot.withMarker (Plot.MarkerSquare, 3.2)
              (Plot.withLineWidth 1.8 (Plot.line nnzPts))))
      val ticks = List.tabulate (nLev, fn i =>
        {value = Real.fromInt i, label = "L" ^ Int.toString i, major = true})
      val subText = "grid complexity = " ^ fmt2 gc ^ ", operator complexity = " ^ fmt2 oc
      val p0 =
        Plot.withSubtitle subText
          (Plot.withYScale VizScale.Log10
            (Plot.withXTicks (SOME ticks)
              (Plot.withLegend Plot.LegendTopRight
                (Plot.plot2d [lRows, lNnz]))))
    in
      Plot.single (applyCommon2d opts ("AMG level", "Count") p0)
    end
end
