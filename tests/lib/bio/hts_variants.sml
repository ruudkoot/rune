(* libraries: test/unit compress io bio bio/io *)
(* Unit tests for BioSam, BioBam, BioVcf, BioBcf, BioBigWig, BioPaf, BioGfa, BioPileup, and BioPopGen. *)
structure BioHtsVariantsTests =
struct
  val check = Expect.that

  fun approxTol tol (a : real, b : real) : bool =
    Real.abs (a - b) <= tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun approx (a : real, b : real) : bool = approxTol 1.0E~5 (a, b)

  fun i64 s =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad int64: " ^ s)

  fun mkReg (c : string, a : string, b : string, st : BioCoord.strand) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = c,
      span = BioCoord.fromZeroHalfOpen {start = i64 a, stop = i64 b},
      strand = st
    }

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  fun isBioError (e : exn) : bool =
    case e of
      BioError.BioError _ => true
    | _ => false

  (* ---- 1. BioSam & BioBam ---- *)
  fun testBioSamBam () =
    let
      val hdrText =
        "@HD\tVN:1.6\tSO:coordinate\n" ^
        "@SQ\tSN:chr1\tLN:10000\n" ^
        "@SQ\tSN:chr2\tLN:5000\n" ^
        "@RG\tID:rg1\tSM:sample1\n" ^
        "@PG\tID:bwa\tPN:bwa\n" ^
        "@CO\tunit test header\n"
      val hdr = BioSam.parseHeader BioSam.defaultReadConfig hdrText
      val hdrRound = BioSam.parseHeader BioSam.defaultReadConfig (BioSam.formatHeader hdr)

      val cigar1 = BioSam.parseCigar "4M1I3M1D2="
      val rec1 : BioSam.record = {
        qname = "read1",
        flag = Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagProperPair, BioSam.flagRead1)),
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "100")),
        mapq = SOME 60,
        cigar = cigar1,
        mateRefId = SOME 0,
        matePos = SOME (BioCoord.posFromZero (i64 "250")),
        tlen = i64 "160",
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGTAC"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"),
        aux = [
          ("RG", BioSam.AuxString "rg1"),
          ("NM", BioSam.AuxInt (i64 "1")),
          ("XF", BioSam.AuxFloat 3.5),
          ("XC", BioSam.AuxChar #"K"),
          ("XH", BioSam.AuxHex (Word8Vector.fromList [0wxAB, 0wxCD])),
          ("XA", BioSam.AuxArray (BioSam.ArrI32 (Vector.fromList [Int32.fromInt ~5, Int32.fromInt 12]))),
          ("XB", BioSam.AuxArray (BioSam.ArrF32 (Vector.fromList [1.25, 2.5])))
        ]
      }
      val rec2 : BioSam.record = {
        qname = "read2",
        flag = Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagReverse, BioSam.flagRead2)),
        refId = SOME 1,
        pos = SOME (BioCoord.posFromZero (i64 "400")),
        mapq = SOME 50,
        cigar = BioSam.parseCigar "8M",
        mateRefId = SOME 0,
        matePos = SOME (BioCoord.posFromZero (i64 "100")),
        tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "TTTTCCCC"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "HHHHHHHH"),
        aux = [("AS", BioSam.AuxInt (i64 "~10"))]
      }
      val recUnmapped : BioSam.record = {
        qname = "read3",
        flag = BioSam.flagUnmapped,
        refId = NONE,
        pos = NONE,
        mapq = NONE,
        cigar = [],
        mateRefId = NONE,
        matePos = NONE,
        tlen = i64 "0",
        seq = NONE,
        qual = NONE,
        aux = []
      }

      (* SAM writer -> SAM reader roundtrip *)
      val (samSink, getSamBytes) = ByteSink.toBytes ()
      val sw = BioSam.openWriter (hdr, samSink)
      val () = List.app (fn r => BioSam.writeRecord (sw, r)) [rec1, rec2, recUnmapped]
      val () = BioSam.closeWriter sw
      val sr = BioSam.openReader BioSam.defaultReadConfig (ByteSource.fromBytes (getSamBytes ()))
      val s1 = BioSam.nextRecord sr
      val s2 = BioSam.nextRecord sr
      val s3 = BioSam.nextRecord sr
      val s4 = BioSam.nextRecord sr
      val () = BioSam.closeReader sr

      (* BAM writer with BAI index -> BAM reader + queryRegion + flagstat + idxstats *)
      val (bamSink, getBamBytes) = ByteSink.toBytes ()
      val bw = BioBam.openWriter {level = Deflate.Default, index = BioBam.WriteIndexBai} (hdr, bamSink)
      val () = List.app (fn r => BioBam.writeRecord (bw, r)) [rec1, rec2, recUnmapped]
      val builtIdx = BioBam.finishWriter bw
      val bai = case builtIdx of BioBam.BuiltBai b => b | _ => raise Fail "expected BuiltBai"
      val bamBytes = getBamBytes ()

      val br = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamBytes)
      val b1 = BioBam.nextRecord br
      val b2 = BioBam.nextRecord br
      val b3 = BioBam.nextRecord br
      val b4 = BioBam.nextRecord br
      val qChr1 = BioBam.queryRegion (br, BioBam.BaiIndex bai, mkReg ("chr1", "95", "115", BioCoord.Unstranded))
      val () = BioBam.closeReader br

      val fsR = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamBytes)
      val fs = BioBam.computeFlagstat fsR
      val () = BioBam.closeReader fsR
      val idxRows = BioBam.idxstats (hdr, BioBam.BaiIndex bai)

      (* Build CSI on-the-fly & via buildCsi *)
      val csi = BioBam.buildCsi BioBam.defaultReadConfig {minShift = 14, depth = 5} (ByteSource.fromBytes bamBytes)
      val brCsi = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamBytes)
      val qCsi = BioBam.queryRegion (brCsi, BioBam.CsiIndex csi, mkReg ("chr2", "395", "410", BioCoord.Unstranded))
      val () = BioBam.closeReader brCsi

      (* Long CIGAR (>65,535 ops -> CG:B,I) *)
      val nOps = 66000 (* 33000 pairs of 1M 1D -> 66000 ops, 33000 query bases *)
      fun mkLongCigar (0, acc) = acc
        | mkLongCigar (n, acc) = mkLongCigar (n - 1, BioSam.Match 1 :: BioSam.Del 1 :: acc)
      val longCigar = mkLongCigar (33000, [])
      val longSeq = BioSeq.fromString BioSeq.Dna (String.implode (List.tabulate (33000, fn _ => #"A")))
      val longRec : BioSam.record = {
        qname = "longCigarRead",
        flag = 0w0,
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "10")),
        mapq = SOME 60,
        cigar = longCigar,
        mateRefId = NONE,
        matePos = NONE,
        tlen = i64 "0",
        seq = SOME longSeq,
        qual = NONE,
        aux = [("RG", BioSam.AuxString "rg1")]
      }
      val (longSink, getLongBam) = ByteSink.toBytes ()
      val lw = BioBam.openWriter BioBam.defaultWriteConfig (hdr, longSink)
      val () = BioBam.writeRecord (lw, longRec)
      val _ = BioBam.finishWriter lw
      val lr = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes (getLongBam ()))
      val longBack = valOf (BioBam.nextRecord lr)
      val () = BioBam.closeReader lr

      val tightLineLim : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = SOME 10,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
    in
      check ("BioSam header, flags, CIGAR geometry, aux tags, SAM streaming roundtrip",
             Vector.length (#refSeqs hdrRound) = 2
             andalso BioSam.findRefId (hdrRound, "chr2") = SOME 1
             andalso BioSam.cigarRefLength cigar1 = i64 "10"
             andalso BioSam.cigarQueryLength cigar1 = 10
             andalso BioSam.formatCigar cigar1 = "4M1I3M1D2="
             andalso BioSam.isMapped rec1
             andalso not (BioSam.isMapped recUnmapped)
             andalso BioSam.isReverse rec2
             andalso (case BioSam.recordRegion (hdr, rec1) of
                        SOME reg => BioCoord.regionChrom reg = "chr1" andalso BioCoord.regionLength reg = i64 "10"
                      | NONE => false)
             andalso Option.isSome s1 andalso Option.isSome s2 andalso Option.isSome s3 andalso not (Option.isSome s4)
             andalso (case BioSam.findAux (valOf s1, "XF") of
                        SOME (BioSam.AuxFloat x) => approx (x, 3.5)
                      | _ => false)
             andalso (case BioSam.findAux (valOf s2, "AS") of
                        SOME (BioSam.AuxInt n) => n = i64 "~10"
                      | _ => false));
      check ("BioBam SAM<->BAM roundtrip across all aux tag types & unmapped record",
             Option.isSome b1 andalso Option.isSome b2 andalso Option.isSome b3 andalso not (Option.isSome b4)
             andalso #qname (valOf b1) = "read1"
             andalso (case BioSam.findAux (valOf b1, "XC") of SOME (BioSam.AuxChar #"K") => true | _ => false)
             andalso (case BioSam.findAux (valOf b1, "XH") of
                        SOME (BioSam.AuxHex hv) => hv = Word8Vector.fromList [0wxAB, 0wxCD]
                      | _ => false)
             andalso (case BioSam.findAux (valOf b1, "XA") of
                        SOME (BioSam.AuxArray (BioSam.ArrI32 v)) => Vector.length v = 2 andalso Int32.toInt (Vector.sub (v, 0)) = ~5
                      | _ => false)
             andalso not (Option.isSome (#seq (valOf b3))));
      check ("BioBam BAI/CSI queryRegion, flagstat, idxstats",
             List.length qChr1 = 1 andalso #qname (hd qChr1) = "read1"
             andalso List.length qCsi = 1 andalso #qname (hd qCsi) = "read2"
             andalso #total fs = IntInf.fromInt 3
             andalso #mapped fs = IntInf.fromInt 2
             andalso #paired fs = IntInf.fromInt 2
             andalso #mateDiffChr fs = IntInf.fromInt 1
             andalso List.length idxRows = 3
             andalso #mapped (hd idxRows) = 0w1);
      check ("BioBam long CIGAR (>65,535 ops via CG:B,I) roundtrip",
             List.length (#cigar longBack) = nOps
             andalso BioSam.cigarRefLength (#cigar longBack) = i64 "66000"
             andalso (case BioSam.findAux (longBack, "RG") of
                        SOME (BioSam.AuxString "rg1") => true
                      | _ => false));
      Expect.raises ("BioSam.parseHeader enforces maxLineBytes",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioSam.parseHeader {mode = BioError.Strict, limits = tightLineLim} "@HD\tVN:1.6\tSO:coordinate\n")
    end

  (* ---- 2. BioVcf & BioBcf ---- *)
  fun testBioVcfBcf () =
    let
      val vcfText =
        "##fileformat=VCFv4.3\n" ^
        "##contig=<ID=chr1,length=10000>\n" ^
        "##contig=<ID=chr2,length=5000>\n" ^
        "##FILTER=<ID=PASS,Description=\"All filters passed\">\n" ^
        "##FILTER=<ID=LowQual,Description=\"Low quality\">\n" ^
        "##INFO=<ID=DP,Number=1,Type=Integer,Description=\"Total Depth\">\n" ^
        "##INFO=<ID=AF,Number=A,Type=Float,Description=\"Allele Frequency\">\n" ^
        "##INFO=<ID=SOMATIC,Number=0,Type=Flag,Description=\"Somatic\">\n" ^
        "##INFO=<ID=NOTE,Number=1,Type=String,Description=\"Note\">\n" ^
        "##INFO=<ID=END,Number=1,Type=Integer,Description=\"End position\">\n" ^
        "##FORMAT=<ID=GT,Number=1,Type=String,Description=\"Genotype\">\n" ^
        "##FORMAT=<ID=GQ,Number=1,Type=Integer,Description=\"Genotype Quality\">\n" ^
        "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tS1\tS2\n" ^
        "chr1\t10\trs1\tA\tG\t55.5\tPASS\tDP=20;AF=0.25;SOMATIC;NOTE=snv\tGT:GQ\t0/1:40\t1|1:50\n" ^
        "chr1\t200\t.\tCAC\tC\t30.0\tLowQual\tDP=15;AF=0.5\tGT:GQ\t0|1:35\t./.:.\n" ^
        "chr2\t50\t.\tT\t<DEL>\t.\tPASS\tEND=150\tGT\t1\t0/1/1\n"

      (* Parse streaming VCF *)
      val vr = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes vcfText))
      val hdr = BioVcf.headerOf vr
      val v1 = valOf (BioVcf.nextRecord vr)
      val v2 = valOf (BioVcf.nextRecord vr)
      val v3 = valOf (BioVcf.nextRecord vr)
      val v4 = BioVcf.nextRecord vr
      val () = BioVcf.closeReader vr

      (* VCF -> BCF 2.2 with CSI -> BCF reader -> VCF *)
      val (bcfSink, getBcfBytes) = ByteSink.toBytes ()
      val bw = BioBcf.openWriter {level = Deflate.Default, buildCsi = SOME {minShift = 14, depth = 5}} (hdr, bcfSink)
      val () = List.app (fn r => BioBcf.writeRecord (bw, r)) [v1, v2, v3]
      val csi = valOf (BioBcf.finishWriter bw)
      val bcfBytes = getBcfBytes ()

      val br = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfBytes)
      val b1 = valOf (BioBcf.nextRecord br)
      val b2 = valOf (BioBcf.nextRecord br)
      val b3 = valOf (BioBcf.nextRecord br)
      val b4 = BioBcf.nextRecord br
      val qBcf = BioBcf.queryRegion (br, csi, mkReg ("chr1", "195", "210", BioCoord.Unstranded))
      val () = BioBcf.closeReader br
      val csi2 = BioBcf.buildCsi BioBcf.defaultReadConfig {minShift = 14, depth = 5} (ByteSource.fromBytes bcfBytes)

      (* Tan et al. (2015) parsimonious left-normalization:
         chr1: 0-based 0..10 = "GCACACACGT"
         Variant at 1-based POS=5 (0-based 4): REF="CAC", ALT="C" -> shifts left to POS=3 (0-based 2) REF="ACA", ALT="A" -> wait:
         pos4="C",5="A",6="C": REF="CAC", ALT="C" -> trim right "C": REF="CA", ALT="", extend left pos3="A": REF="ACA", ALT="A" -> trim right "A": REF="AC", ALT="", extend left pos2="C": REF="CAC", ALT="C" -> trim right "C": REF="CA", ALT="", extend left pos1="G"?! wait: pos1="C" if "GCACACGT":
         Let's use "GACACACGT":
         0:G, 1:A, 2:C, 3:A, 4:C, 5:A, 6:C, 7:G, 8:T
         At 0-based pos=4: "CAC" -> "C":
           trim R 'C': "CA" -> ""
           ext L (pos=3 'A'): "ACA" -> "A"
           trim R 'A': "AC" -> ""
           ext L (pos=2 'C'): "CAC" -> "C"
           trim R 'C': "CA" -> ""
           ext L (pos=1 'A'): "ACA" -> "A"
           trim R 'A': "AC" -> ""
           ext L (pos=0 'G'): "GAC" -> "G" (stops because right bases 'C' != 'G')! *)
      val faText = ">chr1\nGACACACGT\n"
      val faIdx = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes faText))
      val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes (Byte.stringToBytes faText),
        fai = #fai faIdx,
        gzi = #gzi faIdx
      }
      val unnormRec : BioVcf.record = {
        chrom = "chr1",
        pos = BioCoord.posFromZero (i64 "4"),
        ids = [],
        refAllele = "CAC",
        altAlleles = [BioVcf.AltBases "C"],
        qual = NONE,
        filters = ["PASS"],
        info = [],
        formatKeys = [],
        samples = Vector.fromList []
      }
      val normRec = BioVcf.normalize (fasta, unnormRec)
      val badRefRec : BioVcf.record = {
        chrom = "chr1",
        pos = BioCoord.posFromZero (i64 "4"),
        ids = [],
        refAllele = "TTT",
        altAlleles = [BioVcf.AltBases "T"],
        qual = NONE, filters = [], info = [], formatKeys = [], samples = Vector.fromList []
      }
      val () = Expect.raises ("BioVcf.normalize rejects mismatched reference",
        isBioErrorKind BioError.ReferenceMismatch,
        fn () => BioVcf.normalize (fasta, badRefRec))
      val () = BioFasta.closeIndexed fasta

      (* Arbitrary ploidy GT *)
      val gt3 = BioVcf.parseGenotype "0|1/2"
      val gtMiss = BioVcf.parseGenotype "./."

      (* Tabix VCF query *)
      val (bgSink, getBgBytes) = ByteSink.toBytes ()
      val bgw = BioBgzf.openWriter {level = Deflate.Default, buildGzi = false} bgSink
      val () = BioBgzf.writeString (bgw, BioVcf.formatHeader hdr)
      val lineStart1 = BioBgzf.writerVoffset bgw
      val () = BioBgzf.writeString (bgw, "chr1\t10\t.\tA\tG\t30\tPASS\tDP=5\tGT\t0/1\t0/0\n")
      val lineEnd1 = BioBgzf.writerVoffset bgw
      val lineStart2 = BioBgzf.writerVoffset bgw
      val () = BioBgzf.writeString (bgw, "chr1\t20000\t.\tC\tT\t30\tPASS\tDP=5\tGT\t0/1\t0/0\n")
      val lineEnd2 = BioBgzf.writerVoffset bgw
      val _ = BioBgzf.finishWriter bgw
      val tbi : BioIndex.tbi = {
        format = BioIndex.TbiVcf,
        zeroBasedHalfOpen = false,
        seqCol = 1, begCol = 2, endCol = 2, metaChar = #"#", skipLines = 0,
        names = Vector.fromList ["chr1", "chr2"],
        refs = Vector.fromList [
          {bins = Vector.fromList [
             {binId = BioIndex.reg2bin {minShift = 14, depth = 5} (BioCoord.fromZeroHalfOpen {start = i64 "9", stop = i64 "10"}),
              loffset = NONE, chunks = Vector.fromList [{start = lineStart1, stop = lineEnd1}]},
             {binId = BioIndex.reg2bin {minShift = 14, depth = 5} (BioCoord.fromZeroHalfOpen {start = i64 "19999", stop = i64 "20000"}),
              loffset = NONE, chunks = Vector.fromList [{start = lineStart2, stop = lineEnd2}]}
           ],
           linearOffsets = Vector.fromList [],
           meta = NONE},
          {bins = Vector.fromList [], linearOffsets = Vector.fromList [], meta = NONE}
        ],
        noCoordUnmapped = NONE
      }
      val tbiHits = BioVcf.queryTabix BioVcf.defaultReadConfig {
        source = ByteSource.fromBytes (getBgBytes ()),
        index = tbi,
        region = mkReg ("chr1", "19000", "21000", BioCoord.Unstranded)
      }
    in
      check ("BioVcf parse, classify, INFO/FORMAT lookup, GT roundtrip, recordRegion",
             not (Option.isSome v4)
             andalso BioVcf.classify v1 = BioVcf.KindSnv
             andalso BioVcf.classify v2 = BioVcf.KindIndel
             andalso BioVcf.classify v3 = BioVcf.KindSymbolic
             andalso BioCoord.regionSpan (BioVcf.recordRegion v3) = BioCoord.fromZeroHalfOpen {start = i64 "49", stop = i64 "150"}
             andalso (case BioVcf.findInfo (v1, "DP") of SOME (BioVcf.ValInts [SOME 20]) => true | _ => false)
             andalso (case BioVcf.findInfo (v1, "SOMATIC") of SOME BioVcf.ValFlag => true | _ => false)
             andalso BioVcf.formatGenotype gt3 = "0|1/2"
             andalso BioVcf.formatGenotype gtMiss = "./.");
      check ("BioBcf VCF<->BCF 2.2 roundtrip & .csi queryRegion & buildCsi",
             not (Option.isSome b4)
             andalso #refAllele b1 = "A"
             andalso (case BioVcf.findInfo (b1, "DP") of SOME (BioVcf.ValInts [SOME 20]) => true | _ => false)
             andalso (case BioVcf.findSampleFormat (b3, 1, "GT") of
                        SOME (BioVcf.ValGenotype gt) => BioVcf.formatGenotype gt = "0/1/1"
                      | _ => false)
             andalso List.length qBcf = 1
             andalso BioCoord.posToOne (#pos (hd qBcf)) = i64 "200"
             andalso Vector.length (#refs csi2) = 2);
      check ("BioVcf Tan et al. normalize left-aligns parsimoniously",
             BioCoord.posToZero (#pos normRec) = i64 "0"
             andalso #refAllele normRec = "GAC"
             andalso #altAlleles normRec = [BioVcf.AltBases "G"]);
      check ("BioVcf Tabix query filters to target region",
             List.length tbiHits = 1
             andalso BioCoord.posToOne (#pos (hd tbiHits)) = i64 "20000")
    end

  (* ---- 3. BioPaf ---- *)
  fun testBioPaf () =
    let
      val pafText =
        "q1\t100\t10\t90\t+\tt1\t500\t200\t280\t75\t80\t60\tcg:Z:40M1I39M\tcs:Z::10*ag+tc-aa=ACGT~gt50ag:5\n"
      val recs = BioPaf.parse BioPaf.defaultReadConfig pafText
      val fmt = BioPaf.format recs
      val recs2 = BioPaf.parse BioPaf.defaultReadConfig fmt
      val r = hd recs2
      val csStr = ":10*ag+tc-aa=ACGT~gt50ag:5"
      val csOps = BioPaf.parseCs csStr
    in
      check ("BioPaf parse/format, cs short/long, cg CIGAR, regions, blastIdentity",
             List.length recs2 = 1
             andalso #queryName r = "q1"
             andalso #strand r = BioCoord.Plus
             andalso BioPaf.formatCs csOps = csStr
             andalso List.length csOps = 7
             andalso (case BioPaf.cigarOf r of SOME ops => List.length ops = 3 | NONE => false)
             andalso BioCoord.regionChrom (BioPaf.targetRegion r) = "t1"
             andalso BioCoord.regionLength (BioPaf.queryRegion r) = i64 "80"
             andalso approx (BioPaf.blastIdentity r, 75.0 / 80.0))
    end

  (* ---- 4. BioGfa ---- *)
  fun testBioGfa () =
    let
      val gfa10 =
        "H\tVN:Z:1.0\n" ^
        "S\ts1\tAAACCC\tLN:i:6\n" ^
        "S\ts2\tCCCGGG\tLN:i:6\n" ^
        "S\ts3\tTTTTAA\tLN:i:6\n" ^
        "L\ts1\t+\ts2\t+\t3M\n" ^
        "L\ts2\t+\ts3\t-\t2M\n" ^
        "P\tp1\ts1+,s2+,s3-\t3M,2M\n"
      val g10 = BioGfa.parse BioGfa.defaultReadConfig gfa10
      val () = BioGfa.validate g10
      val g10Round = BioGfa.parse BioGfa.defaultReadConfig (BioGfa.format g10)
      (* s1+ = AAACCC; s2+ overlap 3M -> GGG; s3- = TTAAAA overlap 2M -> TTAAAA after skipping 2 -> AAAA?
         Wait: s3- = RC(TTTTAA) = TTAAAA. Wait: overlap 2M with s2+ ("GGG") vs "TT" won't matter to length: 6 + (6-3) + (6-2) = 13 bases *)
      val pathSeq = BioGfa.reconstructPath (g10, Vector.sub (#paths g10, 0))

      val gfa11 =
        "H\tVN:Z:1.1\n" ^
        "S\ts1\tAAA\n" ^
        "S\ts2\tTTT\n" ^
        "L\ts1\t+\ts2\t+\t0M\n" ^
        "W\thg001\t1\tchr1\t0\t6\t>s1>s2\n"
      val g11 = BioGfa.parse BioGfa.defaultReadConfig gfa11
      val () = BioGfa.validate g11
      val g11Round = BioGfa.parse BioGfa.defaultReadConfig (BioGfa.format g11)
      val walkSeq = BioGfa.reconstructWalk (g11, Vector.sub (#walks g11, 0))

      val gfa20 =
        "H\tVN:Z:2.0\n" ^
        "S\ts1\t6\tAAACCC\n" ^
        "S\ts2\t6\tCCCGGG\n" ^
        "E\te1\ts1+\ts2+\t3\t6$\t0\t3\t3M\n" ^
        "G\tg1\ts1+\ts2+\t10\t*\n"
      val g20 = BioGfa.parse BioGfa.defaultReadConfig gfa20
      val () = BioGfa.validate g20
      val g20Round = BioGfa.parse BioGfa.defaultReadConfig (BioGfa.format g20)

      val badGfa = "H\tVN:Z:1.0\nS\ts1\tACGT\nL\ts1\t+\tmissing\t+\t1M\n"
      val gBad = BioGfa.parse BioGfa.defaultReadConfig badGfa
    in
      check ("BioGfa 1.0 parse/format/validate/reconstructPath",
             #version g10Round = BioGfa.Gfa1_0
             andalso Vector.length (#segments g10Round) = 3
             andalso BioSeq.toString pathSeq = "AAACCCGGGAAAA");
      check ("BioGfa 1.1 parse/format/validate/reconstructWalk",
             #version g11Round = BioGfa.Gfa1_1
             andalso Vector.length (#walks g11Round) = 1
             andalso BioSeq.toString walkSeq = "AAATTT");
      check ("BioGfa 2.0 parse/format/validate",
             #version g20Round = BioGfa.Gfa2_0
             andalso Vector.length (#edges2 g20Round) = 1
             andalso Vector.length (#gaps2 g20Round) = 1);
      Expect.raises ("BioGfa.validate rejects dangling segment",
        isBioErrorKind BioError.Format,
        fn () => BioGfa.validate gBad)
    end

  (* ---- 5. BioPileup ---- *)
  fun testBioPileup () =
    let
      val faText = ">chr1\nACGTACGTAC\n"
      val faIdx = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes faText))
      val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes (Byte.stringToBytes faText),
        fai = #fai faIdx,
        gzi = #gzi faIdx
      }
      val hdr : BioSam.header = {
        version = "1.6",
        sortOrder = BioSam.SortCoordinate,
        groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = i64 "10", md5 = NONE, uri = NONE, extra = []}],
        readGroups = [],
        programs = [],
        comments = []
      }
      (* 4 reads covering chr1:0..6; position 2 (G) has A/A/A/G variant + read1 has 1I insertion after pos 1 *)
      fun mkRead (qn, pos0, cigStr, seqStr, rev) : BioSam.record = {
        qname = qn,
        flag = if rev then BioSam.flagReverse else 0w0,
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 pos0)),
        mapq = SOME 60,
        cigar = BioSam.parseCigar cigStr,
        mateRefId = NONE, matePos = NONE, tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna seqStr),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 (String.implode (List.tabulate (String.size seqStr, fn _ => #"I")))),
        aux = []
      }
      val reads = [
        mkRead ("r1", "0", "2M1I3M", "ACTAAC", false),
        mkRead ("r2", "0", "6M", "ACATAC", false),
        mkRead ("r3", "0", "6M", "ACATAC", true),
        mkRead ("r4", "0", "2M1D3M", "ACTAC", false)
      ]
      fun streamFrom xs () =
        let val r = ref xs in
          fn () => case !r of [] => NONE | x :: rest => (r := rest; SOME x)
        end
      val cfg : BioPileup.config = {
        minMapq = 0, minBaseQual = 13,
        excludeFlags = #excludeFlags BioPileup.defaultConfig,
        maxDepth = 100, skipZeroDepth = true,
        reference = SOME (BioFasta.toRefSource fasta)
      }
      val eng1 = BioPileup.openEngine cfg {header = hdr, nextRecord = streamFrom reads ()}
      fun collectCols acc =
        case BioPileup.nextColumn eng1 of
          NONE => List.rev acc
        | SOME c => collectCols (c :: acc)
      val cols = collectCols []

      val col1 = List.nth (cols, 1) (* pos 1: read1 has indelAfter = SOME "+T" *)
      val col2 = List.nth (cols, 2) (* pos 2: ref G, calls A, A, A, deletion * *)
      val lc = BioPileup.callLocus {priorHet = 0.001} col2
      val vcfHdr : BioVcf.header = {
        fileFormat = "VCFv4.3",
        contigs = Vector.fromList [{id = "chr1", length = SOME (i64 "10"), extra = []}],
        filters = [], infos = [], formats = [], alts = [], otherMeta = [],
        samples = Vector.fromList ["S1"]
      }
      val vcfRec = BioPileup.locusCallToVcf (vcfHdr, "S1", lc)

      val eng2 = BioPileup.openEngine cfg {header = hdr, nextRecord = streamFrom reads ()}
      val depthSum = BioPileup.summarizeDepth {thresholds = [1, 3, 5]} (eng2, mkReg ("chr1", "0", "10", BioCoord.Unstranded))

      (* Audit regressions: GQ delta on unnormalized PL, invalid CIGAR op <= 0, huge indel lookahead OOM bomb *)
      val shiftedCall : BioPileup.locus_call = {
        chrom = "chr1",
        pos = BioCoord.posFromZero (i64 "2"),
        refBase = #"G",
        altBases = [#"A"],
        depth = 4,
        consensusBase = #"G",
        phredLikelihoods = [10, 25, 80],
        qualPhred = 15.0
      }
      val shiftedVcf = BioPileup.locusCallToVcf (vcfHdr, "S1", shiftedCall)
      val shiftedGq =
        case List.find (fn (k, _) => k = "GQ") (Vector.sub (#samples shiftedVcf, 0)) of
          SOME (_, BioPopGen.ValInts [SOME g]) => g
        | _ => ~1
      val badZeroCigarRead : BioSam.record = {
        qname = "badZero", flag = 0w0, refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "0")), mapq = SOME 60,
        cigar = [BioAlign.Match 0],
        mateRefId = NONE, matePos = NONE, tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna ""),
        qual = NONE, aux = []
      }
      val bombIndelRead : BioSam.record = {
        qname = "bombDel", flag = 0w0, refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "0")), mapq = SOME 60,
        cigar = [BioAlign.Match 1, BioAlign.Del 500000000],
        mateRefId = NONE, matePos = NONE, tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "A"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "I"),
        aux = []
      }
      val cfgNoRef : BioPileup.config = {
        minMapq = 0, minBaseQual = 13,
        excludeFlags = #excludeFlags BioPileup.defaultConfig,
        maxDepth = 100, skipZeroDepth = true,
        reference = NONE
      }
      val () = BioFasta.closeIndexed fasta
    in
      check ("BioPileup column count and indelAfter",
             List.length cols = 6
             andalso (#indelAfter (Vector.sub (#calls col1, 0)) = SOME "+T"));
      check ("BioPileup diploid PL calling & locusCallToVcf",
             #depth col2 = 4
             andalso #consensusBase lc = #"A"
             andalso #refAllele vcfRec = "G"
             andalso shiftedGq = 15);
      check ("BioPileup summarizeDepth",
             #coveredBases depthSum = i64 "6"
             andalso #maxDepth depthSum = 4);
      Expect.raises ("BioPileup rejects zero-length CIGAR op",
        isBioErrorKind BioError.Format,
        fn () => BioPileup.nextColumn (BioPileup.openEngine cfgNoRef {
          header = hdr, nextRecord = streamFrom [badZeroCigarRead] ()
        }));
      Expect.raises ("BioPileup rejects huge untrusted deletion lookahead before allocation",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioPileup.nextColumn (BioPileup.openEngine cfgNoRef {
          header = hdr, nextRecord = streamFrom [bombIndelRead] ()
        }))
    end

  (* ---- 6. BioPopGen ---- *)
  fun testBioPopGen () =
    let
      (* HWE exact KATs + N = 10^6 *)
      val pPerf = BioPopGen.hweExact {homRef = 25, het = 50, homAlt = 25}
      val pExtreme = BioPopGen.hweExact {homRef = 100, het = 0, homAlt = 100}
      val pMillion = BioPopGen.hweExact {homRef = 250000, het = 500000, homAlt = 250000}

      val hdr = BioVcf.parseHeader BioVcf.defaultReadConfig
        "##fileformat=VCFv4.3\n##contig=<ID=chr1,length=1000>\n##FORMAT=<ID=GT,Number=1,Type=String,Description=\"GT\">\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tS1\tS2\tS3\tS4\tS5\tS6\n"
      val vcfBody =
        "chr1\t10\trs1\tA\tG\t50\tPASS\t.\tGT\t0/0\t0/1\t0/1\t1/1\t1/1\t1/1\n" ^
        "chr1\t20\trs2\tC\tT\t50\tPASS\t.\tGT\t0/0\t0/0\t0/1\t1/1\t1/1\t1/1\n" ^
        "chr1\t30\trs3\tG\tA\t50\tPASS\t.\tGT\t0/0\t0/0\t0/0\t1/1\t1/1\t1/1\n"
      val vr = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes (BioVcf.formatHeader hdr ^ vcfBody)))
      fun readV acc =
        case BioVcf.nextRecord vr of
          NONE => (BioVcf.closeReader vr; List.rev acc)
        | SOME r => readV (r :: acc)
      val recs = readV []

      val ss = BioPopGen.siteStats (hd recs)
      val divStats = BioPopGen.diversity {region = mkReg ("chr1", "0", "100", BioCoord.Unstranded), records = recs}
      val winDiv = BioPopGen.slidingWindowDiversity {
        windowSize = i64 "50", stepSize = i64 "50", chromSizes = [("chr1", i64 "100")]
      } recs
      val fstRes = BioPopGen.fst {pop1Samples = [0, 1, 2], pop2Samples = [3, 4, 5]} recs
      val ldRes = BioPopGen.linkageDisequilibrium (List.nth (recs, 0), List.nth (recs, 2))
      val gwasQ = BioPopGen.gwasQuantitative {
        phenotypes = Vector.fromList [SOME 0.0, SOME 0.5, SOME 1.0, SOME 2.0, SOME 2.5, SOME 3.0],
        minMaf = 0.05
      } recs
      val gwasCC = BioPopGen.gwasCaseControl {
        cases = Vector.fromList [SOME false, SOME false, SOME false, SOME true, SOME true, SOME true],
        minMaf = 0.05
      } recs
      val lam = BioPopGen.genomicInflationLambda (Vector.fromList [0.5, 0.5, 0.5, 0.1])
      val lam15 = BioPopGen.genomicInflationLambda (Vector.fromList [1.0E~15])
      val lam20 = BioPopGen.genomicInflationLambda (Vector.fromList [1.0E~20])
      val lam50 = BioPopGen.genomicInflationLambda (Vector.fromList [1.0E~50])
    in
      check ("BioPopGen hweExact KATs and N=10^6 without overflow",
             approxTol 1.0E~6 (pPerf, 1.0)
             andalso pExtreme < 1.0E~20
             andalso pMillion > 0.99 andalso pMillion <= 1.0);
      check ("BioPopGen siteStats, diversity, slidingWindowDiversity, fst, LD",
             #calledSamples ss = 6
             andalso #segregatingSites divStats = 3
             andalso #pi divStats > 0.0
             andalso #wattersonTheta divStats > 0.0
             andalso Option.isSome (#tajimasD divStats)
             andalso List.length winDiv = 2
             andalso #weirCockerham fstRes > 0.2
             andalso #hudson fstRes > 0.2
             andalso (case ldRes of SOME l => #rSquared l > 0.3 | NONE => false));
      check ("BioPopGen GWAS quantitative, case-control, and extreme-p lambda_GC",
             List.length gwasQ = 3
             andalso #beta (List.nth (gwasQ, 2)) > 0.5
             andalso List.length gwasCC = 3
             andalso #pValue (List.nth (gwasCC, 2)) < 0.05
             andalso lam >= 0.0
             andalso approxTol 1.0E~9 (lam15, 141.625203535724)
             andalso approxTol 1.0E~9 (lam20, 191.591020189652)
             andalso approxTol 1.0E~9 (lam50, 493.222210655622))
    end

  (* ---- 7. Slice B Audit Regressions (BioSam, BioBam, BioVcf, BioBcf, BioBigWig) ---- *)
  fun testSliceBAuditRegressions () =
    let
      (* 7a. BioSam strict float/header/field/aux/writer validation *)
      val samSciText =
        "@HD\tVN:1.6\n" ^
        "@SQ\tSN:chr1\tLN:1000\n" ^
        "r1\t0\tchr1\t10\t60\t4M\t*\t0\t0\tACGT\tIIII\tXF:f:1.e5\tXG:f:1.\tXH:f:.5\tXA:B:f,1.e2,2.5e-1\n"
      val srSci = BioSam.openReader BioSam.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes samSciText))
      val rSci = valOf (BioSam.nextRecord srSci)
      val () = BioSam.closeReader srSci

      val xfVal =
        case BioSam.findAux (rSci, "XF") of SOME (BioSam.AuxFloat x) => x | _ => ~1.0
      val xgVal =
        case BioSam.findAux (rSci, "XG") of SOME (BioSam.AuxFloat x) => x | _ => ~1.0
      val xhVal =
        case BioSam.findAux (rSci, "XH") of SOME (BioSam.AuxFloat x) => x | _ => ~1.0
      val xaVals =
        case BioSam.findAux (rSci, "XA") of
          SOME (BioSam.AuxArray (BioSam.ArrF32 v)) =>
            Vector.length v = 2 andalso approx (Vector.sub (v, 0), 100.0) andalso approx (Vector.sub (v, 1), 0.25)
        | _ => false

      fun parseSamOne txt =
        let
          val r = BioSam.openReader BioSam.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes txt))
          val res = BioSam.nextRecord r
          val () = BioSam.closeReader r
        in
          res
        end

      val baseSamHdr = "@HD\tVN:1.6\n@SQ\tSN:chr1\tLN:1000\n"
      val hdrObj = BioSam.parseHeader BioSam.defaultReadConfig baseSamHdr

      val () = Expect.raises ("BioSam rejects trailing junk in f: tag",
        isBioErrorKind BioError.Format,
        fn () => parseSamOne (baseSamHdr ^ "r1\t0\tchr1\t10\t60\t4M\t*\t0\t0\tACGT\tIIII\tXF:f:1.2.3\n"))
      val () = Expect.raises ("BioSam rejects misplaced @HD after @SQ",
        isBioErrorKind BioError.Format,
        fn () => BioSam.parseHeader BioSam.defaultReadConfig "@SQ\tSN:chr1\tLN:1000\n@HD\tVN:1.6\n")
      val () = Expect.raises ("BioSam rejects QNAME containing @",
        isBioErrorKind BioError.Format,
        fn () => parseSamOne (baseSamHdr ^ "@bad\t0\tchr1\t10\t60\t4M\t*\t0\t0\tACGT\tIIII\n"))
      val () = Expect.raises ("BioSam rejects RNEXT='=' when RNAME='*'",
        isBioErrorKind BioError.Format,
        fn () => parseSamOne (baseSamHdr ^ "r1\t4\t*\t0\t0\t*\t=\t0\t0\tACGT\tIIII\n"))
      val () = Expect.raises ("BioSam rejects QUAL without SEQ",
        isBioErrorKind BioError.Format,
        fn () => parseSamOne (baseSamHdr ^ "r1\t4\t*\t0\t0\t*\t*\t0\t0\t*\tIIII\n"))
      val () = Expect.raises ("BioSam rejects duplicate aux tag in Strict mode",
        isBioErrorKind BioError.Format,
        fn () => parseSamOne (baseSamHdr ^ "r1\t0\tchr1\t10\t60\t4M\t*\t0\t0\tACGT\tIIII\tNM:i:1\tNM:i:2\n"))
      val () = Expect.raises ("BioSam.writeRecord rejects empty qname",
        isBioErrorKind BioError.Format,
        fn () =>
          let
            val (sk, _) = ByteSink.toBytes ()
            val w = BioSam.openWriter (hdrObj, sk)
          in
            BioSam.writeRecord (w, {
              qname = "", flag = BioSam.flagUnmapped, refId = NONE, pos = NONE,
              mapq = NONE, cigar = [], mateRefId = NONE, matePos = NONE, tlen = i64 "0",
              seq = NONE, qual = NONE, aux = []
            })
          end)
      val () = Expect.raises ("BioSam.writeRecord rejects mapq=255",
        isBioErrorKind BioError.Format,
        fn () =>
          let
            val (sk, _) = ByteSink.toBytes ()
            val w = BioSam.openWriter (hdrObj, sk)
          in
            BioSam.writeRecord (w, {
              qname = "r1", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "0")),
              mapq = SOME 255, cigar = [BioSam.Match 4], mateRefId = NONE, matePos = NONE, tlen = i64 "0",
              seq = SOME (BioSeq.fromString BioSeq.Dna "ACGT"), qual = NONE, aux = []
            })
          end)

      (* 7b. BioBam: long CIGAR with dummy 0S (lSeq=0) & flagstat properlyPaired with mateUnmapped & ArrI8 bounds *)
      val bigHdr = BioSam.parseHeader BioSam.defaultReadConfig "@HD\tVN:1.6\tSO:coordinate\n@SQ\tSN:chr1\tLN:200000\n"
      fun mkDels (0, acc) = acc
        | mkDels (n, acc) = mkDels (n - 1, BioSam.Del 1 :: acc)
      val longDelCigar = mkDels (66000, [])
      val longDelRec : BioSam.record = {
        qname = "longDelNoSeq",
        flag = 0w0,
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "5")),
        mapq = SOME 60,
        cigar = longDelCigar,
        mateRefId = NONE, matePos = NONE, tlen = i64 "0",
        seq = NONE, qual = NONE, aux = []
      }
      val (ldSink, getLdBam) = ByteSink.toBytes ()
      val ldw = BioBam.openWriter BioBam.defaultWriteConfig (bigHdr, ldSink)
      val () = BioBam.writeRecord (ldw, longDelRec)
      val _ = BioBam.finishWriter ldw
      val ldr = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes (getLdBam ()))
      val ldBack = valOf (BioBam.nextRecord ldr)
      val () = BioBam.closeReader ldr

      (* flagstat properlyPaired must require mate mapped *)
      val singletonProper : BioSam.record = {
        qname = "badPair",
        flag = Word16.orb (BioSam.flagPaired,
                 Word16.orb (BioSam.flagProperPair, BioSam.flagMateUnmapped)),
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "10")),
        mapq = SOME 60,
        cigar = [BioSam.Match 4],
        mateRefId = NONE, matePos = NONE, tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACGT"),
        qual = NONE, aux = []
      }
      val (fsSink, getFsBam) = ByteSink.toBytes ()
      val fsw = BioBam.openWriter BioBam.defaultWriteConfig (hdrObj, fsSink)
      val () = BioBam.writeRecord (fsw, singletonProper)
      val _ = BioBam.finishWriter fsw
      val fsr = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes (getFsBam ()))
      val fsSingle = BioBam.computeFlagstat fsr
      val () = BioBam.closeReader fsr

      val () = Expect.raises ("BioBam.writeRecord rejects out-of-range ArrI8",
        isBioErrorKind BioError.Format,
        fn () =>
          let
            val (sk, _) = ByteSink.toBytes ()
            val w = BioBam.openWriter BioBam.defaultWriteConfig (hdrObj, sk)
          in
            BioBam.writeRecord (w, {
              qname = "r1", flag = BioSam.flagUnmapped, refId = NONE, pos = NONE,
              mapq = NONE, cigar = [], mateRefId = NONE, matePos = NONE, tlen = i64 "0",
              seq = NONE, qual = NONE,
              aux = [("XA", BioSam.AuxArray (BioSam.ArrI8 (Vector.fromList [200])))]
            })
          end)

      (* 7c. BioVcf: scientific float "1.e5", ValChars with '"' and '\\', FORMAT Flag rejection *)
      val vcfRegText =
        "##fileformat=VCFv4.3\n" ^
        "##contig=<ID=chr1,length=100000>\n" ^
        "##FILTER=<ID=PASS,Description=\"Pass\">\n" ^
        "##INFO=<ID=AF,Number=1,Type=Float,Description=\"AF\">\n" ^
        "##INFO=<ID=CH,Number=2,Type=Character,Description=\"Chars\">\n" ^
        "##FORMAT=<ID=GT,Number=1,Type=String,Description=\"GT\">\n" ^
        "##FORMAT=<ID=FC,Number=1,Type=Character,Description=\"FmtChar\">\n" ^
        "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tS1\tS2\n" ^
        "chr1\t10\t.\tA\tG\t1.e5\tPASS\tAF=1.e-2;CH=\",\\\tGT:FC\t.:\\\t0/1:\"\n"
      val vrReg = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes vcfRegText))
      val vcfRegHdr = BioVcf.headerOf vrReg
      val vReg = valOf (BioVcf.nextRecord vrReg)
      val () = BioVcf.closeReader vrReg

      val (vwSink, getVcfRound) = ByteSink.toBytes ()
      val vw = BioVcf.openWriter (vcfRegHdr, vwSink)
      val () = BioVcf.writeRecord (vw, vReg)
      val () = BioVcf.closeWriter vw
      val vrReg2 = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (getVcfRound ()))
      val vReg2 = valOf (BioVcf.nextRecord vrReg2)
      val () = BioVcf.closeReader vrReg2

      val vcfQualOk =
        case #qual vReg2 of SOME q => approx (q, 100000.0) | NONE => false
      val vcfAfOk =
        case BioVcf.findInfo (vReg2, "AF") of
          SOME (BioVcf.ValFloats [SOME x]) => approx (x, 0.01)
        | _ => false
      val vcfCharsOk =
        case BioVcf.findInfo (vReg2, "CH") of
          SOME (BioVcf.ValChars [SOME #"\"", SOME #"\\"]) => true
        | _ => false
      val vcfFmtCharsOk =
        (case BioVcf.findSampleFormat (vReg2, 0, "FC") of SOME (BioVcf.ValChars [SOME #"\\"]) => true | _ => false)
        andalso
        (case BioVcf.findSampleFormat (vReg2, 1, "FC") of SOME (BioVcf.ValChars [SOME #"\""]) => true | _ => false)

      val () = Expect.raises ("BioVcf rejects trailing junk in QUAL float",
        isBioErrorKind BioError.Format,
        fn () =>
          let
            val bad =
              "##fileformat=VCFv4.3\n##contig=<ID=chr1,length=100>\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n" ^
              "chr1\t10\t.\tA\tG\t1.2.3\tPASS\t.\n"
            val r = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes bad))
          in
            ignore (BioVcf.nextRecord r); BioVcf.closeReader r
          end)
      val () = Expect.raises ("BioVcf rejects Type=Flag in FORMAT",
        isBioErrorKind BioError.Format,
        fn () => BioVcf.parseHeader BioVcf.defaultReadConfig
          "##fileformat=VCFv4.3\n##FORMAT=<ID=FL,Number=0,Type=Flag,Description=\"bad\">\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n")
      val () = Expect.raises ("BioVcf rejects INFO Type=Flag with Number<>0",
        isBioErrorKind BioError.Format,
        fn () => BioVcf.parseHeader BioVcf.defaultReadConfig
          "##fileformat=VCFv4.3\n##INFO=<ID=FL,Number=1,Type=Flag,Description=\"bad\">\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n")

      (* 7d. BioBcf: BCF 2.1 magic, mixed-ploidy missing GT, CHAR 0x07 missing, INT32 sentinel rejection, CSI spanning-tile query *)
      val bcfHdrText =
        "##fileformat=VCFv4.3\n" ^
        "##contig=<ID=chr1,length=100000>\n" ^
        "##contig=<ID=chr2,length=50000,IDX=5>\n" ^
        "##FILTER=<ID=PASS,Description=\"Pass\">\n" ^
        "##INFO=<ID=END,Number=1,Type=Integer,Description=\"End\">\n" ^
        "##INFO=<ID=CI,Number=1,Type=Integer,Description=\"Int\">\n" ^
        "##INFO=<ID=CH,Number=2,Type=Character,Description=\"Chars\">\n" ^
        "##FORMAT=<ID=GT,Number=1,Type=String,Description=\"GT\">\n" ^
        "##FORMAT=<ID=FC,Number=1,Type=Character,Description=\"FmtChar\">\n" ^
        "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tS1\tS2\n"
      val bcfHdr = BioVcf.parseHeader BioVcf.defaultReadConfig bcfHdrText
      val spanDel : BioVcf.record = {
        chrom = "chr1",
        pos = BioCoord.posFromZero (i64 "16000"),
        ids = [],
        refAllele = "A",
        altAlleles = [BioVcf.AltSymbolic "DEL"],
        qual = SOME 40.0,
        filters = ["PASS"],
        info = [
          ("END", BioVcf.ValInts [SOME 17000]),
          ("CH", BioVcf.ValChars [NONE, SOME #"\""])
        ],
        formatKeys = ["GT", "FC"],
        samples = Vector.fromList [
          [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype ".")),
           ("FC", BioVcf.ValChars [NONE])],
          [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype "0/1")),
           ("FC", BioVcf.ValChars [SOME #"\\"])]
        ]
      }
      val tile1Snv : BioVcf.record = {
        chrom = "chr1",
        pos = BioCoord.posFromZero (i64 "17500"),
        ids = [],
        refAllele = "C",
        altAlleles = [BioVcf.AltBases "T"],
        qual = SOME 50.0,
        filters = ["PASS"],
        info = [],
        formatKeys = ["GT", "FC"],
        samples = Vector.fromList [
          [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype "./.")),
           ("FC", BioVcf.ValChars [SOME #"x"])],
          [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype "./1")),
           ("FC", BioVcf.ValChars [NONE])]
        ]
      }
      val idx5Snv : BioVcf.record = {
        chrom = "chr2",
        pos = BioCoord.posFromZero (i64 "500"),
        ids = [],
        refAllele = "G",
        altAlleles = [BioVcf.AltBases "A"],
        qual = SOME 60.0,
        filters = ["PASS"],
        info = [],
        formatKeys = ["GT", "FC"],
        samples = Vector.fromList [
          [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype "0")),
           ("FC", BioVcf.ValChars [SOME #"a"])],
          [("GT", BioVcf.ValGenotype (BioVcf.parseGenotype "1")),
           ("FC", BioVcf.ValChars [SOME #"b"])]
        ]
      }
      val (bcfSink, getBcfBytes) = ByteSink.toBytes ()
      val bcfw = BioBcf.openWriter {level = Deflate.Default, buildCsi = SOME {minShift = 14, depth = 5}} (bcfHdr, bcfSink)
      val () = List.app (fn r => BioBcf.writeRecord (bcfw, r)) [spanDel, tile1Snv, idx5Snv]
      val bcfCsi = valOf (BioBcf.finishWriter bcfw)
      val bcfBytes = getBcfBytes ()

      val bcfr = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfBytes)
      val bRec1 = valOf (BioBcf.nextRecord bcfr)
      val bRec2 = valOf (BioBcf.nextRecord bcfr)
      val bRec3 = valOf (BioBcf.nextRecord bcfr)
      (* Query tile 1 [16400, 16500): must return spanDel which started in tile 0 and crosses 16384! *)
      val spanHits = BioBcf.queryRegion (bcfr, bcfCsi, mkReg ("chr1", "16400", "16500", BioCoord.Unstranded))
      val () = BioBcf.closeReader bcfr

      (* Also verify buildCsi produces the same spanning-tile hit *)
      val bcfCsiScan = BioBcf.buildCsi BioBcf.defaultReadConfig {minShift = 14, depth = 5} (ByteSource.fromBytes bcfBytes)
      val bcfrScan = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfBytes)
      val spanHitsScan = BioBcf.queryRegion (bcfrScan, bcfCsiScan, mkReg ("chr1", "16400", "16500", BioCoord.Unstranded))
      val () = BioBcf.closeReader bcfrScan

      (* Patch BCF 2.2 magic to BCF 2.1 (byte 4 = 0w1) and verify BioBcf.openReader accepts it *)
      val rawBcf22 = BioBgzf.decompress BioLimits.defaultLimits bcfBytes
      val rawBcf21 = Word8Vector.tabulate (Word8Vector.length rawBcf22, fn i =>
        if i = 4 then 0w1 else Word8Vector.sub (rawBcf22, i))
      val bcf21Bytes = BioBgzf.compress Deflate.Default rawBcf21
      val bcfr21 = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcf21Bytes)
      val b21First = valOf (BioBcf.nextRecord bcfr21)
      val () = BioBcf.closeReader bcfr21

      (* Verify BCF writer rejects reserved BCF2 INT32 sentinel values (e.g. ~2147483647) *)
      val sentinelLimInf = IntInf.+ (IntInf.fromLarge (Int32.toLarge (valOf Int32.minInt)), IntInf.fromInt 8)
      val sentinelInt = IntInf.toInt (IntInf.+ (IntInf.fromLarge (Int32.toLarge (valOf Int32.minInt)), IntInf.fromInt 1))
        handle Overflow => ~1073741823
      val () =
        if IntInf.< (IntInf.fromInt sentinelInt, sentinelLimInf) then
          Expect.raises ("BioBcf.writeRecord rejects reserved INT32 sentinel",
            (fn BioError.BioError info =>
                  #kind info = BioError.Coordinate andalso #code info = "BCF_INT32_RANGE"
              | _ => false),
            fn () =>
              let
                val (sk, _) = ByteSink.toBytes ()
                val w = BioBcf.openWriter BioBcf.defaultWriteConfig (bcfHdr, sk)
              in
                BioBcf.writeRecord (w, {
                  chrom = "chr1", pos = BioCoord.posFromZero (i64 "10"), ids = [],
                  refAllele = "A", altAlleles = [BioVcf.AltBases "G"], qual = NONE,
                  filters = ["PASS"], info = [("CI", BioVcf.ValInts [SOME sentinelInt])],
                  formatKeys = [], samples = Vector.fromList [[], []]
                })
              end)
        else ()

      val bcfGtOk =
        (case BioVcf.findSampleFormat (bRec1, 0, "GT") of
           SOME (BioVcf.ValGenotype g) => BioVcf.formatGenotype g = "." | _ => false)
        andalso
        (case BioVcf.findSampleFormat (bRec1, 1, "GT") of
           SOME (BioVcf.ValGenotype g) => BioVcf.formatGenotype g = "0/1" | _ => false)
        andalso
        (case BioVcf.findSampleFormat (bRec2, 0, "GT") of
           SOME (BioVcf.ValGenotype g) => BioVcf.formatGenotype g = "./." | _ => false)
        andalso
        (case BioVcf.findSampleFormat (bRec2, 1, "GT") of
           SOME (BioVcf.ValGenotype g) => BioVcf.formatGenotype g = "./1" | _ => false)
      val bcfCharOk =
        (case BioVcf.findInfo (bRec1, "CH") of
           SOME (BioVcf.ValChars [NONE, SOME #"\""]) => true | _ => false)
        andalso
        (case BioVcf.findSampleFormat (bRec1, 0, "FC") of
           SOME (BioVcf.ValChars [NONE]) => true | _ => false)
        andalso
        (case BioVcf.findSampleFormat (bRec1, 1, "FC") of
           SOME (BioVcf.ValChars [SOME #"\\"]) => true | _ => false)

      (* 7e. BioBigWig: uncompressBufSize bomb, U16 blockSize/itemsPerSlot overflow, NUL rejection *)
      val (bwSink, getBwBytes) = ByteSink.toBytes ()
      val bwCfg = BioBigWig.defaultWriteConfig [("chr1", i64 "1000")]
      val () = BioBigWig.writeBigWig bwCfg ([{region = mkReg ("chr1", "0", "10", BioCoord.Unstranded), value = 1.5}], bwSink)
      val bwValid = getBwBytes ()
      (* Patch uncompressBufSize at offset 52 (4 bytes LE) to 500,000,000 *)
      val bwBomb = Word8Vector.tabulate (Word8Vector.length bwValid, fn i =>
        if i = 52 then 0wx00
        else if i = 53 then 0wx65
        else if i = 54 then 0wxCD
        else if i = 55 then 0wx1D
        else Word8Vector.sub (bwValid, i))
      val tightRecLim : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = SOME (IntInf.fromInt 4096),
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
      val () = Expect.raises ("BioBigWig.openReader rejects uncompressBufSize bomb",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioBigWig.openReader tightRecLim (ByteSource.fromBytes bwBomb))
      val () = Expect.raises ("BioBigWig.writeBigWig rejects blockSize > 65535",
        isBioErrorKind BioError.InvalidArgument,
        fn () =>
          let
            val (sk, _) = ByteSink.toBytes ()
            val badCfg : BioBigWig.write_config = {
              chromSizes = [("chr1", i64 "1000")],
              blockSize = 70000, itemsPerSlot = 1024, zoomLevels = [],
              compress = true, autoSql = NONE
            }
          in
            BioBigWig.writeBigWig badCfg ([], sk)
          end)
      val () = Expect.raises ("BioBigWig.writeBigBed rejects embedded NUL in rest",
        isBioErrorKind BioError.InvalidArgument,
        fn () =>
          let
            val (sk, _) = ByteSink.toBytes ()
          in
            BioBigWig.writeBigBed bwCfg {
              definedFieldCount = 4, fieldCount = 4,
              records = [{region = mkReg ("chr1", "0", "10", BioCoord.Unstranded), rest = "bad\000name"}],
              sink = sk
            }
          end)
    in
      check ("BioSam scientific floats 1.e5, 1., .5 and B:f array parse accurately",
             approx (xfVal, 100000.0) andalso approx (xgVal, 1.0) andalso approx (xhVal, 0.5) andalso xaVals);
      check ("BioBam long CIGAR with 0S dummy op (lSeq=0) and flagstat properlyPaired parity",
             List.length (#cigar ldBack) = 66000
             andalso BioSam.cigarRefLength (#cigar ldBack) = i64 "66000"
             andalso #properlyPaired fsSingle = IntInf.fromInt 0
             andalso #singletons fsSingle = IntInf.fromInt 1);
      check ("BioVcf scientific floats and ValChars quote/backslash roundtrip",
             vcfQualOk andalso vcfAfOk andalso vcfCharsOk andalso vcfFmtCharsOk);
      check ("BioBcf BCF 2.1 magic, explicit IDX, mixed-ploidy missing GT, 0x07 CHAR, and CSI spanning-tile query",
             #chrom bRec3 = "chr2"
             andalso bcfGtOk andalso bcfCharOk
             andalso #chrom b21First = "chr1"
             andalso List.length spanHits = 1
             andalso BioCoord.posToZero (#pos (hd spanHits)) = i64 "16000"
             andalso List.length spanHitsScan = 1
             andalso BioCoord.posToZero (#pos (hd spanHitsScan)) = i64 "16000")
    end

  val tests =
    Test.describe "bio/hts_variants"
      [Test.it "BioSam-and-BioBam" testBioSamBam,
       Test.it "BioVcf-and-BioBcf" testBioVcfBcf,
       Test.it "BioPaf" testBioPaf,
       Test.it "BioGfa" testBioGfa,
       Test.it "BioPileup" testBioPileup,
       Test.it "BioPopGen" testBioPopGen,
       Test.it "SliceB-audit-regressions" testSliceBAuditRegressions]
end

structure BioHtsVariantsMain = Main (struct val name = "bio/hts_variants" val tests = BioHtsVariantsTests.tests end)
val () = BioHtsVariantsMain.main ()
