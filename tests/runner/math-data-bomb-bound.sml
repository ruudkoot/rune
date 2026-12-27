(* Permanent 16 MiB capped-heap DoS bomb-resistance proof for `lib/math/data`
   (`MathData`, `MathTables`, `B12`), verifying pre-decompression compressed size
   caps, bounded `.gz` stream decompression (`Gzip.decompressWith`), and
   GP datum parse depth/size limits under:
     bin/runevm --heap-size 16777216 --heap-limit 16777216 *)
structure MathDataBombBound =
struct
  fun isBudget (MathError.Error {kind = MathError.Budget, ...}) = true
    | isBudget _ = false

  fun isDomain (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomain _ = false

  fun isDataMissing (MathError.Error {kind = MathError.DataMissing, ...}) = true
    | isDataMissing _ = false

  fun isGzipOutputLimit (Deflate.CompressError {code = "OUTPUT-LIMIT", ...}) = true
    | isGzipOutputLimit _ = false

  fun expectBudget (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {name = name, run = f, isExpected = isBudget}

  fun expectDomain (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {name = name, run = f, isExpected = isDomain}

  fun expectMissing (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {name = name, run = f, isExpected = isDataMissing}

  fun withTempDir (f : string -> bool) : bool =
    let
      val root = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove root handle OS.SysErr _ => ())
      val () = FileIo.mkdirs root
      fun cleanup () = (FileIo.removeTree root handle _ => ())
    in
      (f root before cleanup ())
      handle ex => (cleanup (); raise ex)
    end

  fun mkBudget (maxBytes : int) : MathBudget.t = {
    maxBits = 65536,
    maxDegree = 256,
    maxMatrixDim = 128,
    maxSeriesTerms = 256,
    maxIters = 10000,
    maxFactorWork = 5000,
    maxDataBytes = maxBytes
  }

  (* Stream `nChunks * 64 KiB` of zeros through Gzip.newDeflater so a >8 MiB
     gzip bomb is generated in O(1) heap with compressed size < 16 KiB. *)
  fun mkZerosGzBomb (nChunks64k : int) : Word8Vector.vector =
    let
      val chunk64k = Word8VectorSlice.full (Word8Vector.tabulate (65536, fn _ => Word8.fromInt (Char.ord #"0")))
      val d = Gzip.newDeflater Deflate.Best
      fun loop (0, acc) = Word8Vector.concat (List.rev (Gzip.finishDeflate d :: acc))
        | loop (k, acc) = loop (k - 1, Gzip.deflateChunk (d, chunk64k) :: acc)
    in
      loop (nChunks64k, [])
    end

  (* Build an incompressible-ish 2 KiB byte vector whose gzipped form is > 1 KiB. *)
  fun mkIncompressibleGz (nBytes : int) : Word8Vector.vector =
    let
      fun lcg (0, _, acc) = Word8Vector.fromList (List.rev acc)
        | lcg (k, s, acc) =
            let
              val s' = (s * 1103515245 + 12345) mod 2147483647
              val b = Word8.fromInt (33 + ((s' div 65536) mod 90))
            in
              lcg (k - 1, s', b :: acc)
            end
    in
      Gzip.compress Deflate.Fast (lcg (nBytes, 42, []))
    end

  (* ---- 1. Pre-decompression compressed size cap (maxDataBytes) ---- *)

  fun testPreDecompCompressedSizeCap () : bool =
    withTempDir (fn root =>
      let
        val ellDir = OS.Path.concat (root, "elldata")
        val seaDir = OS.Path.concat (root, "seadata")
        val () = FileIo.mkdirs ellDir
        val () = FileIo.mkdirs seaDir
        val bigGz = mkIncompressibleGz 2048
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "ell0.gz"), bigGz)
        val () = FileIo.writeText (OS.Path.concat (seaDir, "sea2"), BombHarness.repeatStr ("1,", 1024) ^ "1\n")
        val tinyCfg : MathData.config = {dataDir = SOME root, budget = mkBudget 512}
        val negCfg : MathData.config = {dataDir = SOME root, budget = mkBudget ~1}
      in
        Word8Vector.length bigGz > 512
        andalso expectBudget ("mathdata-predecomp-gz-over-cap-text", fn () =>
          MathData.readPackageText (tinyCfg, MathData.EllData, "ell0"))
        andalso expectBudget ("mathdata-predecomp-gz-over-cap-file", fn () =>
          MathData.loadPackageFile (tinyCfg, MathData.EllData, "ell0"))
        andalso expectBudget ("mathdata-predecomp-gz-over-cap-lines", fn () =>
          MathData.loadPackageLines (tinyCfg, MathData.EllData, "ell0"))
        andalso expectBudget ("mathdata-plain-over-cap", fn () =>
          MathData.readPackageText (tinyCfg, MathData.SeaData, "sea2"))
        andalso expectBudget ("mathdata-negative-budget", fn () =>
          MathData.readPackageText (negCfg, MathData.EllData, "ell0"))
      end)

  (* ---- 2. Post-decompression multi-MiB gzip bomb cap (B12) ---- *)

  fun testMultiMiBGzipBomb () : bool =
    withTempDir (fn root =>
      let
        val ellDir = OS.Path.concat (root, "elldata")
        val seaDir = OS.Path.concat (root, "seadata")
        val nftDir = OS.Path.concat (root, "nftables")
        val () = FileIo.mkdirs ellDir
        val () = FileIo.mkdirs seaDir
        val () = FileIo.mkdirs nftDir

        (* 9 MiB (144 * 64 KiB) gzip bomb (> MathBudget.default maxDataBytes = 8 MiB
           and > MathBudget.strict16MiB maxDataBytes = 512 KiB), compressed ~ 10 KiB. *)
        val bomb9MiB = mkZerosGzBomb 144
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "ell0.gz"), bomb9MiB)
        val () = FileIo.writeBytes (OS.Path.concat (seaDir, "sea2.gz"), bomb9MiB)
        val () = FileIo.writeBytes (OS.Path.concat (nftDir, "C3.gz"), bomb9MiB)
        val () = FileIo.writeBytes (OS.Path.concat (ellDir, "corrupt.gz"), Byte.stringToBytes "not-a-gzip-stream")

        val strictCfg : MathData.config = {dataDir = SOME root, budget = MathBudget.strict16MiB}
        val defaultCfg : MathData.config = {dataDir = SOME root, budget = MathBudget.default}
      in
        Word8Vector.length bomb9MiB < 32768
        andalso BombHarness.expectReject {
          name = "gzip-decompressWith-9mib-bomb",
          run = fn () => Gzip.decompressWith (SOME (IntInf.fromInt 524288)) bomb9MiB,
          isExpected = isGzipOutputLimit
        }
        andalso expectBudget ("mathdata-gz-9mib-bomb-strict-text", fn () =>
          MathData.readPackageText (strictCfg, MathData.EllData, "ell0"))
        andalso expectBudget ("mathdata-gz-9mib-bomb-strict-file", fn () =>
          MathData.loadPackageFile (strictCfg, MathData.EllData, "ell0"))
        andalso expectBudget ("mathdata-gz-9mib-bomb-strict-lines", fn () =>
          MathData.loadPackageLines (strictCfg, MathData.NfTables, "C3"))
        andalso expectBudget ("mathdata-gz-9mib-bomb-default-text", fn () =>
          MathData.readPackageText (defaultCfg, MathData.EllData, "ell0"))
        andalso expectBudget ("mathtables-ellHook-9mib-bomb", fn () =>
          MathTables.ellHook strictCfg 11)
        andalso expectBudget ("mathtables-seaHook-9mib-bomb", fn () =>
          MathTables.seaHook strictCfg 2)
        andalso expectBudget ("mathtables-nfHook-9mib-bomb", fn () =>
          #readNfTable (MathTables.nfHook strictCfg) "C3")
        andalso expectDomain ("mathdata-corrupt-gz", fn () =>
          MathData.readPackageText (strictCfg, MathData.EllData, "corrupt"))
        andalso expectMissing ("mathdata-missing-file", fn () =>
          MathData.loadPackageFile (strictCfg, MathData.EllData, "missing_ell"))
      end)

  (* ---- 3. GP literal parse depth / size / syntax bombs ---- *)

  fun testParseDepthAndSizeBombs () : bool =
    let
      val deepVec = BombHarness.repeatStr ("[", 300) ^ "1" ^ BombHarness.repeatStr ("]", 300)
      val deepParens = BombHarness.repeatStr ("(", 300) ^ "1" ^ BombHarness.repeatStr (")", 300)
      val deepUnary = BombHarness.repeatStr ("-", 300) ^ "1"
      val hugeText = BombHarness.repeatStr ("1+", 270000) ^ "1"
    in
      expectBudget ("mathdata-deep-vec-300", fn () =>
        MathData.parseDatum (MathBudget.strict16MiB, deepVec))
      andalso expectBudget ("mathdata-deep-parens-300", fn () =>
        MathData.parseDatum (MathBudget.strict16MiB, deepParens))
      andalso expectBudget ("mathdata-deep-unary-300", fn () =>
        MathData.parseDatum (MathBudget.strict16MiB, deepUnary))
      andalso expectBudget ("mathdata-oversized-text", fn () =>
        MathData.parseDatum (MathBudget.strict16MiB, hugeText))
      andalso expectDomain ("mathdata-unclosed-comment", fn () =>
        MathData.parseDatum (MathBudget.strict16MiB, "/* unterminated"))
      andalso expectDomain ("mathdata-unclosed-str", fn () =>
        MathData.parseDatum (MathBudget.strict16MiB, "\"unterminated"))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "math-data-bomb-bound",
      checks = [
        ("predecomp-compressed-size-cap", testPreDecompCompressedSizeCap),
        ("multi-mib-gzip-bomb", testMultiMiBGzipBomb),
        ("parse-depth-and-size-bombs", testParseDepthAndSizeBombs)
      ]
    }
end

val () = MathDataBombBound.main ()
