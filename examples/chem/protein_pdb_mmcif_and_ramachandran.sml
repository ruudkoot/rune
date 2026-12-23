(* Standalone Rune-only example: PDB & PDBx/mmCIF protein parsing, DSSP
   secondary structure, Ramachandran (phi, psi) plotting via lib/plot,
   per-residue SASA, C-alpha Kabsch superposition, DCD trajectory round-trip,
   ligand extraction, and 3D cartoon ribbon rendering via ChemDraw3d. *)
structure ProteinPdbMmcifAndRamachandranExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("protein_pdb_mmcif_and_ramachandran: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun pad8 (s : string) : string =
    if String.size s >= 8 then String.substring (s, 0, 8)
    else CharVector.tabulate (8 - String.size s, fn _ => #" ") ^ s

  fun pad4 (i : int) : string =
    let val s = Int.toString i
    in if String.size s >= 4 then s else CharVector.tabulate (4 - String.size s, fn _ => #" ") ^ s end

  fun pad5 (i : int) : string =
    let val s = Int.toString i
    in if String.size s >= 5 then s else CharVector.tabulate (5 - String.size s, fn _ => #" ") ^ s end

  fun fmtCoord (x : real) : string =
    let
      val neg = x < 0.0
      val s = Real.fmt (StringCvt.FIX (SOME 3)) (if neg then ~x else x)
    in
      pad8 ((if neg then "-" else "") ^ s)
    end

  fun atomLine (ser : int, aname : string, res : string, seq : int, x : real, y : real, z : real, elem : string) : string =
    let
      val an =
        if String.size aname = 4 then aname
        else if String.size aname = 1 then " " ^ aname ^ "  "
        else if String.size aname = 2 then " " ^ aname ^ " "
        else " " ^ aname
    in
      "ATOM  " ^ pad5 ser ^ " " ^ an ^ " " ^ res ^ " A" ^ pad4 seq ^ "    "
      ^ fmtCoord x ^ fmtCoord y ^ fmtCoord z ^ "  1.00 12.00           " ^ elem ^ "\n"
    end

  fun buildSyntheticHelixPdb () : string =
    let
      val deg2rad = Math.pi / 180.0
      val residues = [(1, "ALA"), (2, "GLY"), (3, "SER"), (4, "VAL"), (5, "ALA"), (6, "LEU")]
      fun resLines (idx, rname) =
        let
          val base = (idx - 1) * 4
          val th = Real.fromInt (idx - 1) * 100.0 * deg2rad
          val z0 = Real.fromInt (idx - 1) * 1.5
          val caX = 2.3 * Math.cos th
          val caY = 2.3 * Math.sin th
          val nX = 2.3 * Math.cos (th - 0.35)
          val nY = 2.3 * Math.sin (th - 0.35)
          val cX = 2.3 * Math.cos (th + 0.35)
          val cY = 2.3 * Math.sin (th + 0.35)
          val oX = 2.4 * Math.cos (th + 0.35)
          val oY = 2.4 * Math.sin (th + 0.35)
        in
          atomLine (base + 1, "N", rname, idx, nX, nY, z0 - 0.5, "N")
          ^ atomLine (base + 2, "CA", rname, idx, caX, caY, z0, "C")
          ^ atomLine (base + 3, "C", rname, idx, cX, cY, z0 + 0.5, "C")
          ^ atomLine (base + 4, "O", rname, idx, oX, oY, z0 + 1.7, "O")
        end
      val het =
        "HETATM   25  C1  LIG A  99      10.000   0.000   0.000  1.00  0.00           C\n"
        ^ "HETATM   26  O1  LIG A  99      11.240   0.000   0.000  1.00  0.00           O\n"
        ^ "CONECT   25   26\n"
    in
      "HEADER    SYNTHETIC HELIX                         21-DEC-26   1SYN\n"
      ^ "CRYST1   50.000   50.000   50.000  90.00  90.00  90.00 P 1           1\n"
      ^ String.concat (List.map resLines residues)
      ^ "TER      25      LEU A   6\n"
      ^ het
      ^ "END\n"
    end

  fun run () : unit =
    let
      val book = FontBook.default ()
      val pdbText = buildSyntheticHelixPdb ()
      val bioPdb = ChemBio.parsePdb pdbText
      val mmcifText = ChemBio.toMmcif bioPdb
      val bioCif = ChemBio.parseMmcif mmcifText
      val () = need (Vector.length (#models bioPdb) = 1 andalso Vector.length (#models bioCif) = 1,
                     "PDB/mmCIF model count mismatch")

      val fastaPdb = ChemBio.fasta bioPdb
      val fastaCif = ChemBio.fasta bioCif
      val () = need (fastaPdb = fastaCif andalso fastaPdb = [("A", "AGSVAL")],
                     "FASTA extraction mismatch")

      val m0 = ChemBio.assignSecondaryStructure (Vector.sub (#models bioPdb, 0))
      val rama = ChemBio.ramachandran m0
      val sasaRes = ChemBio.residueSasa {probeRadius = 1.4, nSpherePoints = 92} m0
      val sup = ChemBio.superposeCa {mobile = m0, target = m0}
      val lig = ChemBio.extractLigand {chainId = "A", seqId = 99, resName = SOME "LIG"} bioPdb
      val () = need (List.length rama = 6
                     andalso List.length sasaRes = 7
                     andalso #rmsd sup < 1.0e~9
                     andalso ChemMol.atomCount lig = 2
                     andalso ChemMol.bondCount lig = 1,
                     "macromolecular analysis checks failed")

      (* DCD binary trajectory round-trip *)
      val polyRes = List.filter (fn (r : ChemBio.residue) => not (#isHet r))
                      (Vector.foldr (op ::) [] (#residues (Vector.sub (#chains m0, 0))))
      val caPts = Vector.fromList (List.map (fn r => #pos (Vector.sub (#atoms r, 1))) polyRes)
      val dcdBytes = ChemBio.writeDcd {
        nAtoms = Vector.length caPts,
        frames = Vector.fromList [caPts, caPts],
        unitCells = Vector.fromList [NONE, NONE],
        deltaT = 0.002
      }
      val dcdRead = ChemBio.readDcd ChemLimits.defaults dcdBytes
      val () = need (#nAtoms dcdRead = 6 andalso Vector.length (#frames dcdRead) = 2,
                     "DCD trajectory round-trip failed")

      (* Ramachandran scatter plot via lib/plot *)
      val ramaPts = Vector.fromList (List.mapPartial (fn row =>
        case (#phiDeg row, #psiDeg row) of
          (SOME phi, SOME psi) => SOME (phi, psi)
        | _ => NONE) rama)
      val ramaPlot = Plot.single (
        Plot.withSizePt (240.0, 200.0) (
          Plot.withXLim (~180.0, 180.0) (
            Plot.withYLim (~180.0, 180.0) (
              Plot.withTitle "Ramachandran Plot" (
                Plot.withXLabel "phi (deg)" (
                  Plot.withYLabel "psi (deg)" (
                    Plot.plot2d [Plot.scatter ramaPts])))))))
      val ramaSvg = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book ramaPlot))

      (* 3D ribbon scene via ChemDraw3d *)
      val vp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0}
      val scBio = ChemDraw3d.bioToScene3d {
        style = ChemDraw3d.CartoonRibbon,
        theme = ChemDrawTheme.rdkitLight,
        modelIndex = 0,
        camera = NONE,
        viewport = vp
      } bioPdb
      val pngBio = Png.encode (ChemDraw3d.toImage {dpi = 72.0, supersample = 1} scBio)
      val () = need (Vector.length ramaPts >= 4
                     andalso String.size ramaSvg > 0
                     andalso Word8Vector.length pngBio > 0,
                     "plot or 3D protein rendering failed")
    in
      print "Chem Example 4: Protein PDB, mmCIF, Ramachandran & Ribbon 3D\n";
      print ("  fasta: A=" ^ #2 (hd fastaPdb)
             ^ " ramaPoints=" ^ Int.toString (Vector.length ramaPts)
             ^ " caSelfRmsd=" ^ fmt2 (#rmsd sup) ^ "A\n");
      print ("  ligand(LIG 99): formula=" ^ ChemDescriptor.molecularFormula lig
             ^ " smiles=" ^ ChemSmiles.toCanonicalSmiles lig
             ^ " dcdFrames=" ^ Int.toString (Vector.length (#frames dcdRead)) ^ "\n");
      print ("  renders: ramaPlotSvg=" ^ Int.toString (String.size ramaSvg) ^ "B"
             ^ " cartoonPng=" ^ Int.toString (Word8Vector.length pngBio) ^ "B\n")
    end
end

val () = ProteinPdbMmcifAndRamachandranExample.run ()
