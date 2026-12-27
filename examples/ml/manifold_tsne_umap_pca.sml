(* Standalone Rune-only example: Compare PCA, Isomap, Barnes-Hut t-SNE, and
   UMAP on UCI Wine and Swiss Roll, exporting a 2x2 VizFigure diagnostic grid
   (Scree + PCA + t-SNE + Swiss Roll UMAP) to PNG and SVG.
   Supports --out DIR and -h/--help. *)
structure ManifoldTsneUmapPcaExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("manifold_tsne_umap_pca failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun allFinite (t : Tensor.f64) : bool =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous t)
      val n = RealVector.length rv
      fun lp i =
        if i >= n then true
        else Real.isFinite (RealVector.sub (rv, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun runInDir (dir : string) : unit =
    let
      val wine = MlDataset.loadWine ()
      val scaler = MlPreproc.fitStandardScaler MlPreproc.defaultStandardScalerConfig (#x wine)
      val xWine = MlPreproc.transformStandardScaler scaler (#x wine)
      val yWine = #y wine
      val nWine = Tensor.dim (xWine, 0)

      (* 1. Full PCA + explained variance check *)
      val pcaFull = MlDimReduce.fitPca {
        nComponents = NONE,
        svdSolver = MlDimReduce.FullSvd,
        whiten = false,
        iteratedPower = 2,
        seed = 0w11
      } xWine
      val pInfo = MlDimReduce.pcaInfo pcaFull
      val evSum = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (#explainedVarianceRatio pInfo))
      val () = need (Real.abs (evSum - 1.0) <= 1.0e~6, "PCA variance ratio sum must equal 1.0")
      val pcaEmb = MlDimReduce.transformPca pcaFull xWine

      (* 2. Isomap on Wine *)
      val isoModel = MlDimReduce.fitIsomap {
        nNeighbors = 10,
        nComponents = 2,
        metric = MlNeighbors.MetricEuclidean,
        neighborAlgo = MlNeighbors.AutoAlgo
      } xWine
      val isoEmb = MlDimReduce.isomapEmbedding isoModel
      val () = need (Tensor.shape isoEmb = [nWine, 2] andalso allFinite isoEmb, "Isomap Wine invalid")

      (* 3. Barnes-Hut t-SNE on Wine *)
      val tsneRes = MlDimReduce.fitTsne {
        nComponents = 2,
        perplexity = 15.0,
        earlyExaggeration = 12.0,
        learningRate = 100.0,
        nIter = 250,
        method = MlDimReduce.BarnesHutTsne,
        angle = 0.5,
        init = "pca",
        seed = 0w42
      } xWine
      val tsneEmb = MlDimReduce.tsneEmbedding tsneRes
      val kl = #klDivergence (MlDimReduce.tsneInfo tsneRes)
      val () = need (Tensor.shape tsneEmb = [nWine, 2] andalso allFinite tsneEmb andalso Real.isFinite kl,
                     "Barnes-Hut t-SNE Wine invalid")

      (* 4. UMAP on Wine + out-of-sample transform on Swiss Roll *)
      val umapWine = MlDimReduce.fitUmap {
        nNeighbors = 12,
        nComponents = 2,
        minDist = 0.15,
        spread = 1.0,
        nEpochs = 100,
        learningRate = 1.0,
        negativeSampleRate = 5,
        metric = MlNeighbors.MetricEuclidean,
        seed = 0w77
      } xWine
      val umapWineEmb = MlDimReduce.umapEmbedding umapWine
      val () = need (Tensor.shape umapWineEmb = [nWine, 2] andalso allFinite umapWineEmb, "UMAP Wine invalid")

      val {x = swissX, t = swissT} = MlDataset.makeSwissRoll {nSamples = 90, noise = 0.05, seed = 0w31}
      val swissTrain = Tensor.slice (swissX, [Tensor.Range {start = SOME 0, stop = SOME 75, step = NONE}, Tensor.All])
      val swissTest = Tensor.slice (swissX, [Tensor.Range {start = SOME 75, stop = SOME 90, step = NONE}, Tensor.All])
      val swissTTrain = Tensor.slice (swissT, [Tensor.Range {start = SOME 0, stop = SOME 75, step = NONE}])
      val umapSwiss = MlDimReduce.fitUmap {
        nNeighbors = 10,
        nComponents = 2,
        minDist = 0.1,
        spread = 1.0,
        nEpochs = 100,
        learningRate = 1.0,
        negativeSampleRate = 5,
        metric = MlNeighbors.MetricEuclidean,
        seed = 0w91
      } swissTrain
      val swissEmb = MlDimReduce.umapEmbedding umapSwiss
      val swissOos = MlDimReduce.transformUmap umapSwiss swissTest
      val () = need (Tensor.shape swissEmb = [75, 2] andalso Tensor.shape swissOos = [15, 2]
                     andalso allFinite swissEmb andalso allFinite swissOos,
                     "UMAP Swiss Roll fit/transform invalid")

      (* 5. 2x2 Diagnostic Grid: Scree, PCA, t-SNE, Swiss Roll UMAP *)
      fun mkOpts (ttl, xl, yl) : MlPlot.plot_opts = {
        title = SOME ttl,
        xLabel = SOME xl,
        yLabel = SOME yl,
        widthPt = 340.0,
        heightPt = 240.0,
        theme = MlPlotTheme.publication
      }
      val figScree = MlPlot.screePlot (mkOpts ("Wine PCA Scree", "Component", "Variance Ratio")) {
        explainedVarianceRatio = #explainedVarianceRatio pInfo,
        showCumulative = true
      }
      val figPca = MlPlot.embeddingPlot (mkOpts ("Wine PCA (2D)", "PC1", "PC2")) {
        embedding = pcaEmb,
        colorBy = MlPlot.ColorDiscrete {labels = yWine, classNames = SOME (#targetNames wine)},
        dims = (0, 1)
      }
      val figTsne = MlPlot.embeddingPlot (mkOpts ("Wine Barnes-Hut t-SNE", "t-SNE 1", "t-SNE 2")) {
        embedding = tsneEmb,
        colorBy = MlPlot.ColorDiscrete {labels = yWine, classNames = SOME (#targetNames wine)},
        dims = (0, 1)
      }
      val figUmap = MlPlot.embeddingPlot (mkOpts ("Swiss Roll UMAP", "UMAP 1", "UMAP 2")) {
        embedding = swissEmb,
        colorBy = MlPlot.ColorContinuous {values = swissTTrain, label = SOME "Latent t", cmap = NONE},
        dims = (0, 1)
      }

      val gridFig = VizFigure.withTitle "Dimensionality Reduction & Manifold Learning"
        (VizFigure.grid {rows = 2, cols = 2, gapPt = 10.0} [figScree, figPca, figTsne, figUmap])
      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book gridFig))
      val () = need (String.isSubstring "<svg" svgStr, "SVG output invalid")
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) gridFig)
      val () = need (Word8Vector.length pngBytes > 64, "PNG output invalid")
      val () = writeText (OS.Path.concat (dir, "manifold_grid.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "manifold_grid.png"), pngBytes)
    in
      print ("=== Manifold Learning (PCA, Isomap, Barnes-Hut t-SNE, UMAP) ===\n"
        ^ "  Wine PCA top-2 cumVar="
        ^ fmt3 (Tensor.get (#explainedVarianceRatio pInfo, [0]) + Tensor.get (#explainedVarianceRatio pInfo, [1]))
        ^ ", t-SNE KL=" ^ fmt3 kl ^ "\n"
        ^ "  Wrote manifold_grid.{svg,png} to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: manifold_tsne_umap_pca [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "manifold_tsne_umap_pca OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "manifold_tsne_umap_pca OK!\n")
end
