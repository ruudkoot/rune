(* Standalone Rune-only example: Analytical smooth-blended CSG SDFs,
   Marching Cubes 33 vs. sharp-feature QEF Dual Contouring, binned SAH BVH
   winding-number validation, and deterministic BVH Ambient-Occlusion ray-traced
   PNG render.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure ImplicitDualContouringAndRaytraceExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("implicit_dual_contouring_and_raytrace: " ^ msg)

  fun fmt3 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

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
      (* 1. Compose smooth-union + sharp box-carved analytical SDF *)
      val sBox = MeshImplicit.sdfBox {
        center = Geom3d.origin3,
        halfExtents = Geom3d.vec3 (0.85, 0.85, 0.85)
      }
      val sSphere = MeshImplicit.sdfSphere {
        center = Geom3d.pt3 (0.45, 0.45, 0.45),
        radius = 0.65
      }
      val sCut = MeshImplicit.sdfSphere {
        center = Geom3d.pt3 (~0.55, 0.55, 0.55),
        radius = 0.52
      }
      val sdf = MeshImplicit.sdfDiff (MeshImplicit.sdfSmoothUnion 0.18 (sBox, sSphere), sCut)

      fun finiteDiffNormal (p : Geom3d.point3) : Geom3d.vec3 =
        let
          val eps = 1.0e~4
          val dx = sdf (Geom3d.pt3 (#x p + eps, #y p, #z p)) - sdf (Geom3d.pt3 (#x p - eps, #y p, #z p))
          val dy = sdf (Geom3d.pt3 (#x p, #y p + eps, #z p)) - sdf (Geom3d.pt3 (#x p, #y p - eps, #z p))
          val dz = sdf (Geom3d.pt3 (#x p, #y p, #z p + eps)) - sdf (Geom3d.pt3 (#x p, #y p, #z p - eps))
        in
          Geom3d.normalize3 (Geom3d.vec3 (dx, dy, dz))
        end

      val gridBounds : Geom3d.box3 = {
        minX = ~1.35, minY = ~1.35, minZ = ~1.35,
        maxX = 1.35,  maxY = 1.35,  maxZ = 1.35
      }
      val grid = MeshImplicit.sampleSdf {
        limits = MeshLimits.default, bounds = gridBounds,
        nx = 24, ny = 24, nz = 24
      } sdf

      (* 2. Extract Marching Cubes 33 & sharp-feature QEF Dual Contouring meshes *)
      val mcMesh = MeshImplicit.marchingCubes {isoLevel = 0.0} grid
      val dcMesh = MeshImplicit.dualContouring {
        limits = MeshLimits.default,
        bounds = gridBounds,
        nx = 24, ny = 24, nz = 24,
        isoLevel = 0.0,
        svdThreshold = 0.05,
        evalValue = sdf,
        evalNormal = finiteDiffNormal
      }
      val mcRep = MeshRepair.inspect {checkSelfIntersections = false} mcMesh
      val dcRep = MeshRepair.inspect {checkSelfIntersections = false} dcMesh
      val () = need (#isWatertight mcRep andalso Mesh.triangleCount dcMesh > 0,
                     "surface extraction failed")

      (* 3. Binned SAH BVH & generalized winding-number verification *)
      val bvh = MeshBvh.build (MeshBvh.BinnedSah {buckets = 16, maxLeafSize = 4}) mcMesh
      val st = MeshBvh.stats bvh
      val wnInside = MeshBvh.windingNumber (bvh, Geom3d.origin3)
      val wnOutside = MeshBvh.windingNumber (bvh, Geom3d.pt3 (3.0, 3.0, 3.0))
      val () = need (Real.abs (wnInside - 1.0) < 1.0e~4 andalso Real.abs wnOutside < 1.0e~4,
                     "winding number outside expected solid bounds")

      (* 4. Deterministic BVH AO ray-traced studio render to PNG *)
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 38.0, elevationDeg = 28.0,
        aspect = 4.0 / 3.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.25
      } (Mesh.bounds mcMesh)
      val baseRt = MeshRender.defaultRaytraceConfig cam
      val rtCfg : MeshRender.raytrace_config = {
        width = 120, height = 90,
        samplesPerPixel = 2,
        maxBounces = 2,
        aoSamples = 4,
        aoRadius = 1.0,
        softShadowRadius = 0.15,
        camera = cam,
        background = Color.fromRgb8 (240, 242, 246),
        skyColor = Color.fromRgb8 (230, 240, 255),
        groundColor = Color.fromRgb8 (180, 175, 170),
        envIntensity = 1.1,
        tonemap = MeshRender.TonemapAces,
        exposure = 1.0,
        hdrOutput = false,
        seed = 0w2026
      }
      val defMat = MeshScene.defaultMaterial
      val studioMat : MeshScene.pbr_material = {
        name = SOME "sculpt_ceramic",
        baseColorFactor = (0.86, 0.72, 0.56, 1.0),
        baseColorTexture = NONE,
        metallicFactor = 0.1,
        roughnessFactor = 0.38,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = #emissiveFactor defMat,
        emissiveStrength = #emissiveStrength defMat,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = false,
        unlit = false,
        ior = #ior defMat,
        specularFactor = #specularFactor defMat,
        specularColorFactor = #specularColorFactor defMat,
        transmissionFactor = 0.0,
        clearcoatFactor = 0.35,
        clearcoatRoughnessFactor = 0.2,
        sheenColorFactor = #sheenColorFactor defMat,
        sheenRoughnessFactor = 0.0
      }
      val sc = MeshScene.fromMeshWithMaterial (mcMesh, studioMat)
      val rtImg = MeshRender.rayTraceScene rtCfg {
        scene = sc, pose = MeshScene.restPose sc, images = Vector.fromList []
      }
      val rtPng = Png.encode rtImg

      val pngBytes = withOutputDir (outOpt, fn dir =>
        let
          val p = OS.Path.concat (dir, "implicit_raytrace.png")
          val () = writeBytes (p, rtPng)
        in
          Position.toInt (OS.FileSys.fileSize p)
        end)
      val () = need (pngBytes > 0, "empty raytraced PNG")
      val _ = Random.fromSeed 0w1
    in
      print "Mesh Example 5: Implicit SDF, Marching Cubes 33, Dual Contouring & BVH Ray Trace\n";
      print ("  MC33: V=" ^ Int.toString (#vertexCount mcRep)
             ^ " T=" ^ Int.toString (#triangleCount mcRep)
             ^ " watertight=" ^ Bool.toString (#isWatertight mcRep)
             ^ " | DC: T=" ^ Int.toString (#triangleCount dcRep) ^ "\n");
      print ("  BVH: nodes=" ^ Int.toString (#nodeCount st)
             ^ " depth=" ^ Int.toString (#maxDepth st)
             ^ " wn(0)=" ^ fmt3 wnInside
             ^ " wn(3)=" ^ fmt3 wnOutside ^ "\n");
      print ("  raytrace(120x90, 2spp, 4ao): png=" ^ Int.toString pngBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (implicit_raytrace.png)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: implicit_dual_contouring_and_raytrace [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ImplicitDualContouringAndRaytraceExample.main ()
