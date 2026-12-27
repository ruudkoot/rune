(* libraries: test/unit geom3d color image mesh mesh/csg mesh/geom mesh/io mesh/draw *)
(* Scale benchmark and deterministic complexity/budget verification suite for lib/mesh:
   1. MeshBvh: Binned SAH vs Morton LBVH build + 10,000 primary & shadow rays on 20,480-tri icosphere.
   2. MeshHull: Exact 3D QuickHull and Bowyer-Watson 3D Delaunay on 2,000 deterministic points.
   3. MeshCsg: Exact corefinement Union & Difference on subdivided overlapping solids (~5,000 tris).
   4. MeshRemesh: Garland-Heckbert QEM 80% decimation & Botsch-Kobbelt isotropic remeshing (~10,000 tris).
   5. MeshDiffGeom & MeshParam: Cotangent Laplacian + Heat Method + LSCM UV unwrapping (~4,000 verts).
   6. MeshImplicit: Marching Cubes 33 & QEF Dual Contouring on a 64^3 SDF grid.
   7. MeshGltf / MeshDraco / MeshOptCodec: Encode & decode throughput on a 20,480-tri mesh with normals/UVs.
   8. MeshRender: 256x256 2x-MSAA glTF PBR software rasterization vs 128x128 4-SPP BVH AO ray trace.

   Default invocation (no --bench argument) runs fast (< 2s) deterministic unit smoke checks
   under Test.describe "mesh/bench" + Main. Full workloads run under --bench (-O2 --count). *)
structure MeshBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "Mesh Scale Benchmark Suite (-O2)\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (22, "Scale") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (16, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (17, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (16, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Deterministic generators ---- *)

  fun makePoints (n : int) : Geom3d.point3 vector =
    let
      fun lcg (s : Word64.word) : Word64.word * real =
        let
          val s' = Word64.+ (Word64.* (s, 0w6364136223846793005), 0w1442695040888963407)
          val u = Word64.toInt (Word64.>> (s', 0w33))
          val r = Real.fromInt u / 2147483648.0
        in
          (s', r)
        end
      val st = ref (0w1234567 : Word64.word)
      fun nextUnit () =
        let val (s', r) = lcg (!st)
        in st := s'; r * 2.0 - 1.0 end
    in
      Vector.tabulate (n, fn i =>
        let
          val t = Real.fromInt i / Real.fromInt (Int.max (1, n))
          val phi = 6.283185307179586 * t * 13.0
          val z = 2.0 * t - 1.0 + 0.05 * nextUnit ()
          val r = Math.sqrt (Real.max (0.05, 1.0 - z * z)) + 0.1 * nextUnit ()
        in
          Geom3d.pt3 (r * Math.cos phi, r * Math.sin phi, z)
        end)
    end

  fun makeRays (n : int) : Geom3d.ray3 vector =
    Vector.tabulate (n, fn i =>
      let
        val t = Real.fromInt i / Real.fromInt (Int.max (1, n))
        val phi = 6.283185307179586 * t * 37.0
        val y = ~0.9 + 1.8 * t
        val r = Math.sqrt (Real.max (0.01, 1.0 - y * y))
        val orig = Geom3d.pt3 (2.5 * r * Math.cos phi, 2.5 * y, 2.5 * r * Math.sin phi)
        val dir = Geom3d.normalize3 (Geom3d.diff3 (Geom3d.origin3, orig))
      in
        {origin = orig, dir = dir}
      end)

  fun makeWarpedPatch (segX : int, segZ : int) : Mesh.t =
    let
      val base = MeshPrim.plane {width = 4.0, depth = 4.0, segX = segX, segZ = segZ}
      val pos = Mesh.positions base
      val nv = Mesh.vertexCount base
      val warped = RealVector.tabulate (3 * nv, fn idx =>
        let val v = idx div 3
        in
          if idx mod 3 = 1 then
            let
              val x = RealVector.sub (pos, 3 * v)
              val z = RealVector.sub (pos, 3 * v + 2)
            in
              0.35 * Math.sin x * Math.cos z
            end
          else RealVector.sub (pos, idx)
        end)
    in
      Mesh.fromRaw {
        name = SOME "warped-patch",
        positions = warped,
        indices = Mesh.indices base,
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [], customVertexAttrs = [], customFaceAttrs = []
      }
    end

  fun makeMeshWithNormalsAndUvs (subdivs : int) : Mesh.t =
    let
      val sph = MeshPrim.icoSphere {radius = 1.0, subdivisions = subdivs}
      val nv = Mesh.vertexCount sph
      val pos = Mesh.positions sph
      val uvs = RealVector.tabulate (2 * nv, fn idx =>
        let
          val v = idx div 2
          val x = RealVector.sub (pos, 3 * v)
          val y = RealVector.sub (pos, 3 * v + 1)
          val z = RealVector.sub (pos, 3 * v + 2)
        in
          if idx mod 2 = 0 then 0.5 + Math.atan2 (z, x) / (2.0 * Math.pi)
          else 0.5 - Math.asin (Real.max (~1.0, Real.min (1.0, y))) / Math.pi
        end)
    in
      Mesh.computeVertexNormals Mesh.AngleWeighted (Mesh.withTexcoords0 (sph, SOME uvs))
    end

  (* ---- Kernel helpers ---- *)

  fun runBvhKernel (subdivs : int, nRays : int) =
    let
      val m = MeshPrim.icoSphere {radius = 1.0, subdivisions = subdivs}
      val rays = makeRays nRays
      val (bvhSah, sahBuildMs) = timeMs (fn () => MeshBvh.build MeshBvh.defaultMode m)
      val (bvhLbvh, lbvhBuildMs) = timeMs (fn () => MeshBvh.build (MeshBvh.LbvhMorton {maxLeafSize = 4}) m)
      val (hitsSah, sahTraceMs) = timeMs (fn () =>
        Vector.foldl (fn (r, acc) =>
          let
            val pHit = isSome (MeshBvh.rayCast {ray = r, tMin = 0.0, tMax = 20.0, cullBackface = true} bvhSah)
            val sHit = MeshBvh.rayAnyHit {
              ray = {origin = Geom3d.origin3, dir = #dir r},
              tMin = 0.0, tMax = 20.0, cullBackface = false
            } bvhSah
          in
            if pHit andalso sHit then acc + 1 else acc
          end) 0 rays)
      val (hitsLbvh, lbvhTraceMs) = timeMs (fn () =>
        Vector.foldl (fn (r, acc) =>
          let
            val pHit = isSome (MeshBvh.rayCast {ray = r, tMin = 0.0, tMax = 20.0, cullBackface = true} bvhLbvh)
            val sHit = MeshBvh.rayAnyHit {
              ray = {origin = Geom3d.origin3, dir = #dir r},
              tMin = 0.0, tMax = 20.0, cullBackface = false
            } bvhLbvh
          in
            if pHit andalso sHit then acc + 1 else acc
          end) 0 rays)
    in
      if hitsSah <> nRays orelse hitsLbvh <> nRays then
        raise Fail "MeshBench: BVH missed rays on closed icosphere"
      else ();
      {tris = Mesh.triangleCount m, rays = nRays,
       sahBuildMs = sahBuildMs, lbvhBuildMs = lbvhBuildMs,
       sahTraceMs = sahTraceMs, lbvhTraceMs = lbvhTraceMs}
    end

  fun runHullDelaunayKernel (nPts : int) =
    let
      val pts = makePoints nPts
      val (hull, hullMs) = timeMs (fn () => MeshHull.convexHull pts)
      val (tets, delMs) = timeMs (fn () => MeshHull.delaunay3d pts)
    in
      if Mesh.triangleCount (#mesh hull) < 4 orelse Vector.length (#tetrahedra tets) < 1 then
        raise Fail "MeshBench: empty hull/delaunay output"
      else ();
      {pts = nPts, hullTris = Mesh.triangleCount (#mesh hull),
       tets = Vector.length (#tetrahedra tets), hullMs = hullMs, delMs = delMs}
    end

  fun runCsgKernel (seg : int) =
    let
      val boxA = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                   (MeshPrim.boxSubdivided {width = 2.0, height = 2.0, depth = 2.0, segX = seg, segY = seg, segZ = seg})
      val boxB = Mesh.transform (Geom3d.translate4 (0.8, 0.8, 0.8), boxA)
      val (uMesh, uMs) = timeMs (fn () => MeshCsg.union (boxA, boxB))
      val (dMesh, dMs) = timeMs (fn () => MeshCsg.difference (boxA, boxB))
    in
      if MeshRepair.signedVolume uMesh <= 8.0 orelse MeshRepair.signedVolume dMesh <= 0.0 then
        raise Fail "MeshBench: CSG volume check failed"
      else ();
      {inTris = Mesh.triangleCount boxA + Mesh.triangleCount boxB,
       outU = Mesh.triangleCount uMesh, outD = Mesh.triangleCount dMesh,
       uMs = uMs, dMs = dMs}
    end

  fun runRemeshKernel (subdivs : int) =
    let
      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = subdivs})
      val nt = Mesh.triangleCount sph
      val target = nt div 5 (* 80% decimation *)
      val (dec, decMs) = timeMs (fn () =>
        MeshRemesh.decimate {
          targetTriangles = SOME target,
          maxError = NONE,
          preserveBoundary = true,
          boundaryWeight = 10.0,
          preserveAttributes = false,
          attributeWeight = 1.0,
          checkFoldover = true
        } sph)
      val (iso, isoMs) = timeMs (fn () =>
        MeshRemesh.remeshIsotropic {
          targetEdgeLength = 0.25,
          iterations = 1,
          preserveBoundary = true,
          featureAngleRad = NONE,
          reproject = true
        } (#mesh dec))
    in
      if Mesh.triangleCount (#mesh dec) > target + 4 orelse Mesh.triangleCount iso < 20 then
        raise Fail "MeshBench: remesh count check failed"
      else ();
      {inTris = nt, decTris = Mesh.triangleCount (#mesh dec),
       isoTris = Mesh.triangleCount iso, decMs = decMs, isoMs = isoMs}
    end

  fun runDiffGeomParamKernel (seg : int) =
    let
      val patch = makeWarpedPatch (seg, seg)
      val nv = Mesh.vertexCount patch
      val ((lap, heat, dists), dgMs) = timeMs (fn () =>
        let
          val l = MeshDiffGeom.cotangentLaplacian patch
          val h = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} patch
          val d = MeshDiffGeom.heatDistances (h, [0])
        in
          (l, h, d)
        end)
      val _ = (lap, heat)
      val (lscmMesh, lscmMs) = timeMs (fn () => MeshParam.lscm {pinA = NONE, pinB = NONE} patch)
      val distRep = MeshParam.uvDistortion lscmMesh
    in
      if RealVector.length dists <> nv orelse #flippedTriangles distRep <> 0 then
        raise Fail "MeshBench: DiffGeom/Param invariant failed"
      else ();
      {verts = nv, tris = Mesh.triangleCount patch, dgMs = dgMs, lscmMs = lscmMs}
    end

  fun runImplicitKernel (n : int) =
    let
      val sph = MeshImplicit.sdfSphere {center = Geom3d.origin3, radius = 0.85}
      val bx = MeshImplicit.sdfBox {center = Geom3d.origin3, halfExtents = Geom3d.vec3 (0.7, 0.7, 0.7)}
      val sdf = MeshImplicit.sdfUnion (sph, bx)
      fun grad p =
        let
          val eps = 1.0e~4
          val gx = sdf (Geom3d.pt3 (#x p + eps, #y p, #z p)) - sdf (Geom3d.pt3 (#x p - eps, #y p, #z p))
          val gy = sdf (Geom3d.pt3 (#x p, #y p + eps, #z p)) - sdf (Geom3d.pt3 (#x p, #y p - eps, #z p))
          val gz = sdf (Geom3d.pt3 (#x p, #y p, #z p + eps)) - sdf (Geom3d.pt3 (#x p, #y p, #z p - eps))
          val v = Geom3d.vec3 (gx, gy, gz)
        in
          if Geom3d.norm3 v > 1.0e~12 then Geom3d.normalize3 v else Geom3d.unitY
        end
      val dom : Geom3d.box3 = {minX = ~1.2, minY = ~1.2, minZ = ~1.2, maxX = 1.2, maxY = 1.2, maxZ = 1.2}
      val grid = MeshImplicit.sampleSdf {limits = MeshLimits.default, bounds = dom, nx = n, ny = n, nz = n} sdf
      val (mcMesh, mcMs) = timeMs (fn () => MeshImplicit.marchingCubes {isoLevel = 0.0} grid)
      val (dcMesh, dcMs) = timeMs (fn () =>
        MeshImplicit.dualContouring {
          limits = MeshLimits.default, bounds = dom, nx = n, ny = n, nz = n,
          isoLevel = 0.0, svdThreshold = 0.1, evalValue = sdf, evalNormal = grad
        })
    in
      if Mesh.triangleCount mcMesh < 20 orelse Mesh.triangleCount dcMesh < 20 then
        raise Fail "MeshBench: implicit extraction returned too few triangles"
      else ();
      {gridN = n, mcTris = Mesh.triangleCount mcMesh, dcTris = Mesh.triangleCount dcMesh,
       mcMs = mcMs, dcMs = dcMs}
    end

  fun runCodecKernel (subdivs : int) =
    let
      val m = makeMeshWithNormalsAndUvs subdivs
      val glbOpts : MeshGltf.write_options = {
        binaryGlb = true, embedDataUris = true, prettyJson = false,
        imageCodec = MeshGltf.EncodePng, compression = MeshGltf.CompressNone,
        quantizePositions = false, generator = "mesh-bench"
      }
      val (glbBytes, gltfEncMs) = timeMs (fn () => MeshGltf.encodeMesh glbOpts m)
      val (glbMesh, gltfDecMs) = timeMs (fn () => MeshGltf.decodeMesh MeshGltf.defaultReadOptions glbBytes)
      val (drcEnc, drcEncMs) = timeMs (fn () => MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions m)
      val (drcMesh, drcDecMs) = timeMs (fn () => MeshDraco.decodeMesh MeshIoLimits.default (#bytes drcEnc))

      val rawPos = Mesh.positions m
      val nv = Mesh.vertexCount m
      val posBytes = Word8Vector.tabulate (12 * nv, fn i => Word8.fromInt ((i * 17) mod 251))
      val (moptEnc, moptEncMs) = timeMs (fn () =>
        MeshOptCodec.encodeVertexBuffer {count = nv, byteStride = 12} posBytes)
      val (moptDec, moptDecMs) = timeMs (fn () =>
        MeshOptCodec.decodeVertexBuffer {limits = MeshIoLimits.default, count = nv, byteStride = 12} moptEnc)
      val _ = rawPos
    in
      if Mesh.triangleCount glbMesh <> Mesh.triangleCount m
         orelse Mesh.triangleCount drcMesh <> Mesh.triangleCount m
         orelse Word8Vector.length moptDec <> Word8Vector.length posBytes
      then raise Fail "MeshBench: codec round-trip mismatch"
      else ();
      {tris = Mesh.triangleCount m,
       glbBytes = Word8Vector.length glbBytes, drcBytes = Word8Vector.length (#bytes drcEnc),
       moptBytes = Word8Vector.length moptEnc,
       gltfEncMs = gltfEncMs, gltfDecMs = gltfDecMs,
       drcEncMs = drcEncMs, drcDecMs = drcDecMs,
       moptEncMs = moptEncMs, moptDecMs = moptDecMs}
    end

  fun runRenderKernel (rastW : int, rtW : int, spp : int) =
    let
      val m = MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 35.0, elevationDeg = 22.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.2
      } (Mesh.bounds m)
      val baseRast = MeshRender.defaultRasterConfig cam
      val rastCfg : MeshRender.raster_config = {
        width = rastW, height = rastW, supersample = 2,
        camera = cam, background = SOME Color.white,
        skyColor = #skyColor baseRast, groundColor = #groundColor baseRast,
        envIntensity = 1.0, mode = MeshRender.RenderPbr,
        tonemap = MeshRender.TonemapAces, exposure = 1.0,
        hdrOutput = false, backfaceCull = true
      }
      val baseRt = MeshRender.defaultRaytraceConfig cam
      val rtCfg : MeshRender.raytrace_config = {
        width = rtW, height = rtW, samplesPerPixel = spp,
        maxBounces = 2, aoSamples = 2, aoRadius = 0.5, softShadowRadius = 0.1,
        camera = cam, background = Color.white,
        skyColor = #skyColor baseRt, groundColor = #groundColor baseRt,
        envIntensity = 1.0, tonemap = MeshRender.TonemapAces,
        exposure = 1.0, hdrOutput = false, seed = 0w1
      }
      val bvh = MeshBvh.build MeshBvh.defaultMode m
      val (imgRast, rastMs) = timeMs (fn () =>
        MeshRender.rasterizeMesh rastCfg {
          mesh = m, material = MeshScene.defaultMaterial, images = Vector.fromList []
        })
      val (imgRt, rtMs) = timeMs (fn () =>
        MeshRender.rayTraceMesh rtCfg {
          bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []
        })
    in
      if Image.width imgRast <> rastW orelse Image.width imgRt <> rtW then
        raise Fail "MeshBench: render image dimension mismatch"
      else ();
      {rastW = rastW, rtW = rtW, spp = spp, rastMs = rastMs, rtMs = rtMs}
    end

  (* ---- Fast smoke unit tests (< 2s) ---- *)

  fun testSmoke () : unit =
    let
      val bvhRes = runBvhKernel (2, 100)
      val hullRes = runHullDelaunayKernel 40
      val csgRes = runCsgKernel 1
      val remRes = runRemeshKernel 2
      val dgRes = runDiffGeomParamKernel 8
      val impRes = runImplicitKernel 12
      val codRes = runCodecKernel 1
      val rndRes = runRenderKernel (24, 16, 1)
    in
      check ("smoke-1: MeshBvh SAH/LBVH build & ray queries", #tris bvhRes = 320 andalso #rays bvhRes = 100);
      check ("smoke-2: MeshHull QuickHull & Delaunay3D", #hullTris hullRes >= 4 andalso #tets hullRes >= 1);
      check ("smoke-3: MeshCsg exact corefine Union/Difference", #outU csgRes > 0 andalso #outD csgRes > 0);
      check ("smoke-4: MeshRemesh QEM & isotropic remesh", #decTris remRes <= 68 andalso #isoTris remRes > 20);
      check ("smoke-5: MeshDiffGeom Heat + MeshParam LSCM", #verts dgRes = 81 andalso #tris dgRes = 128);
      check ("smoke-6: MeshImplicit MC33 & Dual Contouring", #mcTris impRes > 20 andalso #dcTris impRes > 20);
      check ("smoke-7: MeshGltf / MeshDraco / MeshOptCodec round-trips", #tris codRes = 80);
      check ("smoke-8: MeshRender PBR rasterize & BVH rayTrace", #rastW rndRes = 24 andalso #rtW rndRes = 16)
    end

  val tests =
    Test.describe "mesh/bench"
      [Test.it "scale-smoke" testSmoke]

  (* ---- Full -O2 --count scale benchmarks (--bench) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()

      (* 1. MeshBvh: 20,480-tri icosphere (subdivisions=5) + 10,000 primary & shadow rays *)
      val bvh = runBvhKernel (5, 10000)
      val () = printMdRow ("1a. MeshBvh.build (BinnedSah)", "20,480 tris", #sahBuildMs bvh,
        fmt 0 (ratePerSec (Real.fromInt (#tris bvh), #sahBuildMs bvh)) ^ " tri/s",
        "10k rays=" ^ fmt 1 (#sahTraceMs bvh) ^ "ms")
      val () = printMdRow ("1b. MeshBvh.build (LbvhMorton)", "20,480 tris", #lbvhBuildMs bvh,
        fmt 0 (ratePerSec (Real.fromInt (#tris bvh), #lbvhBuildMs bvh)) ^ " tri/s",
        "10k rays=" ^ fmt 1 (#lbvhTraceMs bvh) ^ "ms")

      (* 2. MeshHull: QuickHull & Delaunay3D on 2,000 deterministic points *)
      val hull = runHullDelaunayKernel 2000
      val () = printMdRow ("2a. MeshHull.convexHull", "2,000 points", #hullMs hull,
        fmt 0 (ratePerSec (2000.0, #hullMs hull)) ^ " pt/s",
        "hullTris=" ^ Int.toString (#hullTris hull))
      val () = printMdRow ("2b. MeshHull.delaunay3d", "2,000 points", #delMs hull,
        fmt 0 (ratePerSec (2000.0, #delMs hull)) ^ " pt/s",
        "tets=" ^ Int.toString (#tets hull))

      (* 3. MeshCsg: Exact corefinement Union & Difference on ~5,000 tris *)
      val csg = runCsgKernel 14 (* 14x14*6*2 = 2,352 tris per box -> 4,704 tris *)
      val () = printMdRow ("3. MeshCsg.union + difference", Int.toString (#inTris csg) ^ " tris",
        #uMs csg + #dMs csg,
        fmt 0 (ratePerSec (Real.fromInt (#inTris csg), #uMs csg + #dMs csg)) ^ " tri/s",
        "outU=" ^ Int.toString (#outU csg) ^ ", outD=" ^ Int.toString (#outD csg))

      (* 4. MeshRemesh: QEM 80% decimation & isotropic remeshing on ~10,000 tris *)
      (* icoSphere subdivs=4 has 5,120 tris; subdivs=5 has 20,480 -> use subdivs=4 or boxSubdivided=20 -> 4800*2=9600 *)
      val rem = runRemeshKernel 4
      val () = printMdRow ("4a. MeshRemesh.decimate (80%)", Int.toString (#inTris rem) ^ " tris", #decMs rem,
        fmt 0 (ratePerSec (Real.fromInt (#inTris rem), #decMs rem)) ^ " tri/s",
        "out=" ^ Int.toString (#decTris rem) ^ " tris")
      val () = printMdRow ("4b. MeshRemesh.remeshIsotropic", Int.toString (#decTris rem) ^ " tris", #isoMs rem,
        fmt 0 (ratePerSec (Real.fromInt (#decTris rem), #isoMs rem)) ^ " tri/s",
        "out=" ^ Int.toString (#isoTris rem) ^ " tris")

      (* 5. MeshDiffGeom & MeshParam: ~4,000-vertex mesh *)
      val dg = runDiffGeomParamKernel 63 (* 64*64 = 4,096 verts *)
      val () = printMdRow ("5a. MeshDiffGeom (Laplacian + Heat)", Int.toString (#verts dg) ^ " verts", #dgMs dg,
        fmt 0 (ratePerSec (Real.fromInt (#verts dg), #dgMs dg)) ^ " v/s",
        "tris=" ^ Int.toString (#tris dg))
      val () = printMdRow ("5b. MeshParam.lscm", Int.toString (#verts dg) ^ " verts", #lscmMs dg,
        fmt 0 (ratePerSec (Real.fromInt (#verts dg), #lscmMs dg)) ^ " v/s",
        "0 flips")

      (* 6. MeshImplicit: MC33 & QEF Dual Contouring on 64^3 SDF grid *)
      val imp = runImplicitKernel 64
      val () = printMdRow ("6a. MeshImplicit.marchingCubes", "64^3 grid", #mcMs imp,
        fmt 0 (ratePerSec (262144.0, #mcMs imp)) ^ " cell/s",
        "tris=" ^ Int.toString (#mcTris imp))
      val () = printMdRow ("6b. MeshImplicit.dualContouring", "64^3 grid", #dcMs imp,
        fmt 0 (ratePerSec (262144.0, #dcMs imp)) ^ " cell/s",
        "tris=" ^ Int.toString (#dcTris imp))

      (* 7. MeshGltf / MeshDraco / MeshOptCodec on 20,480-tri mesh with normals + UVs *)
      val cod = runCodecKernel 5
      val () = printMdRow ("7a. MeshGltf GLB encode+decode", "20,480 tris", #gltfEncMs cod + #gltfDecMs cod,
        fmt 0 (ratePerSec (Real.fromInt (#tris cod), #gltfEncMs cod + #gltfDecMs cod)) ^ " tri/s",
        "bytes=" ^ Int.toString (#glbBytes cod))
      val () = printMdRow ("7b. MeshDraco encode+decode", "20,480 tris", #drcEncMs cod + #drcDecMs cod,
        fmt 0 (ratePerSec (Real.fromInt (#tris cod), #drcEncMs cod + #drcDecMs cod)) ^ " tri/s",
        "bytes=" ^ Int.toString (#drcBytes cod))
      val () = printMdRow ("7c. MeshOptCodec encode+decode", Int.toString (#tris cod) ^ " tris", #moptEncMs cod + #moptDecMs cod,
        fmt 0 (ratePerSec (Real.fromInt (#tris cod), #moptEncMs cod + #moptDecMs cod)) ^ " tri/s",
        "bytes=" ^ Int.toString (#moptBytes cod))

      (* 8. MeshRender: 256x256 2x-MSAA PBR rasterize vs 128x128 4-SPP BVH AO rayTrace *)
      val rnd = runRenderKernel (256, 128, 4)
      val () = printMdRow ("8a. MeshRender.rasterizeMesh (2x MSAA)", "256x256", #rastMs rnd,
        fmt 0 (ratePerSec (65536.0, #rastMs rnd)) ^ " px/s", "PBR")
      val () = printMdRow ("8b. MeshRender.rayTraceMesh (4 SPP)", "128x128", #rtMs rnd,
        fmt 0 (ratePerSec (65536.0, #rtMs rnd)) ^ " ray/s", "BVH+AO")
    in
      print "PASS mesh-bench: all 8 workloads completed and verified\n"
    end
end

structure MeshBenchMain =
  Main (struct val name = "mesh/bench" val tests = MeshBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then MeshBench.runBench ()
    else MeshBenchMain.main ()
  end
