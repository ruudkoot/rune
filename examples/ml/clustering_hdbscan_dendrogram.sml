(* Standalone Rune-only example: Clustering comparison across Elkan/Lloyd
   KMeans, HDBSCAN, Ward Agglomerative Clustering, and GMM (BIC model
   selection) on makeBlobs/makeMoons, rendering a dendrogram and 2D decision
   boundary plot to PNG and SVG. Supports --out DIR and -h/--help. *)
structure ClusteringHdbscanDendrogramExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("clustering_hdbscan_dendrogram failed: " ^ msg)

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

  fun runInDir (dir : string) : unit =
    let
      val {x = blobsX, y = blobsY, ...} = MlDataset.makeBlobs {
        nSamples = 90,
        nFeatures = 2,
        centers = 3,
        clusterStd = 0.55,
        seed = 0w19
      }
      val {x = moonsX, y = moonsY} = MlDataset.makeMoons {
        nSamples = 80,
        noise = 0.06,
        shuffle = true,
        seed = 0w23
      }

      (* 1. KMeans: Elkan vs Lloyd exact parity *)
      val kmElkan = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
        nInit = 5, maxIter = 100, tol = 1.0e~4, seed = 0w11
      } blobsX
      val kmLloyd = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Lloyd,
        nInit = 5, maxIter = 100, tol = 1.0e~4, seed = 0w11
      } blobsX
      val infoE = MlCluster.kmeansInfo kmElkan
      val infoL = MlCluster.kmeansInfo kmLloyd
      val () = need (Tensor.toList (#labels infoE) = Tensor.toList (#labels infoL),
                     "Elkan and Lloyd KMeans labels must match")
      val () = need (Real.abs (#inertia infoE - #inertia infoL) <= 1.0e~10,
                     "Elkan and Lloyd KMeans inertia must match")

      val kmSil = MlMetrics.silhouetteScore {
        metric = Tensor.DistEuclidean, x = blobsX, labels = #labels infoE
      }
      val kmAri = MlMetrics.adjustedRandScore {
        labelsTrue = blobsY, labelsPred = #labels infoE
      }
      val () = need (kmSil >= 0.55 andalso kmAri >= 0.90, "KMeans blob clustering quality too low")

      (* 2. Ward Agglomerative Clustering & Linkage Dendrogram *)
      val blobsSub = Tensor.slice (blobsX, [Tensor.Range {start = SOME 0, stop = SOME 24, step = NONE}, Tensor.All])
      val agg = MlCluster.fitAgglomerative {
        nClusters = SOME 3,
        distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage,
        metric = Tensor.DistEuclidean
      } blobsSub
      val linkage = MlCluster.agglomerativeLinkage agg
      val () = need (Tensor.shape linkage = [23, 4], "expected [23, 4] linkage matrix")

      val aggFull = MlCluster.fitAgglomerative {
        nClusters = SOME 3,
        distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage,
        metric = Tensor.DistEuclidean
      } blobsX
      val aggAri = MlMetrics.adjustedRandScore {
        labelsTrue = blobsY, labelsPred = MlCluster.agglomerativeLabels aggFull
      }
      val () = need (aggAri >= 0.90, "Ward agglomerative ARI too low")

      (* 3. Gaussian Mixture BIC Selection *)
      fun fitGmmK k =
        let
          val m = MlCluster.fitGmm {
            nComponents = k, covType = MlCluster.FullCov,
            regCovar = 1.0e~6, tol = 1.0e~4, maxIter = 100, nInit = 3, seed = 0w42
          } blobsX
        in
          (k, m, MlCluster.gmmBic m blobsX)
        end
      val (_, gmm2, bic2) = fitGmmK 2
      val (_, gmm3, bic3) = fitGmmK 3
      val (_, gmm4, bic4) = fitGmmK 4
      val _ = gmm2
      val _ = gmm4
      val () = need (bic3 < bic2 andalso bic3 < bic4, "GMM BIC should prefer k=3")
      val gmmAri = MlMetrics.adjustedRandScore {
        labelsTrue = blobsY, labelsPred = MlCluster.predictGmm gmm3 blobsX
      }
      val () = need (gmmAri >= 0.90, "GMM k=3 ARI too low")

      (* 4. HDBSCAN density clustering on non-convex moons *)
      val hdb = MlCluster.fitHdbscan {
        minClusterSize = 6,
        minSamples = NONE,
        metric = MlNeighbors.MetricEuclidean,
        clusterSelection = MlCluster.EomSelect,
        clusterSelectionEpsilon = 0.0,
        allowSingleCluster = false
      } moonsX
      val hdbLabels = MlCluster.hdbscanLabels hdb
      val hdbAri = MlMetrics.adjustedRandScore {labelsTrue = moonsY, labelsPred = hdbLabels}
      val () = need (hdbAri >= 0.75, "HDBSCAN moons ARI too low: " ^ fmt3 hdbAri)

      (* 5. Plot Dendrogram + GMM Decision Boundary -> PNG & SVG *)
      val dendOpts : MlPlot.plot_opts = {
        title = SOME "Ward Agglomerative Dendrogram (n=24)",
        xLabel = SOME "Sample index",
        yLabel = SOME "Ward distance",
        widthPt = 360.0,
        heightPt = 260.0,
        theme = MlPlotTheme.publication
      }
      val dendFig = MlPlot.dendrogramPlot dendOpts {
        linkage = linkage,
        labels = NONE,
        colorThreshold = NONE,
        leafRotationDeg = 45.0
      }
      val dbOpts : MlPlot.plot_opts = {
        title = SOME "GMM (k=3) Decision Regions",
        xLabel = SOME "x0",
        yLabel = SOME "x1",
        widthPt = 360.0,
        heightPt = 260.0,
        theme = MlPlotTheme.publication
      }
      val dbFig = MlPlot.decisionBoundaryPlot dbOpts {
        x = blobsX,
        y = blobsY,
        predictFn = fn gx => MlCluster.predictProbaGmm gmm3 gx,
        resolution = 32,
        padding = 0.5
      }
      val fig = VizFigure.row 12.0 [dendFig, dbFig]
      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val () = need (String.isSubstring "<svg" svgStr, "SVG output invalid")
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val () = need (Word8Vector.length pngBytes > 64, "PNG output invalid")
      val () = writeText (OS.Path.concat (dir, "clustering_dendrogram_gmm.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "clustering_dendrogram_gmm.png"), pngBytes)
    in
      print ("=== Clustering (KMeans, Ward, GMM BIC, HDBSCAN) ===\n"
        ^ "  Blobs KMeans: silhouette=" ^ fmt3 kmSil ^ ", ARI=" ^ fmt3 kmAri ^ "\n"
        ^ "  Blobs Ward ARI=" ^ fmt3 aggAri ^ ", GMM k=3 ARI=" ^ fmt3 gmmAri
        ^ " (BIC=" ^ fmt3 bic3 ^ ")\n"
        ^ "  Moons HDBSCAN ARI=" ^ fmt3 hdbAri ^ "\n"
        ^ "  Wrote clustering_dendrogram_gmm.{svg,png} to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: clustering_hdbscan_dendrogram [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "clustering_hdbscan_dendrogram OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "clustering_hdbscan_dendrogram OK!\n")
end
