(* Standalone Rune-only example: Full geometry processing pipeline --
   puncture & Liepa hole filling, shrinkage-free Taubin smoothing, QEM
   decimation, Gauss-Bonnet curvature & Heat Method geodesics, LSCM UV
   unwrapping, Forsyth vertex-cache & meshlet optimization, and SVG/PDF
   VizFigure comparison sheet export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure GeometryProcessingPipelineExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("geometry_processing_pipeline: " ^ msg)

  fun fmt3 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun fmt4 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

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
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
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

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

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
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()

      (* 1. Create a subdivided icosphere and puncture a 2-triangle hole *)
      val baseSphere = MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}
      val nBase = Mesh.triangleCount baseSphere
      val punctured = Mesh.extractSubmesh (baseSphere, Vector.tabulate (nBase - 2, fn i => i + 2))
      val repPunc = MeshRepair.inspect {checkSelfIntersections = false} punctured
      val () = need (not (#isWatertight repPunc) andalso #boundaryLoops repPunc = 1,
                     "expected 1 open boundary loop after puncture")

      (* 2. Liepa hole filling restores watertightness *)
      val repaired = MeshRepair.fillHoles {maxHoleEdges = 32, fair = true} punctured
      val repRep = MeshRepair.inspect {checkSelfIntersections = false} repaired
      val () = need (#isWatertight repRep andalso #boundaryEdges repRep = 0,
                     "hole filling did not restore watertightness")

      (* 3. Shrinkage-free Taubin smoothing + QEM decimation *)
      val smoothed = MeshRemesh.smooth (MeshRemesh.Taubin {
        lambda = 0.45, mu = ~0.48, iterations = 6, preserveBoundary = false
      }) repaired
      val qemOpts = MeshRemesh.defaultDecimateOptions
      val decRes = MeshRemesh.decimate {
        targetTriangles = SOME (nBase div 2),
        maxError = NONE,
        preserveBoundary = true,
        boundaryWeight = #boundaryWeight qemOpts,
        preserveAttributes = false,
        attributeWeight = #attributeWeight qemOpts,
        checkFoldover = true
      } smoothed
      val decimated = #mesh decRes
      val () = need (Mesh.triangleCount decimated <= nBase div 2 + 4,
                     "QEM decimation target not reached")

      (* 4. Differential geometry: Gauss-Bonnet curvature & Heat Method geodesics *)
      val totalK = MeshDiffGeom.totalGaussianCurvature repaired
      val gaussBonnetErr = Real.abs (totalK - 4.0 * Math.pi)
      val () = need (gaussBonnetErr < 1.0e~6, "Gauss-Bonnet theorem violation")
      val curv = MeshDiffGeom.curvature repaired
      val () = need (RealVector.length (#gaussian curv) = Mesh.vertexCount repaired,
                     "curvature vector length mismatch")
      val solver = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} repaired
      val heatDists = MeshDiffGeom.heatDistances (solver, [0])
      val () = need (RealVector.length heatDists = Mesh.vertexCount repaired,
                     "heat distance length mismatch")

      (* 5. Automatic UV unwrapping & distortion check *)
      val uvRes = MeshParam.unwrap {
        angleThresholdRad = Math.pi * 0.35,
        maxCharts = SOME 6,
        paddingPx = 2,
        resolutionPx = 512,
        allowRotate90 = true
      } decimated
      val () = need (#chartCount uvRes >= 1 andalso #flippedTriangles (#distortion uvRes) = 0,
                     "UV unwrap produced flipped triangles")

      (* 6. GPU vertex-cache optimization & meshlet clustering *)
      val cacheBefore = MeshOpt.computeCacheStats {cacheSize = 32} (#mesh uvRes)
      val optimized = MeshOpt.optimizeAll {cacheSize = 32, overdrawThreshold = 1.05} (#mesh uvRes)
      val cacheAfter = MeshOpt.computeCacheStats {cacheSize = 32} optimized
      val meshlets = MeshOpt.buildMeshlets {
        maxVertices = 64, maxTriangles = 126, coneWeight = 0.5
      } optimized
      val () = need (Vector.length meshlets >= 1, "expected at least one meshlet")

      (* 7. VizFigure comparison sheet + scalar-field panel exported to SVG & PDF *)
      val compFig = MeshDraw.comparisonSheet {
        theme = MeshDrawTheme.cadShaded,
        panelSizePt = (150.0, 120.0),
        shading = Draw3d.ShadedWireframe {
          wireColor = #wireColor MeshDrawTheme.cadShaded,
          wireWidthPt = 0.45
        },
        title = SOME "Geometry Processing Pipeline: Punctured -> Repaired -> QEM Decimated"
      } [
        ("1. Punctured", punctured),
        ("2. Hole-Filled", repaired),
        ("3. Decimated", optimized)
      ]
      val heatSpec : MeshDraw.view_spec = {
        widthPt = 240.0,
        heightPt = 180.0,
        theme = MeshDrawTheme.studio,
        camera = NONE,
        shading = Draw3d.HemisphereSmooth,
        colorMode = MeshDraw.ScalarColormap {
          field = MeshDraw.VertexScalar heatDists,
          stops = ColorPalette.viridis,
          range = NONE,
          label = SOME "Heat Geodesic Distance"
        },
        overlays = MeshDraw.noOverlays,
        hsr = Draw3d.DepthSortPainter,
        title = SOME "Heat Method Geodesics",
        showColorbar = true
      }
      val fullFig = VizFigure.col 10.0 [
        compFig,
        VizFigure.single (MeshDraw.meshPanel heatSpec repaired)
      ]
      val drawScene = VizFigure.toDraw book fullFig
      val svgText = Svg.toString (SvgDraw.fromDraw drawScene)
      val pdfBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) drawScene

      val (svgBytes, pdfSize) = withOutputDir (outOpt, fn dir =>
        let
          val svgPath = OS.Path.concat (dir, "geometry_pipeline.svg")
          val pdfPath = OS.Path.concat (dir, "geometry_pipeline.pdf")
          val () = writeText (svgPath, svgText)
          val () = writeBytes (pdfPath, pdfBytes)
        in
          (Position.toInt (OS.FileSys.fileSize svgPath),
           Position.toInt (OS.FileSys.fileSize pdfPath))
        end)
      val () = need (svgBytes > 0 andalso pdfSize > 0, "empty SVG or PDF output")
    in
      print "Mesh Example 3: Geometry Processing Pipeline (Repair, QEM, Heat, LSCM, SVG/PDF)\n";
      print ("  holeFill: boundaryLoops=" ^ Int.toString (#boundaryLoops repPunc)
             ^ " -> watertight=" ^ Bool.toString (#isWatertight repRep)
             ^ " (T=" ^ Int.toString (Mesh.triangleCount repaired) ^ ")\n");
      print ("  diffGeom: totalK=" ^ fmt4 totalK
             ^ " (err=" ^ fmt4 gaussBonnetErr ^ ")"
             ^ " decimatedT=" ^ Int.toString (Mesh.triangleCount decimated) ^ "\n");
      print ("  uv+opt: charts=" ^ Int.toString (#chartCount uvRes)
             ^ " ACMR=" ^ fmt3 (#acmr cacheBefore) ^ "->" ^ fmt3 (#acmr cacheAfter)
             ^ " meshlets=" ^ Int.toString (Vector.length meshlets) ^ "\n");
      print ("  artifacts: svg=" ^ Int.toString svgBytes
             ^ "B pdf=" ^ Int.toString pdfSize ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (geometry_pipeline.svg, geometry_pipeline.pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: geometry_processing_pipeline [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GeometryProcessingPipelineExample.main ()
