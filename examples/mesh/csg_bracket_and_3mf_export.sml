(* Standalone Rune-only example: Parametric mechanical mounting bracket via
   2D extrusion with holes, exact corefinement CSG booleans (union of boss,
   difference of counterbore holes), Mirtich-Eberly mass properties, binary STL
   & 3MF export/reload, and 4-view engineering SVG drawing.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure CsgBracketAnd3mfExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("csg_bracket_and_3mf_export: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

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

      (* 1. Extrude a 2D mounting bracket base plate with a central cutout *)
      fun weld m = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} m
      val outerPoly = Vector.fromList [
        Geom2d.pt (~3.0, ~1.5), Geom2d.pt (3.0, ~1.5),
        Geom2d.pt (3.0, 1.5),   Geom2d.pt (~3.0, 1.5)
      ]
      val centerHole = Vector.fromList [
        Geom2d.pt (~0.75, ~0.5), Geom2d.pt (~0.75, 0.5),
        Geom2d.pt (0.75, 0.5),   Geom2d.pt (0.75, ~0.5)
      ]
      val basePlate = weld (MeshPrim.extrude2d {
        polygon = {exterior = outerPoly, holes = Vector.fromList [centerHole]},
        depth = 0.75,
        bevelSize = 0.0,
        bevelSegments = 0,
        capped = true
      })

      (* 2. Add a raised octagonal boss and subtract two mounting bolt holes via exact CSG *)
      fun octagon r = Vector.fromList [
        Geom2d.pt (r, ~0.5 * r), Geom2d.pt (r, 0.5 * r),
        Geom2d.pt (0.5 * r, r),  Geom2d.pt (~0.5 * r, r),
        Geom2d.pt (~r, 0.5 * r), Geom2d.pt (~r, ~0.5 * r),
        Geom2d.pt (~0.5 * r, ~r), Geom2d.pt (0.5 * r, ~r)
      ]
      val boss0 = weld (MeshPrim.extrude2d {
        polygon = {exterior = octagon 0.75, holes = Vector.fromList []},
        depth = 1.0,
        bevelSize = 0.0,
        bevelSegments = 0,
        capped = true
      })
      val boss = Mesh.transform (Geom3d.translate4 (1.75, 0.0, 0.25), boss0)

      val bore0 = weld (MeshPrim.extrude2d {
        polygon = {exterior = octagon 0.25, holes = Vector.fromList []},
        depth = 2.0,
        bevelSize = 0.0,
        bevelSegments = 0,
        capped = true
      })
      val boreLeft = Mesh.transform (Geom3d.translate4 (~1.75, 0.0, ~0.5), bore0)
      val boreRight = Mesh.transform (Geom3d.translate4 (1.75, 0.0, ~0.5), bore0)

      val withBoss = MeshCsg.union (basePlate, boss)
      val drilled1 = MeshCsg.difference (withBoss, boreLeft)
      val bracket = Mesh.withName (MeshCsg.difference (drilled1, boreRight), SOME "bracket")

      (* 3. Inspect watertightness & compute exact Mirtich-Eberly mass properties *)
      val rep = MeshRepair.inspect {checkSelfIntersections = false} bracket
      val () = need (#isWatertight rep andalso #isManifold rep, "bracket must be watertight and manifold")
      val mass = MeshRepair.massProperties {density = 2.7} bracket
      val () = need (#signedVolume mass > 10.0 andalso #surfaceArea mass > 20.0,
                     "unexpected bracket volume or surface area")

      (* 4. Export binary STL and 3MF package, reload and verify *)
      val (stlBytes, mfBytes, svgBytes) = withOutputDir (outOpt, fn dir =>
        let
          val stlPath = OS.Path.concat (dir, "bracket.stl")
          val mfPath = OS.Path.concat (dir, "bracket.3mf")
          val svgPath = OS.Path.concat (dir, "bracket_4view.svg")

          val () = MeshStl.writeFile MeshStl.defaultWriteOptions stlPath bracket
          val stlMesh = MeshStl.readFile MeshStl.defaultReadOptions stlPath
          val () = need (Mesh.triangleCount stlMesh = Mesh.triangleCount bracket,
                         "STL reload triangle count mismatch")

          val model3mf : Mesh3mf.model_3mf = {
            unit = Mesh3mf.Millimeter,
            metadata = [("Title", "CSG Mounting Bracket")],
            scene = MeshScene.fromMesh bracket,
            images = Vector.fromList []
          }
          val () = Mesh3mf.writeFile Mesh3mf.defaultWriteOptions mfPath model3mf
          val mfReloaded = Mesh3mf.readFile Mesh3mf.defaultReadOptions mfPath
          val mfFlat = MeshScene.flattenToMesh (MeshScene.restPose (#scene mfReloaded)) (#scene mfReloaded)
          val mfMass = MeshRepair.massProperties {density = 2.7} mfFlat
          val () = need (Real.abs (#signedVolume mfMass - #signedVolume mass) < 1.0e~4,
                         "3MF round-trip volume mismatch")

          (* 5. 4-view engineering sheet exported to SVG *)
          val fig = MeshDraw.fourViewSheet {
            theme = MeshDrawTheme.blueprint,
            panelSizePt = (180.0, 130.0),
            shading = Draw3d.ShadedWireframe {
              wireColor = #wireColor MeshDrawTheme.blueprint,
              wireWidthPt = 0.5
            },
            colorMode = MeshDraw.SolidColor (#surfaceColor MeshDrawTheme.blueprint),
            title = SOME "Parametric CSG Mounting Bracket (4-View)"
          } bracket
          val drawScene = VizFigure.toDraw book fig
          val svgText = Svg.toString (SvgDraw.fromDraw drawScene)
          val () = writeText (svgPath, svgText)
        in
          (Position.toInt (OS.FileSys.fileSize stlPath),
           Position.toInt (OS.FileSys.fileSize mfPath),
           Position.toInt (OS.FileSys.fileSize svgPath))
        end)
      val () = need (stlBytes > 0 andalso mfBytes > 0 andalso svgBytes > 0, "empty output artifacts")
      val (i0, i1, i2) = #principalMoments mass
    in
      print "Mesh Example 1: CSG Mounting Bracket, Mass Properties, STL/3MF & 4-View SVG\n";
      print ("  bracket: V=" ^ Int.toString (#vertexCount rep)
             ^ " T=" ^ Int.toString (#triangleCount rep)
             ^ " watertight=" ^ Bool.toString (#isWatertight rep)
             ^ " chi=" ^ Int.toString (#eulerCharacteristic rep) ^ "\n");
      print ("  mass(rho=2.7): volume=" ^ fmt4 (#signedVolume mass)
             ^ " area=" ^ fmt4 (#surfaceArea mass)
             ^ " I=(" ^ fmt2 i0 ^ "," ^ fmt2 i1 ^ "," ^ fmt2 i2 ^ ")\n");
      print ("  artifacts: stl=" ^ Int.toString stlBytes
             ^ "B 3mf=" ^ Int.toString mfBytes
             ^ "B svg=" ^ Int.toString svgBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (bracket.stl, bracket.3mf, bracket_4view.svg)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: csg_bracket_and_3mf_export [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CsgBracketAnd3mfExample.main ()
