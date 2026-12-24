(* Standalone Rune-only example: Point cloud surface sampling, Point-to-Plane
   ICP registration, PCA+MST normal orientation, Screened Poisson, Ball-Pivoting,
   and 3D Delaunay Alpha Shape reconstruction, binary PLY export, and PNG
   previews.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure PointcloudPoissonIcpAndDelaunayExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("pointcloud_poisson_icp_and_delaunay: " ^ msg)

  fun fmt3 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun fmt4 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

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

  fun addNoise (seed : Word64.word, amp : real, pc : MeshPointCloud.t) : MeshPointCloud.t =
    let
      val raw = MeshPointCloud.toRaw pc
      val pos = #positions raw
      val n = MeshPointCloud.pointCount pc
      val outArr = RealArray.array (3 * n, 0.0)
      fun loop (i, g) =
        if i >= n then ()
        else
          let
            val (rx, g1) = Random.real g
            val (ry, g2) = Random.real g1
            val (rz, g3) = Random.real g2
            val dx = (rx - 0.5) * 2.0 * amp
            val dy = (ry - 0.5) * 2.0 * amp
            val dz = (rz - 0.5) * 2.0 * amp
          in
            RealArray.update (outArr, 3 * i, RealVector.sub (pos, 3 * i) + dx);
            RealArray.update (outArr, 3 * i + 1, RealVector.sub (pos, 3 * i + 1) + dy);
            RealArray.update (outArr, 3 * i + 2, RealVector.sub (pos, 3 * i + 2) + dz);
            loop (i + 1, g3)
          end
      val () = loop (0, Random.fromSeed seed)
    in
      MeshPointCloud.fromRaw {
        positions = RealArray.vector outArr,
        normals = NONE,
        colors = #colors raw,
        intensities = #intensities raw,
        customAttrs = #customAttrs raw
      }
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* 1. Sample torus surface & create a misaligned noisy scan *)
      val torus = MeshPrim.torus {
        majorRadius = 1.0, minorRadius = 0.36,
        majorSegments = 28, minorSegments = 14
      }
      val targetPc = MeshPointCloud.sampleMeshSurface {count = 420, seed = 0w101} torus
      val noisyScan = addNoise (0w303, 0.003, targetPc)

      val gtXform = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (0.12, ~0.08, 0.10),
        rotation = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, 0.3, 0.2)), 0.20),
        scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val movedScan = MeshPointCloud.transform (gtXform, noisyScan)

      (* 2. Recover alignment via Point-to-Plane ICP *)
      val icpRes = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPlane,
        maxIterations = 60,
        tolerance = 1.0e~8,
        maxCorrespondenceDist = SOME 0.6,
        trimFraction = 1.0,
        initialTransform = Geom3d.identity4
      } {source = movedScan, target = targetPc}
      val () = need (#rmse icpRes < 0.02, "ICP RMSE too high")
      val alignedScan = MeshPointCloud.transform (#transform icpRes, movedScan)

      (* 3. Estimate normals + Hoppe MST orientation *)
      val orientedScan = MeshPointCloud.estimateNormals {kNeighbors = 10, orientMst = true} alignedScan
      val () = need (Option.isSome (#normals (MeshPointCloud.toRaw orientedScan)),
                     "normal estimation failed")

      (* 4. Surface reconstruction: Screened Poisson, Ball-Pivoting, and 3D Alpha Shape *)
      val poissonMesh = MeshPointCloud.screenedPoisson {
        limits = MeshLimits.default,
        depth = 4,
        pointWeight = 4.0,
        samplesPerNode = 1.0,
        isoTrimDensity = NONE
      } orientedScan
      val () = need (Mesh.triangleCount poissonMesh > 0, "Screened Poisson produced empty mesh")

      val bpaMesh = MeshPointCloud.ballPivoting {
        radii = [0.22, 0.35],
        maxAngleRad = Math.pi * 0.48
      } orientedScan
      val () = need (Mesh.triangleCount bpaMesh > 0, "Ball-Pivoting produced empty mesh")

      val pts = Vector.tabulate (MeshPointCloud.pointCount orientedScan, fn i =>
        MeshPointCloud.pointAt (orientedScan, i))
      val alphaMesh = MeshHull.alphaShape {alpha = 0.42} pts
      val () = need (Mesh.triangleCount alphaMesh > 0, "Alpha shape produced empty mesh")

      (* 5. Write binary PLY and render shaded comparison PNG previews *)
      fun renderPreview (m : Mesh.t, col : Color.t) : Word8Vector.vector =
        let
          val cam = MeshDraw.autoOrbitCamera {
            azimuthDeg = 35.0, elevationDeg = 32.0,
            aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2
          } (Mesh.bounds m)
          val baseCfg = MeshRender.defaultRasterConfig cam
          val cfg : MeshRender.raster_config = {
            width = 128, height = 128, supersample = 1,
            camera = cam,
            background = SOME (Color.fromRgb8 (246, 248, 250)),
            skyColor = #skyColor baseCfg,
            groundColor = #groundColor baseCfg,
            envIntensity = 1.0,
            mode = MeshRender.RenderPbr,
            tonemap = MeshRender.TonemapAces,
            exposure = 1.0,
            hdrOutput = false,
            backfaceCull = false
          }
          val {r = cr, g = cg, b = cb, ...} = Color.toLinearRgb col
          val defMat = MeshScene.defaultMaterial
          val mat : MeshScene.pbr_material = {
            name = SOME "clay",
            baseColorFactor = (cr, cg, cb, 1.0),
            baseColorTexture = NONE,
            metallicFactor = 0.05,
            roughnessFactor = 0.55,
            metallicRoughnessTexture = NONE,
            normalTexture = NONE,
            occlusionTexture = NONE,
            emissiveFactor = #emissiveFactor defMat,
            emissiveStrength = #emissiveStrength defMat,
            emissiveTexture = NONE,
            alphaMode = MeshScene.AlphaOpaque,
            doubleSided = true,
            unlit = false,
            ior = #ior defMat,
            specularFactor = #specularFactor defMat,
            specularColorFactor = #specularColorFactor defMat,
            transmissionFactor = 0.0,
            clearcoatFactor = 0.0,
            clearcoatRoughnessFactor = 0.0,
            sheenColorFactor = #sheenColorFactor defMat,
            sheenRoughnessFactor = 0.0
          }
        in
          Png.encode (MeshRender.rasterizeMesh cfg {
            mesh = m, material = mat, images = Vector.fromList []
          })
        end

      val pngPoisson = renderPreview (poissonMesh, Color.fromRgb8 (70, 130, 180))
      val pngAlpha = renderPreview (alphaMesh, Color.fromRgb8 (210, 120, 75))

      val (plyBytes, p1Bytes, p2Bytes) = withOutputDir (outOpt, fn dir =>
        let
          val plyPath = OS.Path.concat (dir, "poisson_torus.ply")
          val p1Path = OS.Path.concat (dir, "poisson_preview.png")
          val p2Path = OS.Path.concat (dir, "alpha_preview.png")
          val () = MeshPly.writeMeshFile MeshPly.defaultWriteOptions plyPath poissonMesh
          val reloaded = MeshPly.readMeshFile MeshPly.defaultReadOptions plyPath
          val () = need (Mesh.triangleCount reloaded = Mesh.triangleCount poissonMesh,
                         "PLY round-trip triangle count mismatch")
          val () = writeBytes (p1Path, pngPoisson)
          val () = writeBytes (p2Path, pngAlpha)
        in
          (Position.toInt (OS.FileSys.fileSize plyPath),
           Position.toInt (OS.FileSys.fileSize p1Path),
           Position.toInt (OS.FileSys.fileSize p2Path))
        end)
      val () = need (plyBytes > 0 andalso p1Bytes > 0 andalso p2Bytes > 0, "empty artifacts")
    in
      print "Mesh Example 4: Point Cloud ICP, Screened Poisson, Ball-Pivoting & 3D Alpha Shapes\n";
      print ("  icp(PointToPlane): iters=" ^ Int.toString (#iterations icpRes)
             ^ " inliers=" ^ Int.toString (#inlierCount icpRes)
             ^ " rmse=" ^ fmt4 (#rmse icpRes) ^ "\n");
      print ("  reconstruct: poissonT=" ^ Int.toString (Mesh.triangleCount poissonMesh)
             ^ " bpaT=" ^ Int.toString (Mesh.triangleCount bpaMesh)
             ^ " alphaT=" ^ Int.toString (Mesh.triangleCount alphaMesh) ^ "\n");
      print ("  artifacts: ply=" ^ Int.toString plyBytes
             ^ "B poissonPng=" ^ Int.toString p1Bytes
             ^ "B alphaPng=" ^ Int.toString p2Bytes
             ^ "B (maxRmse=" ^ fmt3 (#rmse icpRes) ^ ")\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (poisson_torus.ply, poisson_preview.png, alpha_preview.png)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: pointcloud_poisson_icp_and_delaunay [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PointcloudPoissonIcpAndDelaunayExample.main ()
