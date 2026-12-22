(* Standalone Rune-only example: ETKDG multi-conformer generation, UFF and
   MMFF94 optimization, Kabsch symmetry-aware RMSD, Shrake-Rupley SASA, and
   2D skeletal + 3D BallAndStick/SpaceFillingCpk SVG & PNG depiction. *)
structure ConformerEtkdgUffMmff94Example =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("conformer_etkdg_uff_mmff94: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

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
         in OS.FileSys.rmDir base end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun run () : unit =
    let
      val book = FontBook.default ()
      val aspBase = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val aspH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} aspBase
      val aspEns = ChemGeom3d.embedMultiple {
        numConfs = 3, seed = 0w2026, pruneRmsd = SOME 0.15, limits = ChemLimits.defaults
      } aspH
      val confs = ChemMol.conformers aspEns
      val () = need (List.length confs >= 2, "expected multiple ETKDG conformers")

      val c0 = #coords (List.nth (confs, 0))
      val c1 = #coords (List.nth (confs, 1))
      val rmsd01 = ChemGeom3d.bestSymmetryRmsd {heavyOnly = true} (aspEns, c0, c1)
      val zmat = ChemGeom3d.toZMatrix (aspEns, c0)
      val c0Round = ChemGeom3d.fromZMatrix zmat
      val zmatErr = ChemGeom3d.kabschRmsd (c0, c0Round)
      val () = need (zmatErr < 1.0e~6, "Z-matrix round-trip RMSD too large")

      val (eUff0, _) = ChemForceField.energyAndGrad {
        kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []
      } aspEns c0
      val uffRes = ChemForceField.minimize {
        kind = ChemForceField.UFF, maxIter = 800, gradTol = 1.0e~3,
        nonbondedCutoff = NONE, restraints = []
      } aspEns 0
      val (eMmff0, _) = ChemForceField.energyAndGrad {
        kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []
      } aspEns c0
      val mmffRes = ChemForceField.minimize {
        kind = ChemForceField.MMFF94, maxIter = 800, gradTol = 1.0e~3,
        nonbondedCutoff = NONE, restraints = []
      } aspEns 0
      val () = need (#converged uffRes andalso #energy uffRes <= eUff0 + 1.0e~6
                     andalso #converged mmffRes andalso #energy mmffRes <= eMmff0 + 1.0e~6,
                     "force-field minimization failed")

      val mdMol = ChemForceField.velocityVerlet {
        kind = ChemForceField.MMFF94, dtFs = 0.5, steps = 5, temperatureK = 300.0, seed = 0w7
      } (#mol mmffRes) 0
      val pmiInfo = ChemDescriptor.pmi (#mol mmffRes) 0
      val sasaInfo = ChemDescriptor.sasa {probeRadius = 1.4, nSpherePoints = 92} (#mol mmffRes) 0
      val charges = ChemDescriptor.gasteigerCharges {nIter = 12} aspBase
      val () = need (#pmi3 pmiInfo >= #pmi1 pmiInfo
                     andalso #total sasaInfo > 200.0
                     andalso Vector.length charges = ChemMol.atomCount aspBase,
                     "3D descriptors check failed")

      (* 2D depiction + 3D BallAndStick & SpaceFillingCpk rendering *)
      val svg2d = Svg.toString (ChemDepict.molToSvg (book, ChemDepict.defaultOptions) aspBase)
      val vp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0}
      val scBall = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
        confId = 0, camera = NONE, viewport = vp
      } mdMol
      val scCpk = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.SpaceFillingCpk, theme = ChemDrawTheme.dark,
        confId = 0, camera = NONE, viewport = vp
      } mdMol
      val svg3d = Svg.toString (ChemDraw3d.toSvg Draw3d.DepthSortPainter scBall)
      val img3d = ChemDraw3d.toImage {dpi = 72.0, supersample = 1} scCpk
      val png3d = Png.encode img3d
      val (svgBytes, pngBytes) = withTempDir (fn dir =>
        let
          val p2 = OS.Path.concat (dir, "aspirin_2d.svg")
          val p3 = OS.Path.concat (dir, "aspirin_3d.svg")
          val pPng = OS.Path.concat (dir, "aspirin_cpk.png")
          val () = writeText (p2, svg2d)
          val () = writeText (p3, svg3d)
          val () = writeBytes (pPng, png3d)
        in
          (Position.toInt (OS.FileSys.fileSize p2) + Position.toInt (OS.FileSys.fileSize p3),
           Position.toInt (OS.FileSys.fileSize pPng))
        end)
      val () = need (svgBytes > 0 andalso pngBytes > 0, "rendered bytes empty")
    in
      print "Chem Example 3: ETKDG Conformers, UFF & MMFF94, and 2D/3D Rendering\n";
      print ("  aspirin(H): atoms=" ^ Int.toString (ChemMol.atomCount aspEns)
             ^ " confs=" ^ Int.toString (List.length confs)
             ^ " symRmsd(0,1)=" ^ fmt2 rmsd01 ^ "A\n");
      print ("  UFF: E0=" ^ fmt2 eUff0 ^ " -> Emin=" ^ fmt2 (#energy uffRes)
             ^ " iters=" ^ Int.toString (#iterations uffRes)
             ^ " | MMFF94: E0=" ^ fmt2 eMmff0 ^ " -> Emin=" ^ fmt2 (#energy mmffRes)
             ^ " iters=" ^ Int.toString (#iterations mmffRes) ^ "\n");
      print ("  SASA=" ^ fmt2 (#total sasaInfo) ^ "A^2"
             ^ " NPR=(" ^ fmt2 (#npr1 pmiInfo) ^ "," ^ fmt2 (#npr2 pmiInfo) ^ ")"
             ^ " svgBytes=" ^ Int.toString svgBytes
             ^ " pngBytes=" ^ Int.toString pngBytes ^ "\n")
    end
end

val () = ConformerEtkdgUffMmff94Example.run ()
