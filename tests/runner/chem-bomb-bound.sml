(* Capped-heap (16 MiB) bomb-resistance and O(1) streaming proof for lib/chem:
   1. SMILES / Ring-Closure Bomb (100k-deep branch, ring-closure, maxAtoms)
   2. Recursive SMARTS Exponential Bomb ($(...) depth > maxRecursiveSmartsDepth + VF2 maxMatchStates)
   3. MCS Combinatorial Explosion (dense molecule pair bounded by maxMcsStates)
   4. V2000/V3000 & SDF Zip-Bomb (999,999,999 atoms + .gz/.bz2/.xz/.zst > maxDecompressedBytes)
   5. STAR / CIF Loop & Column Bomb (> maxCifColumns, > maxCifRows, unterminated ';' text)
   6. Gaussian Cube Grid Memory Bomb (10000 x 10000 x 10000 IntInf pre-allocation check)
   7. Space-Group Supercell / Symmetry / DCD Bomb (100x100x100 supercell, > maxSymOps, 100M-atom DCD)
   8. 100,000-Record Streaming Proof (virtual ByteSource.fromReader SdfStream + multi-thousand-line parsePdbStream)

   Must pass cleanly under:
     bin/runevm --heap-size 16777216 --heap-limit 16777216 *)
structure ChemBombBound =
struct
  fun isLimitEx (ChemError.Error {category = ChemError.LimitExceeded, ...}) = true
    | isLimitEx _ = false

  fun isFormatOrLimitEx (ChemError.Error {category = ChemError.LimitExceeded, ...}) = true
    | isFormatOrLimitEx (ChemError.Error {category = ChemError.Format, ...}) = true
    | isFormatOrLimitEx _ = false

  fun isSyntaxOrLimitEx (ChemError.Error {category = ChemError.LimitExceeded, ...}) = true
    | isSyntaxOrLimitEx (ChemError.Error {category = ChemError.Syntax, ...}) = true
    | isSyntaxOrLimitEx _ = false

  fun isSymmetryEx (ChemError.Error {category = ChemError.Symmetry, ...}) = true
    | isSymmetryEx _ = false

  fun expectLimit (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {name = name, run = f, isExpected = isLimitEx}

  fun expectSymmetry (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {name = name, run = f, isExpected = isSymmetryEx}

  fun tightLimits (maxAtoms : int, maxBonds : int, maxMcs : int) : ChemLimits.limits = {
    maxAtoms = maxAtoms,
    maxBonds = maxBonds,
    maxRings = #maxRings ChemLimits.strict,
    maxRingSize = #maxRingSize ChemLimits.strict,
    maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.strict,
    maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.strict,
    maxMatchStates = #maxMatchStates ChemLimits.strict,
    maxMcsStates = maxMcs,
    maxInputBytes = #maxInputBytes ChemLimits.strict,
    maxDecompressedBytes = #maxDecompressedBytes ChemLimits.strict,
    maxCifColumns = #maxCifColumns ChemLimits.strict,
    maxCifRows = #maxCifRows ChemLimits.strict,
    maxCubeGridPoints = #maxCubeGridPoints ChemLimits.strict,
    maxSymOps = #maxSymOps ChemLimits.strict,
    maxConformers = #maxConformers ChemLimits.strict
  }

  (* Helper: build a dense graph molecule of `n` dummy atoms (`atomicNum = 0`)
     with custom edge predicate `hasEdge (i, j)`. *)
  fun makeDummyGraphMol (n : int, hasEdge : int * int -> bool) : ChemMol.t =
    let
      val bld = ChemMol.Builder.new ()
      val dummyAtom : ChemMol.atom = {
        atomicNum = 0,
        formalCharge = 0,
        isotope = NONE,
        explicitH = 0,
        implicitH = 0,
        radicals = 0,
        aromatic = false,
        hybridization = ChemMol.HybUnspecified,
        stereo = ChemMol.AtomStereoNone,
        cip = NONE,
        atomMap = NONE,
        props = []
      }
      fun addAtoms i =
        if i >= n then ()
        else (ignore (ChemMol.Builder.addAtom (bld, dummyAtom)); addAtoms (i + 1))
      val () = addAtoms 0
      fun addEdges (i, j) =
        if i >= n then ()
        else if j >= n then addEdges (i + 1, i + 2)
        else
          (if hasEdge (i, j) then
             ignore (ChemMol.Builder.addBond (bld, {
               src = i, dst = j,
               order = ChemMol.Single,
               aromatic = false,
               conjugated = false,
               stereo = ChemMol.BondStereoNone,
               cip = NONE,
               dir = ChemMol.DirNone,
               stereoAtoms = NONE
             }))
           else ();
           addEdges (i, j + 1))
      val () = addEdges (0, 1)
    in
      ChemMol.Builder.freeze bld
    end

  (* ---- 1. SMILES / Ring-Closure Bomb ---- *)

  fun testBomb1SmilesAndRingClosure () : bool =
    let
      val deepParens = "C" ^ BombHarness.repeatStr ("(", 100000)
      val deepBalanced =
        "C" ^ BombHarness.repeatStr ("(C", 66) ^ BombHarness.repeatStr (")", 66)
      val ringChain =
        let
          val buf = CharBuf.new 4096
          fun loop i =
            if i >= 220 then CharBuf.toString buf
            else
              let
                val s = Int.toString (i + 1)
                val tok =
                  if i < 110 then "C%(" ^ s ^ ")"
                  else "C%(" ^ Int.toString (i - 109) ^ ")"
              in
                CharBuf.pushString (buf, tok);
                loop (i + 1)
              end
        in
          loop 0
        end
      val tinyAtomChain = BombHarness.repeatStr ("C", 10005)
      val limBonds = tightLimits (500, 150, 1000)
    in
      expectLimit ("smiles-100k-nested-branch", fn () =>
        ChemSmiles.parse deepParens)
      andalso expectLimit ("smiles-strict-branch-depth", fn () =>
        ChemSmiles.parseWith ChemLimits.strict deepBalanced)
      andalso expectLimit ("smiles-ring-closure-maxBonds", fn () =>
        ChemSmiles.parseWith limBonds ringChain)
      andalso expectLimit ("smiles-strict-maxAtoms-10005", fn () =>
        ChemSmiles.parseWith ChemLimits.strict tinyAtomChain)
      andalso BombHarness.expectReject {
        name = "smiles-unclosed-huge-ring",
        run = fn () => ChemSmiles.parse "C%(999999)",
        isExpected = isSyntaxOrLimitEx
      }
      andalso expectLimit ("inchi-formula-C99999999", fn () =>
        ChemInchi.parse "InChI=1S/C99999999")
      andalso expectLimit ("inchi-mult-99999999-comp", fn () =>
        ChemInchi.parse "InChI=1S/99999999*C/c99999999*1")
    end

  (* ---- 2. Recursive SMARTS Exponential Bomb ---- *)

  fun testBomb2RecursiveSmartsAndVf2 () : bool =
    let
      fun mkRecSmarts depth =
        let
          fun go 0 = "[C]"
            | go k = "[$(C" ^ go (k - 1) ^ ")]"
        in
          go depth
        end
      val rec12 = mkRecSmarts 12
      val rec6 = mkRecSmarts 6

      (* Complete graph K11 of wildcard atoms + 8-atom wildcard chain triggers exponential VF2 *)
      val k11 = makeDummyGraphMol (11, fn _ => true)
      val patStrict = ChemSmarts.compileWith ChemLimits.strict "[*]~[*]~[*]~[*]~[*]~[*]~[*]~[*]"
      val patDefaults = ChemSmarts.compile "[*]~[*]~[*]~[*]~[*]~[*]~[*]~[*]"
    in
      expectLimit ("smarts-recursive-depth-12-defaults", fn () =>
        ChemSmarts.compile rec12)
      andalso expectLimit ("smarts-recursive-depth-6-strict", fn () =>
        ChemSmarts.compileWith ChemLimits.strict rec6)
      andalso expectLimit ("smarts-vf2-k11-strict-maxMatchStates", fn () =>
        ChemSmarts.matches (patStrict, k11))
      andalso expectLimit ("smarts-vf2-k11-defaults-maxMatchStates", fn () =>
        ChemSmarts.matches (patDefaults, k11))
    end

  (* ---- 3. MCS Combinatorial Explosion ---- *)

  fun testBomb3McsExplosion () : bool =
    let
      (* Non-isomorphic dense 11- and 12-atom graphs so exact MCS cannot short-circuit *)
      val g1 = makeDummyGraphMol (11, fn (i, j) => (i + j) mod 7 <> 0)
      val g2 = makeDummyGraphMol (12, fn (i, j) => (i * 3 + j) mod 5 <> 0)
      val opts : ChemSmarts.mcs_options = {
        atomCompare = ChemSmarts.McsAtomAny,
        bondCompare = ChemSmarts.McsBondAny,
        ringMatchesRingOnly = false,
        completeRingsOnly = false,
        limits = tightLimits (1000, 2000, 1500)
      }
      val bounded =
        let
          val res = ChemSmarts.findMcs opts [g1, g2]
        in
          #canceled res andalso #numAtoms res >= 0
        end
        handle ex => isLimitEx ex
    in
      if bounded then true
      else (print "FAIL mcs-explosion: expected canceled=true or LimitExceeded\n"; false)
    end

  (* ---- 4. V2000/V3000 & SDF Zip-Bomb ---- *)

  fun testBomb4MolfileAndZipBombs () : bool =
    let
      val v3000Bomb =
        "bomb\n  Rune      3D\n\n"
        ^ "  0  0  0     0  0            999 V3000\n"
        ^ "M  V30 BEGIN CTAB\n"
        ^ "M  V30 COUNTS 999999999 0 0 0 0\n"
        ^ "M  V30 END CTAB\n"
        ^ "M  END\n"
      val v2000Bomb =
        "bomb\n  Rune      3D\n\n"
        ^ "999  0  0  0  0  0  0  0  0  0999 V2000\n"
        ^ "M  END\n"
      val limTinyAtoms = tightLimits (100, 200, 1000)

      (* Build 5 MiB (80 x 64 KiB) zero/space payload streamed into each compressor
         so compressed bomb stays tiny (< 8 KiB) while exceeding strict maxDecompressedBytes (4 MiB). *)
      val chunk64k = Word8VectorSlice.full (Byte.stringToBytes (BombHarness.repeatStr (" ", 65536)))

      fun mkGzBomb () =
        let
          val d = Gzip.newDeflater Deflate.Default
          fun loop (0, acc) = Word8Vector.concat (List.rev (Gzip.finishDeflate d :: acc))
            | loop (k, acc) = loop (k - 1, Gzip.deflateChunk (d, chunk64k) :: acc)
        in
          loop (80, [])
        end

      fun mkBz2Bomb () =
        let
          val d = Bzip2.newDeflater 1
          fun loop (0, acc) = Word8Vector.concat (List.rev (Bzip2.finishDeflate d :: acc))
            | loop (k, acc) = loop (k - 1, Bzip2.deflateChunk (d, chunk64k) :: acc)
        in
          loop (80, [])
        end

      fun mkXzBomb () =
        let
          val opts : Xz.encode_options = {
            lzma2 = {
              props = {lc = 3, lp = 0, pb = 2, dictSize = 4096},
              level = Deflate.Fast
            },
            filters = [],
            check = Xz.CheckCrc32,
            blockSize = NONE
          }
          val d = Xz.newDeflater opts
          fun loop (0, acc) = Word8Vector.concat (List.rev (Xz.finishDeflate d :: acc))
            | loop (k, acc) = loop (k - 1, Xz.deflateChunk (d, chunk64k) :: acc)
        in
          loop (80, [])
        end

      fun mkZstBomb () =
        let
          val d = Zstd.newDeflater {level = Deflate.Fast, checksum = true, windowLog = 17}
          fun loop (0, acc) = Word8Vector.concat (List.rev (Zstd.finishDeflate d :: acc))
            | loop (k, acc) = loop (k - 1, Zstd.deflateChunk (d, chunk64k) :: acc)
        in
          loop (80, [])
        end

      fun crc32Bytes (v : Word8Vector.vector) : Word32.word =
        let
          fun stepBit (c : Word32.word) =
            if Word32.andb (c, 0w1) <> 0w0 then Word32.xorb (Word32.>> (c, 0w1), 0wxEDB88320)
            else Word32.>> (c, 0w1)
          fun byteStep (b : Word8.word, crc : Word32.word) =
            let
              val c0 = Word32.xorb (crc, Word32.fromInt (Word8.toInt b))
              fun bits (0, c) = c
                | bits (k, c) = bits (k - 1, stepBit c)
            in
              bits (8, c0)
            end
        in
          Word32.xorb (Word8Vector.foldl byteStep 0wxFFFFFFFF v, 0wxFFFFFFFF)
        end

      (* Crafted 13-byte 64 MiB window Zstd header: magic 0xFD2FB528, FHD=0x04 (checksum), WD=0x80 (2^26=64 MiB), 3B raw block + 4B checksum *)
      val zst64MHeader = Word8Vector.fromList [
        0wx28, 0wxB5, 0wx2F, 0wxFD,
        0wx04, 0wx80,
        0wx01, 0wx00, 0wx00,
        0wx00, 0wx00, 0wx00, 0wx00
      ]

      (* Crafted 60-byte 16 MiB dict XZ stream + block header *)
      val xz16MHeader =
        let
          val flags = Word8Vector.fromList [0wx00, 0wx00]
          val shCrc = crc32Bytes flags
          val dictProp = Lzma2.encodeDictSizeProp (16 * 1024 * 1024)
          val bhBody = Word8Vector.fromList [
            0wx02, 0wx00, 0wx21, 0wx01, dictProp, 0wx00, 0wx00, 0wx00
          ]
          val bhCrc = crc32Bytes bhBody
          val buf = ByteBuf.new 60
        in
          ByteBuf.pushBytes (buf, Word8Vector.fromList [0wxFD, 0wx37, 0wx7A, 0wx58, 0wx5A, 0wx00]);
          ByteBuf.pushBytes (buf, flags);
          ByteBuf.pushU32LE (buf, shCrc);
          ByteBuf.pushBytes (buf, bhBody);
          ByteBuf.pushU32LE (buf, bhCrc);
          ByteBuf.pushZeros (buf, 36);
          ByteBuf.toVector buf
        end

      fun streamRejects (label : string, payload : Word8Vector.vector) : bool =
        expectLimit (label, fn () =>
          let
            val strm = ChemMolFile.SdfStream.openSource ChemLimits.strict (ByteSource.fromBytes payload)
          in
            (ignore (ChemMolFile.SdfStream.next strm);
             ChemMolFile.SdfStream.close strm)
            handle ex => (ChemMolFile.SdfStream.close strm; raise ex)
          end)

      fun readMolFileRejects (label : string, ext : string, payload : Word8Vector.vector) : bool =
        expectLimit (label, fn () =>
          let
            val tmpBase = OS.FileSys.tmpName ()
            val path = tmpBase ^ ext
            val out = BinIO.openOut path
            val () = (BinIO.output (out, payload); BinIO.closeOut out)
              handle ex => (BinIO.closeOut out handle _ => ();
                            OS.FileSys.remove path handle _ => ();
                            OS.FileSys.remove tmpBase handle _ => ();
                            raise ex)
          in
            (ignore (ChemFormat.readMolFile ChemLimits.strict path);
             OS.FileSys.remove path handle _ => ();
             OS.FileSys.remove tmpBase handle _ => ())
            handle ex =>
              (OS.FileSys.remove path handle _ => ();
               OS.FileSys.remove tmpBase handle _ => ();
               raise ex)
          end)
    in
      expectLimit ("v3000-999999999-atoms", fn () =>
        ChemMolFile.parseMol v3000Bomb)
      andalso expectLimit ("v2000-999-atoms-tight-limit", fn () =>
        ChemMolFile.parseMolWith limTinyAtoms v2000Bomb)
      andalso BombHarness.expectReject {
        name = "v2000-truncated-eof",
        run = fn () => ChemMolFile.parseMol v2000Bomb,
        isExpected = isFormatOrLimitEx
      }
      andalso streamRejects ("sdf-gzip-5mib-zipbomb", mkGzBomb ())
      andalso streamRejects ("sdf-bzip2-5mib-zipbomb", mkBz2Bomb ())
      andalso streamRejects ("sdf-xz-5mib-zipbomb", mkXzBomb ())
      andalso streamRejects ("sdf-zstd-5mib-zipbomb", mkZstBomb ())
      andalso streamRejects ("sdf-zstd-64mib-window-header", zst64MHeader)
      andalso streamRejects ("sdf-xz-16mib-dict-header", xz16MHeader)
      andalso expectLimit ("format-decompress-zstd-64mib-window", fn () =>
        ChemFormat.decompressBytes ChemLimits.strict zst64MHeader)
      andalso expectLimit ("format-decompress-xz-16mib-dict", fn () =>
        ChemFormat.decompressBytes ChemLimits.strict xz16MHeader)
      andalso readMolFileRejects ("format-readMolFile-zstd-64mib-window", ".sdf.zst", zst64MHeader)
      andalso readMolFileRejects ("format-readMolFile-xz-16mib-dict", ".sdf.xz", xz16MHeader)
      andalso expectLimit ("pdb-stream-zstd-64mib-window", fn () =>
        ChemBio.parsePdbStream ChemLimits.strict (ByteSource.fromBytes zst64MHeader))
      andalso expectLimit ("pdb-stream-xz-16mib-dict", fn () =>
        ChemBio.parsePdbStream ChemLimits.strict (ByteSource.fromBytes xz16MHeader))
    end

  (* ---- 5. STAR / CIF Loop & Column Bomb ---- *)

  fun testBomb5CifLoopAndMultiline () : bool =
    let
      val colBomb =
        let
          val buf = CharBuf.new 32768
          val () = CharBuf.pushString (buf, "data_colbomb\nloop_\n")
          fun loop i =
            if i >= 4100 then (CharBuf.pushString (buf, "1\n"); CharBuf.toString buf)
            else (CharBuf.pushString (buf, "_c_" ^ Int.toString i ^ "\n"); loop (i + 1))
        in
          loop 0
        end
      val rowBomb =
        "data_rowbomb\nloop_\n_a\n" ^ BombHarness.repeatStr ("1\n", 50005)
      val unterminatedSemi =
        "data_semi\n_text\n;unterminated multiline value\nline2\n"
    in
      expectLimit ("cif-4100-columns-defaults", fn () =>
        ChemCif.parse colBomb)
      andalso expectLimit ("cif-50005-rows-strict", fn () =>
        ChemCif.parseWith ChemLimits.strict rowBomb)
      andalso BombHarness.expectReject {
        name = "cif-unterminated-semicolon",
        run = fn () => ChemCif.parse unterminatedSemi,
        isExpected = isFormatOrLimitEx
      }
    end

  (* ---- 6. Gaussian Cube Grid & Molden Memory Bombs ---- *)

  fun testBomb6CubeGrid () : bool =
    let
      val cubeBomb =
        "Cube memory bomb\n"
        ^ "10000 x 10000 x 10000 voxels\n"
        ^ "    1    0.000000    0.000000    0.000000\n"
        ^ "10000    1.000000    0.000000    0.000000\n"
        ^ "10000    0.000000    1.000000    0.000000\n"
        ^ "10000    0.000000    0.000000    1.000000\n"
        ^ "    1    1.000000    0.000000    0.000000    0.000000\n"
      val moldenMoHugeIdx =
        "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n"
        ^ "[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n999999999 1.0\n"
      val moldenMo1MIdx =
        "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n"
        ^ "[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1000000 1.0\n"
      val moldenFrCoord10005 =
        "[Molden Format]\n[FR-COORD]\n"
        ^ BombHarness.repeatStr ("H 0.0 0.0 0.0\n", 10005)
      fun emptyGrid (nx, ny, nz) : ChemQuantum.cube_grid = {
        title = "ovf", comment = "",
        origin = Geom3d.origin3,
        counts = (nx, ny, nz),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [],
        charges = Vector.fromList [],
        coords = Vector.fromList [],
        values = Vector.fromList []
      }
      val cube46341 =
        "Cube 31-bit overflow bomb\n"
        ^ "46341 x 46341 x 1 voxels\n"
        ^ "    1    0.000000    0.000000    0.000000\n"
        ^ "46341    1.000000    0.000000    0.000000\n"
        ^ "46341    0.000000    1.000000    0.000000\n"
        ^ "    1    0.000000    0.000000    1.000000\n"
      val cube1025 =
        "Cube non-uniform 31-bit overflow bomb\n"
        ^ "1025 x 1025 x 1025 voxels\n"
        ^ "    1    0.000000    0.000000    0.000000\n"
        ^ " 1025    1.000000    0.000000    0.000000\n"
        ^ " 1025    0.000000    1.000000    0.000000\n"
        ^ " 1025    0.000000    0.000000    1.000000\n"
    in
      expectLimit ("cube-10000x10000x10000-bomb", fn () =>
        ChemQuantumIo.parseCube cubeBomb)
      andalso expectLimit ("cube-46341x46341x1-bomb", fn () =>
        ChemQuantumIo.parseCube cube46341)
      andalso expectLimit ("cube-1025x1025x1025-bomb", fn () =>
        ChemQuantumIo.parseCube cube1025)
      andalso expectLimit ("molden-mo-idx-999999999", fn () =>
        ChemQuantumIo.parseMoldenWith ChemLimits.strict moldenMoHugeIdx)
      andalso expectLimit ("molden-mo-idx-1000000", fn () =>
        ChemQuantumIo.parseMoldenWith ChemLimits.strict moldenMo1MIdx)
      andalso expectLimit ("molden-fr-coord-10005-atoms", fn () =>
        ChemQuantumIo.parseMoldenWith ChemLimits.strict moldenFrCoord10005)
      andalso expectLimit ("mc-grid-overflow-65536x65536x1", fn () =>
        ChemQuantum.marchingCubes {isoLevel = 0.0} (emptyGrid (65536, 65536, 1)))
      andalso expectLimit ("mc-grid-overflow-46341x46341x1", fn () =>
        ChemQuantum.marchingCubes {isoLevel = 0.0} (emptyGrid (46341, 46341, 1)))
      andalso expectLimit ("mc-grid-overflow-1025x1025x1025", fn () =>
        ChemQuantum.marchingCubes {isoLevel = 0.0} (emptyGrid (1025, 1025, 1025)))
      andalso expectLimit ("mc-grid-overflow-32769x32769x1", fn () =>
        ChemQuantum.marchingCubes {isoLevel = 0.0} (emptyGrid (32769, 32769, 1)))
      andalso expectLimit ("mc-grid-overflow-1001x1023x1049", fn () =>
        ChemQuantum.marchingCubes {isoLevel = 0.0} (emptyGrid (1001, 1023, 1049)))
      andalso expectLimit ("checkGridBounds-46341x46341x1-defaults", fn () =>
        ChemQuantum.checkGridBounds (ChemLimits.defaults, IntInf.fromInt 46341, IntInf.fromInt 46341, IntInf.fromInt 1))
      andalso expectLimit ("checkGridBounds-1025x1025x1025-unlimited-31bit", fn () =>
        ChemQuantum.checkGridBounds (ChemLimits.unlimited, IntInf.fromInt 1025, IntInf.fromInt 1025, IntInf.fromInt 1025))
      andalso expectLimit ("checkGridBounds-101x101x101-strict", fn () =>
        ChemQuantum.checkGridBounds (ChemLimits.strict, IntInf.fromInt 101, IntInf.fromInt 101, IntInf.fromInt 101))
      andalso BombHarness.expectReject {
        name = "limits-validate-zero-cap",
        run = fn () => ChemLimits.validate (tightLimits (0, 10, 10)),
        isExpected = isFormatOrLimitEx
      }
    end

  (* ---- 7. Space-Group Supercell / Symmetry / DCD Bomb ---- *)

  fun testBomb7CrystalAndDcdBombs () : bool =
    let
      val cell = ChemCrystal.fromCellParams {
        a = 4.0, b = 4.0, c = 4.0,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val cryst : ChemCrystal.crystal = {
        title = "Cu",
        cell = cell,
        spaceGroup = SOME "P1",
        hallNumber = SOME 1,
        sites = Vector.fromList [
          {atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}
        ]
      }
      val idOp = ChemCrystal.parseSymOp "x,y,z"
      val tooManyOps = List.tabulate (200, fn _ => idOp)

      (* Craft a minimal valid-header DCD declaring nAtoms = 100,000,000 *)
      fun putI32Le (buf : ByteBuf.t, n : int) : unit =
        let
          val w = Word32.fromInt n
          fun byteAt sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
        in
          ByteBuf.pushByte (buf, byteAt 0w0);
          ByteBuf.pushByte (buf, byteAt 0w8);
          ByteBuf.pushByte (buf, byteAt 0w16);
          ByteBuf.pushByte (buf, byteAt 0w24)
        end
      val dcdBomb =
        let
          val buf = ByteBuf.new 220
          fun pushZeros 0 = ()
            | pushZeros k = (ByteBuf.pushByte (buf, 0w0); pushZeros (k - 1))
        in
          (* Record 1: 84 bytes *)
          putI32Le (buf, 84);
          ByteBuf.pushString (buf, "CORD");
          putI32Le (buf, 1); (* nSets = 1 *)
          pushZeros 76;
          putI32Le (buf, 84);
          (* Record 2: title 84 bytes *)
          putI32Le (buf, 84);
          putI32Le (buf, 1);
          pushZeros 80;
          putI32Le (buf, 84);
          (* Record 3: nAtoms = 100,000,000 *)
          putI32Le (buf, 4);
          putI32Le (buf, 100000000);
          putI32Le (buf, 4);
          ByteBuf.toVector buf
        end
      val poscarOverflow =
        "Overflow cell\n"
        ^ "1.0e308\n"
        ^ "3.6 0.0 0.0\n"
        ^ "0.0 3.6 0.0\n"
        ^ "0.0 0.0 3.6\n"
        ^ "Cu\n1\nDirect\n0.0 0.0 0.0\n"
    in
      expectLimit ("crystal-100x100x100-supercell", fn () =>
        ChemCrystal.makeSupercell ChemLimits.defaults (100, 100, 100) cryst)
      andalso expectLimit ("crystal-200-symops", fn () =>
        ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} cryst tooManyOps)
      andalso expectLimit ("dcd-100M-atoms-header", fn () =>
        ChemBio.readDcd ChemLimits.defaults dcdBomb)
      andalso expectSymmetry ("poscar-scale-1e308-overflow", fn () =>
        ChemCrystalIo.parsePoscar poscarOverflow)
    end

  (* ---- 8. 100,000-Record SDF & Multi-Thousand-Line PDB Streaming Proof ---- *)

  fun makeRepeatingSource (unitBytes : Word8Vector.vector, count : int) : ByteSource.source =
    let
      val unitLen = Word8Vector.length unitBytes
      val unitLenInf = IntInf.fromInt unitLen
      val totalSize = IntInf.* (IntInf.fromInt count, unitLenInf)
      fun readAt (offset : IntInf.int, len : int) : Word8Vector.vector =
        if IntInf.>= (offset, totalSize) orelse len <= 0 then Word8Vector.fromList []
        else
          let
            val remInf = IntInf.- (totalSize, offset)
            val want =
              if IntInf.< (remInf, IntInf.fromInt len) then IntInf.toInt remInf
              else len
            val buf = ByteBuf.new want
            fun fill (posInf : IntInf.int, left : int) =
              if left <= 0 then ByteBuf.toVector buf
              else
                let
                  val inRec = IntInf.toInt (IntInf.mod (posInf, unitLenInf))
                  val avail = unitLen - inRec
                  val take = Int.min (left, avail)
                in
                  ByteBuf.pushSlice (buf, Word8VectorSlice.slice (unitBytes, inRec, SOME take));
                  fill (IntInf.+ (posInf, IntInf.fromInt take), left - take)
                end
          in
            fill (offset, want)
          end
    in
      ByteSource.fromReader {size = totalSize, readAt = readAt, close = fn () => ()}
    end

  fun testBomb8StreamingProof () : bool =
    let
      (* 100,000 SDF records streamed via virtual ByteSource.fromReader in O(1) memory *)
      val oneSdfRec = Byte.stringToBytes (
        "methane\n  Rune      3D\n\n"
        ^ "  1  0  0  0  0  0  0  0  0  0999 V2000\n"
        ^ "    0.0000    0.0000    0.0000 C   0  0  0  0  0  0  0  0  0  0  0  0\n"
        ^ "M  END\n"
        ^ "> <ID>\n1\n\n"
        ^ "$$$$\n")
      val sdfSrc = makeRepeatingSource (oneSdfRec, 100000)
      val strm = ChemMolFile.SdfStream.openSource ChemLimits.defaults sdfSrc
      fun consumeSdf (recCnt, atomSum) =
        case ChemMolFile.SdfStream.next strm of
          NONE => (recCnt, atomSum)
        | SOME mol => consumeSdf (recCnt + 1, atomSum + ChemMol.atomCount mol)
      val (sdfRecs, sdfAtoms) =
        consumeSdf (0, 0)
        handle ex => (ChemMolFile.SdfStream.close strm; raise ex)
      val () = ChemMolFile.SdfStream.close strm

      (* Multi-thousand-line PDB streamed via virtual ByteSource.fromReader *)
      val onePdbAtom = Byte.stringToBytes
        "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\n"
      val pdbSrc = makeRepeatingSource (onePdbAtom, 4000)
      val bio = ChemBio.parsePdbStream ChemLimits.strict pdbSrc
      val pdbAtoms =
        if Vector.length (#models bio) = 1 then
          let
            val m0 = Vector.sub (#models bio, 0)
          in
            Vector.foldl (fn (ch, acc) =>
              Vector.foldl (fn (res, acc2) =>
                acc2 + Vector.length (#atoms res)) acc (#residues ch)) 0 (#chains m0)
          end
        else 0

      (* Over-maxAtoms virtual PDB stream (10,005 lines > strict maxAtoms = 10,000) *)
      val overPdbSrc = makeRepeatingSource (onePdbAtom, 10005)
      val pdbRejected = expectLimit ("pdb-stream-maxAtoms-10005", fn () =>
        ChemBio.parsePdbStream ChemLimits.strict overPdbSrc)
    in
      if sdfRecs <> 100000 orelse sdfAtoms <> 100000 then
        (print ("FAIL sdf-stream-100k: recs=" ^ Int.toString sdfRecs
                ^ " atoms=" ^ Int.toString sdfAtoms ^ "\n");
         false)
      else if pdbAtoms <> 4000 then
        (print ("FAIL pdb-stream-4k: atoms=" ^ Int.toString pdbAtoms ^ "\n");
         false)
      else pdbRejected
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "chem-bomb-bound",
      checks = [
        ("smiles-ring-closure-bomb", testBomb1SmilesAndRingClosure),
        ("recursive-smarts-vf2-bomb", testBomb2RecursiveSmartsAndVf2),
        ("mcs-combinatorial-explosion", testBomb3McsExplosion),
        ("molfile-v3000-and-zipbombs", testBomb4MolfileAndZipBombs),
        ("cif-loop-col-row-multiline", testBomb5CifLoopAndMultiline),
        ("gaussian-cube-grid-bomb", testBomb6CubeGrid),
        ("crystal-supercell-symop-dcd", testBomb7CrystalAndDcdBombs),
        ("100k-sdf-and-pdb-streaming", testBomb8StreamingProof)
      ]
    }
end

val () = ChemBombBound.main ()
