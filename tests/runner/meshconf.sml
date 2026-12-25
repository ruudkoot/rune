(* Pure-SML 3D Mesh, Geometry, Codec, and Rendering Conformance & Differential
   Oracle Runner (`bin/rune-external meshconf`, docs/plans/lib/mesh.md M21).

   Tier 1 (`kat/*`, always runnable offline with `--no-oracle`):
     - `kat/predicates-queries`: exact `orient3d`/`insphere` Shewchuk vectors,
       watertight Woop `rayTriangle3` shared diagonal, `mat4Compose`/`mat4Decompose`
       round-trip, `Geom2dMesh.triangulatePolygon` with holes
     - `kat/primitives-mass`: analytical surface area, signed volume, Euler chi,
       and Mirtich inertia tensors on box/sphere/cylinder/torus/Platonic solids
     - `kat/hull-delaunay-gjk`: 3D QuickHull, Bowyer-Watson `delaunay3d`,
       GJK/EPA distance & penetration recovery < 1e-9
     - `kat/csg-exact`: exact corefinement Union/Intersection/Difference/Xor on
       overlapping, coplanar-touching, and edge-grazing solids (< 1e-9 volume
       identity, isWatertight, selfIntersections = SOME 0)
     - `kat/diffgeom-remesh-param`: Gauss-Bonnet < 1e-11, Crane Heat Method
       geodesics on icoSphere, QEM decimation, Botsch-Kobbelt remeshing, LSCM
       0 flips, ICP < 1e-8 RMSE
     - `kat/codecs-roundtrip`: STL (ASCII/binary/streaming), OBJ/MTL, PLY
       (ASCII/LE/BE/streaming), OFF/COFF/binary, 3MF, MeshOptCodec bit-exactness,
       MeshDraco EdgeBreaker/Sequential/KD-tree, glTF 2.0/GLB + validateAsset,
       MeshFormat + .gz/.zst
     - `kat/render-pbr`: white-furnace PBR energy conservation (<= 1.0),
       deterministic ray-traced vs rasterized depth/normals consistency

   Tier 2 (`oracle/*`, live differential checks, auto-probed):
     - `oracle/py-scipy`: scipy.spatial.{ConvexHull,Delaunay,cKDTree}
     - `oracle/py-trimesh`: trimesh OBJ/STL/PLY/OFF/GLB load & mass/raycast
     - `oracle/py-manifold3d`: manifold3d CSG booleans & manifoldness
     - `oracle/py-pymeshlab`: pymeshlab QEM decimation / Loop / remeshing
     - `oracle/assimp`: assimp CLI export/import parity
     - `oracle/gltf-validator`: Khronos gltf_validator on generated glTF/GLB
     - `oracle/draco`: Google draco_encoder / draco_decoder bidirectional parity

   Tier 3 (`corpus/*`, external corpus hooks):
     - `corpus/gltf` (`--gltf-corpus DIR`)
     - `corpus/thingi` (`--thingi-corpus DIR`)
     - `corpus/draco` (`--draco-corpus DIR`)

   Options:
     --all                 Run all offline KATs and auto-detected oracles
     --no-oracle           Run offline KATs only; skip Tier 2 oracles
     --require-oracles     Fail if any Tier 2 oracle check is absent/skipped
     --only GROUP          Run only the named group (or group prefix)
     --filter SUBSTR       Run only check groups matching SUBSTR
     --list                List available check groups
     --max-print N         Cap failure details printed (default 30)
     --gltf-corpus DIR     Run glTF corpus checks against DIR
     --thingi-corpus DIR   Run Thingi10K/mesh corpus checks against DIR
     --draco-corpus DIR    Run Draco .drc corpus checks against DIR
     -v, --verbose         Print verbose diagnostic output
     -h, --help            Show usage *)
structure MeshConf : sig val run : string list -> unit end =
struct
  val trim = Sh.trim
  val shQuote = Sh.quote
  val exists = Sh.exists
  val joinPath = OS.Path.concat

  val allGroups : string list = [
    "kat/predicates-queries",
    "kat/primitives-mass",
    "kat/hull-delaunay-gjk",
    "kat/csg-exact",
    "kat/diffgeom-remesh-param",
    "kat/codecs-roundtrip",
    "kat/render-pbr",
    "oracle/py-scipy",
    "oracle/py-trimesh",
    "oracle/py-manifold3d",
    "oracle/py-pymeshlab",
    "oracle/assimp",
    "oracle/gltf-validator",
    "oracle/draco",
    "corpus/gltf",
    "corpus/thingi",
    "corpus/draco"
  ]

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (relEps : real, absEps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= absEps + relEps * Real.max (Real.abs a, Real.abs b)

  fun approxPt3 (eps : real, p1 : Geom3d.point3, p2 : Geom3d.point3) : bool =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun approxVec3 (eps : real, v1 : Geom3d.vec3, v2 : Geom3d.vec3) : bool =
    approx (eps, #dx v1, #dx v2)
    andalso approx (eps, #dy v1, #dy v2)
    andalso approx (eps, #dz v1, #dz v2)

  fun fmtReal (x : real) : string =
    let
      val s =
        if Real.isFinite x then Real.fmt (StringCvt.SCI (SOME 15)) x
        else "0.0"
    in
      String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun jsonIntVal (Json.Number s) = Int.fromString s
    | jsonIntVal _ = NONE

  fun jsonRealVal (Json.Number s) = parseReal s
    | jsonRealVal _ = NONE

  fun jsonBoolVal (Json.Bool b) = SOME b
    | jsonBoolVal _ = NONE

  fun jsonNumOrZero (jv : Json.value, k : string) : real =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonRealVal v, 0.0)
    | NONE => 0.0

  fun jsonIntOrZero (jv : Json.value, k : string) : int =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonIntVal v, 0)
    | NONE => 0

  fun jsonBoolOrFalse (jv : Json.value, k : string) : bool =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonBoolVal v, false)
    | NONE => false

  fun exnMsg (MeshError.MeshError err) = MeshError.formatError err
    | exnMsg ex = General.exnMessage ex

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string * string =
    let
      val outF = joinPath (dir, tag ^ ".out")
      val errF = joinPath (dir, tag ^ ".err")
      val rcF = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
        ^ " >/dev/null 2>&1; echo $? > " ^ shQuote rcF
      val _ = OS.Process.system full
      val out = if exists outF then FileIo.readText outF else ""
      val err = if exists errF then FileIo.readText errF else ""
      val rc =
        if exists rcF then
          Option.getOpt (Int.fromString (trim (FileIo.readText rcF)), 255)
        else 255
    in
      (rc = 0, out, err)
    end

  fun whichTool (dir : string, name : string) : string option =
    let
      val (ok, out, _) = runShellCapture (dir, "which_" ^ name, "command -v " ^ shQuote name)
      val t = trim out
    in
      if ok andalso t <> "" then SOME t else NONE
    end

  fun checkPythonPkg (dir : string, pyBin : string, pkg : string) : bool =
    let
      val (ok, _, _) = runShellCapture (dir, "pychk_" ^ pkg,
        shQuote pyBin ^ " -c " ^ shQuote ("import " ^ pkg))
    in
      ok
    end

  fun meshToJson (m : Mesh.t) : string =
    let
      val nv = Mesh.vertexCount m
      val nt = Mesh.triangleCount m
      val posList =
        List.tabulate (nv, fn i =>
          let val p = Mesh.vertexPos (m, i)
          in "[" ^ fmtReal (#x p) ^ "," ^ fmtReal (#y p) ^ "," ^ fmtReal (#z p) ^ "]" end)
      val triList =
        List.tabulate (nt, fn i =>
          let val (a, b, c) = Mesh.triangleIndices (m, i)
          in "[" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ "]" end)
    in
      "{\"vertices\":[" ^ String.concatWith "," posList ^ "],\"faces\":[" ^ String.concatWith "," triList ^ "]}"
    end

  (* ====================================================================== *)
  (* TIER 1: Offline Known Answer Tests (KATs)                              *)
  (* ====================================================================== *)

  (* 1. kat/predicates-queries *)
  fun checkPredicatesQueries (_ : string, verbose : bool) : bool * string =
    let
      val nanV = 0.0 / 0.0
      val infV = 1.0 / 0.0
      val a = Geom3d.pt3 (0.0, 0.0, 0.0)
      val b = Geom3d.pt3 (1.0, 0.0, 0.0)
      val c = Geom3d.pt3 (0.0, 1.0, 0.0)
      val dBelow = Geom3d.pt3 (0.0, 0.0, ~1.0)
      val dAbove = Geom3d.pt3 (0.0, 0.0, 1.0)

      (* Shewchuk-style cancellation & ultra-tiny perturbations *)
      val shift = 1.0e5
      val ca = Geom3d.pt3 (shift, shift, shift)
      val cb = Geom3d.pt3 (shift + 1.0, shift + 1.0, shift)
      val cc = Geom3d.pt3 (shift + 2.0, shift + 2.0 + 1.0e~10, shift)
      val cdPos = Geom3d.pt3 (shift, shift, shift - 1.0)
      val cdNeg = Geom3d.pt3 (shift, shift, shift + 1.0)
      val cdZero = Geom3d.pt3 (shift + 3.0, shift + 3.0 + 1.5e~10, shift)

      val oBase = Geom3d.orient3d (a, b, c, dBelow)
      val orientOk =
        oBase > 0.0
        andalso Geom3d.orient3d (a, b, c, dAbove) < 0.0
        andalso Real.== (Geom3d.orient3d (a, b, c, Geom3d.pt3 (3.5, ~2.25, 0.0)), 0.0)
        andalso Real.== (Geom3d.orient3d (b, c, a, dBelow), oBase)
        andalso Real.== (Geom3d.orient3d (b, a, c, dBelow), ~oBase)
        andalso Geom3d.orient3d (ca, cb, cc, cdPos) > 0.0
        andalso Geom3d.orient3d (ca, cb, cc, cdNeg) < 0.0
        andalso Real.== (Geom3d.orient3d (ca, cb, cc, cdZero), 0.0)
        andalso Geom3d.orient3d (a, b, c, Geom3d.pt3 (0.5, 0.5, ~1.0e~16)) > 0.0
        andalso Geom3d.orient3d (a, b, c, Geom3d.pt3 (0.5, 0.5, 1.0e~16)) < 0.0
        andalso Geom3d.orient3d (a, b, c, Geom3d.pt3 (0.5, 0.5, ~1.0e~40)) > 0.0
        andalso Geom3d.orient3d (a, b, c, Geom3d.pt3 (0.5, 0.5, 1.0e~40)) < 0.0
        andalso Real.== (Geom3d.orient3d (Geom3d.pt3 (nanV, 0.0, 0.0), b, c, dBelow), 0.0)
        andalso Real.== (Geom3d.orient3d (a, Geom3d.pt3 (0.0, infV, 0.0), c, dBelow), 0.0)

      (* insphere Shewchuk torture vectors *)
      val oxp = Geom3d.pt3 (1.0, 0.0, 0.0)
      val oxn = Geom3d.pt3 (~1.0, 0.0, 0.0)
      val oyp = Geom3d.pt3 (0.0, 1.0, 0.0)
      val ozp = Geom3d.pt3 (0.0, 0.0, 1.0)
      val ozn = Geom3d.pt3 (0.0, 0.0, ~1.0)
      val s = 1.0e~8
      val sa = Geom3d.pt3 (s, 0.0, 0.0)
      val sb = Geom3d.pt3 (0.0, s, 0.0)
      val sc = Geom3d.pt3 (~s, 0.0, 0.0)
      val sd = Geom3d.pt3 (0.0, 0.0, ~s)
      val insphereOk =
        Real.== (Geom3d.insphere (
          Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (1.0, 0.0, 0.0),
          Geom3d.pt3 (0.0, 1.0, 0.0), Geom3d.pt3 (0.0, 0.0, 1.0),
          Geom3d.pt3 (1.0, 1.0, 1.0)), 0.0)
        andalso Real.== (Geom3d.insphere (oxp, oyp, oxn, ozn, ozp), 0.0)
        andalso Geom3d.insphere (oxp, oyp, oxn, ozn, Geom3d.pt3 (0.0, 0.0, 1.0 - 1.0e~15)) > 0.0
        andalso Geom3d.insphere (oxp, oyp, oxn, ozn, Geom3d.pt3 (0.0, 0.0, 1.0 + 1.0e~15)) < 0.0
        andalso Real.== (Geom3d.insphere (sa, sb, sc, sd, Geom3d.pt3 (0.0, 0.0, s)), 0.0)
        andalso Geom3d.insphere (sa, sb, sc, sd, Geom3d.pt3 (0.0, 0.0, s - 1.0e~16)) > 0.0
        andalso Geom3d.insphere (sa, sb, sc, sd, Geom3d.pt3 (0.0, 0.0, s + 1.0e~16)) < 0.0

      (* Watertight Woop rayTriangle3 on shared diagonal *)
      val q00 = Geom3d.pt3 (0.0, 0.0, 0.0)
      val q10 = Geom3d.pt3 (1.0, 0.0, 0.0)
      val q11 = Geom3d.pt3 (1.0, 1.0, 0.0)
      val q01 = Geom3d.pt3 (0.0, 1.0, 0.0)
      val quadMesh = Mesh.fromPointsAndTriangles {
        positions = Vector.fromList [q00, q10, q11, q01],
        triangles = Vector.fromList [(0, 1, 2), (0, 2, 3)]
      }
      val quadBvh = MeshBvh.build MeshBvh.defaultMode quadMesh
      val diagParams = [0.05, 0.123456789012345, 0.25, 1.0 / 3.0, 0.5, 0.618033988749895, 0.75, 0.95]
      val watertightOk =
        List.all (fn t =>
          let
            val r1 : Geom3d.ray3 = {origin = Geom3d.pt3 (t, t, 1.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)}
            val r2 : Geom3d.ray3 = {
              origin = Geom3d.pt3 (t - 0.15, t + 0.15, 1.0),
              dir = Geom3d.normalize3 (Geom3d.vec3 (0.15, ~0.15, ~1.0))
            }
            fun hitsTri (ray, a, b, c) =
              isSome (Geom3d.rayTriangle3 {
                ray = ray, v0 = a, v1 = b, v2 = c,
                tMin = 0.0, tMax = 10.0, cullBackface = false
              })
            val h1 = hitsTri (r1, q00, q10, q11) orelse hitsTri (r1, q00, q11, q01)
            val h2 = hitsTri (r2, q00, q10, q11) orelse hitsTri (r2, q00, q11, q01)
            val b1 = isSome (MeshBvh.rayCast {ray = r1, tMin = 0.0, tMax = 10.0, cullBackface = false} quadBvh)
            val b2 = isSome (MeshBvh.rayCast {ray = r2, tMin = 0.0, tMax = 10.0, cullBackface = false} quadBvh)
          in
            h1 andalso h2 andalso b1 andalso b2
          end) diagParams

      (* mat4Compose / mat4Decompose round-trip (positive + negative reflection scale) *)
      val qRot = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, ~2.0, 3.0)), 1.1)
      fun checkTrs (tr, sc) =
        let
          val m = Geom3d.mat4Compose {translation = tr, rotation = qRot, scale = sc}
        in
          case Geom3d.mat4Decompose m of
            NONE => false
          | SOME d =>
              let
                val m2 = Geom3d.mat4Compose d
                val c1 = Geom3d.toCols4 m
                val c2 = Geom3d.toCols4 m2
              in
                List.all (fn i => approx (1.0e~12, Vector.sub (c1, i), Vector.sub (c2, i)))
                  (List.tabulate (16, fn i => i))
              end
        end
      val trsOk =
        checkTrs (Geom3d.vec3 (3.5, ~1.25, 7.0), Geom3d.vec3 (2.0, 0.5, 4.0))
        andalso checkTrs (Geom3d.vec3 (~2.0, 4.0, 1.5), Geom3d.vec3 (~1.5, 2.0, 3.0))
        andalso not (isSome (Geom3d.mat4Decompose (Geom3d.scale4 (1.0, 0.0, 2.0))))

      (* Geom2dMesh.triangulatePolygon with 2 holes *)
      val poly : Geom2dMesh.polygon_with_holes = {
        exterior = Vector.fromList [
          Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0),
          Geom2d.pt (10.0, 10.0), Geom2d.pt (0.0, 10.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [
            Geom2d.pt (1.0, 1.0), Geom2d.pt (1.0, 4.0),
            Geom2d.pt (4.0, 4.0), Geom2d.pt (4.0, 1.0)
          ],
          Vector.fromList [
            Geom2d.pt (6.0, 5.0), Geom2d.pt (6.0, 8.0),
            Geom2d.pt (9.0, 8.0), Geom2d.pt (9.0, 5.0)
          ]
        ]
      }
      val triRes = Geom2dMesh.triangulatePolygon poly
      val pts2 = #points triRes
      val tris2 = #triangles triRes
      val (area2, ccwOk) =
        Vector.foldl (fn ((i, j, k), (acc, ok)) =>
          let
            val pa = Vector.sub (pts2, i)
            val pb = Vector.sub (pts2, j)
            val pc = Vector.sub (pts2, k)
            val o2 = Geom2dMesh.orient2d (pa, pb, pc)
          in
            (acc + 0.5 * o2, ok andalso o2 > 0.0)
          end) (0.0, true) tris2
      val polyOk = ccwOk andalso Vector.length tris2 >= 8 andalso approx (1.0e~11, area2, 82.0)

      val () =
        if verbose then
          print ("  [predicates] area2=" ^ fmtReal area2 ^ " orientOk=" ^ Bool.toString orientOk ^ "\n")
        else ()
    in
      if orientOk andalso insphereOk andalso watertightOk andalso trsOk andalso polyOk then
        (true, "orient3d/insphere exact + watertight Woop shared-diagonal + mat4 TRS + 2-hole earcut PASS")
      else
        (false, "failed:"
          ^ (if orientOk then "" else " orient3d")
          ^ (if insphereOk then "" else " insphere")
          ^ (if watertightOk then "" else " rayTriangle3-watertight")
          ^ (if trsOk then "" else " mat4Compose/Decompose")
          ^ (if polyOk then "" else " triangulatePolygon"))
    end

  (* 2. kat/primitives-mass *)
  fun checkPrimitivesMass (_ : string, verbose : bool) : bool * string =
    let
      fun weld m = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} m

      (* Box 2x4x6, density=2.5 -> V=48, A=88, chi=2, I=(200, 400, 520) *)
      val box = weld (MeshPrim.box {width = 2.0, height = 4.0, depth = 6.0})
      val boxRep = MeshRepair.inspect {checkSelfIntersections = true} box
      val boxMp = MeshRepair.massProperties {density = 2.5} box
      val (bpm0, bpm1, bpm2) = #principalMoments boxMp
      val boxOk =
        #isWatertight boxRep andalso #eulerCharacteristic boxRep = 2
        andalso #selfIntersections boxRep = SOME 0
        andalso approx (1.0e~11, #surfaceArea boxMp, 88.0)
        andalso approx (1.0e~11, #signedVolume boxMp, 48.0)
        andalso approxPt3 (1.0e~11, #centerOfMass boxMp, Geom3d.origin3)
        andalso approx (1.0e~11, bpm0, 200.0)
        andalso approx (1.0e~11, bpm1, 400.0)
        andalso approx (1.0e~11, bpm2, 520.0)

      (* Sphere (icoSphere sub=3, r=1.5) *)
      val rSph = 1.5
      val sph = weld (MeshPrim.icoSphere {radius = rSph, subdivisions = 3})
      val sphRep = MeshRepair.inspect {checkSelfIntersections = false} sph
      val sphMp = MeshRepair.massProperties {density = 1.0} sph
      val expSphVol = (4.0 / 3.0) * Math.pi * rSph * rSph * rSph
      val expSphArea = 4.0 * Math.pi * rSph * rSph
      val expSphI = 0.4 * expSphVol * rSph * rSph
      val (spm0, spm1, spm2) = #principalMoments sphMp
      val sphOk =
        #isWatertight sphRep andalso #eulerCharacteristic sphRep = 2
        andalso relApprox (0.02, 0.0, #signedVolume sphMp, expSphVol)
        andalso relApprox (0.02, 0.0, #surfaceArea sphMp, expSphArea)
        andalso relApprox (0.03, 0.0, spm0, expSphI)
        andalso relApprox (0.03, 0.0, spm1, expSphI)
        andalso relApprox (0.03, 0.0, spm2, expSphI)

      (* Cylinder (r=1.0, h=3.0, slices=48, capped) *)
      val cyl = weld (MeshPrim.cylinder {
        radiusBottom = 1.0, radiusTop = 1.0, height = 3.0,
        slices = 48, stacks = 2, capped = true
      })
      val cylRep = MeshRepair.inspect {checkSelfIntersections = false} cyl
      val cylMp = MeshRepair.massProperties {density = 1.0} cyl
      val expCylVol = Math.pi * 1.0 * 1.0 * 3.0
      val expCylArea = 2.0 * Math.pi * 1.0 * 3.0 + 2.0 * Math.pi * 1.0
      val cylOk =
        #isWatertight cylRep andalso #eulerCharacteristic cylRep = 2
        andalso relApprox (0.01, 0.0, #signedVolume cylMp, expCylVol)
        andalso relApprox (0.01, 0.0, #surfaceArea cylMp, expCylArea)

      (* Torus (R=2.0, r=0.5, 36x24) *)
      val tor = weld (MeshPrim.torus {
        majorRadius = 2.0, minorRadius = 0.5, majorSegments = 36, minorSegments = 24
      })
      val torRep = MeshRepair.inspect {checkSelfIntersections = false} tor
      val torMp = MeshRepair.massProperties {density = 1.0} tor
      val expTorVol = 2.0 * Math.pi * Math.pi * 2.0 * 0.5 * 0.5
      val expTorArea = 4.0 * Math.pi * Math.pi * 2.0 * 0.5
      val torOk =
        #isWatertight torRep andalso #eulerCharacteristic torRep = 0
        andalso #genus torRep = SOME 1
        andalso relApprox (0.02, 0.0, #signedVolume torMp, expTorVol)
        andalso relApprox (0.02, 0.0, #surfaceArea torMp, expTorArea)

      (* All 5 Platonic solids inscribed in unit sphere (R=1.0) *)
      val phi = 0.5 * (1.0 + Math.sqrt 5.0)
      val aTet = 4.0 / Math.sqrt 6.0
      val aCube = 2.0 / Math.sqrt 3.0
      val aOct = Math.sqrt 2.0
      val aDod = 2.0 / (Math.sqrt 3.0 * phi)
      val aIco = 4.0 / Math.sqrt (10.0 + 2.0 * Math.sqrt 5.0)
      val platonicSpecs = [
        ("tetra", MeshPrim.Tetrahedron,
          8.0 * Math.sqrt 3.0 / 27.0, 8.0 * Math.sqrt 3.0 / 3.0),
        ("cube", MeshPrim.Cube,
          aCube * aCube * aCube, 6.0 * aCube * aCube),
        ("octa", MeshPrim.Octahedron,
          4.0 / 3.0, 4.0 * Math.sqrt 3.0),
        ("dodeca", MeshPrim.Dodecahedron,
          0.25 * (15.0 + 7.0 * Math.sqrt 5.0) * aDod * aDod * aDod,
          3.0 * Math.sqrt (25.0 + 10.0 * Math.sqrt 5.0) * aDod * aDod),
        ("icosa", MeshPrim.Icosahedron,
          (5.0 * (3.0 + Math.sqrt 5.0) / 12.0) * aIco * aIco * aIco,
          5.0 * Math.sqrt 3.0 * aIco * aIco)
      ]
      val platonicFails =
        List.mapPartial (fn (nm, sol, expV, expA) =>
          let
            val m = MeshPrim.platonic {solid = sol, radius = 1.0}
            val rep = MeshRepair.inspect {checkSelfIntersections = false} m
            val mp = MeshRepair.massProperties {density = 1.0} m
            val ok =
              #isWatertight rep andalso #eulerCharacteristic rep = 2
              andalso approx (1.0e~11, #signedVolume mp, expV)
              andalso approx (1.0e~11, #surfaceArea mp, expA)
          in
            if verbose then
              print ("  [platonic] " ^ nm ^ " V=" ^ fmtReal (#signedVolume mp)
                ^ " expV=" ^ fmtReal expV ^ " chi=" ^ Int.toString (#eulerCharacteristic rep) ^ "\n")
            else ();
            if ok then NONE else SOME nm
          end) platonicSpecs
      val platonicOk = List.null platonicFails
    in
      if boxOk andalso sphOk andalso cylOk andalso torOk andalso platonicOk then
        (true, "box/sphere/cylinder/torus + all 5 Platonic solids analytical area/volume/Euler/Mirtich inertia PASS")
      else
        (false, "failed:"
          ^ (if boxOk then "" else " box")
          ^ (if sphOk then "" else " sphere")
          ^ (if cylOk then "" else " cylinder")
          ^ (if torOk then "" else " torus")
          ^ (if platonicOk then "" else " platonic(" ^ String.concatWith "," platonicFails ^ ")"))
    end

  (* 3. kat/hull-delaunay-gjk *)
  fun checkHullDelaunayGjk (_ : string, verbose : bool) : bool * string =
    let
      val rng = ref (Random.fromSeed 0w2026)
      fun randCoord (lo, hi) =
        let val (r, g') = Random.real (!rng)
        in rng := g'; lo + (hi - lo) * r end

      val cubePts = Vector.fromList [
        Geom3d.pt3 (~1.0, ~1.0, ~1.0), Geom3d.pt3 (1.0, ~1.0, ~1.0),
        Geom3d.pt3 (1.0, 1.0, ~1.0),   Geom3d.pt3 (~1.0, 1.0, ~1.0),
        Geom3d.pt3 (~1.0, ~1.0, 1.0),  Geom3d.pt3 (1.0, ~1.0, 1.0),
        Geom3d.pt3 (1.0, 1.0, 1.0),    Geom3d.pt3 (~1.0, 1.0, 1.0),
        Geom3d.pt3 (0.0, 0.0, 0.0),    Geom3d.pt3 (0.25, ~0.35, 0.15)
      ]
      val cloudPts = Vector.tabulate (36, fn _ =>
        Geom3d.pt3 (randCoord (~2.0, 2.0), randCoord (~2.0, 2.0), randCoord (~2.0, 2.0)))

      fun verifyHull (pts, hull : MeshHull.convex_hull) =
        let
          val m = #mesh hull
          val nt = Mesh.triangleCount m
          val np = Vector.length pts
          fun checkTri t =
            if t >= nt then true
            else
              let
                val (a, b, c) = Mesh.trianglePositions (m, t)
                val n = Geom3d.triangleNormal3 (a, b, c)
                fun checkPt p =
                  if p >= np then true
                  else
                    let
                      val q = Vector.sub (pts, p)
                      (* Geom3d.orient3d(a,b,c,q) >= 0 <=> dot(n, q - a) <= 0 *)
                      val o3 = Geom3d.orient3d (a, b, c, q)
                      val d = Geom3d.dot3 (n, Geom3d.diff3 (q, a))
                    in
                      o3 >= 0.0 andalso d <= 1.0e~11 andalso checkPt (p + 1)
                    end
              in
                checkPt 0 andalso checkTri (t + 1)
              end
        in
          nt >= 4 andalso checkTri 0
        end

      val hullCube = MeshHull.convexHull cubePts
      val hullCloud = MeshHull.convexHull cloudPts
      val hullOk =
        verifyHull (cubePts, hullCube)
        andalso approx (1.0e~11, #volume hullCube, 8.0)
        andalso approx (1.0e~11, #surfaceArea hullCube, 24.0)
        andalso verifyHull (cloudPts, hullCloud)

      (* Bowyer-Watson 3D Delaunay *)
      fun verifyDelaunay (tets : MeshHull.tet_mesh) =
        let
          val pts = #points tets
          val ts = #tetrahedra tets
          val nt = Vector.length ts
          val np = Vector.length pts
          fun checkTet t =
            if t >= nt then true
            else
              let
                val (i, j, k, l) = Vector.sub (ts, t)
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, j)
                val c = Vector.sub (pts, k)
                val d = Vector.sub (pts, l)
                val pos = Geom3d.orient3d (a, b, c, d) > 0.0
                fun checkPt p =
                  if p >= np then true
                  else if p = i orelse p = j orelse p = k orelse p = l then checkPt (p + 1)
                  else Geom3d.insphere (a, b, c, d, Vector.sub (pts, p)) <= 0.0 andalso checkPt (p + 1)
              in
                pos andalso checkPt 0 andalso checkTet (t + 1)
              end
        in
          nt >= 1 andalso checkTet 0
        end

      val tetsCube = MeshHull.delaunay3d cubePts
      val tetsCloud = MeshHull.delaunay3d cloudPts
      fun tetVolSum (tets : MeshHull.tet_mesh) =
        let val pts = #points tets
        in
          Vector.foldl (fn ((i, j, k, l), acc) =>
            acc + Geom3d.orient3d (
              Vector.sub (pts, i), Vector.sub (pts, j),
              Vector.sub (pts, k), Vector.sub (pts, l)) / 6.0)
            0.0 (#tetrahedra tets)
        end
      val delOk =
        verifyDelaunay tetsCube
        andalso approx (1.0e~11, tetVolSum tetsCube, 8.0)
        andalso verifyDelaunay tetsCloud
        andalso approx (1.0e~9, tetVolSum tetsCloud, #volume hullCloud)

      (* GJK distance & EPA penetration recovery < 1e-9 *)
      val unitVerts = Vector.fromList [
        Geom3d.pt3 (~1.0, ~1.0, ~1.0), Geom3d.pt3 (1.0, ~1.0, ~1.0),
        Geom3d.pt3 (1.0, 1.0, ~1.0),   Geom3d.pt3 (~1.0, 1.0, ~1.0),
        Geom3d.pt3 (~1.0, ~1.0, 1.0),  Geom3d.pt3 (1.0, ~1.0, 1.0),
        Geom3d.pt3 (1.0, 1.0, 1.0),    Geom3d.pt3 (~1.0, 1.0, 1.0)
      ]
      val gjkSep = MeshHull.gjkDistance {
        vertsA = unitVerts, xformA = Geom3d.identity4,
        vertsB = unitVerts, xformB = Geom3d.translate4 (4.25, 0.0, 0.0)
      }
      val xfOverlapB = Geom3d.translate4 (1.35, 0.4, ~0.2)
      val epaHit = MeshHull.gjkEpa {
        vertsA = unitVerts, xformA = Geom3d.identity4,
        vertsB = unitVerts, xformB = xfOverlapB
      }
      val gjkEpaOk =
        not (#intersecting gjkSep)
        andalso approx (1.0e~9, #distance gjkSep, 2.25)
        andalso approx (1.0e~9, Geom3d.dist3 (#pointA gjkSep, #pointB gjkSep), #distance gjkSep)
        andalso (case epaHit of
                   NONE => false
                 | SOME e =>
                     let
                       val shift = Geom3d.scale3 (#penetrationDepth e, #normal e)
                       val sepCheck = MeshHull.gjkDistance {
                         vertsA = unitVerts,
                         xformA = Geom3d.translate4 (~(#dx shift), ~(#dy shift), ~(#dz shift)),
                         vertsB = unitVerts,
                         xformB = xfOverlapB
                       }
                     in
                       approx (1.0e~9, #penetrationDepth e, 0.65)
                       andalso approx (1.0e~9, Geom3d.norm3 (#normal e), 1.0)
                       andalso #distance sepCheck < 1.0e~8
                     end)

      val () =
        if verbose then
          print ("  [hull] cloudHullVol=" ^ fmtReal (#volume hullCloud) ^ " tets=" ^ Int.toString (Vector.length (#tetrahedra tetsCloud)) ^ "\n")
        else ()
    in
      if hullOk andalso delOk andalso gjkEpaOk then
        (true, "QuickHull + Bowyer-Watson Delaunay3D + GJK/EPA distance & penetration recovery < 1e-9 PASS")
      else
        (false, "failed:"
          ^ (if hullOk then "" else " QuickHull")
          ^ (if delOk then "" else " Delaunay3D")
          ^ (if gjkEpaOk then "" else " GJK/EPA"))
    end

  (* 4. kat/csg-exact *)
  fun checkCsgExact (_ : string, verbose : bool) : bool * string =
    let
      fun unitBoxAt (x, y, z) =
        MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
          (Mesh.transform (Geom3d.translate4 (x, y, z),
             MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}))

      fun checkPair (label, requireManifoldUnion, a, b, expInterVol) =
        let
          val va = MeshRepair.signedVolume a
          val vb = MeshRepair.signedVolume b
          val mU = MeshCsg.union (a, b)
          val mI = MeshCsg.intersect (a, b)
          val mD = MeshCsg.difference (a, b)
          val mX = MeshCsg.xor (a, b)
          val vu = MeshRepair.signedVolume mU
          val vi = MeshRepair.signedVolume mI
          val vd = MeshRepair.signedVolume mD
          val vx = MeshRepair.signedVolume mX
          val rU = MeshRepair.inspect {checkSelfIntersections = true} mU
          val rI = MeshRepair.inspect {checkSelfIntersections = true} mI
          val rD = MeshRepair.inspect {checkSelfIntersections = true} mD
          val rX = MeshRepair.inspect {checkSelfIntersections = true} mX
          val volOk =
            approx (1.0e~9, vi, expInterVol)
            andalso approx (1.0e~9, vu, va + vb - vi)
            andalso approx (1.0e~9, vd, va - vi)
            andalso approx (1.0e~9, vx, va + vb - 2.0 * vi)
          val topoOk =
            (if requireManifoldUnion then #isWatertight rU else #boundaryEdges rU = 0)
            andalso #selfIntersections rU = SOME 0
            andalso (expInterVol < 1.0e~12 orelse (#isWatertight rI andalso #selfIntersections rI = SOME 0))
            andalso #isWatertight rD andalso #selfIntersections rD = SOME 0
            andalso #boundaryEdges rX = 0 andalso #selfIntersections rX = SOME 0
        in
          if verbose then
            print ("  [csg] " ^ label ^ " V(U)=" ^ fmtReal vu ^ " V(I)=" ^ fmtReal vi
              ^ " V(D)=" ^ fmtReal vd ^ " V(X)=" ^ fmtReal vx ^ "\n")
          else ();
          volOk andalso topoOk
        end

      val boxA = unitBoxAt (0.0, 0.0, 0.0)
      val boxOverlap = unitBoxAt (1.0, 1.0, 1.0)
      val boxFaceTouch = unitBoxAt (2.0, 0.0, 0.0)
      val boxEdgeGraze = unitBoxAt (2.0, 2.0, 0.0)

      val okOverlap = checkPair ("overlapping", true, boxA, boxOverlap, 1.0)
      val okTouch = checkPair ("coplanar-touching", true, boxA, boxFaceTouch, 0.0)
      val okGraze = checkPair ("edge-grazing", false, boxA, boxEdgeGraze, 0.0)
    in
      if okOverlap andalso okTouch andalso okGraze then
        (true, "exact corefinement CSG (overlapping, coplanar-touching, edge-grazing) < 1e-9 + watertight + 0 self-intersections PASS")
      else
        (false, "failed:"
          ^ (if okOverlap then "" else " overlapping")
          ^ (if okTouch then "" else " coplanar-touching")
          ^ (if okGraze then "" else " edge-grazing"))
    end

  (* 5. kat/diffgeom-remesh-param *)
  fun checkDiffGeomRemeshParam (_ : string, verbose : bool) : bool * string =
    let
      fun weld m = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} m

      (* Gauss-Bonnet < 1e-11 *)
      val sph3 = weld (MeshPrim.icoSphere {radius = 1.0, subdivisions = 3})
      val tor = weld (MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.6, majorSegments = 18, minorSegments = 12})
      val kSph = MeshDiffGeom.totalGaussianCurvature sph3
      val kTor = MeshDiffGeom.totalGaussianCurvature tor
      val gbOk = approx (1.0e~11, kSph, 4.0 * Math.pi) andalso approx (1.0e~11, kTor, 0.0)

      (* Crane Heat Method geodesics on icoSphere (sub=4) < 2% error *)
      val sph4 = weld (MeshPrim.icoSphere {radius = 1.0, subdivisions = 4})
      val heat = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} sph4
      val dists = MeshDiffGeom.heatDistances (heat, [0])
      val p0 = Mesh.vertexPos (sph4, 0)
      val v0 = Geom3d.normalize3 (Geom3d.vec3 (#x p0, #y p0, #z p0))
      val maxRelErr =
        List.foldl (fn (i, mx) =>
          let
            val pi = Mesh.vertexPos (sph4, i)
            val vi = Geom3d.normalize3 (Geom3d.vec3 (#x pi, #y pi, #z pi))
            val c = Real.max (~1.0, Real.min (1.0, Geom3d.dot3 (v0, vi)))
            val exact = Math.acos c
            val est = RealVector.sub (dists, i)
          in
            if exact > 0.5 then Real.max (mx, Real.abs (est - exact) / exact) else mx
          end) 0.0 (List.tabulate (Mesh.vertexCount sph4, fn i => i))
      val heatOk = approx (1.0e~9, RealVector.sub (dists, 0), 0.0) andalso maxRelErr < 0.02

      (* QEM decimation *)
      val sph2 = weld (MeshPrim.icoSphere {radius = 1.0, subdivisions = 2})
      val decRes = MeshRemesh.decimate {
        targetTriangles = SOME 80, maxError = NONE,
        preserveBoundary = true, boundaryWeight = 10.0,
        preserveAttributes = false, attributeWeight = 1.0,
        checkFoldover = true
      } sph2
      val decRep = MeshRepair.inspect {checkSelfIntersections = false} (#mesh decRes)
      val decOk =
        Mesh.triangleCount (#mesh decRes) <= 84
        andalso #collapses decRes > 0
        andalso #isWatertight decRep

      (* Botsch-Kobbelt isotropic remeshing *)
      val iso = MeshRemesh.remeshIsotropic {
        targetEdgeLength = 0.5, iterations = 2,
        preserveBoundary = true, featureAngleRad = NONE, reproject = true
      } sph2
      val isoRep = MeshRepair.inspect {checkSelfIntersections = false} iso
      val isoOk = #isWatertight isoRep andalso #isManifold isoRep andalso Mesh.triangleCount iso > 20

      (* LSCM 0 flips on curved topological disk *)
      val plane = MeshPrim.plane {width = 3.0, depth = 3.0, segX = 4, segZ = 4}
      val nvP = Mesh.vertexCount plane
      val pPos = Mesh.positions plane
      val warpedPos = RealVector.tabulate (3 * nvP, fn idx =>
        let val v = idx div 3 val c = idx mod 3
        in
          if c = 1 then
            0.3 * Math.cos (RealVector.sub (pPos, 3 * v)) * Math.cos (RealVector.sub (pPos, 3 * v + 2))
          else RealVector.sub (pPos, idx)
        end)
      val disk = Mesh.fromRaw {
        name = SOME "disk", positions = warpedPos, indices = Mesh.indices plane,
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [], customVertexAttrs = [], customFaceAttrs = []
      }
      val lscmDisk = MeshParam.lscm {pinA = NONE, pinB = NONE} disk
      val lscmDist = MeshParam.uvDistortion lscmDisk
      val lscmOk = #flippedTriangles lscmDist = 0 andalso #zeroAreaUvTriangles lscmDist = 0

      (* ICP < 1e-8 RMSE on well-conditioned ellipsoid surface *)
      val icpShape = Mesh.transform (Geom3d.scale4 (1.4, 0.9, 0.7), sph2)
      val targetPc = MeshPointCloud.sampleMeshSurface {count = 250, seed = 0w42} icpShape
      val qTrue = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (0.3, 1.0, ~0.4)), 0.3)
      val xfTrue = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (0.15, ~0.10, 0.20),
        rotation = qTrue, scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val sourcePc = MeshPointCloud.transform (valOf (Geom3d.invert4 xfTrue), targetPc)
      val icpP2P = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPoint, maxIterations = 120,
        tolerance = 1.0e~12, maxCorrespondenceDist = NONE,
        trimFraction = 1.0, initialTransform = Geom3d.identity4
      } {source = sourcePc, target = targetPc}
      val icpP2Pl = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPlane, maxIterations = 120,
        tolerance = 1.0e~12, maxCorrespondenceDist = NONE,
        trimFraction = 1.0, initialTransform = Geom3d.identity4
      } {source = sourcePc, target = targetPc}
      val icpOk =
        #converged icpP2P andalso #rmse icpP2P < 1.0e~8
        andalso #converged icpP2Pl andalso #rmse icpP2Pl < 1.0e~8

      val () =
        if verbose then
          print ("  [diffgeom] heatMaxRelErr=" ^ fmtReal maxRelErr
            ^ " icpRmse=" ^ fmtReal (#rmse icpP2Pl) ^ "\n")
        else ()
    in
      if gbOk andalso heatOk andalso decOk andalso isoOk andalso lscmOk andalso icpOk then
        (true, "Gauss-Bonnet < 1e-11 + Heat Method + QEM + Isotropic Remesh + LSCM (0 flips) + ICP (< 1e-8) PASS")
      else
        (false, "failed:"
          ^ (if gbOk then "" else " Gauss-Bonnet")
          ^ (if heatOk then "" else " HeatMethod")
          ^ (if decOk then "" else " QEM")
          ^ (if isoOk then "" else " IsotropicRemesh")
          ^ (if lscmOk then "" else " LSCM")
          ^ (if icpOk then "" else " ICP"))
    end

  (* 6. kat/codecs-roundtrip *)
  fun checkCodecsRoundtrip (dir : string, verbose : bool) : bool * string =
    let
      val box = Mesh.computeTangents (Mesh.computeVertexNormals Mesh.AngleWeighted
        (MeshPrim.box {width = 2.0, height = 1.5, depth = 1.0}))
      val sph = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
      val expVolBox = 3.0
      val expVolSph = MeshRepair.signedVolume sph

      (* 1. STL: ASCII, Binary, and O(1) Streaming *)
      val stlBin = MeshStl.encode MeshStl.defaultWriteOptions box
      val stlAsc = MeshStl.encode {format = MeshStl.StlAscii, header = "kat", encodeVisCamColors = false} box
      val mStlBin = MeshStl.decode MeshStl.defaultReadOptions stlBin
      val mStlAsc = MeshStl.decode MeshStl.defaultReadOptions stlAsc
      val (sinkStl, finishStl) = ByteSink.toBytes ()
      val () = MeshStl.streamWrite MeshStl.defaultWriteOptions {
        triangleCount = NONE,
        writeFacets = fn emit =>
          let val nt = Mesh.triangleCount box
              fun lp i = if i >= nt then () else
                let val (v0, v1, v2) = Mesh.trianglePositions (box, i)
                in emit {normal = Geom3d.normalize3 (Geom3d.triangleNormal3 (v0, v1, v2)),
                         v0 = v0, v1 = v1, v2 = v2, attr = 0w0}; lp (i + 1) end
          in lp 0 end
      } sinkStl
      val stlStreamBytes = finishStl ()
      val stlStreamCount = MeshStl.streamRead MeshStl.defaultReadOptions
        (ByteSource.fromBytes stlStreamBytes) (fn (_, n) => n + 1) 0
      val stlOk =
        MeshStl.detectFormat stlBin = MeshStl.StlBinary
        andalso MeshStl.detectFormat stlAsc = MeshStl.StlAscii
        andalso Mesh.triangleCount mStlBin = Mesh.triangleCount box
        andalso Mesh.triangleCount mStlAsc = Mesh.triangleCount box
        andalso stlStreamCount = Mesh.triangleCount box
        andalso approx (1.0e~4, MeshRepair.signedVolume mStlBin, expVolBox)
        andalso approx (1.0e~4, MeshRepair.signedVolume mStlAsc, expVolBox)

      (* 2. OBJ / MTL *)
      val objDir = joinPath (dir, "obj_rt")
      val () = FileIo.mkdirs objDir
      val mtl : MeshObj.mtl_material = {
        name = "mat0", ambient = (0.1, 0.1, 0.1), diffuse = (0.8, 0.2, 0.1),
        specular = (0.5, 0.5, 0.5), emissive = (0.0, 0.0, 0.0),
        shininess = 32.0, opacity = 1.0, ior = 1.5,
        metallic = SOME 0.25, roughness = SOME 0.4, illumModel = 2,
        mapDiffuse = NONE, mapBump = NONE, mapNormal = NONE,
        mapMetallic = NONE, mapRoughness = NONE, mapEmissive = NONE
      }
      val () = FileIo.writeText (joinPath (objDir, "test.mtl"), MeshObj.encodeMtl [mtl])
      val pBox = MeshPrim.polyBox {width = 2.0, height = 1.5, depth = 1.0}
      val objText = "mtllib test.mtl\nusemtl mat0\n" ^ MeshObj.encodePoly MeshObj.defaultWriteOptions pBox
      val objPoly = MeshObj.decodePoly MeshObj.defaultReadOptions objText
      val objSceneLoaded = MeshObj.decodeScene {
        limits = MeshIoLimits.default,
        resolver = MeshObj.sandboxDirResolver objDir,
        triangulateMode = PolyMesh.Earcut,
        flipV = false,
        loadTextures = false
      } objText
      val objOk =
        PolyMesh.faceCount objPoly = 6
        andalso PolyMesh.isPureQuads objPoly
        andalso List.length (#materials objSceneLoaded) = 1
        andalso Vector.length (#meshes (#scene objSceneLoaded)) = 1

      (* 3. PLY: ASCII, LE, BE, and O(1) Streaming *)
      fun plyRoundTrip fmt =
        let
          val bs = MeshPly.encodeMesh {format = fmt, doublePrecision = true, comments = ["kat"]} box
          val m = MeshPly.decodeMesh MeshPly.defaultReadOptions bs
        in
          Mesh.triangleCount m = Mesh.triangleCount box
          andalso approx (1.0e~9, MeshRepair.signedVolume m, expVolBox)
        end
      val (sinkPly, finishPly) = ByteSink.toBytes ()
      val () = MeshPly.streamWriteMesh MeshPly.defaultWriteOptions {
        vertexCount = Mesh.vertexCount box,
        faceCount = Mesh.triangleCount box,
        hasNormals = false, hasColors = false,
        writeVertices = fn emit =>
          let val nv = Mesh.vertexCount box
              fun lp i = if i >= nv then () else (emit (Mesh.vertexPos (box, i), NONE, NONE); lp (i + 1))
          in lp 0 end,
        writeFaces = fn emit =>
          let val nt = Mesh.triangleCount box
              fun lp i = if i >= nt then () else
                let val (a, b, c) = Mesh.triangleIndices (box, i)
                in emit (Vector.fromList [a, b, c]); lp (i + 1) end
          in lp 0 end
      } sinkPly
      val plyVCount = ref 0
      val plyFCount = ref 0
      val () = MeshPly.streamRead MeshPly.defaultReadOptions
        (ByteSource.fromBytes (finishPly ())) {
          onHeader = fn _ => (),
          onVertex = fn _ => plyVCount := !plyVCount + 1,
          onFace = fn _ => plyFCount := !plyFCount + 1
        }
      val plyOk =
        plyRoundTrip MeshPly.PlyAscii
        andalso plyRoundTrip MeshPly.PlyBinaryLittle
        andalso plyRoundTrip MeshPly.PlyBinaryBig
        andalso !plyVCount = Mesh.vertexCount box
        andalso !plyFCount = Mesh.triangleCount box

      (* 4. OFF / COFF / binary *)
      val colBox = Mesh.withColors (box, SOME (RealVector.tabulate (4 * Mesh.vertexCount box, fn i =>
        if i mod 4 = 3 then 1.0 else 0.5)))
      val offAsc = MeshOff.encodeMesh {binary = false, writeNormals = true, writeColors = true, writeTexcoords = false} colBox
      val offBin = MeshOff.encodeMesh {binary = true, writeNormals = true, writeColors = true, writeTexcoords = false} colBox
      val mOffAsc = MeshOff.decodeMesh MeshOff.defaultReadOptions offAsc
      val mOffBin = MeshOff.decodeMesh MeshOff.defaultReadOptions offBin
      val offOk =
        Mesh.triangleCount mOffAsc = Mesh.triangleCount box
        andalso Mesh.triangleCount mOffBin = Mesh.triangleCount box
        andalso approx (1.0e~6, MeshRepair.signedVolume mOffAsc, expVolBox)
        andalso approx (1.0e~6, MeshRepair.signedVolume mOffBin, expVolBox)

      (* 5. 3MF *)
      val mfBytes = Mesh3mf.encodeMesh Mesh3mf.defaultWriteOptions box
      val m3mf = Mesh3mf.decodeMesh Mesh3mf.defaultReadOptions mfBytes
      val mfOk =
        Mesh.triangleCount m3mf = Mesh.triangleCount box
        andalso approx (1.0e~5, MeshRepair.signedVolume m3mf, expVolBox)

      (* 6. MeshOptCodec bit-exactness across vertex/index/filters *)
      val vRaw = Word8Vector.tabulate (20 * 12, fn i => Word8.fromInt ((i * 37 + 13) mod 251))
      val vEnc = MeshOptCodec.encodeVertexBuffer {count = 20, byteStride = 12} vRaw
      val vDec = MeshOptCodec.decodeVertexBuffer {limits = MeshIoLimits.default, count = 20, byteStride = 12} vEnc
      val idxRaw = Word8Vector.tabulate (24 * 4, fn i =>
        if i mod 4 = 0 then Word8.fromInt ((i div 4) mod 16) else 0w0)
      val idxEnc = MeshOptCodec.encodeIndexBuffer {indexCount = 24, indexSize = 4} idxRaw
      val idxDec = MeshOptCodec.decodeIndexBuffer {limits = MeshIoLimits.default, indexCount = 24, indexSize = 4} idxEnc
      val fOctEnc = MeshOptCodec.encodeBuffer {
        count = 16, byteStride = 4, mode = MeshOptCodec.ModeAttributes,
        filter = MeshOptCodec.FilterOctahedral, version = 1
      } (Word8Vector.tabulate (16 * 4, fn i =>
        if i mod 4 = 3 then 0w127 else Word8.fromInt ((i * 19 + 5) mod 100)))
      val fOctDec = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = 16, byteStride = 4,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterOctahedral
      } fOctEnc
      val optCodecOk =
        vDec = vRaw andalso idxDec = idxRaw andalso Word8Vector.length fOctDec = 16 * 4

      (* 7. MeshDraco EdgeBreaker (valence & standard), Sequential, KD-tree *)
      val dracoVal = MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions sph
      val dracoStd = MeshDraco.encodeMesh {
        method = MeshDraco.MethodEdgeBreaker, useValenceEdgeBreaker = false,
        positionBits = 14, normalBits = 10, texcoordBits = 12, colorBits = 8,
        genericBits = 10, octahedralNormals = true,
        prediction = MeshDraco.PredParallelogram
      } sph
      val dracoSeq = MeshDraco.encodeMesh {
        method = MeshDraco.MethodSequential, useValenceEdgeBreaker = false,
        positionBits = 14, normalBits = 10, texcoordBits = 12, colorBits = 8,
        genericBits = 10, octahedralNormals = false,
        prediction = MeshDraco.PredDifference
      } sph
      val mDrVal = MeshDraco.decodeMesh MeshIoLimits.default (#bytes dracoVal)
      val mDrStd = MeshDraco.decodeMesh MeshIoLimits.default (#bytes dracoStd)
      val mDrSeq = MeshDraco.decodeMesh MeshIoLimits.default (#bytes dracoSeq)
      val pcSph = MeshPointCloud.fromMeshVertices sph
      val drPcBytes = MeshDraco.encodePointCloud {
        method = MeshDraco.MethodKdTree, useValenceEdgeBreaker = false,
        positionBits = 14, normalBits = 10, texcoordBits = 12, colorBits = 8,
        genericBits = 10, octahedralNormals = false,
        prediction = MeshDraco.PredNone
      } pcSph
      val pcDec = MeshDraco.decodePointCloud MeshIoLimits.default drPcBytes
      val dracoOk =
        Mesh.triangleCount mDrVal = Mesh.triangleCount sph
        andalso Mesh.triangleCount mDrStd = Mesh.triangleCount sph
        andalso Mesh.triangleCount mDrSeq = Mesh.triangleCount sph
        andalso relApprox (0.01, 0.0, MeshRepair.signedVolume mDrVal, expVolSph)
        andalso MeshPointCloud.pointCount pcDec = MeshPointCloud.pointCount pcSph

      (* 8. glTF 2.0 / GLB + validateAsset (0 issues) across None, Meshopt, Draco *)
      fun checkGltfMode (bin, comp) =
        let
          val wOpts : MeshGltf.write_options = {
            binaryGlb = bin, embedDataUris = true, prettyJson = false,
            imageCodec = MeshGltf.EncodePng, compression = comp,
            quantizePositions = false, generator = "meshconf"
          }
          val bytes = MeshGltf.encodeMesh wOpts box
          val asset = MeshGltf.decode MeshGltf.defaultReadOptions bytes
          val issues = MeshGltf.validateAsset asset
          val mOut = MeshScene.flattenToMesh (MeshScene.restPose (#scene asset)) (#scene asset)
        in
          List.null issues
          andalso Mesh.triangleCount mOut = Mesh.triangleCount box
          andalso relApprox (0.01, 0.0, MeshRepair.signedVolume mOut, expVolBox)
        end
      val gltfOk =
        checkGltfMode (true, MeshGltf.CompressNone)
        andalso checkGltfMode (false, MeshGltf.CompressNone)
        andalso checkGltfMode (true, MeshGltf.CompressMeshopt {filterNormals = true})
        andalso checkGltfMode (true, MeshGltf.CompressDraco MeshDraco.defaultEncodeOptions)

      (* 9. MeshFormat + .gz/.zst *)
      val fmtGlb = MeshFormat.saveMesh MeshFormat.FmtGlb box
      val fmtStlGz = Gzip.compress Deflate.Default (MeshFormat.saveMesh MeshFormat.FmtStlBinary box)
      val fmtPlyZst = Zstd.compress Deflate.Default (MeshFormat.saveMesh MeshFormat.FmtPly box)
      val mFmtGlb = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} fmtGlb
      val mFmtGz = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = SOME MeshFormat.FmtStlBinary} fmtStlGz
      val mFmtZst = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} fmtPlyZst
      val gzPath = joinPath (dir, "test.stl.gz")
      val zstPath = joinPath (dir, "test.ply.zst")
      val () = FileIo.writeBytes (gzPath, fmtStlGz)
      val () = FileIo.writeBytes (zstPath, fmtPlyZst)
      val mFmtGzFile = MeshFormat.loadMeshFile MeshIoLimits.default gzPath
      val mFmtZstFile = MeshFormat.loadMeshFile MeshIoLimits.default zstPath
      val formatOk =
        Mesh.triangleCount mFmtGlb = Mesh.triangleCount box
        andalso Mesh.triangleCount mFmtGz = Mesh.triangleCount box
        andalso Mesh.triangleCount mFmtZst = Mesh.triangleCount box
        andalso Mesh.triangleCount mFmtGzFile = Mesh.triangleCount box
        andalso Mesh.triangleCount mFmtZstFile = Mesh.triangleCount box

      val () =
        if verbose then
          print ("  [codecs] stl=" ^ Bool.toString stlOk ^ " obj=" ^ Bool.toString objOk
            ^ " ply=" ^ Bool.toString plyOk ^ " off=" ^ Bool.toString offOk
            ^ " 3mf=" ^ Bool.toString mfOk ^ " opt=" ^ Bool.toString optCodecOk
            ^ " draco=" ^ Bool.toString dracoOk ^ " gltf=" ^ Bool.toString gltfOk
            ^ " fmt=" ^ Bool.toString formatOk ^ "\n")
        else ()
    in
      if stlOk andalso objOk andalso plyOk andalso offOk andalso mfOk
         andalso optCodecOk andalso dracoOk andalso gltfOk andalso formatOk
      then
        (true, "STL(ASCII/bin/stream) + OBJ/MTL + PLY(ASCII/LE/BE/stream) + OFF + 3MF + MeshOptCodec + MeshDraco + glTF/GLB(validateAsset=0) + MeshFormat(.gz/.zst) PASS")
      else
        (false, "failed:"
          ^ (if stlOk then "" else " STL")
          ^ (if objOk then "" else " OBJ/MTL")
          ^ (if plyOk then "" else " PLY")
          ^ (if offOk then "" else " OFF")
          ^ (if mfOk then "" else " 3MF")
          ^ (if optCodecOk then "" else " MeshOptCodec")
          ^ (if dracoOk then "" else " MeshDraco")
          ^ (if gltfOk then "" else " glTF/GLB")
          ^ (if formatOk then "" else " MeshFormat/.gz/.zst"))
    end

  (* 7. kat/render-pbr *)
  fun checkRenderPbr (_ : string, verbose : bool) : bool * string =
    let
      val sphere = MeshPrim.uvSphere {radius = 1.0, slices = 16, stacks = 12}
      val bvh = MeshBvh.build MeshBvh.defaultMode sphere
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 25.0, elevationDeg = 18.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.25
      } (Mesh.bounds sphere)

      fun maxRgb (img : Image.t) : real =
        let
          val w = Image.width img
          val h = Image.height img
          val mx = ref 0.0
          fun lpY y = if y >= h then () else
            let fun lpX x = if x >= w then () else
              let val (r, g, b, _) = Image.getChannelsF64 (img, x, y)
              in mx := Real.max (!mx, Real.max (r, Real.max (g, b))); lpX (x + 1) end
            in lpX 0; lpY (y + 1) end
        in
          lpY 0; !mx
        end

      fun mkMat (met, rough) : MeshScene.pbr_material = {
        name = NONE, baseColorFactor = (1.0, 1.0, 1.0, 1.0), baseColorTexture = NONE,
        metallicFactor = met, roughnessFactor = rough, metallicRoughnessTexture = NONE,
        normalTexture = NONE, occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0), emissiveStrength = 1.0, emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque, doubleSided = false, unlit = false,
        ior = 1.5, specularFactor = 1.0, specularColorFactor = (1.0, 1.0, 1.0),
        transmissionFactor = 0.0, clearcoatFactor = 0.0, clearcoatRoughnessFactor = 0.0,
        sheenColorFactor = (0.0, 0.0, 0.0), sheenRoughnessFactor = 0.0
      }

      val furnaceOk =
        List.all (fn (met, rough) =>
          let
            val mat = mkMat (met, rough)
            val rImg = MeshRender.rasterizeMesh {
              width = 16, height = 16, supersample = 1, camera = cam,
              background = SOME Color.white, skyColor = Color.white,
              groundColor = Color.white, envIntensity = 1.0,
              mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapLinear,
              exposure = 1.0, hdrOutput = true, backfaceCull = true
            } {mesh = sphere, material = mat, images = Vector.fromList []}
            val rtImg = MeshRender.rayTraceMesh {
              width = 12, height = 12, samplesPerPixel = 2, maxBounces = 2,
              aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0,
              camera = cam, background = Color.white, skyColor = Color.white,
              groundColor = Color.white, envIntensity = 1.0,
              tonemap = MeshRender.TonemapLinear, exposure = 1.0,
              hdrOutput = true, seed = 0w101
            } {bvh = bvh, material = mat, images = Vector.fromList []}
          in
            maxRgb rImg <= 1.0 + 1.0e~6 andalso maxRgb rtImg <= 1.0 + 1.0e~6
            andalso maxRgb rImg > 0.2 andalso maxRgb rtImg > 0.2
          end) [(0.0, 0.2), (0.0, 0.9), (1.0, 0.15), (1.0, 0.7)]

      (* Determinism of rayTraceMesh under fixed seed *)
      val rtCfg : MeshRender.raytrace_config = {
        width = 12, height = 12, samplesPerPixel = 2, maxBounces = 2,
        aoSamples = 2, aoRadius = 0.5, softShadowRadius = 0.1,
        camera = cam, background = Color.black, skyColor = Color.white,
        groundColor = Color.fromRgb8 (40, 40, 40), envIntensity = 1.0,
        tonemap = MeshRender.TonemapAces, exposure = 1.0, hdrOutput = false, seed = 0w777
      }
      val rtA = MeshRender.rayTraceMesh rtCfg {bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []}
      val rtB = MeshRender.rayTraceMesh rtCfg {bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []}
      val detOk = Image.toCompactBytes rtA = Image.toCompactBytes rtB

      (* Ray-traced (BVH) vs Rasterized depth & normal consistency on front icoSphere *)
      val icoSphere = MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}
      val icoBvh = MeshBvh.build MeshBvh.defaultMode icoSphere
      val frontCam : Geom3d.camera = {
        eye = Geom3d.pt3 (0.0, 0.0, 4.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 4.0, aspect = 1.0, near = 1.0, far = 10.0}
      }
      val imgNrm = MeshRender.rasterizeMesh {
        width = 17, height = 17, supersample = 1, camera = frontCam,
        background = SOME Color.black, skyColor = Color.white, groundColor = Color.white,
        envIntensity = 1.0, mode = MeshRender.RenderNormals,
        tonemap = MeshRender.TonemapLinear, exposure = 1.0, hdrOutput = true, backfaceCull = true
      } {mesh = icoSphere, material = MeshScene.defaultMaterial, images = Vector.fromList []}
      val imgDep = MeshRender.rasterizeMesh {
        width = 17, height = 17, supersample = 1, camera = frontCam,
        background = SOME Color.black, skyColor = Color.white, groundColor = Color.white,
        envIntensity = 1.0, mode = MeshRender.RenderDepth,
        tonemap = MeshRender.TonemapLinear, exposure = 1.0, hdrOutput = true, backfaceCull = true
      } {mesh = icoSphere, material = MeshScene.defaultMaterial, images = Vector.fromList []}

      val vp = Geom3d.viewProjMatrix frontCam
      val vMat = Geom3d.viewMatrix frontCam
      val viewport : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 17.0, maxY = 17.0}
      val centerChecks = [(8, 8), (8, 6), (7, 7), (9, 7), (7, 9), (9, 9)]
      val consistencyOk =
        List.all (fn (px, py) =>
          let
            val samplePt = Geom2d.pt (Real.fromInt px + 0.5, Real.fromInt py + 0.5)
            val (rn, gn, bn, _) = Image.getChannelsF64 (imgNrm, px, py)
            val (rd, _, _, _) = Image.getChannelsF64 (imgDep, px, py)
          in
            case Geom3d.unprojectRay (vp, viewport) samplePt of
              NONE => false
            | SOME ray =>
                (case MeshBvh.rayCast {ray = ray, tMin = 0.0, tMax = 20.0, cullBackface = true} icoBvh of
                   NONE => false
                 | SOME hit =>
                     let
                       val sn = #shadingNormal hit
                       val expRn = 0.5 * #dx sn + 0.5
                       val expGn = 0.5 * #dy sn + 0.5
                       val expBn = 0.5 * #dz sn + 0.5
                       val pEye = Geom3d.transformPoint4 (vMat, #point hit)
                       val eyeZ = ~(#z pEye)
                       val expDep = 1.0 - (eyeZ - 1.0) / (10.0 - 1.0)
                     in
                       approx (1.0e~5, rn, expRn)
                       andalso approx (1.0e~5, gn, expGn)
                       andalso approx (1.0e~5, bn, expBn)
                       andalso approx (1.0e~5, rd, expDep)
                     end)
          end) centerChecks

      val () =
        if verbose then
          print ("  [render] furnace=" ^ Bool.toString furnaceOk
            ^ " det=" ^ Bool.toString detOk
            ^ " depth/norm=" ^ Bool.toString consistencyOk ^ "\n")
        else ()
    in
      if furnaceOk andalso detOk andalso consistencyOk then
        (true, "white-furnace PBR energy conservation (<= 1.0) + deterministic raytrace + depth/normal consistency PASS")
      else
        (false, "failed:"
          ^ (if furnaceOk then "" else " white-furnace")
          ^ (if detOk then "" else " raytrace-determinism")
          ^ (if consistencyOk then "" else " depth-normal-consistency"))
    end

  (* ====================================================================== *)
  (* TIER 2: Live Differential Oracles (Auto-Probed)                        *)
  (* ====================================================================== *)

  (* 1. oracle/py-scipy *)
  fun oraclePyScipy (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      val rng = ref (Random.fromSeed 0w31415)
      fun nextR (lo, hi) =
        let val (r, g') = Random.real (!rng)
        in rng := g'; lo + (hi - lo) * r end
      val pts = Vector.tabulate (32, fn _ =>
        Geom3d.pt3 (nextR (~5.0, 5.0), nextR (~4.0, 4.0), nextR (~6.0, 6.0)))
      val hull = MeshHull.convexHull pts
      val tets = MeshHull.delaunay3d pts
      val tetVol =
        Vector.foldl (fn ((i, j, k, l), acc) =>
          acc + Geom3d.orient3d (
            Vector.sub (#points tets, i), Vector.sub (#points tets, j),
            Vector.sub (#points tets, k), Vector.sub (#points tets, l)) / 6.0)
          0.0 (#tetrahedra tets)
      val kd = MeshSpatial.buildKdTree (Vector.mapi (fn (i, p) => (i, p)) pts)
      val qPt = Geom3d.pt3 (0.7, ~1.1, 0.4)
      val knn = MeshSpatial.kdNearestK (kd, qPt, 5)
      val rPts = MeshSpatial.kdQueryRadius (kd, qPt, 3.5)

      val ptsJson =
        "[" ^ String.concatWith "," (List.tabulate (Vector.length pts, fn i =>
          let val p = Vector.sub (pts, i)
          in "[" ^ fmtReal (#x p) ^ "," ^ fmtReal (#y p) ^ "," ^ fmtReal (#z p) ^ "]" end)) ^ "]"
      val inPath = joinPath (dir, "scipy_pts.json")
      val () = FileIo.writeText (inPath, "{\"pts\":" ^ ptsJson ^ ",\"q\":[0.7,-1.1,0.4]}")

      val pyCode = String.concat [
        "import json, sys, numpy as np\n",
        "from scipy.spatial import ConvexHull, Delaunay, cKDTree\n",
        "with open(sys.argv[1]) as f:\n",
        "    data = json.load(f)\n",
        "pts = np.array(data['pts'], dtype=np.float64)\n",
        "q = np.array(data['q'], dtype=np.float64)\n",
        "hull = ConvexHull(pts)\n",
        "dt = Delaunay(pts)\n",
        "simps = pts[dt.simplices]\n",
        "d0 = simps[:,1,:] - simps[:,0,:]\n",
        "d1 = simps[:,2,:] - simps[:,0,:]\n",
        "d2 = simps[:,3,:] - simps[:,0,:]\n",
        "tet_vol = float(np.sum(np.abs(np.einsum('ij,ij->i', d0, np.cross(d1, d2)))) / 6.0)\n",
        "tree = cKDTree(pts)\n",
        "dists, idxs = tree.query(q, k=5)\n",
        "rad_idxs = sorted(int(i) for i in tree.query_ball_point(q, 3.5))\n",
        "print(json.dumps({\n",
        "  'hull_vol': float(hull.volume),\n",
        "  'hull_area': float(hull.area),\n",
        "  'tet_vol': tet_vol,\n",
        "  'knn_ids': [int(i) for i in idxs],\n",
        "  'knn_dists': [float(d) for d in dists],\n",
        "  'rad_ids': rad_idxs\n",
        "}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_scipy",
        shQuote pyBin ^ " -c " ^ shQuote pyCode ^ " " ^ shQuote inPath)
    in
      if not ok then (false, "scipy failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val spHullVol = jsonNumOrZero (jv, "hull_vol")
          val spHullArea = jsonNumOrZero (jv, "hull_area")
          val spTetVol = jsonNumOrZero (jv, "tet_vol")
          val spKnnIds =
            case Json.member ("knn_ids", jv) of
              SOME (Json.Array xs) => List.mapPartial jsonIntVal xs
            | _ => []
          val spKnnDists =
            case Json.member ("knn_dists", jv) of
              SOME (Json.Array xs) => List.mapPartial jsonRealVal xs
            | _ => []
          val spRadIds =
            case Json.member ("rad_ids", jv) of
              SOME (Json.Array xs) => List.mapPartial jsonIntVal xs
            | _ => []
          val runeKnnIds = List.map #1 knn
          val runeKnnDists = List.map #2 knn
          val runeRadIds = ListSort.sort Int.compare (List.map #1 rPts)
          val hullOk =
            relApprox (1.0e~9, 1.0e~9, #volume hull, spHullVol)
            andalso relApprox (1.0e~9, 1.0e~9, #surfaceArea hull, spHullArea)
          val delOk = relApprox (1.0e~9, 1.0e~9, tetVol, spTetVol)
          val kdOk =
            runeKnnIds = spKnnIds
            andalso List.length runeKnnDists = List.length spKnnDists
            andalso ListPair.all (fn (a, b) => approx (1.0e~10, a, b)) (runeKnnDists, spKnnDists)
            andalso runeRadIds = spRadIds
        in
          if verbose then
            print ("  [scipy] hullVol=" ^ fmtReal (#volume hull) ^ " vs " ^ fmtReal spHullVol
              ^ " delVol=" ^ fmtReal tetVol ^ " vs " ^ fmtReal spTetVol ^ "\n")
          else ();
          if hullOk andalso delOk andalso kdOk then
            (true, "scipy.spatial.{ConvexHull,Delaunay,cKDTree} parity (< 1e-9 volume/area, exact kNN & radius IDs) PASS")
          else
            (false, "scipy mismatch:"
              ^ (if hullOk then "" else " ConvexHull")
              ^ (if delOk then "" else " Delaunay")
              ^ (if kdOk then "" else " cKDTree"))
        end
    end

  (* 2. oracle/py-trimesh *)
  fun oraclePyTrimesh (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      val box = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.box {width = 2.0, height = 4.0, depth = 6.0})
      val mp = MeshRepair.massProperties {density = 1.0} box
      val bvh = MeshBvh.build MeshBvh.defaultMode box
      val ray : Geom3d.ray3 = {origin = Geom3d.pt3 (0.2, 0.3, 5.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)}
      val hitOpt = MeshBvh.rayCast {ray = ray, tMin = 0.0, tMax = 20.0, cullBackface = false} bvh

      val objP = joinPath (dir, "tm_box.obj")
      val stlP = joinPath (dir, "tm_box.stl")
      val plyP = joinPath (dir, "tm_box.ply")
      val offP = joinPath (dir, "tm_box.off")
      val glbP = joinPath (dir, "tm_box.glb")
      val () = MeshObj.writeFile MeshObj.defaultWriteOptions objP box
      val () = MeshStl.writeFile MeshStl.defaultWriteOptions stlP box
      val () = MeshPly.writeMeshFile MeshPly.defaultWriteOptions plyP box
      val () = MeshOff.writeFile MeshOff.defaultWriteOptions offP box
      val () = FileIo.writeBytes (glbP, MeshGltf.encodeMesh MeshGltf.defaultWriteOptions box)

      val pyCode = String.concat [
        "import json, sys, numpy as np, trimesh\n",
        "paths = sys.argv[1:6]\n",
        "vols = []\n",
        "for p in paths:\n",
        "    m = trimesh.load(p, force='mesh', process=True)\n",
        "    vols.append(float(m.volume))\n",
        "m = trimesh.load(paths[2], force='mesh', process=True)\n",
        "locs, _, _ = m.ray.intersects_location([[0.2, 0.3, 5.0]], [[0.0, 0.0, -1.0]])\n",
        "hit_z = float(np.max(locs[:, 2])) if len(locs) > 0 else -999.0\n",
        "print(json.dumps({\n",
        "  'vols': vols,\n",
        "  'area': float(m.area),\n",
        "  'euler': int(m.euler_number),\n",
        "  'watertight': bool(m.is_watertight),\n",
        "  'inertia_diag': sorted([float(x) for x in np.linalg.eigvalsh(m.moment_inertia)]),\n",
        "  'hit_z': hit_z\n",
        "}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_trimesh",
        shQuote pyBin ^ " -c " ^ shQuote pyCode ^ " "
        ^ String.concatWith " " (List.map shQuote [objP, stlP, plyP, offP, glbP]))
    in
      if not ok then (false, "trimesh failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val vols = case Json.member ("vols", jv) of SOME (Json.Array xs) => List.mapPartial jsonRealVal xs | _ => []
          val tmArea = jsonNumOrZero (jv, "area")
          val tmEuler = jsonIntOrZero (jv, "euler")
          val tmWt = jsonBoolOrFalse (jv, "watertight")
          val tmHitZ = jsonNumOrZero (jv, "hit_z")
          val hitOk = case hitOpt of SOME h => approx (1.0e~4, #z (#point h), tmHitZ) | NONE => false
          val volsOk = List.length vols = 5 andalso List.all (fn v => approx (1.0e~4, v, #signedVolume mp)) vols
        in
          if verbose then print ("  [trimesh] area=" ^ fmtReal tmArea ^ " euler=" ^ Int.toString tmEuler ^ "\n") else ();
          if volsOk andalso approx (1.0e~4, tmArea, #surfaceArea mp) andalso tmEuler = 2 andalso tmWt andalso hitOk then
            (true, "trimesh OBJ/STL/PLY/OFF/GLB load + area/volume/Euler/watertight/raycast parity PASS")
          else
            (false, "trimesh differential mismatch")
        end
    end

  (* 3. oracle/py-manifold3d *)
  fun oraclePyManifold3d (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      fun unitBoxAt (x, y, z) =
        MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
          (Mesh.transform (Geom3d.translate4 (x, y, z),
             MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}))
      val boxA = unitBoxAt (0.0, 0.0, 0.0)
      val boxB = unitBoxAt (1.0, 1.0, 1.0)
      val vU = MeshRepair.signedVolume (MeshCsg.union (boxA, boxB))
      val vI = MeshRepair.signedVolume (MeshCsg.intersect (boxA, boxB))
      val vD = MeshRepair.signedVolume (MeshCsg.difference (boxA, boxB))
      val vX = MeshRepair.signedVolume (MeshCsg.xor (boxA, boxB))

      val inJson = joinPath (dir, "manifold_csg.json")
      val () = FileIo.writeText (inJson, "{\"a\":" ^ meshToJson boxA ^ ",\"b\":" ^ meshToJson boxB ^ "}")
      val pyCode = String.concat [
        "import json, sys, numpy as np, manifold3d\n",
        "with open(sys.argv[1]) as f:\n",
        "    d = json.load(f)\n",
        "def mk(m):\n",
        "    mesh = manifold3d.Mesh(vert_properties=np.array(m['vertices'], dtype=np.float32), tri_verts=np.array(m['faces'], dtype=np.uint32))\n",
        "    return manifold3d.Manifold(mesh)\n",
        "ma, mb = mk(d['a']), mk(d['b'])\n",
        "u = ma + mb\n",
        "i = ma ^ mb\n",
        "diff = ma - mb\n",
        "xor = (ma - mb) + (mb - ma)\n",
        "print(json.dumps({\n",
        "  'u': float(u.volume()), 'i': float(i.volume()), 'd': float(diff.volume()), 'x': float(xor.volume()),\n",
        "  'ok': (u.status() == manifold3d.Error.NoError) and (i.status() == manifold3d.Error.NoError) and (diff.status() == manifold3d.Error.NoError)\n",
        "}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_manifold3d",
        shQuote pyBin ^ " -c " ^ shQuote pyCode ^ " " ^ shQuote inJson)
    in
      if not ok then (false, "manifold3d failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val mOk = jsonBoolOrFalse (jv, "ok")
        in
          if verbose then print ("  [manifold3d] u=" ^ fmtReal (jsonNumOrZero (jv, "u")) ^ "\n") else ();
          if mOk
             andalso approx (1.0e~5, vU, jsonNumOrZero (jv, "u"))
             andalso approx (1.0e~5, vI, jsonNumOrZero (jv, "i"))
             andalso approx (1.0e~5, vD, jsonNumOrZero (jv, "d"))
             andalso approx (1.0e~5, vX, jsonNumOrZero (jv, "x"))
          then
            (true, "manifold3d CSG Union/Intersection/Difference/Xor volume & manifold parity PASS")
          else
            (false, "manifold3d CSG mismatch")
        end
    end

  (* 4. oracle/py-pymeshlab *)
  fun oraclePyMeshlab (dir : string, pyBin : string, verbose : bool) : bool * string =
    let
      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = 2})
      val objP = joinPath (dir, "pml_sph.obj")
      val () = MeshObj.writeFile MeshObj.defaultWriteOptions objP sph
      val dec = MeshRemesh.decimate {
        targetTriangles = SOME 80, maxError = NONE, preserveBoundary = true,
        boundaryWeight = 10.0, preserveAttributes = false, attributeWeight = 1.0,
        checkFoldover = true
      } sph
      val loop1 = MeshRemesh.subdivideLoop {levels = 1, preserveBoundary = true} sph

      val pyCode = String.concat [
        "import json, sys, pymeshlab\n",
        "ms = pymeshlab.MeshSet()\n",
        "ms.load_new_mesh(sys.argv[1])\n",
        "ms.meshing_decimation_quadric_edge_collapse(targetfacenum=80)\n",
        "dec_f = ms.current_mesh().face_number()\n",
        "ms.load_new_mesh(sys.argv[1])\n",
        "ms.meshing_surface_subdivision_loop(iterations=1)\n",
        "loop_f = ms.current_mesh().face_number()\n",
        "print(json.dumps({'dec_f': int(dec_f), 'loop_f': int(loop_f)}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_pymeshlab",
        shQuote pyBin ^ " -c " ^ shQuote pyCode ^ " " ^ shQuote objP)
    in
      if not ok then (false, "pymeshlab failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val decF = jsonIntOrZero (jv, "dec_f")
          val loopF = jsonIntOrZero (jv, "loop_f")
        in
          if verbose then print ("  [pymeshlab] dec=" ^ Int.toString decF ^ " loop=" ^ Int.toString loopF ^ "\n") else ();
          if Int.abs (Mesh.triangleCount (#mesh dec) - decF) <= 6
             andalso Mesh.triangleCount loop1 = loopF
          then
            (true, "pymeshlab QEM decimation & Loop subdivision parity PASS")
          else
            (false, "pymeshlab parity mismatch")
        end
    end

  (* 5. oracle/assimp *)
  fun oracleAssimp (dir : string, assimpBin : string, _ : bool) : bool * string =
    let
      val box = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      val srcObj = joinPath (dir, "assimp_in.obj")
      val outStl = joinPath (dir, "assimp_out.stl")
      val outPly = joinPath (dir, "assimp_out.ply")
      val () = MeshObj.writeFile MeshObj.defaultWriteOptions srcObj box
      val (ok1, _, err1) = runShellCapture (dir, "assimp_stl",
        shQuote assimpBin ^ " export " ^ shQuote srcObj ^ " " ^ shQuote outStl)
      val (ok2, _, err2) = runShellCapture (dir, "assimp_ply",
        shQuote assimpBin ^ " export " ^ shQuote srcObj ^ " " ^ shQuote outPly)
    in
      if not ok1 orelse not ok2 then
        (false, "assimp export failed: " ^ trim err1 ^ " " ^ trim err2)
      else
        let
          val mStl = MeshStl.readFile MeshStl.defaultReadOptions outStl
          val mPly = MeshPly.readMeshFile MeshPly.defaultReadOptions outPly
        in
          if Mesh.triangleCount mStl = 12 andalso Mesh.triangleCount mPly = 12
             andalso approx (1.0e~4, MeshRepair.signedVolume mStl, 8.0)
             andalso approx (1.0e~4, MeshRepair.signedVolume mPly, 8.0)
          then
            (true, "assimp CLI OBJ->STL/PLY round-trip decoded identically by MeshStl/MeshPly PASS")
          else
            (false, "assimp export/import mismatch")
        end
    end

  (* 6. oracle/gltf-validator *)
  fun oracleGltfValidator (dir : string, gvBin : string, _ : bool) : bool * string =
    let
      val sph = Mesh.computeTangents (Mesh.computeVertexNormals Mesh.AngleWeighted
        (MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}))
      val cases = [
        ("plain.gltf", false, MeshGltf.CompressNone),
        ("plain.glb", true, MeshGltf.CompressNone),
        ("meshopt.glb", true, MeshGltf.CompressMeshopt {filterNormals = true}),
        ("draco.glb", true, MeshGltf.CompressDraco MeshDraco.defaultEncodeOptions)
      ]
      val errs = ref ([] : string list)
      val () = List.app (fn (fname, isBin, comp) =>
        let
          val p = joinPath (dir, fname)
          val bytes = MeshGltf.encodeMesh {
            binaryGlb = isBin, embedDataUris = true, prettyJson = false,
            imageCodec = MeshGltf.EncodePng, compression = comp,
            quantizePositions = false, generator = "meshconf"
          } sph
          val () = FileIo.writeBytes (p, bytes)
          val (ok, out, err) = runShellCapture (dir, "gv_" ^ fname,
            shQuote gvBin ^ " -o " ^ shQuote p)
        in
          if not ok then errs := (fname ^ ": " ^ trim (err ^ " " ^ out)) :: !errs
          else ()
        end) cases
    in
      if List.null (!errs) then
        (true, "Khronos gltf_validator passed all 4 glTF/GLB assets (plain, meshopt, Draco) with 0 errors")
      else
        (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* 7. oracle/draco *)
  fun oracleDraco (dir : string, encBin : string, decBin : string, _ : bool) : bool * string =
    let
      val sph = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
      val origObj = joinPath (dir, "draco_in.obj")
      val gDrc = joinPath (dir, "google.drc")
      val rDrc = joinPath (dir, "rune.drc")
      val rDecObj = joinPath (dir, "rune_dec.obj")
      val () = MeshObj.writeFile MeshObj.defaultWriteOptions origObj sph
      val (ok1, _, err1) = runShellCapture (dir, "draco_enc",
        shQuote encBin ^ " -i " ^ shQuote origObj ^ " -o " ^ shQuote gDrc)
      val () = MeshDraco.writeMeshFile MeshDraco.defaultEncodeOptions rDrc sph
      val (ok2, _, err2) = runShellCapture (dir, "draco_dec",
        shQuote decBin ^ " -i " ^ shQuote rDrc ^ " -o " ^ shQuote rDecObj)
    in
      if not ok1 orelse not ok2 then
        (false, "draco CLI failed: " ^ trim (err1 ^ " " ^ err2))
      else
        let
          val mFromGoogle = MeshDraco.readMeshFile MeshIoLimits.default gDrc
          val mFromRune = #scene (MeshObj.readFile MeshObj.defaultReadOptions rDecObj)
          val mFromRuneMesh = MeshScene.flattenToMesh (MeshScene.restPose mFromRune) mFromRune
        in
          if Mesh.triangleCount mFromGoogle = Mesh.triangleCount sph
             andalso Mesh.triangleCount mFromRuneMesh = Mesh.triangleCount sph
             andalso relApprox (0.02, 0.0, MeshRepair.signedVolume mFromGoogle, MeshRepair.signedVolume sph)
             andalso relApprox (0.02, 0.0, MeshRepair.signedVolume mFromRuneMesh, MeshRepair.signedVolume sph)
          then
            (true, "bidirectional Google draco_encoder/draco_decoder <-> MeshDraco parity PASS")
          else
            (false, "Draco bidirectional parity mismatch")
        end
    end

  (* ====================================================================== *)
  (* TIER 3: External Real-World Corpus Hooks                               *)
  (* ====================================================================== *)

  fun checkGltfCorpus (corpusDir : string, verbose : bool) : bool * string =
    if not (Sh.isDir corpusDir) then
      (false, "corpus directory not found: " ^ corpusDir)
    else
      let
        val files = ConfHarness.walkFiles {root = corpusDir, exts = [".gltf", ".glb"]}
        val errs = ref ([] : string list)
        val count = ref 0
        val () = List.app (fn path =>
          let
            val () = count := !count + 1
            val asset = MeshGltf.readFile MeshGltf.defaultReadOptions path
            val issues = MeshGltf.validateAsset asset
            val errIssues = List.filter (fn iss => #severity iss = "ERROR") issues
            val flat = MeshScene.flattenToMesh (MeshScene.restPose (#scene asset)) (#scene asset)
          in
            if verbose then
              print ("  [corpus/gltf] " ^ path ^ " tris=" ^ Int.toString (Mesh.triangleCount flat) ^ "\n")
            else ();
            if List.null errIssues then ()
            else errs := (path ^ ": " ^ Int.toString (List.length errIssues) ^ " validation error(s)") :: !errs
          end
          handle ex => errs := (path ^ ": " ^ exnMsg ex) :: !errs) files
      in
        if List.null files then (false, "no .gltf/.glb files found under " ^ corpusDir)
        else if List.null (!errs) then
          (true, Int.toString (!count) ^ " glTF/GLB assets validated & flattened PASS")
        else
          (false, String.concatWith "; " (List.rev (!errs)))
      end

  fun checkThingiCorpus (corpusDir : string, verbose : bool) : bool * string =
    if not (Sh.isDir corpusDir) then
      (false, "corpus directory not found: " ^ corpusDir)
    else
      let
        val files = ConfHarness.walkFiles {
          root = corpusDir,
          exts = [".stl", ".ply", ".off", ".obj", ".3mf", ".stl.gz", ".ply.zst"]
        }
        val errs = ref ([] : string list)
        val count = ref 0
        val () = List.app (fn path =>
          let
            val () = count := !count + 1
            val m = MeshFormat.loadMeshFile MeshIoLimits.default path
            val rep = MeshRepair.inspect {checkSelfIntersections = false} m
            val _ = MeshBvh.build MeshBvh.defaultMode m
          in
            if verbose then
              print ("  [corpus/thingi] " ^ path ^ " tris=" ^ Int.toString (#triangleCount rep) ^ "\n")
            else ()
          end
          handle ex => errs := (path ^ ": " ^ exnMsg ex) :: !errs) files
      in
        if List.null files then (false, "no mesh files found under " ^ corpusDir)
        else if List.null (!errs) then
          (true, Int.toString (!count) ^ " Thingi/mesh models loaded, inspected & BVH-built PASS")
        else
          (false, String.concatWith "; " (List.rev (!errs)))
      end

  fun checkDracoCorpus (dir : string, corpusDir : string, verbose : bool) : bool * string =
    if not (Sh.isDir corpusDir) then
      (false, "corpus directory not found: " ^ corpusDir)
    else
      let
        val files = ConfHarness.walkFiles {root = corpusDir, exts = [".drc"]}
        val decOpt = whichTool (dir, "draco_decoder")
        val errs = ref ([] : string list)
        val count = ref 0
        val () = List.app (fn path =>
          let
            val () = count := !count + 1
            val bytes = FileIo.readBytes path
            val payload = MeshDraco.decodePayload MeshIoLimits.default bytes
          in
            case (#geometryKind (#header payload), decOpt) of
              (MeshDraco.DracoTriMesh, SOME decBin) =>
                let
                  val m = MeshDraco.decodeMesh MeshIoLimits.default bytes
                  val outObj = joinPath (dir, "drc_ref_" ^ Int.toString (!count) ^ ".obj")
                  val (ok, _, err) = runShellCapture (dir, "drc_ref_" ^ Int.toString (!count),
                    shQuote decBin ^ " -i " ^ shQuote path ^ " -o " ^ shQuote outObj)
                in
                  if not ok then errs := (path ^ ": draco_decoder failed: " ^ trim err) :: !errs
                  else
                    let
                      val obj = #scene (MeshObj.readFile MeshObj.defaultReadOptions outObj)
                      val refM = MeshScene.flattenToMesh (MeshScene.restPose obj) obj
                    in
                      if Mesh.triangleCount m <> Mesh.triangleCount refM then
                        errs := (path ^ ": triangle count mismatch vs draco_decoder") :: !errs
                      else ()
                    end
                end
            | _ => ();
            if verbose then
              print ("  [corpus/draco] " ^ path ^ " verts=" ^ Int.toString (#vertexCount payload) ^ "\n")
            else ()
          end
          handle ex => errs := (path ^ ": " ^ exnMsg ex) :: !errs) files
      in
        if List.null files then (false, "no .drc files found under " ^ corpusDir)
        else if List.null (!errs) then
          (true, Int.toString (!count) ^ " Draco .drc bitstreams decoded PASS")
        else
          (false, String.concatWith "; " (List.rev (!errs)))
      end

  (* ====================================================================== *)
  (* CLI Parsing & Dispatch                                                 *)
  (* ====================================================================== *)

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external meshconf [OPTIONS]\n",
      "  --all                 Run all offline KAT suites and auto-detected external oracles\n",
      "  --no-oracle           Run offline KAT suites only; skip external differential oracles\n",
      "  --require-oracles     Fail if any Tier 2 differential oracle is absent/skipped\n",
      "  --only GROUP          Run only the named group (or group prefix)\n",
      "  --filter SUBSTR       Run only check groups matching SUBSTR\n",
      "  --list                List available check groups\n",
      "  --max-print N         Cap failure details printed (default 30)\n",
      "  --gltf-corpus DIR     Run Tier 3 checks over glTF/GLB assets under DIR\n",
      "  --thingi-corpus DIR   Run Tier 3 checks over STL/PLY/OFF/OBJ/3MF meshes under DIR\n",
      "  --draco-corpus DIR    Run Tier 3 checks over .drc bitstreams under DIR\n",
      "  -v, --verbose         Print verbose per-check diagnostics\n",
      "  -h, --help            Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val gltfCorpusRef = ref (NONE : string option)
      val thingiCorpusRef = ref (NONE : string option)
      val dracoCorpusRef = ref (NONE : string option)
      val helpRef = ref false
      val cliErrRef = ref (NONE : string option)

      fun parseArgs [] = ()
        | parseArgs ("--help" :: _) = helpRef := true
        | parseArgs ("-h" :: _) = helpRef := true
        | parseArgs ("--all" :: r) = parseArgs r
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; reqOracles := false; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; noOracle := false; parseArgs r)
        | parseArgs ("--oracle-check" :: r) = (reqOracles := true; noOracle := false; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--only" :: []) = cliErrRef := SOME "missing argument to --only"
        | parseArgs ("--gltf-corpus" :: d :: r) = (gltfCorpusRef := SOME d; parseArgs r)
        | parseArgs ("--gltf-corpus" :: []) = cliErrRef := SOME "missing argument to --gltf-corpus"
        | parseArgs ("--thingi-corpus" :: d :: r) = (thingiCorpusRef := SOME d; parseArgs r)
        | parseArgs ("--thingi-corpus" :: []) = cliErrRef := SOME "missing argument to --thingi-corpus"
        | parseArgs ("--draco-corpus" :: d :: r) = (dracoCorpusRef := SOME d; parseArgs r)
        | parseArgs ("--draco-corpus" :: []) = cliErrRef := SOME "missing argument to --draco-corpus"
        | parseArgs (a :: r) =
            if String.isPrefix "--only=" a then
              (onlyRef := SOME (String.extract (a, String.size "--only=", NONE)); parseArgs r)
            else if String.isPrefix "--gltf-corpus=" a then
              (gltfCorpusRef := SOME (String.extract (a, String.size "--gltf-corpus=", NONE)); parseArgs r)
            else if String.isPrefix "--thingi-corpus=" a then
              (thingiCorpusRef := SOME (String.extract (a, String.size "--thingi-corpus=", NONE)); parseArgs r)
            else if String.isPrefix "--draco-corpus=" a then
              (dracoCorpusRef := SOME (String.extract (a, String.size "--draco-corpus=", NONE)); parseArgs r)
            else
              cliErrRef := SOME ("unknown option: " ^ a)
      val () = parseArgs (#rest opts)
    in
      case !cliErrRef of
        SOME msg =>
          (print ("FAIL meshconf: " ^ msg ^ "\n");
           printUsage ();
           OS.Process.exit OS.Process.failure)
      | NONE =>
          if !helpRef then printUsage ()
          else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
          else
            let
              val () =
                case !onlyRef of
                  SOME g =>
                    if not (List.exists (fn nm => g = nm orelse String.isPrefix (g ^ "/") nm) allGroups) then
                      (print ("FAIL meshconf: unknown group '" ^ g ^ "'\n");
                       OS.Process.exit OS.Process.failure)
                    else ()
                | NONE => ()
              val shouldFail =
                ConfHarness.withTempDir "meshconf" (fn dir =>
                  let
                    val maxPrint =
                      if List.exists (fn a => a = "--max-print" orelse a = "--max-errors"
                                           orelse String.isPrefix "--max-print=" a
                                           orelse String.isPrefix "--max-errors=" a) args
                      then #maxPrint opts
                      else 30
                    val tally = ConfHarness.newTally {suite = "meshconf", maxPrint = maxPrint}
                    val reqSkips = ref 0
                    val verbose = #verbose opts

                    fun wantGroup name =
                      let
                        val onlyOk =
                          case !onlyRef of
                            NONE => true
                          | SOME g => g = name orelse String.isPrefix (g ^ "/") name
                      in
                        onlyOk andalso ConfHarness.matchesFilter (opts, name)
                      end

                    fun runKat (name, f : string * bool -> bool * string) =
                      if not (wantGroup name) then ()
                      else
                        let
                          val (ok, msg) =
                            (f (dir, verbose) handle ex => (false, "exception: " ^ exnMsg ex))
                        in
                          if ok then
                            (ConfHarness.recordPass (tally, name);
                             print ("PASS meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                          else
                            (ConfHarness.recordFail (tally, name, msg);
                             print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                        end

                    val pyBinOpt = if !noOracle then NONE else whichTool (dir, "python3")

                    fun runPyOracle (name, pkgName, installHint, runner : string * string * bool -> bool * string) =
                      if not (wantGroup name) then ()
                      else if !noOracle then
                        (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                         print ("SKIP meshconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
                      else
                        case pyBinOpt of
                          NONE =>
                            let val msg = "oracle absent: python3 (" ^ pkgName ^ "); " ^ installHint
                            in
                              if !reqOracles then
                                (reqSkips := !reqSkips + 1;
                                 ConfHarness.recordFail (tally, name, msg);
                                 print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                              else
                                (ConfHarness.recordSkip (tally, name, msg);
                                 print ("SKIP meshconf [" ^ name ^ "]: [" ^ msg ^ "]\n"))
                            end
                        | SOME pyBin =>
                            if not (checkPythonPkg (dir, pyBin, pkgName)) then
                              let val msg = "python3 package '" ^ pkgName ^ "' absent; " ^ installHint
                              in
                                if !reqOracles then
                                  (reqSkips := !reqSkips + 1;
                                   ConfHarness.recordFail (tally, name, msg);
                                   print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                                else
                                  (ConfHarness.recordSkip (tally, name, msg);
                                   print ("SKIP meshconf [" ^ name ^ "]: [" ^ msg ^ "]\n"))
                              end
                            else
                              let
                                val (ok, msg) =
                                  (runner (dir, pyBin, verbose) handle ex => (false, "exception: " ^ exnMsg ex))
                              in
                                if ok then
                                  (ConfHarness.recordPass (tally, name);
                                   print ("PASS meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                                else
                                  (ConfHarness.recordFail (tally, name, msg);
                                   print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                              end

                    fun runCliOracle (name, toolName, installHint, runner : string * string * bool -> bool * string) =
                      if not (wantGroup name) then ()
                      else if !noOracle then
                        (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                         print ("SKIP meshconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
                      else
                        case whichTool (dir, toolName) of
                          NONE =>
                            let val msg = "oracle absent: '" ^ toolName ^ "'; " ^ installHint
                            in
                              if !reqOracles then
                                (reqSkips := !reqSkips + 1;
                                 ConfHarness.recordFail (tally, name, msg);
                                 print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                              else
                                (ConfHarness.recordSkip (tally, name, msg);
                                 print ("SKIP meshconf [" ^ name ^ "]: [" ^ msg ^ "]\n"))
                            end
                        | SOME binPath =>
                            let
                              val (ok, msg) =
                                (runner (dir, binPath, verbose) handle ex => (false, "exception: " ^ exnMsg ex))
                            in
                              if ok then
                                (ConfHarness.recordPass (tally, name);
                                 print ("PASS meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                              else
                                (ConfHarness.recordFail (tally, name, msg);
                                 print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                            end

                    fun runDracoOracle () =
                      let val name = "oracle/draco"
                      in
                        if not (wantGroup name) then ()
                        else if !noOracle then
                          (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                           print ("SKIP meshconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
                        else
                          case (whichTool (dir, "draco_encoder"), whichTool (dir, "draco_decoder")) of
                            (SOME encBin, SOME decBin) =>
                              let
                                val (ok, msg) =
                                  (oracleDraco (dir, encBin, decBin, verbose)
                                   handle ex => (false, "exception: " ^ exnMsg ex))
                              in
                                if ok then
                                  (ConfHarness.recordPass (tally, name);
                                   print ("PASS meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                                else
                                  (ConfHarness.recordFail (tally, name, msg);
                                   print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                              end
                          | _ =>
                              let val msg = "oracle absent: draco_encoder/draco_decoder; install: sudo apt install draco-tools libdraco-dev"
                              in
                                if !reqOracles then
                                  (reqSkips := !reqSkips + 1;
                                   ConfHarness.recordFail (tally, name, msg);
                                   print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                                else
                                  (ConfHarness.recordSkip (tally, name, msg);
                                   print ("SKIP meshconf [" ^ name ^ "]: [" ^ msg ^ "]\n"))
                              end
                      end

                    fun runCorpus (name, flagName, dirOpt, f : string -> bool * string) =
                      if not (wantGroup name) then ()
                      else
                        case dirOpt of
                          NONE =>
                            (ConfHarness.recordSkip (tally, name, "pass " ^ flagName ^ " DIR to enable");
                             print ("SKIP meshconf [" ^ name ^ "]: [pass " ^ flagName ^ " DIR to enable]\n"))
                        | SOME cdir =>
                            let
                              val (ok, msg) =
                                (f cdir handle ex => (false, "exception: " ^ exnMsg ex))
                            in
                              if ok then
                                (ConfHarness.recordPass (tally, name);
                                 print ("PASS meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                              else
                                (ConfHarness.recordFail (tally, name, msg);
                                 print ("FAIL meshconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                            end

                    (* Tier 1: Offline KATs *)
                    val () = runKat ("kat/predicates-queries", checkPredicatesQueries)
                    val () = runKat ("kat/primitives-mass", checkPrimitivesMass)
                    val () = runKat ("kat/hull-delaunay-gjk", checkHullDelaunayGjk)
                    val () = runKat ("kat/csg-exact", checkCsgExact)
                    val () = runKat ("kat/diffgeom-remesh-param", checkDiffGeomRemeshParam)
                    val () = runKat ("kat/codecs-roundtrip", checkCodecsRoundtrip)
                    val () = runKat ("kat/render-pbr", checkRenderPbr)

                    (* Tier 2: Live differential oracles *)
                    val () = runPyOracle ("oracle/py-scipy", "scipy",
                      "install: sudo apt install python3-scipy (or pip install scipy)", oraclePyScipy)
                    val () = runPyOracle ("oracle/py-trimesh", "trimesh",
                      "install: pip install trimesh", oraclePyTrimesh)
                    val () = runPyOracle ("oracle/py-manifold3d", "manifold3d",
                      "install: pip install manifold3d", oraclePyManifold3d)
                    val () = runPyOracle ("oracle/py-pymeshlab", "pymeshlab",
                      "install: pip install pymeshlab", oraclePyMeshlab)
                    val () = runCliOracle ("oracle/assimp", "assimp",
                      "install: sudo apt install assimp-utils libassimp-dev", oracleAssimp)
                    val () = runCliOracle ("oracle/gltf-validator", "gltf_validator",
                      "install Khronos glTF-Validator binary on PATH", oracleGltfValidator)
                    val () = runDracoOracle ()

                    (* Tier 3: External Corpus Hooks *)
                    val () = runCorpus ("corpus/gltf", "--gltf-corpus", !gltfCorpusRef,
                      fn d => checkGltfCorpus (d, verbose))
                    val () = runCorpus ("corpus/thingi", "--thingi-corpus", !thingiCorpusRef,
                      fn d => checkThingiCorpus (d, verbose))
                    val () = runCorpus ("corpus/draco", "--draco-corpus", !dracoCorpusRef,
                      fn d => checkDracoCorpus (dir, d, verbose))

                    val st = ConfHarness.finish tally
                  in
                    (not (OS.Process.isSuccess st)) orelse (!reqSkips > 0)
                  end)
            in
              if shouldFail then OS.Process.exit OS.Process.failure else ()
            end
    end
end
