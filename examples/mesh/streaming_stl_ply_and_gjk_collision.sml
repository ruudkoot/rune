(* Standalone Rune-only example: O(1)-memory streaming binary STL and PLY
   round-trips over ByteSource/ByteSink, exact 3D convex hulls & OBBs, and
   GJK distance / EPA penetration queries across a collision trajectory.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure StreamingStlPlyAndGjkExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("streaming_stl_ply_and_gjk_collision: " ^ msg)

  fun fmt4 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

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
      (* 1. Procedural high-poly mesh (5,120 triangles) *)
      val sphere = MeshPrim.icoSphere {radius = 1.0, subdivisions = 4}
      val nV = Mesh.vertexCount sphere
      val nT = Mesh.triangleCount sphere
      val faceNormals = Mesh.computeFaceNormals sphere

      (* 2. O(1)-memory streaming binary STL & binary PLY round-trips *)
      val (stlBytes, plyBytes, stlCount, plyV, plyF) = withOutputDir (outOpt, fn dir =>
        let
          val stlPath = OS.Path.concat (dir, "streamed_icosphere.stl")
          val plyPath = OS.Path.concat (dir, "streamed_icosphere.ply")

          val stlSink = ByteSink.toFile stlPath
          val () = MeshStl.streamWrite MeshStl.defaultWriteOptions {
            triangleCount = SOME nT,
            writeFacets = fn emit =>
              let
                fun loop i =
                  if i >= nT then ()
                  else
                    let val (p0, p1, p2) = Mesh.trianglePositions (sphere, i)
                    in
                      emit {
                        normal = Vector.sub (faceNormals, i),
                        v0 = p0, v1 = p1, v2 = p2,
                        attr = 0w0
                      };
                      loop (i + 1)
                    end
              in
                loop 0
              end
          } stlSink
          val () = ByteSink.close stlSink

          val stlSrc = ByteSource.fromFile stlPath
          val stlCnt = MeshStl.streamRead MeshStl.defaultReadOptions stlSrc (fn (_, acc) => acc + 1) 0
          val () = ByteSource.close stlSrc
          val () = need (stlCnt = nT, "streamed STL triangle count mismatch")

          val plySink = ByteSink.toFile plyPath
          val () = MeshPly.streamWriteMesh MeshPly.defaultWriteOptions {
            vertexCount = nV,
            faceCount = nT,
            hasNormals = false,
            hasColors = false,
            writeVertices = fn emit =>
              let
                fun loop i =
                  if i >= nV then ()
                  else (emit (Mesh.vertexPos (sphere, i), NONE, NONE); loop (i + 1))
              in
                loop 0
              end,
            writeFaces = fn emit =>
              let
                fun loop i =
                  if i >= nT then ()
                  else
                    let val (a, b, c) = Mesh.triangleIndices (sphere, i)
                    in
                      emit (Vector.fromList [a, b, c]);
                      loop (i + 1)
                    end
              in
                loop 0
              end
          } plySink
          val () = ByteSink.close plySink

          val plySrc = ByteSource.fromFile plyPath
          val vSeen = ref 0
          val fSeen = ref 0
          val () = MeshPly.streamRead MeshPly.defaultReadOptions plySrc {
            onHeader = fn _ => (),
            onVertex = fn _ => vSeen := !vSeen + 1,
            onFace = fn _ => fSeen := !fSeen + 1
          }
          val () = ByteSource.close plySrc
          val () = need (!vSeen = nV andalso !fSeen = nT, "streamed PLY count mismatch")
        in
          (Position.toInt (OS.FileSys.fileSize stlPath),
           Position.toInt (OS.FileSys.fileSize plyPath),
           stlCnt, !vSeen, !fSeen)
        end)

      (* 3. Exact 3D convex hulls, OBBs, and GJK/EPA collision trajectory *)
      val hullA = MeshHull.convexHullMesh (MeshPrim.platonic {solid = MeshPrim.Dodecahedron, radius = 1.0})
      val hullB = MeshHull.convexHullMesh (MeshPrim.box {width = 1.4, height = 1.0, depth = 0.8})
      val ptsA = Vector.tabulate (Mesh.vertexCount (#mesh hullA), fn i => Mesh.vertexPos (#mesh hullA, i))
      val ptsB = Vector.tabulate (Mesh.vertexCount (#mesh hullB), fn i => Mesh.vertexPos (#mesh hullB, i))
      val obbA = case MeshHull.orientedBoundingBox ptsA of SOME o0 => o0 | NONE => raise Fail "obbA"
      val obbB = case MeshHull.orientedBoundingBox ptsB of SOME o0 => o0 | NONE => raise Fail "obbB"
      val () = need (MeshHull.satObbObb (obbA, obbB), "expected overlapping origin OBBs")

      val xformDisjoint = Geom3d.translate4 (3.0, 0.0, 0.0)
      val xformOverlap = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (1.1, 0.15, 0.0),
        rotation = Geom3d.quatFromAxisAngle (Geom3d.unitY, 0.35),
        scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val gjkFar = MeshHull.gjkDistance {
        vertsA = ptsA, xformA = Geom3d.identity4,
        vertsB = ptsB, xformB = xformDisjoint
      }
      val gjkNear = MeshHull.gjkDistance {
        vertsA = ptsA, xformA = Geom3d.identity4,
        vertsB = ptsB, xformB = xformOverlap
      }
      val epaHit = MeshHull.gjkEpa {
        vertsA = ptsA, xformA = Geom3d.identity4,
        vertsB = ptsB, xformB = xformOverlap
      }
      val () = need (not (#intersecting gjkFar) andalso #distance gjkFar > 1.0,
                     "expected positive GJK separation at x=3.0")
      val () = need (#intersecting gjkNear andalso isSome epaHit,
                     "expected GJK/EPA overlap at x=1.1")
      val epaDepth = case epaHit of SOME r => #penetrationDepth r | NONE => 0.0
      val () = need (epaDepth > 0.1, "expected positive EPA penetration depth")
    in
      print "Mesh Example 6: O(1) Streaming STL/PLY, Convex Hulls, OBB & GJK/EPA Collision\n";
      print ("  streaming: stlT=" ^ Int.toString stlCount
             ^ " (" ^ Int.toString stlBytes ^ "B)"
             ^ " plyV=" ^ Int.toString plyV
             ^ " plyF=" ^ Int.toString plyF
             ^ " (" ^ Int.toString plyBytes ^ "B)\n");
      print ("  hulls: V_hullA=" ^ fmt4 (#volume hullA)
             ^ " V_hullB=" ^ fmt4 (#volume hullB) ^ "\n");
      print ("  GJK/EPA: sepDist=" ^ fmt4 (#distance gjkFar)
             ^ " overlapDepth=" ^ fmt4 epaDepth ^ "\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (streamed_icosphere.stl, streamed_icosphere.ply)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: streaming_stl_ply_and_gjk_collision [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = StreamingStlPlyAndGjkExample.main ()
