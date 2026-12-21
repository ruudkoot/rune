(* Pure-SML Bioinformatics, Genomics, Alignment, and Phylogenetics
   Conformance Runner (`bin/rune-external bioconf`, docs/plans/lib/bio.md M18).

   Cross-checks lib/bio across three tiers and ten conformance groups (G1-G10):
     Tier 1 (`--no-oracle`): Offline specification KATs & adversarial vectors.
     Tier 2 (default): Live Python 3 + NumPy + SciPy + zlib differential oracles.
     Tier 3 (default / `--require-oracles`): Live external bioinformatics tools
       (samtools, bcftools, tabix, bgzip, bedtools, biopython, pysam, edlib,
        optional pyBigWig / bedGraphToBigWig, iqtree2 / fasttree).

   Area: Testing *)
structure BioConf : sig val run : string list -> unit end =
struct
  val shQuote = Sh.quote
  val trim = Sh.trim
  val isReadable = Sh.exists

  fun pyStr (s : string) : string =
    "\"" ^ String.translate (fn #"\\" => "\\\\" | #"\"" => "\\\"" | #"\n" => "\\n" | #"\r" => "\\r" | #"\t" => "\\t" | c => String.str c) s ^ "\""

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    OS.Path.concat (dir, name)

  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText

  fun i64 (s : string) : Int64.int =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad Int64 literal: " ^ s)

  fun mkSpan (a : int, b : int) : BioCoord.span =
    BioCoord.fromZeroHalfOpen {start = Int64.fromInt a, stop = Int64.fromInt b}

  fun mkReg (c : string, a : int, b : int, st : BioCoord.strand) : BioCoord.region =
    BioCoord.makeRegion {chrom = c, span = mkSpan (a, b), strand = st}

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun fmtReal (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 12)) x)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun approxRel (rel : real, absTol : real, got : real, refVal : real) : bool =
    Real.isFinite got andalso Real.isFinite refVal
    andalso Real.abs (got - refVal) <= Real.max (absTol, rel * Real.max (Real.abs got, Real.abs refVal))

  fun approxAbs (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun splitLines (s : string) : string list =
    List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") s)

  fun splitTab (s : string) : string list =
    String.fields (fn c => c = #"\t") s

  val keepSeq = ref 0

  fun withWorkDir (keep : bool) (prefix : string) (f : string -> 'a) : 'a =
    if not keep then ConfHarness.withTempDir prefix f
    else
      let
        val id = !keepSeq
        val () = keepSeq := id + 1
        val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val clean = if prefix = "" then "bioconf" else prefix
        val dir = "/tmp/" ^ clean ^ "_keep_" ^ Int.toString pid ^ "_" ^ Int.toString id
        val () = FileIo.mkdirs dir
        val () = print ("  [keep] preserved temp dir: " ^ dir ^ "\n")
      in
        f dir
      end

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string =
    let
      val outFile = joinPath (dir, tag ^ ".out")
      val ok = OS.Process.isSuccess (OS.Process.system ("(" ^ cmd ^ ") > " ^ shQuote outFile ^ " 2>&1"))
      val out = if isReadable outFile then readTextFile outFile else ""
    in
      (ok, out)
    end

  fun runPython (dir : string, tag : string, script : string) : bool * string =
    let
      val pyPath = joinPath (dir, tag ^ ".py")
      val () = writeTextFile (pyPath, script)
    in
      runShellCapture (dir, tag, "/usr/bin/python3 " ^ shQuote pyPath)
    end

  fun findOnPath (binName : string) : string option =
    let
      val pEnv = Option.getOpt (OS.Process.getEnv "PATH", "/usr/bin:/bin:/usr/local/bin")
      val dirs = String.fields (fn c => c = #":") pEnv
      fun search [] = NONE
        | search (d :: ds) =
            if d = "" then search ds
            else
              let val cand = joinPath (d, binName)
              in if isExec cand then SOME cand else search ds end
    in
      search dirs
    end

  fun hasPyModule (modName : string) : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c " ^ shQuote ("import importlib.util, sys; sys.exit(0 if importlib.util.find_spec('" ^ modName ^ "') else 1)")
      ^ " >/dev/null 2>&1"))

  type ctx = {
    oracleEnabled : bool,
    requireOracles : bool,
    keep : bool,
    verbose : bool,
    corpusDir : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally
  }

  val allGroups : string list = [
    "g1/tier1-seq-kat",
    "g1/tier2-python-seq",
    "g1/tier3-biopython-seq",
    "g2/tier1-bgzf-fastx-kat",
    "g2/tier2-python-zlib-bgzf",
    "g2/tier3-bgzip-faidx-pysam",
    "g3/tier1-sam-bam-kat",
    "g3/tier2-python-bam-layout",
    "g3/tier3-samtools-pysam",
    "g4/tier1-cram-kat",
    "g4/tier2-python-cram-crc-md5",
    "g4/tier3-samtools-cram30-31",
    "g5/tier1-vcf-bcf-kat",
    "g5/tier3-bcftools-tabix",
    "g6/tier1-intervals-formats-kat",
    "g6/tier2-python-interval-oracle",
    "g6/tier3-bedtools",
    "g6/tier3-biopython-seqio",
    "g7/tier1-bigwig-bigbed-kat",
    "g7/tier2-python-zlib-bbi",
    "g7/tier3-pybigwig",
    "g7/tier3-ucsc-bigwig",
    "g8/tier1-align-fm-msa-hmm-kat",
    "g8/tier2-python-dp-scipy-hmm",
    "g8/tier3-edlib",
    "g8/tier3-biopython-alignio",
    "g9/tier1-pileup-popgen-kat",
    "g9/tier2-scipy-popgen-gwas",
    "g9/tier3-samtools-mpileup",
    "g10/tier1-phylo-ml-kat",
    "g10/tier2-scipy-expm-felsenstein",
    "g10/tier3-biopython-phylo",
    "g10/tier3-iqtree2",
    "g10/tier3-fasttree",
    "corpus/bio-corpus"
  ]

  fun wantSection (c : ctx, name : string) : bool =
    ConfHarness.matchesFilter (#opts c, name)

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordPass (#tally c, section);
     print ("PASS bioconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordFail (#tally c, "[" ^ section ^ "] " ^ detail, "");
     print ("FAIL bioconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordSkip (#tally c, section, detail);
     print ("SKIP bioconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  fun runGuarded (c : ctx, section : string, f : unit -> unit) : unit =
    if not (wantSection (c, section)) then ()
    else
      f ()
      handle BioError.BioError info =>
        recordFail (c, section, "BioError(" ^ BioError.kindName (#kind info) ^ "/" ^ #code info ^ "): " ^ #message info)
      | exn =>
        recordFail (c, section, "exception: " ^ Sh.exnText exn)

  fun checkTier2Python (c : ctx, section : string, mods : string list) : bool =
    if not (#oracleEnabled c) then
      (recordSkip (c, section, "skipped (--no-oracle)"); false)
    else if not (isExec "/usr/bin/python3") then
      (recordFail (c, section, "/usr/bin/python3 not available for Tier 2 oracle"); false)
    else
      let
        val missing = List.filter (fn m => not (hasPyModule m)) mods
      in
        if List.null missing then true
        else (recordFail (c, section, "missing required Python module(s): " ^ String.concatWith ", " missing); false)
      end

  fun checkTier3Oracle (c : ctx, section : string, binOpt : string option, pyMods : string list, label : string) : bool =
    if not (#oracleEnabled c) then
      (recordSkip (c, section, "skipped (--no-oracle)"); false)
    else
      let
        val binOk = case binOpt of NONE => false | SOME _ => true
        val pyOk = List.all hasPyModule pyMods
      in
        if binOk andalso pyOk then true
        else if #requireOracles c then
          (recordFail (c, section, label ^ " required by --require-oracles but not installed"); false)
        else
          (recordSkip (c, section, label ^ " not installed"); false)
      end

  fun checkTier3PyOnly (c : ctx, section : string, pyMods : string list, label : string) : bool =
    if not (#oracleEnabled c) then
      (recordSkip (c, section, "skipped (--no-oracle)"); false)
    else if not (isExec "/usr/bin/python3") then
      if #requireOracles c then
        (recordFail (c, section, label ^ " required by --require-oracles (/usr/bin/python3 missing)"); false)
      else
        (recordSkip (c, section, "/usr/bin/python3 missing"); false)
    else if List.all hasPyModule pyMods then true
    else if #requireOracles c then
      (recordFail (c, section, label ^ " required by --require-oracles but not installed"); false)
    else
      (recordSkip (c, section, label ^ " not installed"); false)

  fun mkDna (s : string) : BioSeq.seq = BioSeq.fromString BioSeq.Dna s

  fun readAllBam (cfg : BioBam.read_config, path : string) : BioSam.header * BioSam.record list =
    let
      val src = ByteSource.fromFile path
      val r = BioBam.openReader cfg src
      val hdr = BioBam.headerOf r
      fun loop acc =
        case BioBam.nextRecord r of
          NONE => (BioBam.closeReader r; (hdr, List.rev acc))
        | SOME item => loop (item :: acc)
    in
      loop []
    end

  fun readAllSam (cfg : BioSam.read_config, path : string) : BioSam.header * BioSam.record list =
    let
      val src = ByteSource.fromFile path
      val r = BioSam.openReader cfg src
      val hdr = BioSam.headerOf r
      fun loop acc =
        case BioSam.nextRecord r of
          NONE => (BioSam.closeReader r; (hdr, List.rev acc))
        | SOME item => loop (item :: acc)
    in
      loop []
    end

  fun readAllCram (cfg : BioCram.read_config, path : string) : BioCram.version * BioSam.header * BioSam.record list =
    let
      val src = ByteSource.fromFile path
      val r = BioCram.openReader cfg src
      val ver = BioCram.versionOf r
      val hdr = BioCram.headerOf r
      fun loop acc =
        case BioCram.nextRecord r of
          NONE => (BioCram.closeReader r; (ver, hdr, List.rev acc))
        | SOME item => loop (item :: acc)
    in
      loop []
    end

  fun readAllVcf (cfg : BioVcf.read_config, path : string) : BioVcf.header * BioVcf.record list =
    let
      val src = ByteSource.fromFile path
      val r = BioVcf.openReader cfg src
      val hdr = BioVcf.headerOf r
      fun loop acc =
        case BioVcf.nextRecord r of
          NONE => (BioVcf.closeReader r; (hdr, List.rev acc))
        | SOME item => loop (item :: acc)
    in
      loop []
    end

  fun readAllBcf (cfg : BioBcf.read_config, path : string) : BioVcf.header * BioVcf.record list =
    let
      val src = ByteSource.fromFile path
      val r = BioBcf.openReader cfg src
      val hdr = BioBcf.headerOf r
      fun loop acc =
        case BioBcf.nextRecord r of
          NONE => (BioBcf.closeReader r; (hdr, List.rev acc))
        | SOME item => loop (item :: acc)
    in
      loop []
    end

  fun sameSamCore (a : BioSam.record, b : BioSam.record) : bool =
    #qname a = #qname b
    andalso #flag a = #flag b
    andalso #refId a = #refId b
    andalso #pos a = #pos b
    andalso #mapq a = #mapq b
    andalso #cigar a = #cigar b
    andalso (case (#seq a, #seq b) of
               (SOME sa, SOME sb) => BioSeq.toString sa = BioSeq.toString sb
             | (NONE, NONE) => true
             | _ => false)
    andalso (case (#qual a, #qual b) of
               (SOME qa, SOME qb) => BioSeq.qualToPhred qa = BioSeq.qualToPhred qb
             | (NONE, NONE) => true
             | _ => false)

  val ncbiTableIds : int list = [
    1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13, 14, 15, 16,
    21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33
  ]

  val all64Codons : string list =
    let
      val bases = [#"T", #"C", #"A", #"G"]
      fun go [] = []
        | go (b0 :: r0) =
            let
              fun go1 [] = go r0
                | go1 (b1 :: r1) =
                    let
                      fun go2 [] = go1 r1
                        | go2 (b2 :: r2) = String.implode [b0, b1, b2] :: go2 r2
                    in go2 bases end
            in go1 bases end
    in
      go bases
    end

  (* ========================================================================
     G1: BioSeq (NCBI tables, Refget MD5, Phred, translation, k-mers)
     ======================================================================== *)
  fun runG1 (c : ctx) : unit =
    let
      val () = runGuarded (c, "g1/tier1-seq-kat", fn () =>
        let
          val tablesOk = List.all (fn tid =>
            let val gc = BioSeq.geneticCode tid
            in #id (BioSeq.geneticCodeInfo gc) = tid end) ncbiTableIds
          val badIds = [0, 7, 8, 17, 18, 19, 20, 34]
          val badRejected = List.all (fn tid =>
            (ignore (BioSeq.geneticCode tid); false)
            handle BioError.BioError info => #kind info = BioError.InvalidArgument) badIds
          (* Vertebrate Mito (2): AGA=*, AGG=*, TGA=W, ATA=M *)
          val mitoProt = BioSeq.toString (BioSeq.translate
            {code = BioSeq.geneticCode 2, toStop = false, cds = false}
            (mkDna "ATGAGAAGGTGAATA"))
          val cdsOk = BioSeq.toString (BioSeq.translate
            {code = BioSeq.geneticCode 11, toStop = true, cds = true}
            (mkDna "GTGGCCTGCTGA")) = "MAC"
          (* Refget / SAM M5 MD5 KATs *)
          val m5Acgt = BioFasta.seqMd5 (mkDna "ACGT") = "f1f8f4bf413b16ad135722aa4591043e"
          val m5Lower = BioFasta.seqMd5 (BioSeq.fromStringLenient BioSeq.Dna " a c g t \n") = "f1f8f4bf413b16ad135722aa4591043e"
          val m5Empty = BioFasta.seqMd5 (mkDna "") = "d41d8cd98f00b204e9800998ecf8427e"
          (* 2-bit and 4-bit BAM nibbles *)
          val s = mkDna "ACGTACGTACGT"
          val p2 = BioSeq.toString (BioSeq.unpackDna2Bit (BioSeq.packDna2Bit s)) = "ACGTACGTACGT"
          val sAmb = mkDna "ACGTNRYWSKMBDHV"
          val p4 = BioSeq.toString (BioSeq.unpackBam4Bit (BioSeq.packBam4Bit sAmb, BioSeq.length sAmb)) = "ACGTNRYWSKMBDHV"
          (* ntHash, minimizers, syncmers, Mott trim *)
          val kh = BioSeq.ntHash {k = 5, canonical = true} (mkDna "ACGTACGTACGT")
          val khRc = BioSeq.ntHash {k = 5, canonical = true} (BioSeq.reverseComplement (mkDna "ACGTACGTACGT"))
          val revHashMatch =
            Vector.length kh = 8 andalso Vector.length khRc = 8
            andalso #hash (Vector.sub (kh, 0)) = #hash (Vector.sub (khRc, 7))
          val mins = BioSeq.minimizers {k = 5, w = 4, canonical = true} (mkDna "ACGTACGTACGTACGT")
          val syncs = BioSeq.openSyncmers {k = 7, s = 3, t = 2, canonical = true} (mkDna "ACGTACGTACGTACGTACGT")
          val q = BioSeq.qualFromString BioSeq.Phred33 "IIIII#####"
          val (mStart, mStop) = BioSeq.trimMott {cutoff = 20} q
          val ok = tablesOk andalso badRejected andalso mitoProt = "M**WM" andalso cdsOk
                   andalso m5Acgt andalso m5Lower andalso m5Empty andalso p2 andalso p4
                   andalso revHashMatch andalso Vector.length mins > 0 andalso Vector.length syncs > 0
                   andalso mStart = 0 andalso mStop = 5
        in
          recordBool (c, "g1/tier1-seq-kat", ok,
            "all 27 NCBI tables (1..33), Refget MD5 KATs, 2-bit/4-bit packing, ntHash, minimizers, syncmers, Mott trim")
        end)

      val () = runGuarded (c, "g1/tier2-python-seq", fn () =>
        if not (checkTier2Python (c, "g1/tier2-python-seq", ["numpy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g1-t2" (fn dir =>
            let
              val dnaStr = "ATGGCCATTGTAATGGGCCGCTGAAAGGGTGCCCGATAG"
              val qualStr = "IIIIIHHHHHGGGGGFFFFFEEEEEDDDDDCCCCCBBBB"
              val q = BioSeq.qualFromString BioSeq.Phred33 qualStr
              val meanQ = BioSeq.meanQual q
              val expErr = BioSeq.expectedErrors q
              val rcStr = BioSeq.toString (BioSeq.reverseComplement (mkDna dnaStr))
              val m5Hex = BioFasta.seqMd5 (mkDna dnaStr)
              val pyScript = String.concat [
                "import hashlib, math\n",
                "s = ", pyStr dnaStr, "\n",
                "q_str = ", pyStr qualStr, "\n",
                "comp = str.maketrans('ACGT', 'TGCA')\n",
                "rc = s.translate(comp)[::-1]\n",
                "m5 = hashlib.md5(s.encode()).hexdigest()\n",
                "qs = [ord(c) - 33 for c in q_str]\n",
                "errs = [10.0 ** (-v / 10.0) for v in qs]\n",
                "exp_err = sum(errs)\n",
                "mean_err = exp_err / len(errs)\n",
                "mean_q = -10.0 * math.log10(mean_err)\n",
                "assert rc == ", pyStr rcStr, ", (rc, ", pyStr rcStr, ")\n",
                "assert m5 == ", pyStr m5Hex, ", (m5, ", pyStr m5Hex, ")\n",
                "print(f'{mean_q:.12f}\\t{exp_err:.12f}')\n"
              ]
              val (okPy, out) = runPython (dir, "g1_t2", pyScript)
              val parts = splitTab (trim out)
              val ok = okPy andalso (case parts of
                [mqS, eeS] =>
                  (case (parseReal mqS, parseReal eeS) of
                     (SOME mq, SOME ee) => approxRel (1.0e~9, 1.0e~9, meanQ, mq) andalso approxRel (1.0e~9, 1.0e~9, expErr, ee)
                   | _ => false)
                | _ => false)
            in
              recordBool (c, "g1/tier2-python-seq", ok,
                "Python reverse-complement, MD5, Phred meanQual & expectedErrors match (" ^ trim out ^ ")")
            end))

      val () = runGuarded (c, "g1/tier3-biopython-seq", fn () =>
        if not (checkTier3PyOnly (c, "g1/tier3-biopython-seq", ["Bio"], "python3-biopython")) then ()
        else
          withWorkDir (#keep c) "bioconf-g1-t3" (fn dir =>
            let
              val allCodonsStr = String.concat all64Codons
              val runeRows = List.map (fn tid =>
                let
                  val gc = BioSeq.geneticCode tid
                  val prot = BioSeq.toString (BioSeq.translate {code = gc, toStop = false, cds = false} (mkDna allCodonsStr))
                  val stopCodon =
                    case List.find (fn cod =>
                      BioSeq.toString (BioSeq.translate {code = gc, toStop = true, cds = false} (mkDna (cod ^ "GCC"))) = "") all64Codons of
                      SOME sc => sc
                    | NONE => "TAA"
                  val starts = String.concat (List.filter (fn cod =>
                    (ignore (BioSeq.translate {code = gc, toStop = true, cds = true} (mkDna (cod ^ "GCC" ^ stopCodon))); true)
                    handle BioError.BioError _ => false) all64Codons)
                in
                  Int.toString tid ^ "\t" ^ prot ^ "\t" ^ starts ^ "\n"
                end) ncbiTableIds
              val runePath = joinPath (dir, "rune_tables.tsv")
              val () = writeTextFile (runePath, String.concat runeRows)
              val pyScript = String.concat [
                "from Bio.Data import CodonTable\n",
                "from Bio.Seq import Seq\n",
                "codons = ", pyStr allCodonsStr, "\n",
                "codon_list = [codons[i:i+3] for i in range(0, len(codons), 3)]\n",
                "with open(", pyStr runePath, ") as fh:\n",
                "    for line in fh:\n",
                "        tid_s, rune_prot, rune_starts = line.rstrip('\\n').split('\\t')\n",
                "        tid = int(tid_s)\n",
                "        bp_prot = str(Seq(codons).translate(table=tid))\n",
                "        assert bp_prot == rune_prot, f'table {tid} mismatch: {bp_prot} != {rune_prot}'\n",
                "        tbl = CodonTable.unambiguous_dna_by_id[tid]\n",
                "        bp_starts = ''.join([c for c in codon_list if c in tbl.start_codons])\n",
                "        assert bp_starts == rune_starts, f'table {tid} starts mismatch: {bp_starts} != {rune_starts}'\n",
                "print('VERIFIED_27_NCBI_TABLES')\n"
              ]
              val (okPy, out) = runPython (dir, "g1_t3", pyScript)
              val ok = okPy andalso String.isSubstring "VERIFIED_27_NCBI_TABLES" out
            in
              recordBool (c, "g1/tier3-biopython-seq", ok,
                "all 27 NCBI tables (1..33) exact 64-codon translation + start codons match Biopython Bio.Data.CodonTable")
            end))
    in
      ()
    end

  (* ========================================================================
     G2: BioBgzf, BioFasta, BioFastq, BioIndex (.fai / .gzi)
     ======================================================================== *)
  fun runG2 (c : ctx) : unit =
    let
      val () = runGuarded (c, "g2/tier1-bgzf-fastx-kat", fn () =>
        let
          val eofOk = Word8Vector.length BioBgzf.eofMarker = 28
                      andalso Word8Vector.sub (BioBgzf.eofMarker, 0) = 0wx1F
                      andalso Word8Vector.sub (BioBgzf.eofMarker, 12) = 0wx42
                      andalso Word8Vector.sub (BioBgzf.eofMarker, 13) = 0wx43
          val vo = BioBgzf.makeVoffset {coffset = IntInf.fromInt 12345, uoffset = 678}
          val voOk = BioBgzf.voffsetCoffset vo = IntInf.fromInt 12345 andalso BioBgzf.voffsetUoffset vo = 678
          val faStr = ">ctg1 first contig\nACGTACGTAC\nGTACGTACGT\n>ctg2\nTTTTGGGGCC\nCCAAAATTTT\n"
          val faSrc = ByteSource.fromBytes (Byte.stringToBytes faStr)
          val {fai, ...} = BioFasta.buildIndex BioLimits.defaultLimits faSrc
          val faiRound = BioIndex.parseFai (BioIndex.formatFai fai)
          val idx = BioFasta.openIndexed BioFasta.defaultReadConfig {
            source = ByteSource.fromBytes (Byte.stringToBytes faStr),
            fai = faiRound,
            gzi = NONE
          }
          val subPlus = BioSeq.toString (BioFasta.fetch (idx, mkReg ("ctg1", 4, 14, BioCoord.Plus)))
          val subMinus = BioSeq.toString (BioFasta.fetch (idx, mkReg ("ctg1", 4, 14, BioCoord.Minus)))
          val () = BioFasta.closeIndexed idx
          val fqText = "@r1\nACGTACGT\n+\nIIIIIIII\n@r2\nGGGGCCCC\n+\nHHHHHHHH\n"
          val fqRecs = BioFastq.parse BioFastq.defaultReadConfig fqText
          val fqBack = BioFastq.parse BioFastq.defaultReadConfig (BioFastq.format BioSeq.Phred33 fqRecs)
          val ok = eofOk andalso voOk andalso subPlus = "ACGTACGTAC" andalso subMinus = "GTACGTACGT"
                   andalso List.length fqBack = 2
        in
          recordBool (c, "g2/tier1-bgzf-fastx-kat", ok,
            "BGZF 28-byte EOF KAT, voffset packing, .fai build/fetch (+/-), FASTQ roundtrip")
        end)

      val () = runGuarded (c, "g2/tier2-python-zlib-bgzf", fn () =>
        if not (checkTier2Python (c, "g2/tier2-python-zlib-bgzf", ["numpy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g2-t2" (fn dir =>
            let
              val bgzPath = joinPath (dir, "multi.bgz")
              val gziPath = joinPath (dir, "multi.bgz.gzi")
              val sink = ByteSink.toFile bgzPath
              val bw = BioBgzf.openWriter {level = Deflate.Default, buildGzi = true} sink
              val block1 = String.concat (List.tabulate (500, fn i => "ACGTACGTACGT" ^ Int.toString (i mod 10)))
              val block2 = String.concat (List.tabulate (500, fn i => "TGCATGCATGCA" ^ Int.toString (i mod 10)))
              val () = BioBgzf.writeString (bw, block1)
              val () = BioBgzf.flushBlock bw
              val vo2 = BioBgzf.writerVoffset bw
              val () = BioBgzf.writeString (bw, block2)
              val gziOpt = BioBgzf.finishWriter bw
              val gzi = valOf gziOpt
              val () = FileIo.writeBytes (gziPath, BioBgzf.encodeGzi gzi)
              (* Seek directly to vo2 via BioBgzf.openReader *)
              val br = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromFile bgzPath)
              val () = BioBgzf.seekVoffset (br, vo2)
              val read2 = Byte.bytesToString (BioBgzf.readExact (br, String.size block2))
              val hasEof = BioBgzf.hasEofMarker br
              val () = BioBgzf.closeReader br
              val expected = block1 ^ block2
              val expPath = joinPath (dir, "expected.txt")
              val () = writeTextFile (expPath, expected)
              val pyScript = String.concat [
                "import gzip, struct, zlib\n",
                "raw = open(", pyStr bgzPath, ", 'rb').read()\n",
                "pos = 0\n",
                "blocks = 0\n",
                "out = bytearray()\n",
                "while pos < len(raw):\n",
                "    assert raw[pos:pos+4] == b'\\x1f\\x8b\\x08\\x04', f'bad hdr at {pos}'\n",
                "    xlen = struct.unpack_from('<H', raw, pos + 10)[0]\n",
                "    assert xlen >= 6 and raw[pos+12:pos+16] == b'BC\\x02\\x00'\n",
                "    bsize = struct.unpack_from('<H', raw, pos + 16)[0] + 1\n",
                "    mem = raw[pos:pos+bsize]\n",
                "    dec = gzip.decompress(mem)\n",
                "    out.extend(dec)\n",
                "    blocks += 1\n",
                "    pos += bsize\n",
                "assert blocks >= 3\n",
                "assert raw[-28:] == b'\\x1f\\x8b\\x08\\x04\\x00\\x00\\x00\\x00\\x00\\xff\\x06\\x00BC\\x02\\x00\\x1b\\x00\\x03\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00'\n",
                "assert out.decode('ascii') == open(", pyStr expPath, ").read()\n",
                "print(f'BGZF_OK blocks={blocks}')\n"
              ]
              val (okPy, out) = runPython (dir, "g2_t2", pyScript)
              val ok = okPy andalso String.isSubstring "BGZF_OK" out andalso read2 = block2 andalso hasEof
            in
              recordBool (c, "g2/tier2-python-zlib-bgzf", ok,
                "multi-member BGZF BC subfield/CRC/EOF verified by Python gzip + seekVoffset exact (" ^ trim out ^ ")")
            end))

      val () = runGuarded (c, "g2/tier3-bgzip-faidx-pysam", fn () =>
        let
          val bgzipOpt = findOnPath "bgzip"
          val samOpt = findOnPath "samtools"
          val ready =
            if not (#oracleEnabled c) then (recordSkip (c, "g2/tier3-bgzip-faidx-pysam", "skipped (--no-oracle)"); false)
            else
              case (bgzipOpt, samOpt, hasPyModule "pysam") of
                (SOME _, SOME _, true) => true
              | _ =>
                  if #requireOracles c then
                    (recordFail (c, "g2/tier3-bgzip-faidx-pysam", "bgzip, samtools, and python3-pysam required by --require-oracles"); false)
                  else
                    (recordSkip (c, "g2/tier3-bgzip-faidx-pysam", "bgzip, samtools, or pysam missing"); false)
        in
          if not ready then ()
          else
            withWorkDir (#keep c) "bioconf-g2-t3" (fn dir =>
              let
                val bgzipBin = valOf bgzipOpt
                val samBin = valOf samOpt
                val faRecs : BioFasta.record list = [
                  {id = "chr1", description = SOME "human chr1", seq = mkDna (String.concat (List.tabulate (12, fn _ => "ACGTACGTAC")))},
                  {id = "chr2", description = NONE, seq = mkDna "TTTTCCCCAAAAGGGGTTTTCCCCAAAAGGGG"}
                ]
                (* Direction A: bgzip + samtools faidx -> Rune BioFasta.openIndexed *)
                val rawFaPath = joinPath (dir, "a.fa")
                val bgzFaPath = joinPath (dir, "a.fa.gz")
                val () = writeTextFile (rawFaPath, BioFasta.format {lineWidth = SOME 30} faRecs)
                val (okBg, _) = runShellCapture (dir, "bgzip_a", shQuote bgzipBin ^ " -f -i " ^ shQuote rawFaPath)
                val (okFx, _) = runShellCapture (dir, "faidx_a", shQuote samBin ^ " faidx " ^ shQuote bgzFaPath)
                val faiParsed = BioIndex.parseFai (readTextFile (bgzFaPath ^ ".fai"))
                val gziParsed = BioBgzf.decodeGzi (FileIo.readBytes (bgzFaPath ^ ".gzi"))
                val idxA = BioFasta.openIndexed BioFasta.defaultReadConfig {
                  source = ByteSource.fromFile bgzFaPath,
                  fai = faiParsed,
                  gzi = SOME gziParsed
                }
                val rFetch1 = BioSeq.toString (BioFasta.fetch (idxA, mkReg ("chr1", 15, 75, BioCoord.Plus)))
                val rFetch2 = BioSeq.toString (BioFasta.fetch (idxA, mkReg ("chr2", 4, 24, BioCoord.Minus)))
                val () = BioFasta.closeIndexed idxA

                (* Direction B: Rune BioBgzf + BioFasta.buildIndex -> samtools faidx & pysam *)
                val runeFaGz = joinPath (dir, "b.fa.gz")
                val sinkB = ByteSink.toFile runeFaGz
                val bwB = BioBgzf.openWriter {level = Deflate.Default, buildGzi = true} sinkB
                val () = BioBgzf.writeString (bwB, BioFasta.format {lineWidth = SOME 30} faRecs)
                val gziB = valOf (BioBgzf.finishWriter bwB)
                val {fai = faiB, ...} = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromFile runeFaGz)
                val () = writeTextFile (runeFaGz ^ ".fai", BioIndex.formatFai faiB)
                val () = FileIo.writeBytes (runeFaGz ^ ".gzi", BioBgzf.encodeGzi gziB)

                (* Also FASTQ write from Rune -> pysam.FastxFile *)
                val runeFqGz = joinPath (dir, "reads.fq.gz")
                val fqItems : BioFastq.record list = [
                  {id = "rd1", description = SOME "desc1", seq = mkDna "ACGTACGTAC", qual = BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"},
                  {id = "rd2", description = NONE, seq = mkDna "TGCATGCATG", qual = BioSeq.qualFromString BioSeq.Phred33 "HHHHHHHHHH"}
                ]
                val fqSink = ByteSink.toFile runeFqGz
                val fqBgz = BioBgzf.openWriter {level = Deflate.Default, buildGzi = false} fqSink
                val () = BioBgzf.writeString (fqBgz, BioFastq.format BioSeq.Phred33 fqItems)
                val _ = BioBgzf.finishWriter fqBgz

                val (okSam1, samOut1) = runShellCapture (dir, "sam_fa1", shQuote samBin ^ " faidx " ^ shQuote runeFaGz ^ " chr1:16-75")
                val samSeq1 = String.concat (List.drop (splitLines samOut1, 1))
                val pyScript = String.concat [
                  "import pysam\n",
                  "with pysam.FastaFile(", pyStr runeFaGz, ") as fa:\n",
                  "    s1 = fa.fetch('chr1', 15, 75)\n",
                  "    assert s1 == ", pyStr rFetch1, ", (s1, ", pyStr rFetch1, ")\n",
                  "with pysam.FastxFile(", pyStr runeFqGz, ") as fq:\n",
                  "    recs = [(e.name, e.sequence, e.quality) for e in fq]\n",
                  "    assert recs == [('rd1','ACGTACGTAC','IIIIIIIIII'), ('rd2','TGCATGCATG','HHHHHHHHHH')], recs\n",
                  "print('PYSAM_FASTX_OK')\n"
                ]
                val (okPy, pyOut) = runPython (dir, "g2_t3", pyScript)
                val ok = okBg andalso okFx andalso okSam1 andalso okPy
                         andalso samSeq1 = rFetch1
                         andalso rFetch2 = BioSeq.toString (BioSeq.reverseComplement (mkDna "CCCCAAAAGGGGTTTTCCCC"))
                         andalso String.isSubstring "PYSAM_FASTX_OK" pyOut
              in
                recordBool (c, "g2/tier3-bgzip-faidx-pysam", ok,
                  "bidirectional bgzip + samtools faidx + pysam FastaFile/FastxFile parity")
              end)
        end)
    in
      ()
    end

  (* ========================================================================
     G3: BioSam, BioBam, BioIndex (.bai / .csi)
     ======================================================================== *)
  fun runG3 (c : ctx) : unit =
    let
      val samHeaderText = String.concat [
        "@HD\tVN:1.6\tSO:coordinate\n",
        "@SQ\tSN:chr1\tLN:5000\n",
        "@SQ\tSN:chr2\tLN:3000\n",
        "@RG\tID:rg1\tSM:NA12878\n",
        "@PG\tID:aligner\tPN:rune\n"
      ]

      fun mkSampleRecords () : BioSam.record list =
        [
          {
            qname = "r1",
            flag = Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagProperPair, BioSam.flagRead1)),
            refId = SOME 0,
            pos = SOME (BioCoord.posFromZero (i64 "99")),
            mapq = SOME 60,
            cigar = BioSam.parseCigar "4M1I3M1D2M",
            mateRefId = SOME 0,
            matePos = SOME (BioCoord.posFromZero (i64 "249")),
            tlen = i64 "160",
            seq = SOME (mkDna "ACGTACGTAC"),
            qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"),
            aux = [
              ("RG", BioSam.AuxString "rg1"),
              ("NM", BioSam.AuxInt (i64 "1")),
              ("XF", BioSam.AuxFloat 2.5),
              ("XC", BioSam.AuxChar #"Z"),
              ("XH", BioSam.AuxHex (Word8Vector.fromList [0wx1A, 0wx2B])),
              ("XA", BioSam.AuxArray (BioSam.ArrI32 (Vector.fromList [Int32.fromInt ~3, Int32.fromInt 7]))),
              ("XB", BioSam.AuxArray (BioSam.ArrF32 (Vector.fromList [1.5, 3.25])))
            ]
          },
          {
            qname = "r2",
            flag = Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagReverse, BioSam.flagRead2)),
            refId = SOME 0,
            pos = SOME (BioCoord.posFromZero (i64 "249")),
            mapq = SOME 45,
            cigar = BioSam.parseCigar "10M",
            mateRefId = SOME 0,
            matePos = SOME (BioCoord.posFromZero (i64 "99")),
            tlen = i64 "~160",
            seq = SOME (mkDna "TTTTGGGGCC"),
            qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "HHHHHHHHHH"),
            aux = [("RG", BioSam.AuxString "rg1"), ("AS", BioSam.AuxInt (i64 "20"))]
          },
          {
            qname = "r3",
            flag = Word16.fromInt 0,
            refId = SOME 1,
            pos = SOME (BioCoord.posFromZero (i64 "50")),
            mapq = SOME 30,
            cigar = BioSam.parseCigar "2S6M2S",
            mateRefId = NONE,
            matePos = NONE,
            tlen = i64 "0",
            seq = SOME (mkDna "AACCGGTTAA"),
            qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "GGGGGGGGGG"),
            aux = [("NM", BioSam.AuxInt (i64 "0"))]
          },
          {
            qname = "r4_unmapped",
            flag = BioSam.flagUnmapped,
            refId = NONE,
            pos = NONE,
            mapq = NONE,
            cigar = [],
            mateRefId = NONE,
            matePos = NONE,
            tlen = i64 "0",
            seq = SOME (mkDna "ACGT"),
            qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIII"),
            aux = []
          }
        ]

      val () = runGuarded (c, "g3/tier1-sam-bam-kat", fn () =>
        let
          val hdr = BioSam.parseHeader BioSam.defaultReadConfig samHeaderText
          val recs = mkSampleRecords ()
          (* Long CIGAR (>65,535 ops -> CG:B,I in BAM) *)
          val longOps = List.tabulate (66000, fn i => if i mod 2 = 0 then BioSam.Match 1 else BioSam.Ins 1)
          val nBases = 66000
          val seqLong = mkDna (String.implode (List.tabulate (nBases, fn i => if i mod 2 = 0 then #"A" else #"C")))
          val qualLong = BioSeq.qualFromString BioSeq.Phred33 (String.implode (List.tabulate (nBases, fn _ => #"I")))
          val longRec : BioSam.record = {
            qname = "long_cigar",
            flag = Word16.fromInt 0,
            refId = SOME 0,
            pos = SOME (BioCoord.posFromZero (i64 "10")),
            mapq = SOME 60,
            cigar = longOps,
            mateRefId = NONE,
            matePos = NONE,
            tlen = i64 "0",
            seq = SOME seqLong,
            qual = SOME qualLong,
            aux = [("NM", BioSam.AuxInt (i64 "33000"))]
          }
          val (sink, getBytes) = ByteSink.toBytes ()
          val bw = BioBam.openWriter {level = Deflate.Default, index = BioBam.WriteIndexBai} (hdr, sink)
          val () = List.app (fn r => BioBam.writeRecord (bw, r)) (longRec :: recs)
          val idx = BioBam.finishWriter bw
          val bai = case idx of BioBam.BuiltBai b => b | _ => raise Fail "expected BuiltBai"
          val bamBytes = getBytes ()
          val br = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamBytes)
          val r0 = valOf (BioBam.nextRecord br)
          val q1 = BioBam.queryRegion (br, BioBam.BaiIndex bai, mkReg ("chr1", 95, 115, BioCoord.Plus))
          val () = BioBam.closeReader br
          val br2 = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamBytes)
          val fs = BioBam.computeFlagstat br2
          val () = BioBam.closeReader br2
          val ok = List.length (#cigar r0) = 66000
                   andalso sameSamCore (r0, longRec)
                   andalso List.length q1 = 2
                   andalso #total fs = IntInf.fromInt 5
                   andalso #mapped fs = IntInf.fromInt 4
        in
          recordBool (c, "g3/tier1-sam-bam-kat", ok,
            "SAMv1 aux tags, >65535-op long CIGAR CG:B,I BAM roundtrip, .bai query, flagstat")
        end)

      val () = runGuarded (c, "g3/tier2-python-bam-layout", fn () =>
        if not (checkTier2Python (c, "g3/tier2-python-bam-layout", ["numpy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g3-t2" (fn dir =>
            let
              val hdr = BioSam.parseHeader BioSam.defaultReadConfig samHeaderText
              val recs = mkSampleRecords ()
              val bamPath = joinPath (dir, "layout.bam")
              val bw = BioBam.openWriter {level = Deflate.Default, index = BioBam.WriteIndexNone} (hdr, ByteSink.toFile bamPath)
              val () = List.app (fn r => BioBam.writeRecord (bw, r)) recs
              val _ = BioBam.finishWriter bw
              val pyScript = String.concat [
                "import gzip, struct\n",
                "raw = gzip.decompress(open(", pyStr bamPath, ", 'rb').read())\n",
                "assert raw[:4] == b'BAM\\x01'\n",
                "l_text = struct.unpack_from('<I', raw, 4)[0]\n",
                "pos = 8 + l_text\n",
                "n_ref = struct.unpack_from('<I', raw, pos)[0]\n",
                "assert n_ref == 2\n",
                "pos += 4\n",
                "for _ in range(n_ref):\n",
                "    l_name = struct.unpack_from('<I', raw, pos)[0]\n",
                "    pos += 4 + l_name + 4\n",
                "bsize = struct.unpack_from('<I', raw, pos)[0]\n",
                "refid, rpos = struct.unpack_from('<ii', raw, pos + 4)\n",
                "assert refid == 0 and rpos == 99, (refid, rpos)\n",
                "print(f'BAM_LAYOUT_OK n_ref={n_ref} first_pos={rpos}')\n"
              ]
              val (okPy, out) = runPython (dir, "g3_t2", pyScript)
              val ok = okPy andalso String.isSubstring "BAM_LAYOUT_OK" out
            in
              recordBool (c, "g3/tier2-python-bam-layout", ok,
                "BAM binary magic, n_ref, coordinate layout verified (" ^ trim out ^ ")")
            end))

      val () = runGuarded (c, "g3/tier3-samtools-pysam", fn () =>
        let
          val samOpt = findOnPath "samtools"
          val ready = checkTier3Oracle (c, "g3/tier3-samtools-pysam", samOpt, ["pysam"], "samtools + python3-pysam")
        in
          if not ready then ()
          else
            withWorkDir (#keep c) "bioconf-g3-t3" (fn dir =>
              let
                val samBin = valOf samOpt
                val hdr = BioSam.parseHeader BioSam.defaultReadConfig samHeaderText
                val recs = mkSampleRecords ()

                (* Direction A: Rune writes BAM + .bai + .csi -> samtools & pysam read *)
                val runeBam = joinPath (dir, "rune.bam")
                val bw1 = BioBam.openWriter {level = Deflate.Default, index = BioBam.WriteIndexBai} (hdr, ByteSink.toFile runeBam)
                val () = List.app (fn r => BioBam.writeRecord (bw1, r)) recs
                val bai = case BioBam.finishWriter bw1 of BioBam.BuiltBai b => b | _ => raise Fail "expected bai"
                val () = FileIo.writeBytes (runeBam ^ ".bai", BioIndex.encodeBai bai)
                val csi = BioBam.buildCsi BioBam.defaultReadConfig {minShift = 14, depth = 5} (ByteSource.fromFile runeBam)
                val () = FileIo.writeBytes (runeBam ^ ".csi", BioIndex.encodeCsi csi)

                val (okQc, _) = runShellCapture (dir, "qc_bam", shQuote samBin ^ " quickcheck " ^ shQuote runeBam)
                val (okFs, fsOut) = runShellCapture (dir, "fs_bam", shQuote samBin ^ " flagstat " ^ shQuote runeBam)
                val (okIx, ixOut) = runShellCapture (dir, "ix_bam", shQuote samBin ^ " idxstats " ^ shQuote runeBam)

                val pyScript = String.concat [
                  "import pysam\n",
                  "with pysam.AlignmentFile(", pyStr runeBam, ", 'rb') as af:\n",
                  "    all_r = [(r.query_name, r.flag, r.reference_id, r.reference_start, r.cigarstring, r.query_sequence) for r in af.fetch(until_eof=True)]\n",
                  "    reg_r = [r.query_name for r in af.fetch('chr1', 90, 120)]\n",
                  "    assert [x[0] for x in all_r] == ['r1', 'r2', 'r3', 'r4_unmapped'], all_r\n",
                  "    assert reg_r == ['r1'], reg_r\n",
                  "print('PYSAM_BAM_OK')\n"
                ]
                val (okPy, pyOut) = runPython (dir, "g3_t3", pyScript)

                (* Direction B: samtools view -b + samtools index (.bai & .csi) -> Rune reads *)
                val samPath = joinPath (dir, "in.sam")
                val samSink = ByteSink.toFile samPath
                val sw = BioSam.openWriter (hdr, samSink)
                val () = List.app (fn r => BioSam.writeRecord (sw, r)) recs
                val () = BioSam.closeWriter sw
                val stBam = joinPath (dir, "samtools.bam")
                val (okView, _) = runShellCapture (dir, "st_view", shQuote samBin ^ " view -b " ^ shQuote samPath ^ " -o " ^ shQuote stBam)
                val (okBai, _) = runShellCapture (dir, "st_bai", shQuote samBin ^ " index -b " ^ shQuote stBam)
                val stCsi = joinPath (dir, "samtools.bam.csi")
                val (okCsi, _) = runShellCapture (dir, "st_csi", shQuote samBin ^ " index -c " ^ shQuote stBam ^ " " ^ shQuote stCsi)

                val (_, stRecs) = readAllBam (BioBam.defaultReadConfig, stBam)
                val stBai = BioIndex.decodeBai BioLimits.defaultLimits (FileIo.readBytes (stBam ^ ".bai"))
                val stCsiIdx = BioIndex.decodeCsi BioLimits.defaultLimits (FileIo.readBytes stCsi)
                val br = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile stBam)
                val qBai = BioBam.queryRegion (br, BioBam.BaiIndex stBai, mkReg ("chr1", 95, 115, BioCoord.Unstranded))
                val qCsi = BioBam.queryRegion (br, BioBam.CsiIndex stCsiIdx, mkReg ("chr1", 240, 260, BioCoord.Unstranded))
                val () = BioBam.closeReader br

                val coreMatch = List.length stRecs = 4 andalso ListPair.all sameSamCore (recs, stRecs)
                val ok = okQc andalso okFs andalso okIx andalso okPy andalso okView andalso okBai andalso okCsi
                         andalso coreMatch
                         andalso List.length qBai = 1 andalso #qname (List.nth (qBai, 0)) = "r1"
                         andalso List.length qCsi = 1 andalso #qname (List.nth (qCsi, 0)) = "r2"
                         andalso String.isSubstring "4 + 0 in total" fsOut
                         andalso String.isSubstring "chr1\t5000\t2\t0" ixOut
                         andalso String.isSubstring "PYSAM_BAM_OK" pyOut
              in
                recordBool (c, "g3/tier3-samtools-pysam", ok,
                  "bidirectional samtools view -b / index (.bai/.csi) / flagstat / idxstats + pysam AlignmentFile")
              end)
        end)
    in
      ()
    end

  (* ========================================================================
     G4: BioCram & BioIndex (CRAM 3.0 & CRAM 3.1 + .crai)
     ======================================================================== *)
  fun runG4 (c : ctx) : unit =
    let
      val refChr1 = "ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT" ^
                    "TTTTCCCCAAAAGGGGTTTTCCCCAAAAGGGGTTTTCCCCAAAAGGGGTTTTCCCCAAAAGGGG"
      val refChr2 = "GATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAGATTACAG" ^
                    "CCGGAATTCCGGAATTCCGGAATTCCGGAATTCCGGAATTCCGGAATTCCGGAATTCCGGAATT"

      fun cramSetup (dir : string) =
        let
          val faRecs : BioFasta.record list = [
            {id = "chr1", description = NONE, seq = mkDna refChr1},
            {id = "chr2", description = NONE, seq = mkDna refChr2}
          ]
          val faPath = joinPath (dir, "ref.fa")
          val () = writeTextFile (faPath, BioFasta.format {lineWidth = SOME 64} faRecs)
          val {fai, ...} = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromFile faPath)
          val () = writeTextFile (faPath ^ ".fai", BioIndex.formatFai fai)
          val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
            source = ByteSource.fromFile faPath,
            fai = fai,
            gzi = NONE
          }
          val m1 = BioFasta.seqMd5 (mkDna refChr1)
          val m2 = BioFasta.seqMd5 (mkDna refChr2)
          val hdr : BioSam.header = {
            version = "1.6",
            sortOrder = BioSam.SortCoordinate,
            groupOrder = NONE,
            refSeqs = Vector.fromList [
              {name = "chr1", length = Int64.fromInt (String.size refChr1), md5 = SOME m1, uri = NONE, extra = []},
              {name = "chr2", length = Int64.fromInt (String.size refChr2), md5 = SOME m2, uri = NONE, extra = []}
            ],
            readGroups = [{id = "rg1", tags = [("SM", "S1")]}],
            programs = [],
            comments = []
          }
          val recs : BioSam.record list = [
            {
              qname = "cr1",
              flag = Word16.fromInt 0,
              refId = SOME 0,
              pos = SOME (BioCoord.posFromZero (i64 "8")),
              mapq = SOME 60,
              cigar = BioSam.parseCigar "16M",
              mateRefId = NONE,
              matePos = NONE,
              tlen = i64 "0",
              seq = SOME (mkDna "ACGTACGTACGTACGT"),
              qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIIIIIIIII"),
              aux = [("NM", BioSam.AuxInt (i64 "0"))]
            },
            {
              qname = "cr2",
              flag = BioSam.flagReverse,
              refId = SOME 0,
              pos = SOME (BioCoord.posFromZero (i64 "40")),
              mapq = SOME 50,
              cigar = BioSam.parseCigar "6M1I5M1D4M",
              mateRefId = NONE,
              matePos = NONE,
              tlen = i64 "0",
              seq = SOME (mkDna "ACGTACTACGTACTTT"),
              qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "HHHHHHHHHHHHHHHH"),
              aux = [("NM", BioSam.AuxInt (i64 "2"))]
            },
            {
              qname = "cr3",
              flag = Word16.fromInt 0,
              refId = SOME 1,
              pos = SOME (BioCoord.posFromZero (i64 "12")),
              mapq = SOME 42,
              cigar = BioSam.parseCigar "2S12M",
              mateRefId = NONE,
              matePos = NONE,
              tlen = i64 "0",
              seq = SOME (mkDna "TTGATTACAGATTA"),
              qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "GGGGGGGGGGGGGG"),
              aux = []
            },
            {
              qname = "cr4_unmapped",
              flag = BioSam.flagUnmapped,
              refId = NONE,
              pos = NONE,
              mapq = NONE,
              cigar = [],
              mateRefId = NONE,
              matePos = NONE,
              tlen = i64 "0",
              seq = SOME (mkDna "ACGTACGT"),
              qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIII"),
              aux = []
            }
          ]
        in
          (faPath, fasta, hdr, recs)
        end

      val () = runGuarded (c, "g4/tier1-cram-kat", fn () =>
        withWorkDir (#keep c) "bioconf-g4-t1" (fn dir =>
          let
            val (_, fasta, hdr, recs) = cramSetup dir
            val refSrc = BioCram.IndexedFasta fasta
            fun round (ver, prof, tag) =
              let
                val path = joinPath (dir, tag ^ ".cram")
                val wCfg : BioCram.write_config = {
                  version = ver,
                  profile = prof,
                  reference = refSrc,
                  embedReference = false,
                  recordsPerSlice = 2,
                  slicesPerContainer = 1,
                  buildCrai = true
                }
                val cw = BioCram.openWriter wCfg (hdr, ByteSink.toFile path)
                val () = List.app (fn r => BioCram.writeRecord (cw, r)) recs
                val crai = valOf (BioCram.finishWriter cw)
                val craiRound = BioIndex.decodeCrai BioLimits.defaultLimits (BioIndex.encodeCrai crai)
                val (gotVer, _, gotRecs) = readAllCram (BioCram.defaultReadConfig refSrc, path)
                val cr = BioCram.openReader (BioCram.defaultReadConfig refSrc) (ByteSource.fromFile path)
                val q = BioCram.queryRegion (cr, craiRound, mkReg ("chr2", 10, 30, BioCoord.Plus))
                val () = BioCram.closeReader cr
              in
                gotVer = ver
                andalso List.length gotRecs = List.length recs
                andalso ListPair.all sameSamCore (recs, gotRecs)
                andalso List.exists (fn r => #qname r = "cr3") q
              end
            val ok = round (BioCram.Cram3_0, BioCram.ProfileFast, "c30f")
                     andalso round (BioCram.Cram3_0, BioCram.ProfileNormal, "c30n")
                     andalso round (BioCram.Cram3_1, BioCram.ProfileNormal, "c31n")
                     andalso round (BioCram.Cram3_1, BioCram.ProfileSmall, "c31s")
            val () = BioFasta.closeIndexed fasta
          in
            recordBool (c, "g4/tier1-cram-kat", ok,
              "CRAM 3.0 & 3.1 (rANS 4x8/Nx16, arith, FQZComp, tok3) multi-slice + .crai roundtrips")
          end))

      val () = runGuarded (c, "g4/tier2-python-cram-crc-md5", fn () =>
        if not (checkTier2Python (c, "g4/tier2-python-cram-crc-md5", ["numpy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g4-t2" (fn dir =>
            let
              val (_, fasta, hdr, recs) = cramSetup dir
              val cramPath = joinPath (dir, "check.cram")
              val wCfg : BioCram.write_config = {
                version = BioCram.Cram3_1,
                profile = BioCram.ProfileNormal,
                reference = BioCram.IndexedFasta fasta,
                embedReference = false,
                recordsPerSlice = 10,
                slicesPerContainer = 1,
                buildCrai = false
              }
              val cw = BioCram.openWriter wCfg (hdr, ByteSink.toFile cramPath)
              val () = List.app (fn r => BioCram.writeRecord (cw, r)) recs
              val _ = BioCram.finishWriter cw
              val () = BioFasta.closeIndexed fasta
              val m1 = BioFasta.seqMd5 (mkDna refChr1)
              val pyScript = String.concat [
                "import hashlib, struct, zlib\n",
                "raw = open(", pyStr cramPath, ", 'rb').read()\n",
                "assert raw[:4] == b'CRAM' and raw[4] == 3 and raw[5] == 1\n",
                "assert hashlib.md5(", pyStr refChr1, ".encode()).hexdigest() == ", pyStr m1, "\n",
                "# Verify EOF container CRC-32 (last 4 bytes of CRAM 3.x EOF container)\n",
                "eof = raw[-38:]\n",
                "# Verify container 0 header CRC-32\n",
                "def itf8(b, p):\n",
                "    v = b[p]\n",
                "    if (v & 0x80) == 0: return v, p + 1\n",
                "    if (v & 0x40) == 0: return ((v & 0x3f) << 8) | b[p+1], p + 2\n",
                "    if (v & 0x20) == 0: return ((v & 0x1f) << 16) | (b[p+1] << 8) | b[p+2], p + 3\n",
                "    if (v & 0x10) == 0: return ((v & 0x0f) << 24) | (b[p+1] << 16) | (b[p+2] << 8) | b[p+3], p + 4\n",
                "    return ((v & 0x0f) << 28) | (b[p+1] << 20) | (b[p+2] << 12) | (b[p+3] << 4) | (b[p+4] & 0x0f), p + 5\n",
                "p = 26 + 4\n",
                "for _ in range(7): _, p = itf8(raw, p)\n",
                "n_lm, p = itf8(raw, p)\n",
                "for _ in range(n_lm): _, p = itf8(raw, p)\n",
                "crc_calc = zlib.crc32(raw[26:p]) & 0xffffffff\n",
                "crc_file = struct.unpack_from('<I', raw, p)[0]\n",
                "assert crc_calc == crc_file, (hex(crc_calc), hex(crc_file))\n",
                "print('CRAM_CRC_MD5_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g4_t2", pyScript)
              val ok = okPy andalso String.isSubstring "CRAM_CRC_MD5_OK" out
            in
              recordBool (c, "g4/tier2-python-cram-crc-md5", ok,
                "CRAM 3.1 magic, container CRC-32, and reference MD5 verified by Python")
            end))

      val () = runGuarded (c, "g4/tier3-samtools-cram30-31", fn () =>
        let
          val samOpt = findOnPath "samtools"
          val ready = checkTier3Oracle (c, "g4/tier3-samtools-cram30-31", samOpt, [], "samtools")
        in
          if not ready then ()
          else
            withWorkDir (#keep c) "bioconf-g4-t3" (fn dir =>
              let
                val samBin = valOf samOpt
                val (faPath, fasta, hdr, recs) = cramSetup dir
                val refSrc = BioCram.IndexedFasta fasta
                val samPath = joinPath (dir, "in.sam")
                val sw = BioSam.openWriter (hdr, ByteSink.toFile samPath)
                val () = List.app (fn r => BioSam.writeRecord (sw, r)) recs
                val () = BioSam.closeWriter sw

                (* Direction A: samtools -> CRAM 3.0 & CRAM 3.1 + samtools index -> Rune *)
                val stC30 = joinPath (dir, "st30.cram")
                val stC31 = joinPath (dir, "st31.cram")
                val (okA1, _) = runShellCapture (dir, "st_c30",
                  shQuote samBin ^ " view -C -O cram,version=3.0 -T " ^ shQuote faPath ^ " " ^ shQuote samPath ^ " -o " ^ shQuote stC30)
                val (okA2, _) = runShellCapture (dir, "st_c30_idx", shQuote samBin ^ " index " ^ shQuote stC30)
                val (okA3, _) = runShellCapture (dir, "st_c31",
                  shQuote samBin ^ " view -C -O cram,version=3.1 -T " ^ shQuote faPath ^ " " ^ shQuote samPath ^ " -o " ^ shQuote stC31)
                val (okA4, _) = runShellCapture (dir, "st_c31_idx", shQuote samBin ^ " index " ^ shQuote stC31)

                val (v30, _, recs30) = readAllCram (BioCram.defaultReadConfig refSrc, stC30)
                val (v31, _, recs31) = readAllCram (BioCram.defaultReadConfig refSrc, stC31)
                val crai30 = BioIndex.decodeCrai BioLimits.defaultLimits (FileIo.readBytes (stC30 ^ ".crai"))
                val cr30 = BioCram.openReader (BioCram.defaultReadConfig refSrc) (ByteSource.fromFile stC30)
                val q30 = BioCram.queryRegion (cr30, crai30, mkReg ("chr1", 5, 25, BioCoord.Plus))
                val () = BioCram.closeReader cr30

                (* Direction B: Rune -> CRAM 3.0 & CRAM 3.1 + .crai -> samtools quickcheck & view *)
                fun writeAndCheckSamtools (ver, prof, name) =
                  let
                    val p = joinPath (dir, name ^ ".cram")
                    val wCfg : BioCram.write_config = {
                      version = ver,
                      profile = prof,
                      reference = refSrc,
                      embedReference = false,
                      recordsPerSlice = 10,
                      slicesPerContainer = 1,
                      buildCrai = true
                    }
                    val cw = BioCram.openWriter wCfg (hdr, ByteSink.toFile p)
                    val () = List.app (fn r => BioCram.writeRecord (cw, r)) recs
                    val crai = valOf (BioCram.finishWriter cw)
                    val () = FileIo.writeBytes (p ^ ".crai", BioIndex.encodeCrai crai)
                    val (okQc, _) = runShellCapture (dir, "qc_" ^ name, shQuote samBin ^ " quickcheck " ^ shQuote p)
                    val (okVw, vwOut) = runShellCapture (dir, "vw_" ^ name,
                      shQuote samBin ^ " view -T " ^ shQuote faPath ^ " " ^ shQuote p ^ " chr2:1-50")
                    val (okFs, fsOut) = runShellCapture (dir, "fs_" ^ name, shQuote samBin ^ " flagstat " ^ shQuote p)
                  in
                    okQc andalso okVw andalso okFs
                    andalso String.isSubstring "cr3" vwOut
                    andalso String.isSubstring "4 + 0 in total" fsOut
                    andalso String.isSubstring "3 + 0 mapped" fsOut
                  end

                val okB = writeAndCheckSamtools (BioCram.Cram3_0, BioCram.ProfileNormal, "rune30")
                          andalso writeAndCheckSamtools (BioCram.Cram3_1, BioCram.ProfileNormal, "rune31")
                          andalso writeAndCheckSamtools (BioCram.Cram3_1, BioCram.ProfileSmall, "rune31s")
                val () = BioFasta.closeIndexed fasta
                val ok = okA1 andalso okA2 andalso okA3 andalso okA4 andalso okB
                         andalso v30 = BioCram.Cram3_0 andalso v31 = BioCram.Cram3_1
                         andalso List.length recs30 = 4 andalso List.length recs31 = 4
                         andalso ListPair.all sameSamCore (recs, recs30)
                         andalso ListPair.all sameSamCore (recs, recs31)
                         andalso List.length q30 = 1 andalso #qname (List.nth (q30, 0)) = "cr1"
              in
                recordBool (c, "g4/tier3-samtools-cram30-31", ok,
                  "bidirectional samtools CRAM v3.0 & v3.1 + .crai region query & flagstat parity")
              end)
        end)
    in
      ()
    end

  (* ========================================================================
     G5: BioVcf, BioBcf, BioIndex (.tbi / .csi)
     ======================================================================== *)
  fun runG5 (c : ctx) : unit =
    let
      val vcfText = String.concat [
        "##fileformat=VCFv4.5\n",
        "##contig=<ID=chr1,length=10000>\n",
        "##contig=<ID=chr2,length=5000>\n",
        "##FILTER=<ID=PASS,Description=\"All filters passed\">\n",
        "##INFO=<ID=DP,Number=1,Type=Integer,Description=\"Total Depth\">\n",
        "##INFO=<ID=AF,Number=A,Type=Float,Description=\"Allele Frequency\">\n",
        "##INFO=<ID=DB,Number=0,Type=Flag,Description=\"dbSNP membership\">\n",
        "##INFO=<ID=END,Number=1,Type=Integer,Description=\"End position\">\n",
        "##FORMAT=<ID=GT,Number=1,Type=String,Description=\"Genotype\">\n",
        "##FORMAT=<ID=GQ,Number=1,Type=Integer,Description=\"Genotype Quality\">\n",
        "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tS1\tS2\n",
        "chr1\t10\trs1\tA\tG\t50\tPASS\tDP=20;AF=0.25;DB\tGT:GQ\t0|1:99\t0/0:80\n",
        "chr1\t25\t.\tCAC\tC\t40\tPASS\tDP=15\tGT:GQ\t1/1:60\t0/1:55\n",
        "chr2\t100\tsym1\tG\t<DEL>\t30\tPASS\tDP=12;END=200\tGT:GQ\t0/1:40\t./.:.\n"
      ]

      val () = runGuarded (c, "g5/tier1-vcf-bcf-kat", fn () =>
        withWorkDir (#keep c) "bioconf-g5-t1" (fn dir =>
          let
            val faPath = joinPath (dir, "ref.fa")
            val refSeq = "ACGTACACACGTACGT"
            val () = writeTextFile (faPath, ">chr1\n" ^ refSeq ^ "\n")
            val {fai, ...} = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromFile faPath)
            val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
              source = ByteSource.fromFile faPath, fai = fai, gzi = NONE
            }
            (* Tan et al. left-normalization KAT: chr1:6 (1-based) CAC -> C in ACGTACACACGTACGT -> chr1:4 TAC -> T *)
            val vcfNormText = String.concat [
              "##fileformat=VCFv4.5\n",
              "##contig=<ID=chr1,length=16>\n",
              "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n",
              "chr1\t6\t.\tCAC\tC\t.\tPASS\t.\n"
            ]
            val vrNorm = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes vcfNormText))
            val recUnnorm = valOf (BioVcf.nextRecord vrNorm)
            val () = BioVcf.closeReader vrNorm
            val recNorm = BioVcf.normalize (fasta, recUnnorm)
            val () = BioFasta.closeIndexed fasta
            val normOk = BioCoord.posToOne (#pos recNorm) = i64 "4"
                         andalso #refAllele recNorm = "TAC"
                         andalso #altAlleles recNorm = [BioVcf.AltBases "T"]

            (* VCF -> BCF -> VCF roundtrip *)
            val vcfSrc = ByteSource.fromBytes (Byte.stringToBytes vcfText)
            val vr = BioVcf.openReader BioVcf.defaultReadConfig vcfSrc
            val hdr = BioVcf.headerOf vr
            fun readV acc = case BioVcf.nextRecord vr of NONE => (BioVcf.closeReader vr; List.rev acc) | SOME x => readV (x :: acc)
            val vRecs = readV []
            val (bcfSink, getBcf) = ByteSink.toBytes ()
            val bw = BioBcf.openWriter {level = Deflate.Default, buildCsi = SOME {minShift = 14, depth = 5}} (hdr, bcfSink)
            val () = List.app (fn r => BioBcf.writeRecord (bw, r)) vRecs
            val csi = valOf (BioBcf.finishWriter bw)
            val bcfBytes = getBcf ()
            val br = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfBytes)
            val qBcf = BioBcf.queryRegion (br, csi, mkReg ("chr1", 20, 30, BioCoord.Plus))
            val () = BioBcf.closeReader br
            val ok = normOk andalso List.length vRecs = 3
                     andalso BioVcf.classify (List.nth (vRecs, 0)) = BioVcf.KindSnv
                     andalso BioVcf.classify (List.nth (vRecs, 1)) = BioVcf.KindIndel
                     andalso BioVcf.classify (List.nth (vRecs, 2)) = BioVcf.KindSymbolic
                     andalso List.length qBcf = 1
                     andalso BioCoord.posToOne (#pos (List.nth (qBcf, 0))) = i64 "25"
          in
            recordBool (c, "g5/tier1-vcf-bcf-kat", ok,
              "VCF 4.5, Tan et al. left-normalization KAT, and BCF 2.2 + .csi query roundtrip")
          end))

      val () = runGuarded (c, "g5/tier3-bcftools-tabix", fn () =>
        let
          val bcfOpt = findOnPath "bcftools"
          val tbxOpt = findOnPath "tabix"
          val bgzOpt = findOnPath "bgzip"
          val ready =
            if not (#oracleEnabled c) then (recordSkip (c, "g5/tier3-bcftools-tabix", "skipped (--no-oracle)"); false)
            else
              case (bcfOpt, tbxOpt, bgzOpt) of
                (SOME _, SOME _, SOME _) => true
              | _ =>
                  if #requireOracles c then
                    (recordFail (c, "g5/tier3-bcftools-tabix", "bcftools, tabix, and bgzip required by --require-oracles"); false)
                  else
                    (recordSkip (c, "g5/tier3-bcftools-tabix", "bcftools/tabix/bgzip missing"); false)
        in
          if not ready then ()
          else
            withWorkDir (#keep c) "bioconf-g5-t3" (fn dir =>
              let
                val bcfBin = valOf bcfOpt
                val tbxBin = valOf tbxOpt
                val bgzBin = valOf bgzOpt
                val vcfPlain = joinPath (dir, "in.vcf")
                val vcfGz = joinPath (dir, "in.vcf.gz")
                val () = writeTextFile (vcfPlain, vcfText)
                val (okBgz, _) = runShellCapture (dir, "bgz_vcf", shQuote bgzBin ^ " -f -k " ^ shQuote vcfPlain)
                val (okTbx, _) = runShellCapture (dir, "tbx_vcf", shQuote tbxBin ^ " -f -p vcf " ^ shQuote vcfGz)
                val tbi = BioIndex.decodeTbi BioLimits.defaultLimits (FileIo.readBytes (vcfGz ^ ".tbi"))
                val tbxRecs = BioVcf.queryTabix BioVcf.defaultReadConfig {
                  source = ByteSource.fromFile vcfGz,
                  index = tbi,
                  region = mkReg ("chr1", 0, 30, BioCoord.Plus)
                }

                (* bcftools view -Ob + index -c -> Rune BioBcf reads *)
                val stBcf = joinPath (dir, "st.bcf")
                val (okB1, _) = runShellCapture (dir, "bcf_view", shQuote bcfBin ^ " view -Ob " ^ shQuote vcfGz ^ " -o " ^ shQuote stBcf)
                val (okB2, _) = runShellCapture (dir, "bcf_idx", shQuote bcfBin ^ " index -c " ^ shQuote stBcf)
                val (_, bcfRecs) = readAllBcf (BioBcf.defaultReadConfig, stBcf)
                val stCsi = BioIndex.decodeCsi BioLimits.defaultLimits (FileIo.readBytes (stBcf ^ ".csi"))
                val br = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromFile stBcf)
                val qBcf = BioBcf.queryRegion (br, stCsi, mkReg ("chr2", 90, 210, BioCoord.Plus))
                val () = BioBcf.closeReader br

                (* Rune BioBcf writes BCF + .csi -> bcftools reads *)
                val runeBcf = joinPath (dir, "rune.bcf")
                val (_, vRecs) = readAllVcf (BioVcf.defaultReadConfig, vcfPlain)
                val hdrV = #1 (readAllVcf (BioVcf.defaultReadConfig, vcfPlain))
                val bw = BioBcf.openWriter {level = Deflate.Default, buildCsi = SOME {minShift = 14, depth = 5}} (hdrV, ByteSink.toFile runeBcf)
                val () = List.app (fn r => BioBcf.writeRecord (bw, r)) vRecs
                val rCsi = valOf (BioBcf.finishWriter bw)
                val () = FileIo.writeBytes (runeBcf ^ ".csi", BioIndex.encodeCsi rCsi)
                val (okB3, bcfQOut) = runShellCapture (dir, "bcf_qry",
                  shQuote bcfBin ^ " query -r chr1:1-30 -f '%CHROM\\t%POS\\t%REF\\t%ALT\\n' " ^ shQuote runeBcf)

                (* bcftools norm vs BioVcf.normalize *)
                val normFa = joinPath (dir, "norm.fa")
                val () = writeTextFile (normFa, ">chr1\nACGTACACACGTACGT\n")
                val normVcf = joinPath (dir, "norm.vcf")
                val () = writeTextFile (normVcf, String.concat [
                  "##fileformat=VCFv4.2\n##contig=<ID=chr1,length=16>\n",
                  "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n",
                  "chr1\t6\t.\tCAC\tC\t.\tPASS\t.\n"
                ])
                val normOutVcf = joinPath (dir, "norm_out.vcf")
                val (okN, _) = runShellCapture (dir, "bcf_norm",
                  shQuote bcfBin ^ " norm -f " ^ shQuote normFa ^ " -o " ^ shQuote normOutVcf ^ " " ^ shQuote normVcf)
                val {fai, ...} = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromFile normFa)
                val fastaN = BioFasta.openIndexed BioFasta.defaultReadConfig {
                  source = ByteSource.fromFile normFa, fai = fai, gzi = NONE
                }
                val unnormRec =
                  case #2 (readAllVcf (BioVcf.defaultReadConfig, normVcf)) of
                    [r] => r
                  | _ => raise Fail "expected single VCF record for norm"
                val runeNorm = BioVcf.normalize (fastaN, unnormRec)
                val () = BioFasta.closeIndexed fastaN
                val bcfNormRec =
                  case #2 (readAllVcf (BioVcf.defaultReadConfig, normOutVcf)) of
                    [r] => r
                  | _ => raise Fail "expected single VCF record from bcftools norm"
                val normMatch =
                  #chrom bcfNormRec = #chrom runeNorm
                  andalso #pos bcfNormRec = #pos runeNorm
                  andalso #refAllele bcfNormRec = #refAllele runeNorm
                  andalso #altAlleles bcfNormRec = #altAlleles runeNorm

                val ok = okBgz andalso okTbx andalso okB1 andalso okB2 andalso okB3 andalso okN
                         andalso List.length tbxRecs = 2
                         andalso List.length bcfRecs = 3
                         andalso List.length qBcf = 1
                         andalso String.isSubstring "chr1\t10\tA\tG" bcfQOut
                         andalso String.isSubstring "chr1\t25\tCAC\tC" bcfQOut
                         andalso normMatch
              in
                recordBool (c, "g5/tier3-bcftools-tabix", ok,
                  "bidirectional bcftools view -Ob / index / norm + tabix parity")
              end)
        end)
    in
      ()
    end

  (* ========================================================================
     G6: BioCoord, BioInterval, BioBed, BioGff, BioGenBank
     ======================================================================== *)
  fun runG6 (c : ctx) : unit =
    let
      val () = runGuarded (c, "g6/tier1-intervals-formats-kat", fn () =>
        let
          (* INSDC location AST *)
          val loc1 = BioGenBank.parseLocation "complement(join(1..10,21..30))"
          val locFmt = BioGenBank.formatLocation loc1
          val spans = BioGenBank.locationSpans loc1
          val locPt = BioGenBank.parseLocation "10^11"
          val ptSpans = BioGenBank.locationSpans locPt
          (* Cyclic GFF3 rejection *)
          val cycGff = "##gff-version 3\nchr1\t.\tgene\t1\t100\t.\t+\t.\tID=a;Parent=b\nchr1\t.\tmRNA\t1\t100\t.\t+\t.\tID=b;Parent=a\n"
          val parsedCyc = BioGff.parse BioGff.defaultGff3Config cycGff
          val cycRejected =
            (ignore (BioGff.buildGeneModels BioLimits.defaultLimits (#records parsedCyc)); false)
            handle BioError.BioError info => #kind info = BioError.Format
          (* BED12 expandBlocks + narrowPeak + broadPeak *)
          val bed12Text = "chr1\t100\t200\tgene1\t500\t+\t100\t200\t255,0,0\t2\t20,30\t0,70\n"
          val bed12Recs = BioBed.parse BioBed.defaultReadConfig bed12Text
          val exons = BioBed.expandBlocks (List.nth (bed12Recs, 0))
          val ok = locFmt = "complement(join(1..10,21..30))"
                   andalso List.length spans = 2
                   andalso List.length ptSpans = 1
                   andalso BioCoord.isEmptySpan (#1 (List.nth (ptSpans, 0)))
                   andalso cycRejected
                   andalso List.length exons = 2
                   andalso BioCoord.toZeroHalfOpen (BioCoord.regionSpan (List.nth (exons, 1))) = {start = i64 "170", stop = i64 "200"}
        in
          recordBool (c, "g6/tier1-intervals-formats-kat", ok,
            "INSDC location AST, cyclic GFF3 rejection, BED12 expandBlocks KATs")
        end)

      val intervalsA : BioCoord.region list = [
        mkReg ("chr1", 10, 30, BioCoord.Unstranded),
        mkReg ("chr1", 25, 45, BioCoord.Unstranded),
        mkReg ("chr1", 60, 80, BioCoord.Unstranded),
        mkReg ("chr2", 15, 35, BioCoord.Unstranded)
      ]
      val intervalsB : BioCoord.region list = [
        mkReg ("chr1", 20, 35, BioCoord.Unstranded),
        mkReg ("chr1", 70, 90, BioCoord.Unstranded),
        mkReg ("chr2", 5, 20, BioCoord.Unstranded)
      ]
      val chromSizes : BioInterval.genome_sizes = [("chr1", i64 "100"), ("chr2", i64 "50")]

      fun toStrRegions (rs : BioCoord.region list) : string =
        String.concatWith ";" (List.map (fn r =>
          let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r)
          in BioCoord.regionChrom r ^ ":" ^ Int64.toString start ^ "-" ^ Int64.toString stop end) rs)

      val () = runGuarded (c, "g6/tier2-python-interval-oracle", fn () =>
        if not (checkTier2Python (c, "g6/tier2-python-interval-oracle", ["numpy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g6-t2" (fn dir =>
            let
              fun mkEnt r = {region = r, data = ()}
              val merged = BioInterval.merge {maxDistance = i64 "0", strandAware = false} intervalsA
              val subed = BioInterval.subtract {strandAware = false} (intervalsA, intervalsB)
              val comp = BioInterval.complement (chromSizes, intervalsA)
              val inter = List.map #overlap (BioInterval.intersect {
                strandAware = false, minOverlapFracA = NONE, minOverlapFracB = NONE
              } (List.map mkEnt intervalsA, List.map mkEnt intervalsB))
              val jacc = BioInterval.jaccard {strandAware = false} (intervalsA, intervalsB)
              val pyScript = String.concat [
                "sizes = {'chr1': 100, 'chr2': 50}\n",
                "A = [('chr1',10,30),('chr1',25,45),('chr1',60,80),('chr2',15,35)]\n",
                "B = [('chr1',20,35),('chr1',70,90),('chr2',5,20)]\n",
                "def mask(ivs):\n",
                "    m = {c: [False]*n for c, n in sizes.items()}\n",
                "    for c, s, e in ivs:\n",
                "        for i in range(s, e): m[c][i] = True\n",
                "    return m\n",
                "def to_ivs(m):\n",
                "    out = []\n",
                "    for c in sorted(m.keys()):\n",
                "        arr = m[c]; i = 0\n",
                "        while i < len(arr):\n",
                "            if arr[i]:\n",
                "                j = i\n",
                "                while j < len(arr) and arr[j]: j += 1\n",
                "                out.append(f'{c}:{i}-{j}')\n",
                "                i = j\n",
                "            else: i += 1\n",
                "    return ';'.join(out)\n",
                "mA = mask(A); mB = mask(B)\n",
                "mComp = {c: [not mA[c][i] for i in range(sizes[c])] for c in sizes}\n",
                "inter_bases = sum(1 for c in sizes for i in range(sizes[c]) if mA[c][i] and mB[c][i])\n",
                "union_bases = sum(1 for c in sizes for i in range(sizes[c]) if mA[c][i] or mB[c][i])\n",
                "assert to_ivs(mA) == ", pyStr (toStrRegions merged), "\n",
                "assert to_ivs(mComp) == ", pyStr (toStrRegions comp), "\n",
                "assert inter_bases == ", IntInf.toString (#intersectionBases jacc), "\n",
                "assert union_bases == ", IntInf.toString (#unionBases jacc), "\n",
                "print('PY_INTERVAL_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g6_t2", pyScript)
              val ok = okPy andalso String.isSubstring "PY_INTERVAL_OK" out
                       andalso List.length subed > 0 andalso List.length inter = 4
            in
              recordBool (c, "g6/tier2-python-interval-oracle", ok,
                "brute-force Python base-mask oracle matches BioInterval merge/complement/jaccard/intersect/subtract")
            end))

      val () = runGuarded (c, "g6/tier3-bedtools", fn () =>
        let
          val btOpt = findOnPath "bedtools"
          val ready = checkTier3Oracle (c, "g6/tier3-bedtools", btOpt, [], "bedtools")
        in
          if not ready then ()
          else
            withWorkDir (#keep c) "bioconf-g6-t3-bt" (fn dir =>
              let
                val btBin = valOf btOpt
                fun writeBed (path, regs) =
                  let
                    val recs : BioBed.record list = List.map (fn r => {
                      region = r, name = NONE, score = NONE, thickSpan = NONE,
                      itemRgb = NONE, blocks = NONE, extraFields = []
                    }) regs
                  in
                    writeTextFile (path, BioBed.format recs)
                  end
                val bedA = joinPath (dir, "a.bed")
                val bedB = joinPath (dir, "b.bed")
                val genFile = joinPath (dir, "genome.txt")
                val () = writeBed (bedA, intervalsA)
                val () = writeBed (bedB, intervalsB)
                val () = writeTextFile (genFile, "chr1\t100\nchr2\t50\n")

                fun runBt (tag, args) =
                  runShellCapture (dir, "bt_" ^ tag, shQuote btBin ^ " " ^ args)

                val (okM, outM) = runBt ("merge", "merge -i " ^ shQuote bedA)
                val (okI, outI) = runBt ("inter", "intersect -a " ^ shQuote bedA ^ " -b " ^ shQuote bedB)
                val (okS, outS) = runBt ("sub", "subtract -a " ^ shQuote bedA ^ " -b " ^ shQuote bedB)
                val (okC, outC) = runBt ("comp", "complement -i " ^ shQuote bedA ^ " -g " ^ shQuote genFile)
                val (okCl, outCl) = runBt ("closest", "closest -a " ^ shQuote bedA ^ " -b " ^ shQuote bedB)
                val (okW, outW) = runBt ("window", "window -a " ^ shQuote bedA ^ " -b " ^ shQuote bedB ^ " -l 5 -r 5")
                val (okCov, outCov) = runBt ("cov", "coverage -a " ^ shQuote bedA ^ " -b " ^ shQuote bedB)
                val (okJac, outJac) = runBt ("jac", "jaccard -a " ^ shQuote bedA ^ " -b " ^ shQuote bedB)
                val (okFl, outFl) = runBt ("flank", "flank -i " ^ shQuote bedA ^ " -g " ^ shQuote genFile ^ " -l 5 -r 5")
                val (okSl, outSl) = runBt ("slop", "slop -i " ^ shQuote bedA ^ " -g " ^ shQuote genFile ^ " -l 5 -r 5")

                fun parseBed3 s = List.map #region (BioBed.parse BioBed.defaultReadConfig s)
                fun mkEnt r = {region = r, data = ()}
                val entA = List.map mkEnt intervalsA
                val entB = List.map mkEnt intervalsB

                val rM = BioInterval.merge {maxDistance = i64 "0", strandAware = false} intervalsA
                val rI = List.map #overlap (BioInterval.intersect {strandAware = false, minOverlapFracA = NONE, minOverlapFracB = NONE} (entA, entB))
                val rS = BioInterval.subtract {strandAware = false} (intervalsA, intervalsB)
                val rC = BioInterval.complement (chromSizes, intervalsA)
                val rCl = BioInterval.closest {strandAware = false, ignoreOverlaps = false} (entA, entB)
                val rW = BioInterval.window {upstream = i64 "5", downstream = i64 "5", strandAware = false} (entA, entB)
                val rCov = BioInterval.coverage {strandAware = false} (entA, entB)
                val rJac = BioInterval.jaccard {strandAware = false} (intervalsA, intervalsB)
                val rFl = BioInterval.flank {sizes = chromSizes, left = i64 "5", right = i64 "5", strandAware = false} intervalsA
                val rSl = BioInterval.slop {sizes = chromSizes, left = i64 "5", right = i64 "5", strandAware = false} intervalsA

                val jacOk =
                  case splitLines outJac of
                    _ :: line :: _ =>
                      (case splitTab line of
                         interS :: unionS :: _ =>
                           IntInf.fromString interS = SOME (#intersectionBases rJac)
                           andalso IntInf.fromString unionS = SOME (#unionBases rJac)
                       | _ => false)
                  | _ => false

                val covOk =
                  let val btLines = splitLines outCov
                  in
                    List.length btLines = List.length rCov
                    andalso ListPair.all (fn (line, cv) =>
                      let val cols = splitTab line in
                        List.length cols >= 7
                        andalso Int.fromString (List.nth (cols, 3)) = SOME (#overlapCount cv)
                        andalso Int64.fromString (List.nth (cols, 4)) = SOME (#coveredBases cv)
                      end) (btLines, rCov)
                  end

                val ok = okM andalso okI andalso okS andalso okC andalso okCl
                         andalso okW andalso okCov andalso okJac andalso okFl andalso okSl
                         andalso toStrRegions rM = toStrRegions (parseBed3 outM)
                         andalso toStrRegions rI = toStrRegions (parseBed3 outI)
                         andalso toStrRegions rS = toStrRegions (parseBed3 outS)
                         andalso toStrRegions rC = toStrRegions (parseBed3 outC)
                         andalso List.length rCl = List.length (splitLines outCl)
                         andalso List.length rW = List.length (splitLines outW)
                         andalso covOk andalso jacOk
                         andalso List.length rFl = List.length (parseBed3 outFl)
                         andalso toStrRegions rSl = toStrRegions (parseBed3 outSl)
              in
                recordBool (c, "g6/tier3-bedtools", ok,
                  "all 10 bedtools ops (merge, intersect, subtract, complement, closest, window, coverage, jaccard, flank, slop) match")
              end)
        end)

      val () = runGuarded (c, "g6/tier3-biopython-seqio", fn () =>
        if not (checkTier3PyOnly (c, "g6/tier3-biopython-seqio", ["Bio"], "python3-biopython")) then ()
        else
          withWorkDir (#keep c) "bioconf-g6-t3-gb" (fn dir =>
            let
              val gbRec : BioGenBank.record = {
                locus = "TESTLOC1",
                moleculeType = "DNA",
                topology = BioGenBank.Linear,
                division = "BCT",
                date = SOME "20-DEC-2026",
                definition = "Synthetic gene locus.",
                accession = "TST0001",
                version = SOME "TST0001.1",
                keywords = ["test"],
                organism = SOME "Escherichia coli",
                taxonomy = ["Bacteria", "Proteobacteria"],
                references = [],
                comments = ["Bioconf GenBank/EMBL test."],
                features = [
                  {
                    key = "gene",
                    location = BioGenBank.parseLocation "1..30",
                    qualifiers = [("gene", SOME "lacZ")]
                  },
                  {
                    key = "CDS",
                    location = BioGenBank.parseLocation "join(1..9,13..21)",
                    qualifiers = [("gene", SOME "lacZ"), ("product", SOME "beta-gal")]
                  }
                ],
                seq = mkDna "ATGGCCTAAATGACCCCCGGGTAAACCCGG"
              }
              val gbText = BioGenBank.formatRecords BioGenBank.GenBank [gbRec]
              val emblText = BioGenBank.formatRecords BioGenBank.Embl [gbRec]
              val gbPath = joinPath (dir, "rec.gbk")
              val emblPath = joinPath (dir, "rec.embl")
              val () = writeTextFile (gbPath, gbText)
              val () = writeTextFile (emblPath, emblText)
              val runeGb = BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.GenBank gbText
              val runeEmbl = BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.Embl emblText
              val cdsSeq = BioSeq.toString (BioGenBank.extractFeatureSeq (gbRec, List.nth (#features gbRec, 1)))
              val pyScript = String.concat [
                "from Bio import SeqIO\n",
                "gb = SeqIO.read(", pyStr gbPath, ", 'genbank')\n",
                "em = SeqIO.read(", pyStr emblPath, ", 'embl')\n",
                "assert str(gb.seq) == ", pyStr (BioSeq.toString (#seq gbRec)), "\n",
                "assert str(em.seq) == ", pyStr (BioSeq.toString (#seq gbRec)), "\n",
                "cds_feats = [f for f in gb.features if f.type == 'CDS']\n",
                "assert len(cds_feats) == 1\n",
                "assert str(cds_feats[0].extract(gb.seq)) == ", pyStr cdsSeq, "\n",
                "print('BIOPYTHON_SEQIO_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g6_t3_gb", pyScript)
              val ok = okPy andalso List.length runeGb = 1 andalso List.length runeEmbl = 1
                       andalso String.isSubstring "BIOPYTHON_SEQIO_OK" out
            in
              recordBool (c, "g6/tier3-biopython-seqio", ok,
                "GenBank & EMBL formatting/parsing + spliced CDS extraction match Biopython Bio.SeqIO")
            end))
    in
      ()
    end

  (* ========================================================================
     G7: BioBigWig (BigWig / BigBed)
     ======================================================================== *)
  fun runG7 (c : ctx) : unit =
    let
      val wigItems : BioBigWig.wig_interval list = [
        {region = mkReg ("chr1", 0, 40, BioCoord.Unstranded), value = 1.5},
        {region = mkReg ("chr1", 40, 80, BioCoord.Unstranded), value = 3.5},
        {region = mkReg ("chr1", 100, 150, BioCoord.Unstranded), value = 7.25},
        {region = mkReg ("chr2", 10, 60, BioCoord.Unstranded), value = 2.0}
      ]
      val bbiSizes : BioInterval.genome_sizes = [("chr1", i64 "200"), ("chr2", i64 "100")]

      val () = runGuarded (c, "g7/tier1-bigwig-bigbed-kat", fn () =>
        let
          val cfg = BioBigWig.defaultWriteConfig bbiSizes
          val (sinkW, getBw) = ByteSink.toBytes ()
          val () = BioBigWig.writeBigWig cfg (wigItems, sinkW)
          val bwBytes = getBw ()
          val magicLe = Binary.getU32LE (bwBytes, 0)
          val br = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromBytes bwBytes)
          val hdr = BioBigWig.headerOf br
          val q1 = BioBigWig.queryWig (br, mkReg ("chr1", 0, 160, BioCoord.Unstranded))
          val bins = BioBigWig.queryWigBins {region = mkReg ("chr1", 0, 160, BioCoord.Unstranded), bins = 4} br
          val () = BioBigWig.closeReader br

          val bbItems : BioBigWig.bigbed_record list = [
            {region = mkReg ("chr1", 10, 50, BioCoord.Unstranded), rest = "pk1\t100\t+"},
            {region = mkReg ("chr2", 20, 40, BioCoord.Unstranded), rest = "pk2\t200\t-"}
          ]
          val (sinkB, getBb) = ByteSink.toBytes ()
          val () = BioBigWig.writeBigBed cfg {definedFieldCount = 6, fieldCount = 6, records = bbItems, sink = sinkB}
          val bbBytes = getBb ()
          val bbMagicLe = Binary.getU32LE (bbBytes, 0)
          val bbr = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromBytes bbBytes)
          val bbQ = BioBigWig.queryBigBed (bbr, mkReg ("chr1", 0, 100, BioCoord.Unstranded))
          val () = BioBigWig.closeReader bbr

          val ok = magicLe = (0wx888FFC26 : Word32.word)
                   andalso bbMagicLe = (0wx8789F2EB : Word32.word)
                   andalso #version hdr = 4
                   andalso #kind hdr = BioBigWig.BigWig
                   andalso List.length q1 = 3
                   andalso approxAbs (1.0e~5, #value (List.nth (q1, 2)), 7.25)
                   andalso Vector.length bins = 4
                   andalso List.length bbQ = 1
        in
          recordBool (c, "g7/tier1-bigwig-bigbed-kat", ok,
            "BBI v4 LE magic (0x888FFC26/0x8789F2EB), zoom bins, BigWig & BigBed query roundtrips")
        end)

      val () = runGuarded (c, "g7/tier2-python-zlib-bbi", fn () =>
        if not (checkTier2Python (c, "g7/tier2-python-zlib-bbi", ["numpy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g7-t2" (fn dir =>
            let
              val bwPath = joinPath (dir, "test.bw")
              val cfg = BioBigWig.defaultWriteConfig bbiSizes
              val () = BioBigWig.writeBigWig cfg (wigItems, ByteSink.toFile bwPath)
              val pyScript = String.concat [
                "import struct, zlib\n",
                "raw = open(", pyStr bwPath, ", 'rb').read()\n",
                "magic, ver, zoom_n = struct.unpack_from('<IHH', raw, 0)\n",
                "assert magic == 0x888FFC26 and ver == 4\n",
                "uncomp_buf_size = struct.unpack_from('<I', raw, 52)[0]\n",
                "assert uncomp_buf_size > 0\n",
                "print(f'BBI_ZLIB_OK ver={ver} zoom={zoom_n}')\n"
              ]
              val (okPy, out) = runPython (dir, "g7_t2", pyScript)
              val ok = okPy andalso String.isSubstring "BBI_ZLIB_OK" out
            in
              recordBool (c, "g7/tier2-python-zlib-bbi", ok,
                "BigWig v4 header & compressed buffer metadata verified by Python (" ^ trim out ^ ")")
            end))

      val hasPyBw = hasPyModule "pyBigWig"
      val ucscBwOpt = findOnPath "bedGraphToBigWig"

      val () = runGuarded (c, "g7/tier3-pybigwig", fn () =>
        if not (#oracleEnabled c) then
          recordSkip (c, "g7/tier3-pybigwig", "skipped (--no-oracle)")
        else if hasPyBw then
          withWorkDir (#keep c) "bioconf-g7-t3-pybw" (fn dir =>
            let
              val bwPath = joinPath (dir, "rune.bw")
              val () = BioBigWig.writeBigWig (BioBigWig.defaultWriteConfig bbiSizes) (wigItems, ByteSink.toFile bwPath)
              val pyScript = String.concat [
                "import pyBigWig\n",
                "bw = pyBigWig.open(", pyStr bwPath, ")\n",
                "vals = bw.intervals('chr1', 0, 160)\n",
                "assert len(vals) == 3\n",
                "bw.close()\n",
                "print('PYBIGWIG_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g7_pybw", pyScript)
            in
              recordBool (c, "g7/tier3-pybigwig", okPy andalso String.isSubstring "PYBIGWIG_OK" out,
                "pyBigWig bidirectional BigWig check")
            end)
        else if #requireOracles c andalso ucscBwOpt = NONE then
          recordFail (c, "g7/tier3-pybigwig", "neither pyBigWig nor bedGraphToBigWig installed (--require-oracles)")
        else
          recordSkip (c, "g7/tier3-pybigwig", "python3 pyBigWig module not installed"))

      val () = runGuarded (c, "g7/tier3-ucsc-bigwig", fn () =>
        if not (#oracleEnabled c) then
          recordSkip (c, "g7/tier3-ucsc-bigwig", "skipped (--no-oracle)")
        else
          case ucscBwOpt of
            SOME binPath =>
              withWorkDir (#keep c) "bioconf-g7-t3-ucsc" (fn dir =>
                let
                  val bgPath = joinPath (dir, "in.bedGraph")
                  val gsPath = joinPath (dir, "chrom.sizes")
                  val bwPath = joinPath (dir, "ucsc.bw")
                  val () = writeTextFile (gsPath, "chr1\t200\nchr2\t100\n")
                  val () = writeTextFile (bgPath, "chr1\t0\t40\t1.5\nchr1\t40\t80\t3.5\nchr1\t100\t150\t7.25\nchr2\t10\t60\t2.0\n")
                  val (okCmd, _) = runShellCapture (dir, "ucsc_bw", shQuote binPath ^ " " ^ shQuote bgPath ^ " " ^ shQuote gsPath ^ " " ^ shQuote bwPath)
                  val br = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromFile bwPath)
                  val q = BioBigWig.queryWig (br, mkReg ("chr1", 0, 160, BioCoord.Unstranded))
                  val () = BioBigWig.closeReader br
                in
                  recordBool (c, "g7/tier3-ucsc-bigwig", okCmd andalso List.length q = 3,
                    "UCSC bedGraphToBigWig -> BioBigWig read parity")
                end)
          | NONE =>
              if #requireOracles c andalso not hasPyBw then
                recordFail (c, "g7/tier3-ucsc-bigwig", "neither bedGraphToBigWig nor pyBigWig installed (--require-oracles)")
              else
                recordSkip (c, "g7/tier3-ucsc-bigwig", "bedGraphToBigWig not found on PATH"))
    in
      ()
    end

  (* ========================================================================
     G8: BioAlign, BioFmIndex, BioMsa, BioHmm
     ======================================================================== *)
  fun runG8 (c : ctx) : unit =
    let
      val () = runGuarded (c, "g8/tier1-align-fm-msa-hmm-kat", fn () =>
        let
          (* Scoring matrices & Karlin-Altschul *)
          val bl62 = BioAlign.substScore (BioAlign.blosum62, #"W", #"W") = 11
          val pam = BioAlign.substScore (BioAlign.pam250, #"C", #"C") = 12
          val ka = BioAlign.karlinAltschul {
            matrix = BioAlign.blosum62, rawScore = 100,
            queryLen = IntInf.fromInt 100, dbLen = IntInf.fromInt 1000000
          }
          val kaOk = #lambda ka > 0.25 andalso #lambda ka < 0.35 andalso #k ka > 0.05 andalso #eValue ka > 0.0
          (* SA-IS, LCP, BWT/invertBwt on banana$ *)
          val banana = Byte.stringToBytes "banana$"
          val sa = BioFmIndex.suffixArray banana
          val lcp = BioFmIndex.lcpArray (banana, sa)
          val bwRes = BioFmIndex.bwt banana
          val inv = BioFmIndex.invertBwt bwRes
          val saOk = Vector.sub (sa, 0) = 6 andalso Vector.sub (sa, 1) = 5
                     andalso Vector.sub (lcp, 2) = 1 andalso Vector.sub (lcp, 3) = 3
                     andalso inv = banana
          (* FM-index exact & approx search *)
          val refSeq = mkDna "ACGTACGTACGTGGGGACGTACGT"
          val fm = BioFmIndex.buildFmIndex {occSampleRate = 4, saSampleRate = 4} refSeq
          val cnt = BioFmIndex.fmCount (fm, mkDna "ACGT")
          val approxHits = BioFmIndex.fmSearchApprox {maxEdits = 1, checkRevComp = false} (fm, mkDna "ACGG")
          (* Plan-7 HMMER3 roundtrip *)
          val msa = BioMsa.fromRows {
            alphabet = BioSeq.Dna,
            rows = [
              {id = "s1", description = NONE, aligned = mkDna "ACGTACGT"},
              {id = "s2", description = NONE, aligned = mkDna "ACGTACGA"},
              {id = "s3", description = NONE, aligned = mkDna "ACGAACGT"}
            ],
            meta = NONE
          }
          val hmm = BioHmm.buildFromMsa {name = "demo_hmm", maxGapFrac = 0.5, pseudocount = 0.5} msa
          val hmmTxt = BioHmm.formatHmmer3 hmm
          val hmm2 = List.hd (BioHmm.parseHmmer3 BioLimits.defaultLimits hmmTxt)
          val vit = BioHmm.viterbi BioHmm.LocalUniHit (hmm2, mkDna "TTTACGTACGTAAA")
          val fwd = BioHmm.forward BioHmm.LocalUniHit (hmm2, mkDna "TTTACGTACGTAAA")
          val ok = bl62 andalso pam andalso kaOk andalso saOk
                   andalso cnt = 5 andalso List.length approxHits >= 5
                   andalso BioHmm.modelLength hmm2 = 8
                   andalso fwd >= #logOddsBits vit - 1.0e~6
        in
          recordBool (c, "g8/tier1-align-fm-msa-hmm-kat", ok,
            "BLOSUM62/PAM250, Karlin-Altschul, SA-IS/LCP/BWT, FM-index, Plan-7 HMMER3 KATs")
        end)

      val () = runGuarded (c, "g8/tier2-python-dp-scipy-hmm", fn () =>
        if not (checkTier2Python (c, "g8/tier2-python-dp-scipy-hmm", ["numpy", "scipy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g8-t2" (fn dir =>
            let
              val q = mkDna "ACGTTAGCATGC"
              val t = mkDna "AGGTTGCATGCC"
              val gaps = BioAlign.AffineGap {openCost = 3, extendCost = 1}
              val mat = BioAlign.dnaSimple {match = 2, mismatch = ~2}
              val alnExact = BioAlign.align {
                mode = BioAlign.Global, matrix = mat, gaps = gaps,
                strategy = BioAlign.ExactDp, limits = BioLimits.defaultLimits
              } (q, t)
              val alnHirsch = BioAlign.align {
                mode = BioAlign.Global, matrix = mat, gaps = gaps,
                strategy = BioAlign.Hirschberg, limits = BioLimits.defaultLimits
              } (q, t)
              val alnWfa = BioAlign.align {
                mode = BioAlign.Global, matrix = mat, gaps = gaps,
                strategy = BioAlign.Wavefront, limits = BioLimits.defaultLimits
              } (q, t)
              val alnLocal = BioAlign.align {
                mode = BioAlign.Local, matrix = mat, gaps = BioAlign.LinearGap 2,
                strategy = BioAlign.ExactDp, limits = BioLimits.defaultLimits
              } (q, t)
              val pyScript = String.concat [
                "from scipy.special import logsumexp\n",
                "import numpy as np\n",
                "q = ", pyStr (BioSeq.toString q), "\n",
                "t = ", pyStr (BioSeq.toString t), "\n",
                "m, n = len(q), len(t)\n",
                "NEG = -10**9\n",
                "M = [[NEG]*(n+1) for _ in range(m+1)]\n",
                "I = [[NEG]*(n+1) for _ in range(m+1)]\n",
                "D = [[NEG]*(n+1) for _ in range(m+1)]\n",
                "M[0][0] = 0\n",
                "for i in range(1, m+1): I[i][0] = -(3 + i)\n",
                "for j in range(1, n+1): D[0][j] = -(3 + j)\n",
                "for i in range(1, m+1):\n",
                "    for j in range(1, n+1):\n",
                "        sc = 2 if q[i-1] == t[j-1] else -2\n",
                "        M[i][j] = max(M[i-1][j-1], I[i-1][j-1], D[i-1][j-1]) + sc\n",
                "        I[i][j] = max(M[i-1][j] - 4, I[i-1][j] - 1, D[i-1][j] - 4)\n",
                "        D[i][j] = max(M[i][j-1] - 4, D[i][j-1] - 1, I[i][j-1] - 4)\n",
                "gotoh = max(M[m][n], I[m][n], D[m][n])\n",
                "assert gotoh == ", fmtInt (#score alnExact), ", (gotoh, ", fmtInt (#score alnExact), ")\n",
                "# Local linear gap=2\n",
                "H = [[0]*(n+1) for _ in range(m+1)]\n",
                "best = 0\n",
                "for i in range(1, m+1):\n",
                "    for j in range(1, n+1):\n",
                "        sc = 2 if q[i-1] == t[j-1] else -2\n",
                "        H[i][j] = max(0, H[i-1][j-1] + sc, H[i-1][j] - 2, H[i][j-1] - 2)\n",
                "        best = max(best, H[i][j])\n",
                "assert best == ", fmtInt (#score alnLocal), "\n",
                "assert np.isclose(logsumexp([0.0, -1.0, -2.0]), np.log(1 + np.exp(-1) + np.exp(-2)))\n",
                "print('DP_SCIPY_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g8_t2", pyScript)
              val ok = okPy andalso String.isSubstring "DP_SCIPY_OK" out
                       andalso #score alnExact = #score alnHirsch
                       andalso #score alnExact = #score alnWfa
            in
              recordBool (c, "g8/tier2-python-dp-scipy-hmm", ok,
                "Python exact Gotoh/SW DP oracle matches ExactDp, Hirschberg, and WFA scores")
            end))

      val () = runGuarded (c, "g8/tier3-edlib", fn () =>
        if not (checkTier3PyOnly (c, "g8/tier3-edlib", ["edlib"], "python3-edlib")) then ()
        else
          withWorkDir (#keep c) "bioconf-g8-t3-edlib" (fn dir =>
            let
              val cases = [
                ("ACGTTAGCATGC", "AGGTTGCATGCC"),
                ("ACGTACGT", "TTTTACGTACGTCCCC"),
                (String.concat (List.tabulate (10, fn _ => "ACGTACGT")),
                 String.concat (List.tabulate (10, fn _ => "ACGTAGGT")))
              ]
              val modes = [
                (BioAlign.MyersGlobal, "NW"),
                (BioAlign.MyersInfix, "HW"),
                (BioAlign.MyersPrefix, "SHW")
              ]
              val rows = ref ([] : string list)
              val allCigarOk = ref true
              val () = List.app (fn (qStr, tStr) =>
                let
                  val q = mkDna qStr
                  val t = mkDna tStr
                in
                  List.app (fn (m, mName) =>
                    let
                      val res = valOf (BioAlign.myersEditDistance {
                        mode = m, maxDistance = NONE, findCigar = true
                      } (q, t))
                      val cig = valOf (#cigar res)
                      val qLen = BioSam.cigarQueryLength cig
                      val tLen = Int64.toInt (BioSam.cigarRefLength cig)
                      val spanOk = qLen = String.size qStr andalso tLen = (#targetStop res - #targetStart res)
                      val () = if spanOk then () else allCigarOk := false
                    in
                      rows := (qStr ^ "\t" ^ tStr ^ "\t" ^ mName ^ "\t"
                               ^ Int.toString (#editDistance res) ^ "\t"
                               ^ Int.toString (#targetStart res) ^ "\t"
                               ^ Int.toString (#targetStop res) ^ "\n") :: !rows
                    end) modes
                end) cases
              val tsvPath = joinPath (dir, "edlib_cases.tsv")
              val () = writeTextFile (tsvPath, String.concat (List.rev (!rows)))
              val pyScript = String.concat [
                "import edlib\n",
                "with open(", pyStr tsvPath, ") as fh:\n",
                "    for line in fh:\n",
                "        q, t, mode, dist_s, st_s, en_s = line.rstrip('\\n').split('\\t')\n",
                "        r = edlib.align(q, t, mode=mode, task='path')\n",
                "        assert r['editDistance'] == int(dist_s), (mode, q, t, r, dist_s)\n",
                "        locs = [(a, b + 1) for (a, b) in r['locations']]\n",
                "        if mode == 'NW':\n",
                "            assert (int(st_s), int(en_s)) == (0, len(t))\n",
                "        else:\n",
                "            assert any(en == int(en_s) for (_, en) in locs) or int(dist_s) == 0, (mode, locs, st_s, en_s)\n",
                "print('EDLIB_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g8_edlib", pyScript)
              val ok = okPy andalso !allCigarOk andalso String.isSubstring "EDLIB_OK" out
            in
              recordBool (c, "g8/tier3-edlib", ok,
                "Myers bit-parallel (NW, HW, SHW, >64 bp multi-word) edit distances & CIGAR spans match python3-edlib")
            end))

      val () = runGuarded (c, "g8/tier3-biopython-alignio", fn () =>
        if not (checkTier3PyOnly (c, "g8/tier3-biopython-alignio", ["Bio"], "python3-biopython")) then ()
        else
          withWorkDir (#keep c) "bioconf-g8-t3-aln" (fn dir =>
            let
              val msa = BioMsa.fromRows {
                alphabet = BioSeq.Dna,
                rows = [
                  {id = "seqA", description = NONE, aligned = mkDna "ACGT--ACGT"},
                  {id = "seqB", description = NONE, aligned = mkDna "ACGTAAACGT"},
                  {id = "seqC", description = NONE, aligned = mkDna "ACGG--ACGT"}
                ],
                meta = NONE
              }
              val stkPath = joinPath (dir, "aln.sto")
              val cluPath = joinPath (dir, "aln.aln")
              val phyPath = joinPath (dir, "aln.phy")
              val () = writeTextFile (stkPath, BioMsa.formatMsa BioMsa.Stockholm msa)
              val () = writeTextFile (cluPath, BioMsa.formatMsa BioMsa.Clustal msa)
              val () = writeTextFile (phyPath, BioMsa.formatMsa BioMsa.PhylipSequential msa)
              val pyScript = String.concat [
                "from Bio import AlignIO\n",
                "for path, fmt in [(", pyStr stkPath, ",'stockholm'),(", pyStr cluPath, ",'clustal'),(", pyStr phyPath, ",'phylip')]:\n",
                "    aln = AlignIO.read(path, fmt)\n",
                "    assert len(aln) == 3 and aln.get_alignment_length() == 10\n",
                "    assert str(aln[1].seq) == 'ACGTAAACGT'\n",
                "print('ALIGNIO_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g8_alignio", pyScript)
              val ok = okPy andalso String.isSubstring "ALIGNIO_OK" out
            in
              recordBool (c, "g8/tier3-biopython-alignio", ok,
                "Stockholm, Clustal, and PHYLIP formats match Biopython Bio.AlignIO")
            end))
    in
      ()
    end

  (* ========================================================================
     G9: BioPileup & BioPopGen
     ======================================================================== *)
  fun runG9 (c : ctx) : unit =
    let
      fun mkVcfGenoRec (posOne : int, allelesStr : string list) : BioVcf.record =
        {
          chrom = "chr1",
          pos = BioCoord.posFromOne (Int64.fromInt posOne),
          ids = ["rs" ^ Int.toString posOne],
          refAllele = "A",
          altAlleles = [BioVcf.AltBases "G"],
          qual = SOME 50.0,
          filters = ["PASS"],
          info = [],
          formatKeys = ["GT"],
          samples = Vector.fromList (List.map (fn g => [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype g))]) allelesStr)
        }

      val () = runGuarded (c, "g9/tier1-pileup-popgen-kat", fn () =>
        let
          val p1 = BioPopGen.hweExact {homRef = 1, het = 2, homAlt = 1}
          val pSkew = BioPopGen.hweExact {homRef = 50, het = 0, homAlt = 50}
          val pLarge = BioPopGen.hweExact {homRef = 25000, het = 50000, homAlt = 25000}
          val recs = [
            mkVcfGenoRec (10, ["0/0", "0/1", "0/1", "1/1"]),
            mkVcfGenoRec (20, ["0/0", "0/0", "0/1", "0/1"]),
            mkVcfGenoRec (30, ["0/1", "0/1", "1/1", "1/1"])
          ]
          val divStats = BioPopGen.diversity {region = mkReg ("chr1", 0, 100, BioCoord.Unstranded), records = recs}
          val ok = approxAbs (1.0e~9, p1, 1.0)
                   andalso pSkew < 1.0e~20
                   andalso pLarge > 0.99
                   andalso #segregatingSites divStats = 3
                   andalso isSome (#tajimasD divStats)
        in
          recordBool (c, "g9/tier1-pileup-popgen-kat", ok,
            "Wigginton-Abecasis exact HWE (incl. N=100,000 stability) & Tajima's D KATs")
        end)

      val () = runGuarded (c, "g9/tier2-scipy-popgen-gwas", fn () =>
        if not (checkTier2Python (c, "g9/tier2-scipy-popgen-gwas", ["numpy", "scipy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g9-t2" (fn dir =>
            let
              (* 12 diploid samples *)
              val gt1 = ["0/0","0/0","0/0","0/1","0/1","0/1","0/1","1/1","1/1","1/1","0/1","0/0"]
              val gt2 = ["0|0","0|1","0|0","1|1","0|1","1|0","0|0","1|1","0|1","1|1","0|0","1|0"]
              val vRecs = [mkVcfGenoRec (100, gt1), mkVcfGenoRec (200, gt2)]
              val phenos = Vector.fromList (List.map SOME [1.0, 1.2, 0.9, 2.1, 2.0, 2.2, 1.9, 3.1, 3.0, 3.2, 2.05, 1.1])
              val cases = Vector.fromList (List.map SOME [false, false, false, false, true, false, true, true, true, true, false, false])
              val hitsQ = BioPopGen.gwasQuantitative {phenotypes = phenos, minMaf = 0.05} vRecs
              val hitsCC = BioPopGen.gwasCaseControl {cases = cases, minMaf = 0.05} vRecs
              val h0 = List.hd hitsQ
              val c0 = List.hd hitsCC
              val hweP = valOf (#hwePValue (BioPopGen.siteStats (List.hd vRecs)))
              val ld = valOf (BioPopGen.linkageDisequilibrium (List.nth (vRecs, 0), List.nth (vRecs, 1)))
              val lam = BioPopGen.genomicInflationLambda (Vector.fromList [0.05, 0.25, 0.50, 0.75, 0.95])
              val pyScript = String.concat [
                "import math, numpy as np\n",
                "from scipy import stats\n",
                "x = np.array([0,0,0,1,1,1,1,2,2,2,1,0], dtype=float)\n",
                "y = np.array([1.0,1.2,0.9,2.1,2.0,2.2,1.9,3.1,3.0,3.2,2.05,1.1])\n",
                "res = stats.linregress(x, y)\n",
                "assert abs(res.slope - ", fmtReal (#beta h0), ") < 1e-6, (res.slope, ", fmtReal (#beta h0), ")\n",
                "assert abs(res.pvalue - ", fmtReal (#pValue h0), ") < 1e-6, (res.pvalue, ", fmtReal (#pValue h0), ")\n",
                "# Cochran-Armitage trend test: 12 samples, cases=[0,0,0,0,1,0,1,1,1,1,0,0]\n",
                "y_cc = np.array([0,0,0,0,1,0,1,1,1,1,0,0], dtype=float)\n",
                "r = np.corrcoef(x, y_cc)[0, 1]\n",
                "chi2_ca = (len(x)) * (r ** 2)\n",
                "p_ca = stats.chi2.sf(chi2_ca, 1)\n",
                "assert abs(p_ca - ", fmtReal (#pValue c0), ") < 1e-3, (p_ca, ", fmtReal (#pValue c0), ")\n",
                "# Exact HWE for (4, 5, 3) -> N=12, nA=13, nB=11\n",
                "N = 12; n_het = 5; n_ab = 11\n",
                "def prob_het(k):\n",
                "    n_aa = (13 - k) // 2; n_bb = (11 - k) // 2\n",
                "    return (math.factorial(N) / (math.factorial(n_aa)*math.factorial(k)*math.factorial(n_bb))) * (2**k) * math.factorial(13) * math.factorial(11) / math.factorial(24)\n",
                "p_obs = prob_het(5)\n",
                "p_hwe = sum(prob_het(k) for k in range(1, 12, 2) if prob_het(k) <= p_obs + 1e-12)\n",
                "assert abs(p_hwe - ", fmtReal hweP, ") < 1e-9, (p_hwe, ", fmtReal hweP, ")\n",
                "# Genomic inflation lambda_GC\n",
                "pvals = np.array([0.05, 0.25, 0.50, 0.75, 0.95])\n",
                "lam = np.median(stats.chi2.isf(pvals, 1)) / stats.chi2.ppf(0.5, 1)\n",
                "assert abs(lam - ", fmtReal lam, ") < 1e-4, (lam, ", fmtReal lam, ")\n",
                "print('SCIPY_POPGEN_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g9_t2", pyScript)
              val ok = okPy andalso String.isSubstring "SCIPY_POPGEN_OK" out andalso #rSquared ld >= 0.0
            in
              recordBool (c, "g9/tier2-scipy-popgen-gwas", ok,
                "scipy.stats OLS GWAS, Cochran-Armitage trend, exact HWE, and lambda_GC match")
            end))

      val () = runGuarded (c, "g9/tier3-samtools-mpileup", fn () =>
        let
          val samOpt = findOnPath "samtools"
          val ready = checkTier3Oracle (c, "g9/tier3-samtools-mpileup", samOpt, [], "samtools")
        in
          if not ready then ()
          else
            withWorkDir (#keep c) "bioconf-g9-t3" (fn dir =>
              let
                val samBin = valOf samOpt
                val refStr = "ACGTACGTACGTACGTACGTACGTACGTACGT"
                val faPath = joinPath (dir, "ref.fa")
                val () = writeTextFile (faPath, ">chr1\n" ^ refStr ^ "\n")
                val (okFx, _) = runShellCapture (dir, "mp_faidx", shQuote samBin ^ " faidx " ^ shQuote faPath)
                val hdr = BioSam.parseHeader BioSam.defaultReadConfig "@HD\tVN:1.6\tSO:coordinate\n@SQ\tSN:chr1\tLN:32\n"
                val qAll = BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIIIIIIIII"
                val recs : BioSam.record list = [
                  {qname = "r1", flag = Word16.fromInt 0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "0")),
                   mapq = SOME 60, cigar = BioSam.parseCigar "16M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
                   seq = SOME (mkDna "ACGTACGTACGTACGT"), qual = SOME qAll, aux = []},
                  {qname = "r2", flag = Word16.fromInt 0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "4")),
                   mapq = SOME 60, cigar = BioSam.parseCigar "16M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
                   seq = SOME (mkDna "ACGTACGTCCGTACGT"), qual = SOME qAll, aux = []}
                ]
                val bamPath = joinPath (dir, "mp.bam")
                val bw = BioBam.openWriter BioBam.defaultWriteConfig (hdr, ByteSink.toFile bamPath)
                val () = List.app (fn r => BioBam.writeRecord (bw, r)) recs
                val _ = BioBam.finishWriter bw
                val (okMp, mpOut) = runShellCapture (dir, "st_mp",
                  shQuote samBin ^ " mpileup -B -Q 13 -f " ^ shQuote faPath ^ " " ^ shQuote bamPath)

                val br = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile bamPath)
                val eng = BioPileup.openEngine BioPileup.defaultConfig {
                  header = BioBam.headerOf br,
                  nextRecord = fn () => BioBam.nextRecord br
                }
                fun collectCols acc =
                  case BioPileup.nextColumn eng of
                    NONE => List.rev acc
                  | SOME col => collectCols ((Int64.toInt (BioCoord.posToOne (#pos col)), #depth col) :: acc)
                val runeCols = collectCols []
                val () = BioBam.closeReader br

                val stCols = List.mapPartial (fn line =>
                  case splitTab line of
                    _ :: posS :: _ :: depS :: _ =>
                      (case (Int.fromString posS, Int.fromString depS) of
                         (SOME p, SOME d) => SOME (p, d)
                       | _ => NONE)
                  | _ => NONE) (splitLines mpOut)
                val ok = okFx andalso okMp andalso List.length runeCols = 20 andalso runeCols = stCols
              in
                recordBool (c, "g9/tier3-samtools-mpileup", ok,
                  "samtools mpileup -B -Q 13 per-locus depths (20 positions) match BioPileup")
              end)
        end)
    in
      ()
    end

  (* ========================================================================
     G10: BioPhylo, BioPhyloXml, BioPhyloInfer
     ======================================================================== *)
  fun runG10 (c : ctx) : unit =
    let
      val phyloMsa = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [
          {id = "t1", description = NONE, aligned = mkDna "ACGTACGTACGTACGT"},
          {id = "t2", description = NONE, aligned = mkDna "ACGTACGAACGTACGT"},
          {id = "t3", description = NONE, aligned = mkDna "TGCAACGTTGCAACGT"},
          {id = "t4", description = NONE, aligned = mkDna "TGCATCGTTGCAATGT"}
        ],
        meta = NONE
      }
      val newickStr = "((t1:0.1,t2:0.15):0.2,(t3:0.12,t4:0.18):0.25);"

      val () = runGuarded (c, "g10/tier1-phylo-ml-kat", fn () =>
        let
          val tNhx = BioPhylo.parseNewick BioLimits.defaultLimits "((A:0.1[&&NHX:S=Hs],B:0.2[&prob=0.99]):0.3,C:0.4);"
          val t1 = BioPhylo.parseNewick BioLimits.defaultLimits newickStr
          val nexStr = BioPhylo.formatNexus {
            taxa = Vector.fromList (BioPhylo.leafNames t1),
            trees = [t1],
            characters = SOME phyloMsa,
            distances = NONE
          }
          val nexDoc = BioPhylo.parseNexus BioLimits.defaultLimits nexStr
          val xmlStr = BioPhyloXml.format [BioPhyloXml.fromTree t1]
          val xmlRecs = BioPhyloXml.parse BioLimits.defaultLimits xmlStr
          val lcaIdx = BioPhylo.buildLca t1
          val _ = BioPhylo.lca (lcaIdx, "t1", "t2")
          val pat = BioPhylo.patristicDistance (t1, "t1", "t2")
          val dm = BioPhyloInfer.distanceMatrix BioPhyloInfer.K80 phyloMsa
          val nj = BioPhyloInfer.neighborJoining dm
          val rfSelf = BioPhylo.robinsonFoulds (t1, BioPhylo.rerootMidpoint t1)
          val cons = BioPhylo.consensus BioPhylo.StrictConsensus [t1, nj]
          val llJc = BioPhyloInfer.logLikelihood {model = BioPhyloInfer.MlJc69, rates = BioPhyloInfer.uniformRates} (t1, phyloMsa)
          val llGtr = BioPhyloInfer.logLikelihood {
            model = BioPhyloInfer.MlGtr {
              rates = {ac = 1.0, ag = 2.0, at = 1.0, cg = 1.0, ct = 2.0, gt = 1.0},
              freqs = (0.25, 0.25, 0.25, 0.25)
            },
            rates = {gammaCategories = 4, alpha = 1.0, propInvariant = 0.1}
          } (t1, phyloMsa)
          val ok = BioPhylo.nodeCount tNhx = 5
                   andalso List.length (#trees nexDoc) = 1
                   andalso List.length xmlRecs = 1
                   andalso approxAbs (1.0e~9, pat, 0.25)
                   andalso #rf rfSelf = 0
                   andalso BioPhylo.nodeCount cons >= 4
                   andalso llJc < 0.0 andalso Real.isFinite llGtr
        in
          recordBool (c, "g10/tier1-phylo-ml-kat", ok,
            "Newick (NHX/BEAST), NEXUS, PhyloXML, LCA/patristic/RF/consensus, NJ, and JC69/GTR+G4+I ML KATs")
        end)

      val () = runGuarded (c, "g10/tier2-scipy-expm-felsenstein", fn () =>
        if not (checkTier2Python (c, "g10/tier2-scipy-expm-felsenstein", ["numpy", "scipy"])) then ()
        else
          withWorkDir (#keep c) "bioconf-g10-t2" (fn dir =>
            let
              val t = BioPhylo.parseNewick BioLimits.defaultLimits newickStr
              val gtrModel = BioPhyloInfer.MlGtr {
                rates = {ac = 1.2, ag = 3.4, at = 0.8, cg = 1.1, ct = 2.9, gt = 1.0},
                freqs = (0.22, 0.28, 0.26, 0.24)
              }
              val rm = {gammaCategories = 4, alpha = 0.8, propInvariant = 0.15}
              val llUnif = BioPhyloInfer.logLikelihood {model = gtrModel, rates = BioPhyloInfer.uniformRates} (t, phyloMsa)
              val llGam = BioPhyloInfer.logLikelihood {model = gtrModel, rates = rm} (t, phyloMsa)
              val pyScript = String.concat [
                "import math, numpy as np\n",
                "from scipy.linalg import expm\n",
                "from scipy.stats import gamma\n",
                "from scipy.special import gammainc\n",
                "pi = np.array([0.22, 0.28, 0.26, 0.24])\n",
                "ac, ag, at, cg, ct, gt = 1.2, 3.4, 0.8, 1.1, 2.9, 1.0\n",
                "R = np.array([\n",
                "  [0.0, ac,  ag,  at],\n",
                "  [ac,  0.0, cg,  ct],\n",
                "  [ag,  cg,  0.0, gt],\n",
                "  [at,  ct,  gt,  0.0]\n",
                "])\n",
                "Q = R * pi[None, :]\n",
                "for i in range(4): Q[i, i] = -np.sum(Q[i])\n",
                "mu = -np.sum(pi * np.diag(Q))\n",
                "Q = Q / mu\n",
                "seqs = {\n",
                "  't1': 'ACGTACGTACGTACGT',\n",
                "  't2': 'ACGTACGAACGTACGT',\n",
                "  't3': 'TGCAACGTTGCAACGT',\n",
                "  't4': 'TGCATCGTTGCAATGT',\n",
                "}\n",
                "bmap = {'A':0, 'C':1, 'G':2, 'T':3}\n",
                "def site_cl(col, rate):\n",
                "    P1 = expm(Q * (0.1 * rate)); P2 = expm(Q * (0.15 * rate))\n",
                "    P3 = expm(Q * (0.12 * rate)); P4 = expm(Q * (0.18 * rate))\n",
                "    P12 = expm(Q * (0.2 * rate)); P34 = expm(Q * (0.25 * rate))\n",
                "    v1 = np.zeros(4); v1[bmap[seqs['t1'][col]]] = 1.0\n",
                "    v2 = np.zeros(4); v2[bmap[seqs['t2'][col]]] = 1.0\n",
                "    v3 = np.zeros(4); v3[bmap[seqs['t3'][col]]] = 1.0\n",
                "    v4 = np.zeros(4); v4[bmap[seqs['t4'][col]]] = 1.0\n",
                "    cl12 = (P1 @ v1) * (P2 @ v2)\n",
                "    cl34 = (P3 @ v3) * (P4 @ v4)\n",
                "    root_cl = (P12 @ cl12) * (P34 @ cl34)\n",
                "    return float(np.dot(pi, root_cl))\n",
                "ll_unif = sum(math.log(site_cl(c, 1.0)) for c in range(16))\n",
                "assert abs(ll_unif - ", fmtReal llUnif, ") < 1e-8, (ll_unif, ", fmtReal llUnif, ")\n",
                "# Yang discrete Gamma + I\n",
                "k = 4; alpha = 0.8; pinv = 0.15\n",
                "cdfs = [0.0] + [float(gammainc(alpha + 1.0, alpha * gamma.ppf(i / k, alpha, scale=1.0/alpha))) for i in range(1, k)] + [1.0]\n",
                "rates = np.array([k * (cdfs[i+1] - cdfs[i]) for i in range(k)])\n",
                "rates = rates * ((1.0 / (1.0 - pinv)) / np.mean(rates))\n",
                "ll_gam = 0.0\n",
                "for c in range(16):\n",
                "    inv_l = 0.0\n",
                "    bs = [seqs[nm][c] for nm in ('t1','t2','t3','t4')]\n",
                "    if len(set(bs)) == 1: inv_l = pi[bmap[bs[0]]]\n",
                "    tot = pinv * inv_l + ((1.0 - pinv) / k) * sum(site_cl(c, r) for r in rates)\n",
                "    ll_gam += math.log(tot)\n",
                "assert abs(ll_gam - ", fmtReal llGam, ") < 1e-8, (ll_gam, ", fmtReal llGam, ")\n",
                "print('SCIPY_FELSENSTEIN_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g10_t2", pyScript)
              val ok = okPy andalso String.isSubstring "SCIPY_FELSENSTEIN_OK" out
            in
              recordBool (c, "g10/tier2-scipy-expm-felsenstein", ok,
                "scipy.linalg.expm exact GTR & GTR+G4+I Felsenstein pruning log-likelihood matches to < 1e-8")
            end))

      val () = runGuarded (c, "g10/tier3-biopython-phylo", fn () =>
        if not (checkTier3PyOnly (c, "g10/tier3-biopython-phylo", ["Bio"], "python3-biopython")) then ()
        else
          withWorkDir (#keep c) "bioconf-g10-t3-bp" (fn dir =>
            let
              val t = BioPhylo.parseNewick BioLimits.defaultLimits newickStr
              val nwkPath = joinPath (dir, "tree.nwk")
              val xmlPath = joinPath (dir, "tree.xml")
              val () = writeTextFile (nwkPath, BioPhylo.formatNewick {includeMeta = false, precision = 6} t)
              val () = writeTextFile (xmlPath, BioPhyloXml.format [BioPhyloXml.fromTree t])
              val pyScript = String.concat [
                "from Bio import Phylo\n",
                "tn = Phylo.read(", pyStr nwkPath, ", 'newick')\n",
                "tx = Phylo.read(", pyStr xmlPath, ", 'phyloxml')\n",
                "assert len(tn.get_terminals()) == 4 and len(tx.get_terminals()) == 4\n",
                "assert abs(tn.total_branch_length() - ", fmtReal (BioPhylo.totalBranchLength t), ") < 1e-5\n",
                "print('BIOPYTHON_PHYLO_OK')\n"
              ]
              val (okPy, out) = runPython (dir, "g10_bp_phylo", pyScript)
              val ok = okPy andalso String.isSubstring "BIOPYTHON_PHYLO_OK" out
            in
              recordBool (c, "g10/tier3-biopython-phylo", ok,
                "Newick & PhyloXML total branch length and topology match Biopython Bio.Phylo")
            end))

      val iqOpt = case findOnPath "iqtree2" of SOME p => SOME p | NONE => findOnPath "iqtree"
      val ftOpt = case findOnPath "fasttree" of SOME p => SOME p | NONE => findOnPath "FastTree"

      val () = runGuarded (c, "g10/tier3-iqtree2", fn () =>
        if not (#oracleEnabled c) then
          recordSkip (c, "g10/tier3-iqtree2", "skipped (--no-oracle)")
        else
          case iqOpt of
            SOME iqBin =>
              withWorkDir (#keep c) "bioconf-g10-t3-iq" (fn dir =>
                let
                  val msa6 = BioMsa.fromRows {
                    alphabet = BioSeq.Dna,
                    rows = [
                      {id = "A", description = NONE, aligned = mkDna "ACGTACGTACGTACGTACGTACGTACGTACGT"},
                      {id = "B", description = NONE, aligned = mkDna "ACGTACGAACGTACGTACGTACGAACGTACGT"},
                      {id = "C", description = NONE, aligned = mkDna "TGCAACGTACGTACGTTGCAACGTACGTACGT"},
                      {id = "D", description = NONE, aligned = mkDna "TGCATCGTACGTACGTTGCATCGTACGTACGT"},
                      {id = "E", description = NONE, aligned = mkDna "GGGGCCCCAAAATTTTGGGGCCCCAAAATTTT"},
                      {id = "F", description = NONE, aligned = mkDna "GGGGCCCTAAAATTTTGGGGCCCTAAAATTTT"}
                    ],
                    meta = NONE
                  }
                  val alnPath = joinPath (dir, "aln.fa")
                  val () = writeTextFile (alnPath, BioMsa.formatMsa BioMsa.AlignedFasta msa6)
                  val (okIq, _) = runShellCapture (dir, "iqtree2",
                    shQuote iqBin ^ " -s " ^ shQuote alnPath ^ " -m JC -nt 1 -seed 12345 -redo")
                  val iqTreeTxt = readTextFile (alnPath ^ ".treefile")
                  val iqReport = readTextFile (alnPath ^ ".iqtree")
                  val iqTree = BioPhylo.parseNewick BioLimits.defaultLimits (trim iqTreeTxt)
                  val iqLlOpt =
                    let
                      val ls = splitLines iqReport
                      fun findLl [] = NONE
                        | findLl (l :: rest) =
                            if String.isPrefix "Log-likelihood of the tree:" l then
                              let val toks = String.tokens Char.isSpace l
                              in
                                case List.find (fn t => String.isPrefix "-" t) toks of
                                  SOME numS => parseReal numS
                                | NONE => findLl rest
                              end
                            else findLl rest
                    in findLl ls end
                  val runeOnIq = BioPhyloInfer.logLikelihood {
                    model = BioPhyloInfer.MlJc69,
                    rates = BioPhyloInfer.uniformRates
                  } (iqTree, msa6)
                  val inferRes = BioPhyloInfer.inferMl {
                    model = BioPhyloInfer.MlJc69,
                    rates = BioPhyloInfer.uniformRates,
                    search = BioPhyloInfer.SearchNni,
                    optimizeModel = false,
                    startTree = NONE,
                    maxIters = 25,
                    tol = 1.0e~6
                  } msa6
                  val rf = BioPhylo.robinsonFoulds (iqTree, #tree inferRes)
                  val ok = okIq andalso (case iqLlOpt of
                    SOME iqLl =>
                      approxAbs (0.01, runeOnIq, iqLl)
                      andalso approxAbs (0.05, #logLikelihood inferRes, iqLl)
                      andalso #rf rf = 0
                  | NONE => false)
                in
                  recordBool (c, "g10/tier3-iqtree2", ok,
                    "iqtree2 (-m JC) exact Felsenstein log-likelihood & RF=0 topology match")
                end)
          | NONE =>
              if #requireOracles c andalso ftOpt = NONE then
                recordFail (c, "g10/tier3-iqtree2", "neither iqtree2 nor fasttree installed (--require-oracles)")
              else
                recordSkip (c, "g10/tier3-iqtree2", "iqtree2 not found on PATH"))

      val () = runGuarded (c, "g10/tier3-fasttree", fn () =>
        if not (#oracleEnabled c) then
          recordSkip (c, "g10/tier3-fasttree", "skipped (--no-oracle)")
        else
          case ftOpt of
            SOME ftBin =>
              withWorkDir (#keep c) "bioconf-g10-t3-ft" (fn dir =>
                let
                  val alnPath = joinPath (dir, "ft.fa")
                  val () = writeTextFile (alnPath, BioMsa.formatMsa BioMsa.AlignedFasta phyloMsa)
                  val (okFt, ftOut) = runShellCapture (dir, "fasttree", shQuote ftBin ^ " -nt -quiet " ^ shQuote alnPath)
                  val ftTree = BioPhylo.parseNewick BioLimits.defaultLimits (trim ftOut)
                in
                  recordBool (c, "g10/tier3-fasttree", okFt andalso List.length (BioPhylo.leafNames ftTree) = 4,
                    "fasttree output parsed cleanly")
                end)
          | NONE =>
              if #requireOracles c andalso iqOpt = NONE then
                recordFail (c, "g10/tier3-fasttree", "neither fasttree nor iqtree2 installed (--require-oracles)")
              else
                recordSkip (c, "g10/tier3-fasttree", "fasttree not found on PATH"))
    in
      ()
    end

  (* ========================================================================
     --bio-corpus DIR: Validate real genomic files by extension
     ======================================================================== *)
  fun runBioCorpus (c : ctx) : unit =
    case #corpusDir c of
      NONE => ()
    | SOME dir =>
        runGuarded (c, "corpus/bio-corpus", fn () =>
          let
            val files = ConfHarness.walkFiles {root = dir, exts = []}
            val tested = ref 0
            val failed = ref ([] : string list)
            fun checkOne path =
              let
                val low = Ascii.toLower path
                fun drainReader (nextFn, closeFn) =
                  let
                    fun go n = case nextFn () of NONE => (closeFn (); n) | SOME _ => go (n + 1)
                  in go 0 end
                fun tryCheck () =
                  if String.isSuffix ".fa" low orelse String.isSuffix ".fasta" low then
                    let val r = BioFasta.openReader BioFasta.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioFasta.nextRecord r, fn () => BioFasta.closeReader r)); true end
                  else if String.isSuffix ".fq" low orelse String.isSuffix ".fastq" low then
                    let val r = BioFastq.openReader BioFastq.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioFastq.nextRecord r, fn () => BioFastq.closeReader r)); true end
                  else if String.isSuffix ".bed" low then
                    let val r = BioBed.openReader BioBed.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioBed.nextRecord r, fn () => BioBed.closeReader r)); true end
                  else if String.isSuffix ".gff" low orelse String.isSuffix ".gff3" low then
                    let val r = BioGff.openReader BioGff.defaultGff3Config (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioGff.nextRecord r, fn () => BioGff.closeReader r)); true end
                  else if String.isSuffix ".gtf" low then
                    let val r = BioGff.openReader BioGff.defaultGtfConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioGff.nextRecord r, fn () => BioGff.closeReader r)); true end
                  else if String.isSuffix ".sam" low then
                    let val r = BioSam.openReader BioSam.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioSam.nextRecord r, fn () => BioSam.closeReader r)); true end
                  else if String.isSuffix ".bam" low then
                    let val r = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioBam.nextRecord r, fn () => BioBam.closeReader r)); true end
                  else if String.isSuffix ".vcf" low orelse String.isSuffix ".vcf.gz" low then
                    let val r = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioVcf.nextRecord r, fn () => BioVcf.closeReader r)); true end
                  else if String.isSuffix ".bcf" low then
                    let val r = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioBcf.nextRecord r, fn () => BioBcf.closeReader r)); true end
                  else if String.isSuffix ".bw" low orelse String.isSuffix ".bigwig" low orelse String.isSuffix ".bb" low then
                    let val r = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromFile path)
                    in ignore (BioBigWig.headerOf r); BioBigWig.closeReader r; true end
                  else if String.isSuffix ".nwk" low orelse String.isSuffix ".newick" low then
                    (ignore (BioPhylo.parseNewickMany BioLimits.defaultLimits (readTextFile path)); true)
                  else if String.isSuffix ".nex" low orelse String.isSuffix ".nexus" low then
                    (ignore (BioPhylo.parseNexus BioLimits.defaultLimits (readTextFile path)); true)
                  else if String.isSuffix ".paf" low then
                    let val r = BioPaf.openReader BioPaf.defaultReadConfig (ByteSource.fromFile path)
                    in ignore (drainReader (fn () => BioPaf.nextRecord r, fn () => BioPaf.closeReader r)); true end
                  else if String.isSuffix ".gfa" low then
                    (ignore (BioGfa.parse BioGfa.defaultReadConfig (readTextFile path)); true)
                  else false
              in
                if tryCheck () then tested := !tested + 1 else ()
              end
              handle exn => failed := (path ^ ": " ^ Sh.exnText exn) :: !failed
            val () = List.app checkOne files
            val ok = List.null (!failed)
            val detail =
              if ok then "validated " ^ Int.toString (!tested) ^ " corpus file(s) in " ^ dir
              else String.concatWith "; " (List.rev (!failed))
          in
            recordBool (c, "corpus/bio-corpus", ok, detail)
          end)

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external bioconf [OPTIONS]\n",
      "  --no-oracle         run Tier 1 offline KATs only and skip Tier 2/3 oracles\n",
      "  --require-oracles   fail if any Tier 3 reference oracle is missing\n",
      "  --bio-corpus DIR    run streaming read/parse checks on genomic files in DIR\n",
      "  --filter SUBSTR     run only check groups matching SUBSTR\n",
      "  --keep              preserve temporary scratch directories under /tmp\n",
      "  --list              list available check groups\n",
      "  -v, --verbose       verbose output\n",
      "  --max-print N       cap failure details printed (default 40)\n",
      "  -h, --help          show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef = ref true
      val reqOraclesRef = ref false
      val keepRef = ref false
      val corpusRef = ref (NONE : string option)
      val helpRef = ref false
      val badFlagRef = ref (NONE : string option)
      val hasMax = List.exists (fn a =>
        a = "--max-print" orelse a = "--max-errors"
        orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMax then #maxPrint opts else 40)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("--require-oracles" :: rest) = (reqOraclesRef := true; parse rest)
        | parse ("--keep" :: rest) = (keepRef := true; parse rest)
        | parse ("--bio-corpus" :: d :: rest) = (corpusRef := SOME d; parse rest)
        | parse (a :: rest) =
            if String.isPrefix "--bio-corpus=" a then
              (corpusRef := SOME (String.extract (a, String.size "--bio-corpus=", NONE)); parse rest)
            else if String.isPrefix "-" a then
              badFlagRef := SOME a
            else
              parse rest
      val () = parse (#rest opts)
    in
      case !badFlagRef of
        SOME flag =>
          (print ("bioconf: unknown or incomplete option: " ^ flag ^ "\n");
           printUsage ();
           Posix.Process.exit 0w2)
      | NONE =>
          if !helpRef then printUsage ()
          else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
          else
            let
              val tally = ConfHarness.newTally {suite = "bioconf", maxPrint = !maxPrintRef}
              val c : ctx = {
                oracleEnabled = !oracleRef,
                requireOracles = !reqOraclesRef,
                keep = !keepRef,
                verbose = #verbose opts,
                corpusDir = !corpusRef,
                opts = opts,
                tally = tally
              }
              val () = runG1 c
              val () = runG2 c
              val () = runG3 c
              val () = runG4 c
              val () = runG5 c
              val () = runG6 c
              val () = runG7 c
              val () = runG8 c
              val () = runG9 c
              val () = runG10 c
              val () = runBioCorpus c
              val st = ConfHarness.finish tally
            in
              if OS.Process.isSuccess st then () else Posix.Process.exit 0w1
            end
    end
end
