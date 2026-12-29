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

  fun safeSize (fallback : real, x : real) : real =
    if Real.isFinite x then Real.max (60.0, x) else fallback

  fun applyCommon2d (opts : plot_opts) (xDef : string, yDef : string) (p0 : Plot.plot2d) : Plot.plot2d =
    let
      val th = #plotTheme (#theme opts)
      val p1 = Plot.withTheme th p0
      val p2 = Plot.withSizePt (safeSize (432.0, #widthPt opts), safeSize (288.0, #heightPt opts)) p1
      val p3 =
        case #title opts of
          SOME t => Plot.withTitle t p2
        | NONE => p2
      val p4 = Plot.withXLabel (Option.getOpt (#xLabel opts, xDef)) p3
      val p5 = Plot.withYLabel (Option.getOpt (#yLabel opts, yDef)) p4
    in
      p5
    end

  fun forEachCoord (a : 'a M.t, visit : int * int -> unit) : unit =
    case M.format a of
      M.Coo =>
        let
          val rVec = M.cooRows a
          val cVec = M.cooCols a
          val n = Vector.length rVec
          fun lp (i : int) : unit =
            if i >= n then ()
            else (visit (Vector.sub (rVec, i), Vector.sub (cVec, i)); lp (i + 1))
        in
          lp 0
        end
    | M.Csr =>
        let
          val nrows = M.rows a
          val rp = M.rowPtr a
          val ci = M.colIdx a
          fun lpR (r : int) : unit =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun lpK (k : int) : unit =
                  if k >= e then ()
                  else (visit (r, Vector.sub (ci, k)); lpK (k + 1))
              in
                lpK s;
                lpR (r + 1)
              end
        in
          lpR 0
        end
    | M.Csc =>
        let
          val ncols = M.cols a
          val cp = M.colPtr a
          val ri = M.rowIdx a
          fun lpC (c : int) : unit =
            if c >= ncols then ()
            else
              let
                val s = Vector.sub (cp, c)
                val e = Vector.sub (cp, c + 1)
                fun lpK (k : int) : unit =
                  if k >= e then ()
                  else (visit (Vector.sub (ri, k), c); lpK (k + 1))
              in
                lpK s;
                lpC (c + 1)
              end
        in
          lpC 0
        end
    | _ =>
        let
          val coo = M.toCoo a
          val rVec = M.cooRows coo
          val cVec = M.cooCols coo
          val n = Vector.length rVec
          fun lp (i : int) : unit =
            if i >= n then ()
            else (visit (Vector.sub (rVec, i), Vector.sub (cVec, i)); lp (i + 1))
        in
          lp 0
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
      if nrows <= 0 orelse ncols <= 0 then
        applyCommon2d opts ("Column", "Row") (Plot.plot2d [])
      else if useScatter then
        let
          val ptsRev = ref ([] : (real * real) list)
          val () = forEachCoord (a, fn (r, c) =>
            ptsRev := (Real.fromInt c, Real.fromInt r) :: !ptsRev)
          val pts = Vector.fromList (List.rev (!ptsRev))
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
          val nrInf = IntInf.fromInt nrows
          val ncInf = IntInf.fromInt ncols
          val bhInf = IntInf.fromInt bh
          val bwInf = IntInf.fromInt bw
          fun binRow (r : int) : int =
            Int.max (0, Int.min (bh - 1,
              IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt r, bhInf), nrInf))))
          fun binCol (c : int) : int =
            Int.max (0, Int.min (bw - 1,
              IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt c, bwInf), ncInf))))
          val () = forEachCoord (a, fn (r, c) =>
            let
              val br = binRow r
              val bc = binCol c
              val idx = br * bw + bc
            in
              Array.update (counts, idx, Array.sub (counts, idx) + 1)
            end)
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
                let
                  val km1Inf = IntInf.fromInt (k - 1)
                  val dimM1Inf = IntInf.fromInt (Int.max (0, dimLen - 1))
                in
                  List.tabulate (k, fn i =>
                    let
                      val bPos = Real.fromInt (i * (nBins - 1)) / Real.fromInt (k - 1)
                      val idxValInf = IntInf.div (IntInf.* (IntInf.fromInt i, dimM1Inf), km1Inf)
                    in
                      {value = bPos, label = IntInf.toString idxValInf, major = true}
                    end)
                end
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
        val nrows = M.rows a
        val ncols = M.cols a
        val isSq = nrows = ncols
        val colsG = Int.min (3, nOrd)
        val rowsG = (nOrd + colsG - 1) div colsG
        val wTot = safeSize (432.0, #widthPt opts)
        val hTot = safeSize (288.0, #heightPt opts)
        val subW = Real.max (140.0, (wTot - Real.fromInt (colsG - 1) * 10.0) / Real.fromInt colsG)
        val subH = Real.max (140.0, (hTot - Real.fromInt (rowsG - 1) * 10.0) / Real.fromInt rowsG)

        fun buildPanel (label : string, ord : O.ordering) : Plot.figure =
          let
            val (aPerm, nnzLOpt) =
              if nrows = 0 orelse ncols = 0 then
                (a, if showCholFill andalso isSq then SOME 0 else NONE)
              else if showCholFill andalso isSq then
                let
                  val sym = O.symbolicCholesky ord a
                  val p = #perm sym
                in
                  (M.permute {rowPerm = SOME p, colPerm = SOME p} a, SOME (#nnzL sym))
                end
              else
                let
                  val p = O.computeOrder ord a
                  val permA =
                    if isSq then M.permute {rowPerm = SOME p, colPerm = SOME p} a
                    else M.permute {rowPerm = NONE, colPerm = SOME p} a
                in
                  (permA, NONE)
                end
            val panelTitle =
              case nnzLOpt of
                SOME nnzL =>
                  label ^ " (nnz=" ^ Int.toString (M.nnz aPerm) ^ ", nnzL=" ^ Int.toString nnzL ^ ")"
              | NONE =>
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

  datatype etree_frame =
      EtEnter of int * int
    | EtExit of int * int list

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
            if i < 0 then ()
            else
              let val p = Vector.sub (parent, i)
              in
                if p < 0 orelse p >= n orelse p = i then roots := i :: !roots
                else Array.update (children, p, i :: Array.sub (children, p));
                collect (i - 1)
              end
          val () = collect (n - 1)
          val visited = Array.array (n, false)
          val xPos = Array.array (n, 0.0)
          val depthArr = Array.array (n, 0)
          val leafCursor = ref 0
          val maxDepth = ref 0

          (* Iterative post-order DFS layout: O(1) call stack on arbitrarily deep trees
             and cycle-safe on malformed parent vectors. *)
          fun pushEnters ([], _, st) = st
            | pushEnters (v :: vs, d, st) = pushEnters (vs, d, EtEnter (v, d) :: st)

          fun runStack [] = ()
            | runStack (EtEnter (u, d) :: rest) =
                if Array.sub (visited, u) then runStack rest
                else
                  let
                    val () = Array.update (visited, u, true)
                    val () = Array.update (depthArr, u, d)
                    val () = if d > !maxDepth then maxDepth := d else ()
                    val ch = List.filter (fn v => not (Array.sub (visited, v))) (Array.sub (children, u))
                  in
                    case ch of
                      [] =>
                        let val x = Real.fromInt (!leafCursor)
                        in
                          leafCursor := !leafCursor + 1;
                          Array.update (xPos, u, x);
                          runStack rest
                        end
                    | _ =>
                        runStack (pushEnters (List.rev ch, d + 1, EtExit (u, ch) :: rest))
                  end
            | runStack (EtExit (u, ch) :: rest) =
                let
                  fun sumCh ([], acc, cnt) = (acc, cnt)
                    | sumCh (v :: vs, acc, cnt) =
                        sumCh (vs, acc + Array.sub (xPos, v), cnt + 1)
                  val (sumX, cnt) = sumCh (ch, 0.0, 0)
                  val avgX = if cnt > 0 then sumX / Real.fromInt cnt else 0.0
                in
                  Array.update (xPos, u, avgX);
                  runStack rest
                end

          val () = List.app (fn r => runStack [EtEnter (r, 0)]) (!roots)
          (* Any node still unvisited belongs to a cyclic component; break cycle deterministically. *)
          fun visitRemaining i =
            if i >= n then ()
            else
              (if not (Array.sub (visited, i)) then runStack [EtEnter (i, 0)] else ();
               visitRemaining (i + 1))
          val () = visitRemaining 0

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

  fun logClampFloor (minPosOpt : real option) : real =
    case minPosOpt of
      NONE => 1.0e~16
    | SOME mp => Real.max (1.0e~300, Real.min (1.0e~16, mp * 0.01))

  fun krylovConvergencePlot (opts : plot_opts)
                            {curves : {label : string, history : real vector} list} : Plot.figure =
    let
      val th = #theme opts
      val minPosOpt =
        List.foldl (fn ({history, ...}, acc) =>
          Vector.foldl (fn (v, best) =>
            if Real.isFinite v then
              let val av = Real.abs v
              in
                if av > 0.0 then
                  case best of NONE => SOME av | SOME m => SOME (Real.min (m, av))
                else best
              end
            else best) acc history) NONE curves
      val floorVal = logClampFloor minPosOpt
      fun buildLayers (_, [], acc) = List.rev acc
        | buildLayers (idx, {label, history} :: rest, acc) =
            let
              val col = paletteColor (th, idx)
              val pts = Vector.tabulate (Vector.length history, fn k =>
                let
                  val v = Vector.sub (history, k)
                  val safeV =
                    if Real.isFinite v then Real.max (floorVal, Real.abs v)
                    else nan
                in
                  (Real.fromInt k, safeV)
                end)
              val layer =
                Plot.withLabel label
                  (Plot.withColor col
                    (Plot.withLineWidth 1.7 (Plot.line pts)))
            in
              buildLayers (idx + 1, rest, layer :: acc)
            end
      val layers = buildLayers (0, curves, [])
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
      val wTot = safeSize (432.0, #widthPt opts)
      val hTot = safeSize (288.0, #heightPt opts)
      fun mkEigPanel (ev : T.c128) (wPt : real, hPt : real) : Plot.figure =
        let
          val flat = T.toVector (T.contiguous ev)
          val nFlat = Vector.length flat
          fun collectFinite (i, acc) =
            if i >= nFlat then Vector.fromList (List.rev acc)
            else
              let val {re, im} = Vector.sub (flat, i)
              in
                if Real.isFinite re andalso Real.isFinite im then
                  collectFinite (i + 1, (re, im) :: acc)
                else collectFinite (i + 1, acc)
              end
          val pts = collectFinite (0, [])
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
          val nSv = RealVector.length rv
          fun findMinPos (i, best) =
            if i >= nSv then best
            else
              let val v = RealVector.sub (rv, i)
              in
                if Real.isFinite v then
                  let val av = Real.abs v
                  in
                    if av > 0.0 then
                      findMinPos (i + 1, case best of NONE => SOME av | SOME m => SOME (Real.min (m, av)))
                    else findMinPos (i + 1, best)
                  end
                else findMinPos (i + 1, best)
              end
          val floorVal = logClampFloor (findMinPos (0, NONE))
          val pts = Vector.tabulate (nSv, fn i =>
            let val v = RealVector.sub (rv, i)
            in (Real.fromInt i, if Real.isFinite v then Real.max (floorVal, Real.abs v) else nan) end)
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
            val wSub = Real.max (160.0, (wTot - 12.0) * 0.5)
            val combined = Plot.row 12.0 [mkEigPanel ev (wSub, hTot),
                                          mkSvPanel sv (wSub, hTot)]
          in
            case #title opts of
              SOME t => VizFigure.withTitle t combined
            | NONE => combined
          end
      | (SOME ev, NONE) => mkEigPanel ev (wTot, hTot)
      | (NONE, SOME sv) => mkSvPanel sv (wTot, hTot)
      | (NONE, NONE) => Plot.single (applyCommon2d opts ("x", "y") (Plot.plot2d []))
    end

  (* ---- 6. amgHierarchyPlot ---- *)

  fun fmt2 (x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then (if x < 0.0 then "-Inf" else "Inf")
    else String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME 2)) x)

  fun amgHierarchyPlot (opts : plot_opts) (h : 'a P.amg_hierarchy) : Plot.figure =
    let
      val th = #theme opts
      val sizesV = Vector.fromList (P.amgLevelSizes h)
      val gc = P.gridComplexity h
      val oc = P.operatorComplexity h
      val nLev = Vector.length sizesV
      val rowPts = Vector.tabulate (nLev, fn i =>
        (Real.fromInt i, Real.fromInt (Int.max (1, #rows (Vector.sub (sizesV, i))))))
      val nnzPts = Vector.tabulate (nLev, fn i =>
        (Real.fromInt i, Real.fromInt (Int.max (1, #nnz (Vector.sub (sizesV, i))))))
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
      val ticksOpt =
        if nLev = 0 then NONE
        else SOME (List.tabulate (nLev, fn i =>
          {value = Real.fromInt i, label = "L" ^ Int.toString i, major = true}))
      val subText = "grid complexity = " ^ fmt2 gc ^ ", operator complexity = " ^ fmt2 oc
      val p0 =
        Plot.withSubtitle subText
          (Plot.withYScale VizScale.Log10
            (Plot.withXTicks ticksOpt
              (Plot.withLegend Plot.LegendTopRight
                (Plot.plot2d [lRows, lNnz]))))
    in
      Plot.single (applyCommon2d opts ("AMG level", "Count") p0)
    end
end
