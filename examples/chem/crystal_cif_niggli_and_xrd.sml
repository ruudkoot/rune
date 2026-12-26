(* Standalone Rune-only example: crystallographic CIF & Fm-3m symmetry
   expansion (NaCl), Niggli cell reduction, 2x2x2 supercell, POSCAR/extXYZ
   export, PBC neighbor list, RDF g(r), powder XRD plotting via lib/plot,
   and 3D unit-cell rendering via ChemDraw3d. *)
structure CrystalCifNiggliAndXrdExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("crystal_cif_niggli_and_xrd: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun run () : unit =
    let
      val book = FontBook.default ()
      val cell = ChemCrystal.fromCellParams {
        a = 5.6402, b = 5.6402, c = 5.6402,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val asym : ChemCrystal.crystal = {
        title = "NaCl",
        cell = cell,
        spaceGroup = SOME "Fm-3m",
        hallNumber = SOME 523,
        sites = Vector.fromList [
          {atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0},
          {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}
        ]
      }
      val sg = ChemCrystal.spaceGroupBySymbol "Fm-3m"
      val nacl = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} asym (#ops sg)
      val () = need (#number sg = 225 andalso List.length (#ops sg) = 192
                     andalso Vector.length (#sites nacl) = 8,
                     "NaCl space-group expansion failed")

      val cifRound = ChemCrystalIo.parseCif (ChemCrystalIo.toCif nacl)
      val poscarRound = ChemCrystalIo.parsePoscar (ChemCrystalIo.toPoscar {direct = true} nacl)
      val extXyzRound = ChemCrystalIo.parseExtXyz (ChemCrystalIo.toExtXyz nacl)
      val () = need (Vector.length (#sites cifRound) = 8
                     andalso Vector.length (#sites poscarRound) = 8
                     andalso Vector.length (#sites extXyzRound) = 8,
                     "crystal format round-trip failed")

      (* Niggli reduction of a sheared cell preserves cell volume *)
      val skewed : ChemCrystal.crystal = {
        title = "skew",
        cell = {
          a = Geom3d.vec3 (4.0, 0.0, 0.0),
          b = Geom3d.vec3 (4.0, 4.0, 0.0),
          c = Geom3d.vec3 (4.0, 0.0, 4.0),
          periodic = (true, true, true)
        },
        spaceGroup = NONE,
        hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]
      }
      val niggli = ChemCrystal.niggliReduce {tol = 1.0e~5} skewed
      val () = need (Real.abs (ChemCrystal.cellVolume (#cell niggli) - ChemCrystal.cellVolume (#cell skewed)) < 1.0e~6,
                     "Niggli reduction volume mismatch")

      val super222 = ChemCrystal.makeSupercell ChemLimits.defaults (2, 2, 2) nacl
      val slab = ChemCrystal.cutSlab {miller = (1, 0, 0), layers = 3, vacuum = 10.0} nacl
      val nl = ChemCrystal.neighborList 3.0 nacl
      val rdfRes = ChemCrystal.rdf {rMax = 6.0, bins = 60} nacl
      val xrd = ChemCrystal.powderXrd {
        wavelength = 1.54056, twoThetaMin = 20.0, twoThetaMax = 75.0, step = 0.25, fwhm = 0.4
      } nacl
      val () = need (Vector.length (#sites super222) = 64
                     andalso #periodic (#cell slab) = (true, true, false)
                     andalso not (List.null nl)
                     andalso Vector.length (#r rdfRes) = 60
                     andalso not (List.null (#reflections xrd)),
                     "materials algorithms check failed")

      (* Plot powder XRD pattern via lib/plot + 3D crystal scene via ChemDraw3d *)
      val xrdPts = Vector.tabulate (Vector.length (#twoTheta xrd), fn i =>
        (Vector.sub (#twoTheta xrd, i), Vector.sub (#intensity xrd, i)))
      val xrdPlot = Plot.single (
        Plot.withSizePt (260.0, 160.0) (
          Plot.withTitle "NaCl Cu-Ka Powder XRD" (
            Plot.withXLabel "2-theta (deg)" (
              Plot.withYLabel "Intensity" (
                Plot.plot2d [Plot.line xrdPts])))))
      val xrdSvg = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book xrdPlot))

      val sc3 = ChemDraw3d.crystalToScene3d {
        style = ChemDraw3d.BallAndStick,
        theme = ChemDrawTheme.rdkitLight,
        showUnitCell = true,
        camera = NONE,
        viewport = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0}
      } nacl
      val pngCrystal = Png.encode (ChemDraw3d.toImage {dpi = 72.0, supersample = 1} sc3)
      val () = need (String.size xrdSvg > 0 andalso Word8Vector.length pngCrystal > 0,
                     "XRD plot or 3D crystal rendering failed")
    in
      print "Chem Example 5: Crystal CIF, Fm-3m Symmetry, Niggli & Powder XRD\n";
      print ("  NaCl(Fm-3m): sites=" ^ Int.toString (Vector.length (#sites nacl))
             ^ " vol=" ^ fmt2 (ChemCrystal.cellVolume (#cell nacl)) ^ "A^3"
             ^ " super222=" ^ Int.toString (Vector.length (#sites super222))
             ^ " slabSites=" ^ Int.toString (Vector.length (#sites slab)) ^ "\n");
      print ("  analysis: pbcPairs(3A)=" ^ Int.toString (List.length nl)
             ^ " xrdReflections=" ^ Int.toString (List.length (#reflections xrd))
             ^ " niggliVol=" ^ fmt2 (ChemCrystal.cellVolume (#cell niggli)) ^ "\n");
      print ("  renders: xrdPlotSvg=" ^ Int.toString (String.size xrdSvg) ^ "B"
             ^ " unitCellPng=" ^ Int.toString (Word8Vector.length pngCrystal) ^ "B\n")
    end
end

val () = CrystalCifNiggliAndXrdExample.run ()
