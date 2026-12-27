(* libraries: test/unit rational collections io compress math/algebra math/data *)
(* M3 black-box tests for lib/math/data: MathData (parseDatum, readPackageText,
   loadPackageFile, loadPackageLines, bounded .gz inflation + .gz bomb rejection)
   and MathTables hooks (seaHook, ellHook, galHook, nfHook). *)

structure MathDataTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecEq (eqElem : 'a * 'a -> bool) (a : 'a vector, b : 'a vector) : bool =
    let
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else eqElem (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun datumEq (a : MathData.datum, b : MathData.datum) : bool =
    case (a, b) of
      (MathData.DInt x, MathData.DInt y) => x = y
    | (MathData.DRat x, MathData.DRat y) => R.compare (x, y) = EQUAL
    | (MathData.DStr x, MathData.DStr y) => x = y
    | (MathData.DVec xs, MathData.DVec ys) => vecEq datumEq (xs, ys)
    | (MathData.DVecSmall xs, MathData.DVecSmall ys) => vecEq (fn (x, y) => x = y) (xs, ys)
    | (MathData.DVar x, MathData.DVar y) => x = y
    | (MathData.DAdd (x1, x2), MathData.DAdd (y1, y2)) => datumEq (x1, y1) andalso datumEq (x2, y2)
    | (MathData.DSub (x1, x2), MathData.DSub (y1, y2)) => datumEq (x1, y1) andalso datumEq (x2, y2)
    | (MathData.DMul (x1, x2), MathData.DMul (y1, y2)) => datumEq (x1, y1) andalso datumEq (x2, y2)
    | (MathData.DPow (x1, e1), MathData.DPow (y1, e2)) => e1 = e2 andalso datumEq (x1, y1)
    | (MathData.DNeg x, MathData.DNeg y) => datumEq (x, y)
    | _ => false

  fun datumShow (d : MathData.datum) : string =
    case d of
      MathData.DInt x => "DInt(" ^ IntInf.toString x ^ ")"
    | MathData.DRat r => "DRat(" ^ R.toString r ^ ")"
    | MathData.DStr s => "DStr(\"" ^ s ^ "\")"
    | MathData.DVec xs =>
        "DVec[" ^ String.concatWith ", " (List.tabulate (Vector.length xs, fn i => datumShow (Vector.sub (xs, i)))) ^ "]"
    | MathData.DVecSmall xs =>
        "DVecSmall[" ^ String.concatWith ", " (List.tabulate (Vector.length xs, fn i => Int.toString (Vector.sub (xs, i)))) ^ "]"
    | MathData.DVar v => "DVar(" ^ v ^ ")"
    | MathData.DAdd (a, b) => "DAdd(" ^ datumShow a ^ ", " ^ datumShow b ^ ")"
    | MathData.DSub (a, b) => "DSub(" ^ datumShow a ^ ", " ^ datumShow b ^ ")"
    | MathData.DMul (a, b) => "DMul(" ^ datumShow a ^ ", " ^ datumShow b ^ ")"
    | MathData.DPow (a, e) => "DPow(" ^ datumShow a ^ ", " ^ Int.toString e ^ ")"
    | MathData.DNeg a => "DNeg(" ^ datumShow a ^ ")"

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val root = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove root handle OS.SysErr _ => ())
      val () = FileIo.mkdirs root
      fun cleanup () = (FileIo.removeTree root handle _ => ())
    in
      (f root before cleanup ())
      handle e => (cleanup (); raise e)
    end

  fun testParseDatum () =
    let
      val bdg = MathBudget.default
      val missingCfg : MathData.config = {
        dataDir = SOME "/tmp/nonexistent_rune_pari_data_dir_0000",
        budget = bdg
      }
      val smallByteBdg : MathBudget.t = {
        maxBits = 65536,
        maxDegree = 256,
        maxMatrixDim = 128,
        maxSeriesTerms = 256,
        maxIters = 1000,
        maxFactorWork = 1000,
        maxDataBytes = 12
      }
      fun repeatStr (s : string, k : int) : string =
        String.concat (List.tabulate (k, fn _ => s))
      val depthBomb = repeatStr ("[", 300) ^ "1" ^ repeatStr ("]", 300)

      val ellFixture = "[\"11a1\", [0, -1, 1, -10, -20], [[5, 5], [16, -61]], 1]"
      val ellExpected =
        MathData.DVec (Vector.fromList [
          MathData.DStr "11a1",
          MathData.DVec (Vector.fromList [MathData.DInt (z 0), MathData.DInt (z ~1), MathData.DInt (z 1),
                                          MathData.DInt (z ~10), MathData.DInt (z ~20)]),
          MathData.DVec (Vector.fromList [
            MathData.DVec (Vector.fromList [MathData.DInt (z 5), MathData.DInt (z 5)]),
            MathData.DVec (Vector.fromList [MathData.DInt (z 16), MathData.DInt (z ~61)])
          ]),
          MathData.DInt (z 1)
        ])

      val seaFixture = "[2, 1, [[2, 0, -1], [1, -162000, 1488]], Vecsmall([1, -1])]"
      val seaExpected =
        MathData.DVec (Vector.fromList [
          MathData.DInt (z 2),
          MathData.DInt (z 1),
          MathData.DVec (Vector.fromList [
            MathData.DVec (Vector.fromList [MathData.DInt (z 2), MathData.DInt (z 0), MathData.DInt (z ~1)]),
            MathData.DVec (Vector.fromList [MathData.DInt (z 1), MathData.DInt (z ~162000), MathData.DInt (z 1488)])
          ]),
          MathData.DVecSmall (Vector.fromList [1, ~1])
        ])

      val galFixture = "[4, [x^4 - 2*x^2 + 9, 3, \"V4\"]]"
      val galPolyAst =
        MathData.DAdd (
          MathData.DSub (
            MathData.DPow (MathData.DVar "x", 4),
            MathData.DMul (MathData.DInt (z 2), MathData.DPow (MathData.DVar "x", 2))),
          MathData.DInt (z 9))
      val galExpected =
        MathData.DVec (Vector.fromList [
          MathData.DInt (z 4),
          MathData.DVec (Vector.fromList [galPolyAst, MathData.DInt (z 3), MathData.DStr "V4"])
        ])
    in
      Expect.eq (fn s => s) ("pkg-elldata", "elldata", fn () => MathData.packageName MathData.EllData);
      Expect.eq (fn s => s) ("pkg-seadata", "seadata", fn () => MathData.packageName MathData.SeaData);
      Expect.eq (fn s => s) ("pkg-galdata", "galdata", fn () => MathData.packageName MathData.GalData);
      Expect.eq (fn s => s) ("pkg-galpol", "galpol", fn () => MathData.packageName MathData.GalPol);
      Expect.eq (fn s => s) ("pkg-nflistdata", "nflistdata", fn () => MathData.packageName MathData.NfListData);
      Expect.eq (fn s => s) ("pkg-nftables", "nftables", fn () => MathData.packageName MathData.NfTables);

      Expect.that ("resolveDataDir-explicit",
        MathData.resolveDataDir missingCfg = SOME "/tmp/nonexistent_rune_pari_data_dir_0000");
      Expect.that ("hasPackage-missing", not (MathData.hasPackage (missingCfg, MathData.EllData)));

      Expect.equal (datumEq, datumShow) ("parse-DInt",
        MathData.DInt (zs "-123456789012345678901234567890"),
        fn () => MathData.parseDatum (bdg, "-123456789012345678901234567890"));
      Expect.equal (datumEq, datumShow) ("parse-DRat",
        MathData.DRat (q (~7, 11)),
        fn () => MathData.parseDatum (bdg, "-7/11"));
      Expect.equal (datumEq, datumShow) ("parse-DStr-esc",
        MathData.DStr "a\nb\tc\"\\",
        fn () => MathData.parseDatum (bdg, "\"a\\nb\\tc\\\"\\\\\""));
      Expect.equal (datumEq, datumShow) ("parse-DVec-empty",
        MathData.DVec (Vector.fromList []),
        fn () => MathData.parseDatum (bdg, "[]"));
      Expect.equal (datumEq, datumShow) ("parse-DVecSmall-empty",
        MathData.DVecSmall (Vector.fromList []),
        fn () => MathData.parseDatum (bdg, "Vecsmall([])"));
      Expect.equal (datumEq, datumShow) ("parse-DVecSmall",
        MathData.DVecSmall (Vector.fromList [1, ~2, 300]),
        fn () => MathData.parseDatum (bdg, "Vecsmall([1, -2, 300])"));
      Expect.equal (datumEq, datumShow) ("parse-DVar",
        MathData.DVar "t_1",
        fn () => MathData.parseDatum (bdg, "t_1"));

      Expect.equal (datumEq, datumShow) ("parse-expr-semi",
        MathData.DAdd (
          MathData.DSub (MathData.DPow (MathData.DVar "x", 3),
                         MathData.DMul (MathData.DInt (z 2), MathData.DVar "x")),
          MathData.DInt (z 1)),
        fn () => MathData.parseDatum (bdg, "x^3 - 2*x + 1;"));
      Expect.equal (datumEq, datumShow) ("parse-neg-expr",
        MathData.DNeg (MathData.DAdd (MathData.DVar "x", MathData.DVar "y")),
        fn () => MathData.parseDatum (bdg, "-(x + y)"));
      Expect.equal (datumEq, datumShow) ("parse-neg-exp",
        MathData.DPow (MathData.DVar "x", ~2),
        fn () => MathData.parseDatum (bdg, "x^(-2)"));
      Expect.equal (datumEq, datumShow) ("parse-comments",
        MathData.DVec (Vector.fromList [MathData.DInt (z 1), MathData.DInt (z 2)]),
        fn () => MathData.parseDatum (bdg, "\\\\ header comment\n[1, /* inline */ 2] \\\\ tail\n"));

      Expect.equal (datumEq, datumShow) ("parse-elldata-fixture", ellExpected,
        fn () => MathData.parseDatum (bdg, ellFixture));
      Expect.equal (datumEq, datumShow) ("parse-seadata-fixture", seaExpected,
        fn () => MathData.parseDatum (bdg, seaFixture));
      Expect.equal (datumEq, datumShow) ("parse-galpol-fixture", galExpected,
        fn () => MathData.parseDatum (bdg, galFixture));

      expectMathError ("parse-byte-budget", MathError.Budget,
        fn () => MathData.parseDatum (smallByteBdg, "[1, 2, 3, 4, 5]"));
      expectMathError ("parse-depth-bomb", MathError.Budget,
        fn () => MathData.parseDatum (bdg, depthBomb));
      expectMathError ("parse-exp-paren-depth-bomb", MathError.Budget,
        fn () => MathData.parseDatum (bdg, "x^" ^ repeatStr ("(", 300) ^ "2" ^ repeatStr (")", 300)));
      let
        val digits100 = repeatStr ("9876543210", 10)
      in
        Expect.equal (datumEq, datumShow) ("parse-large-int-100-digits",
          MathData.DInt (zs digits100),
          fn () => MathData.parseDatum (bdg, digits100))
      end;
      expectMathError ("parse-empty", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "   \\\\ comment only\n"));
      expectMathError ("parse-unclosed-str", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "\"unterminated"));
      expectMathError ("parse-unclosed-comment", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "/* unclosed"));
      expectMathError ("parse-trailing", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "1 2"));
      expectMathError ("parse-div0", MathError.DivByZero,
        fn () => MathData.parseDatum (bdg, "1/0"));

      expectMathError ("loadPackageFile-missing", MathError.DataMissing,
        fn () => MathData.loadPackageFile (missingCfg, MathData.EllData, "ell0"));
      expectMathError ("loadPackageLines-missing", MathError.DataMissing,
        fn () => MathData.loadPackageLines (missingCfg, MathData.SeaData, "sea2"));
      expectMathError ("loadPackageFile-galpol-missing", MathError.DataMissing,
        fn () => MathData.loadPackageFile (missingCfg, MathData.GalPol, "4/gp1"))
    end

  fun testPackageIoAndGzBomb () =
    withTempDir (fn root =>
      let
        val ellDir = OS.Path.concat (root, "elldata")
        val seaDir = OS.Path.concat (root, "seadata")
        val nftDir = OS.Path.concat (root, "nftables")
        val () = FileIo.mkdirs ellDir
        val () = FileIo.mkdirs seaDir
        val () = FileIo.mkdirs nftDir

        val plainTxt = "[1, 2, 3]\n"
        val () = FileIo.writeText (OS.Path.concat (seaDir, "sea2"), plainTxt)

        val gzPayload = "[[11,[\"11a1\",[0,-1,1,-10,-20],[]]]]\n"
        val gzBytes = Gzip.compress Deflate.Default (Byte.stringToBytes gzPayload)
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "ell0.gz"), gzBytes)

        val linesTxt = "[[1, 2], 10]\n\n[[3, 4], 20]\n"
        val linesGz = Gzip.compress Deflate.Default (Byte.stringToBytes linesTxt)
        val () = FileIo.writeBytes (OS.Path.concat (nftDir, "C3.gz"), linesGz)

        (* Gzip bomb: >200 KiB of zeros compressed to < 1 KiB *)
        val bombText = String.implode (List.tabulate (220000, fn _ => #"0"))
        val bombGz = Gzip.compress Deflate.Best (Byte.stringToBytes bombText)
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "bomb.gz"), bombGz)

        (* Corrupt gzip *)
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "corrupt.gz"), Byte.stringToBytes "not-a-gzip-stream")

        val cfg : MathData.config = {dataDir = SOME root, budget = MathBudget.default}
        val tightBdg : MathBudget.t = {
          maxBits = 65536,
          maxDegree = 256,
          maxMatrixDim = 128,
          maxSeriesTerms = 256,
          maxIters = 1000,
          maxFactorWork = 1000,
          maxDataBytes = 4096
        }
        val tightCfg : MathData.config = {dataDir = SOME root, budget = tightBdg}
        val negCfg : MathData.config = {
          dataDir = SOME root,
          budget = {
            maxBits = 65536,
            maxDegree = 256,
            maxMatrixDim = 128,
            maxSeriesTerms = 256,
            maxIters = 1000,
            maxFactorWork = 1000,
            maxDataBytes = ~1
          }
        }
      in
        Expect.that ("hasPackage elldata", MathData.hasPackage (cfg, MathData.EllData));
        Expect.eq (fn s => s) ("readPackageText plain", plainTxt,
          fn () => MathData.readPackageText (cfg, MathData.SeaData, "sea2"));
        Expect.eq (fn s => s) ("readPackageText gz", gzPayload,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "ell0"));
        Expect.eq (fn s => s) ("readPackageText explicit .gz suffix", gzPayload,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "ell0.gz"));
        expectMathError ("readPackageText rejects parent traversal", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "../seadata/sea2"));
        expectMathError ("readPackageText rejects nested traversal", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "sub/../../seadata/sea2"));
        expectMathError ("readPackageText rejects absolute path", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "/etc/passwd"));
        expectMathError ("readPackageText rejects empty path", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, ""));
        expectMathError ("readPackageText rejects backslash", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "a\\b"));
        expectMathError ("readPackageText rejects NUL byte", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "ell0\000.gz"));
        Expect.equal (datumEq, datumShow) ("loadPackageFile plain",
          MathData.DVec (Vector.fromList [MathData.DInt (z 1), MathData.DInt (z 2), MathData.DInt (z 3)]),
          fn () => MathData.loadPackageFile (cfg, MathData.SeaData, "sea2"));
        Expect.eq Int.toString ("loadPackageLines gz len", 2,
          fn () => List.length (MathData.loadPackageLines (cfg, MathData.NfTables, "C3")));
        expectMathError ("readPackageText gz bomb budget", MathError.Budget,
          fn () => MathData.readPackageText (tightCfg, MathData.EllData, "bomb"));
        expectMathError ("loadPackageFile gz bomb budget", MathError.Budget,
          fn () => MathData.loadPackageFile (tightCfg, MathData.EllData, "bomb"));
        expectMathError ("readPackageText negative budget", MathError.Budget,
          fn () => MathData.readPackageText (negCfg, MathData.EllData, "ell0"));
        expectMathError ("readPackageText corrupt gz", MathError.Domain,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "corrupt"));
        expectMathError ("readPackageText missing plain and gz", MathError.DataMissing,
          fn () => MathData.readPackageText (cfg, MathData.EllData, "does_not_exist"))
      end)

  fun testMathTablesHooks () =
    withTempDir (fn root =>
      let
        val seaDir = OS.Path.concat (root, "seadata")
        val ellDir = OS.Path.concat (root, "elldata")
        val galDir = OS.Path.concat (root, "galpol")
        val galDataDir = OS.Path.concat (root, "galdata")
        val nflDir = OS.Path.concat (root, "nflistdata")
        val nftDir = OS.Path.concat (root, "nftables")
        val () = FileIo.mkdirs seaDir
        val () = FileIo.mkdirs ellDir
        val () = FileIo.mkdirs (OS.Path.concat (OS.Path.concat (galDir, "5"), "1"))
        val () = FileIo.mkdirs galDataDir
        val () = FileIo.mkdirs (OS.Path.concat (OS.Path.concat (nflDir, "5"), "4/0"))
        val () = FileIo.mkdirs (OS.Path.concat (OS.Path.concat (nflDir, "3"), "2"))
        val () = FileIo.mkdirs nftDir

        (* seadata sea2 compressed *)
        val sea2Txt = "[[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1]]\n"
        val () = FileIo.writeBytes (OS.Path.concat (seaDir, "sea2.gz"),
          Gzip.compress Deflate.Default (Byte.stringToBytes sea2Txt))

        (* elldata ell0 compressed with unsorted and split conductors to exercise binary search + merging *)
        val ell0Txt =
          "[[389,[\"389a1\",[0,1,1,-2,0],[[0,0],[1,0]]]]," ^
          "[11,[\"11a1\",[0,-1,1,-10,-20],[]]]," ^
          "[37,[\"37a1\",[0,0,1,-1,0],[[0,0]]]]," ^
          "[11,[\"11a2\",[0,-1,1,-7820,-263580],[]]]]\n"
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "ell0.gz"),
          Gzip.compress Deflate.Default (Byte.stringToBytes ell0Txt))

        (* galpol & galdata *)
        val () = FileIo.writeText (OS.Path.concat (galDir, "5/1/name"), "\"C5_test\"\n")
        val () = FileIo.writeText (OS.Path.concat (galDataDir, "NAM8"), "[\"C8\", \"D8\"]\n")
        val () = FileIo.writeBytes (OS.Path.concat (galDataDir, "COS8_1_1"), Byte.stringToBytes "1 0000010")

        (* nflistdata & nftables *)
        val () = FileIo.writeText (OS.Path.concat (nflDir, "5/4/0/0"), "[[16, 20, 0, 0, 0, 1], 14400]\n")
        val () = FileIo.writeText (OS.Path.concat (nflDir, "3/2/QT"),
          "x^3 - t*x + 1\nx^3 + (1/2)*x + 1\nx^3 + x^(-1)\n[[1], [\"bad\"], [0], [1]]\n")
        val () = FileIo.mkdirs (OS.Path.concat (OS.Path.concat (nflDir, "3"), "3"))
        val () = FileIo.writeText (OS.Path.concat (nflDir, "3/3/QT"), "x^3 + 2^1000000000\n")
        val () = FileIo.mkdirs (OS.Path.concat (OS.Path.concat (nflDir, "3"), "4"))
        val () = FileIo.writeText (OS.Path.concat (nflDir, "3/4/QT"), "(x^10)^1000000000\n")
        val () = FileIo.writeText (OS.Path.concat (nftDir, "A5"), "[[16, 20, 0, 0, 0, 1], 207360000]\n")

        val cfg : MathData.config = {dataDir = SOME root, budget = MathBudget.default}
        val sh = MathTables.seaHook cfg
        val eh = MathTables.ellHook cfg
        val gh = MathTables.galHook cfg
        val nh = MathTables.nfHook cfg
      in
        Expect.eq Int.toString ("seaHook(2) len", 4,
          fn () => Vector.length (Option.valOf (sh 2)));
        Expect.that ("seaHook(3) missing = NONE", sh 3 = NONE);

        Expect.eq Int.toString ("ellHook(389) len", 1,
          fn () => List.length (Option.valOf (eh 389)));
        Expect.eq (fn s => s) ("ellHook(389) name", "389a1",
          fn () => #name (List.hd (Option.valOf (eh 389))));
        Expect.eq Int.toString ("ellHook(11) merged duplicate groups len", 2,
          fn () => List.length (Option.valOf (eh 11)));
        Expect.eq Int.toString ("ellHook(37) len", 1,
          fn () => List.length (Option.valOf (eh 37)));
        Expect.eq Int.toString ("ellHook(12) in ell0 empty", 0,
          fn () => List.length (Option.valOf (eh 12)));
        Expect.that ("ellHook(0) = NONE", eh 0 = NONE);
        Expect.that ("ellHook(1001) missing ell1 = NONE", eh 1001 = NONE);

        Expect.eq (fn s => s) ("galHook.readPolText", "\"C5_test\"\n",
          fn () => Option.valOf (#readPolText gh (5, 1, "name")));
        Expect.eq Int.toString ("galHook.readNames(8) len", 2,
          fn () => Vector.length (Option.valOf (#readNames gh 8)));
        Expect.eq Int.toString ("galHook.readBytes len", 9,
          fn () => Word8Vector.length (Option.valOf (#readBytes gh "COS8_1_1")));
        expectMathError ("galHook.readBytes rejects traversal", MathError.Domain,
          fn () => #readBytes gh "../seadata/sea2");
        expectMathError ("galHook.readPolText rejects traversal", MathError.Domain,
          fn () => #readPolText gh (5, 1, "../../seadata/sea2"));
        expectMathError ("nfHook.readNfTable rejects traversal", MathError.Domain,
          fn () => #readNfTable nh "../seadata/sea2");

        Expect.eq Int.toString ("nfHook.readA5Bucket(0,0) len", 1,
          fn () => List.length (Option.valOf (#readA5Bucket nh (0, 0))));
        Expect.that ("nfHook.readA5Bucket negative = NONE", #readA5Bucket nh (~1, 0) = NONE);
        Expect.eq Int.toString ("nfHook.readQtExprs(3,2,5) filters malformed entries to 1 valid poly", 1,
          fn () => List.length (Option.valOf (#readQtExprs nh (3, 2, z 5))));
        Expect.that ("nfHook.readQtExprs negative deg = NONE", #readQtExprs nh (~1, 2, z 5) = NONE);
        expectMathError ("nfHook.readQtExprs constant power bomb rejected by maxBits", MathError.Budget,
          fn () => #readQtExprs nh (3, 3, z 5));
        expectMathError ("nfHook.readQtExprs huge degree bomb rejected without overflow", MathError.Budget,
          fn () => #readQtExprs nh (3, 4, z 5));
        Expect.eq Int.toString ("nfHook.readNfTable(A5) len", 1,
          fn () => List.length (Option.valOf (#readNfTable nh "A5")))
      end)

  val tests =
    Test.describe "math/data/math_data_test"
      [Test.it "parse-datum" testParseDatum,
       Test.it "package-io-and-gz-bomb" testPackageIoAndGzBomb,
       Test.it "math-tables-hooks" testMathTablesHooks]
end

structure MathDataTestMain =
  Main (struct val name = "math/data/math_data_test" val tests = MathDataTest.tests end)
val () = MathDataTestMain.main ()
