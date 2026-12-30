(* libraries: test/unit binary compress io pretty json bio bio/io *)
(* Unit tests for BioInterval, BioBed, BioGff, BioBigWig, and BioGenBank. *)
structure BioIntervalsFormatsTests =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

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

  (* Build a single-block BGZF buffer + Tabix index for line records *)
  fun buildBgzipAndTabix {zeroBasedHalfOpen : bool, format : BioIndex.tbi_format,
                          seqCol : int, begCol : int, endCol : int, metaChar : char,
                          chromNames : string list,
                          lines : (string * int * BioCoord.span) list}
      : Word8Vector.vector * BioIndex.tbi =
    let
      val (sink, getBytes) = ByteSink.toBytes ()
      val bw = BioBgzf.openWriter {level = Deflate.Default, buildGzi = false} sink
      val chromIdxList = ListPair.zip (chromNames, List.tabulate (List.length chromNames, fn i => i))
      val refBins : (int * BioIndex.bin list * BioBgzf.voffset list) list ref =
        ref (List.map (fn (_, idx) => (idx, [], [])) chromIdxList)
      fun findChromIdx name =
        case List.find (fn (n, _) => n = name) chromIdxList of
          SOME (_, i) => i
        | NONE => raise Fail ("unknown chrom " ^ name)
      val chunksByRef : (int * Word32.word * BioIndex.chunk) list ref = ref []
      val () = List.app (fn (lineText, chromIdx, sp) =>
        let
          val sVo = BioBgzf.writerVoffset bw
          val () = BioBgzf.writeString (bw, lineText ^ "\n")
          val eVo = BioBgzf.writerVoffset bw
          val binId = BioIndex.reg2bin {minShift = 14, depth = 5} sp
        in
          chunksByRef := (chromIdx, binId, {start = sVo, stop = eVo}) :: !chunksByRef
        end) lines
      val _ = BioBgzf.finishWriter bw
      val bgBytes = getBytes ()
      fun groupBins (items : (Word32.word * BioIndex.chunk) list) : BioIndex.bin list =
        let
          fun insertChunk (bid, ch, []) = [(bid, [ch])]
            | insertChunk (bid, ch, (b, cs) :: rest) =
                if b = bid then (b, cs @ [ch]) :: rest
                else (b, cs) :: insertChunk (bid, ch, rest)
          val grouped = List.foldl (fn ((bid, ch), acc) => insertChunk (bid, ch, acc)) [] items
        in
          List.map (fn (bid, cs) => {binId = bid, loffset = NONE, chunks = Vector.fromList cs}) grouped
        end
      val refs = Vector.tabulate (List.length chromNames, fn idx =>
        let
          val itemsForRef =
            List.map (fn (_, bid, ch) => (bid, ch))
              (List.filter (fn (ci, _, _) => ci = idx) (List.rev (!chunksByRef)))
          val binsForRef = groupBins itemsForRef
        in
          {bins = Vector.fromList binsForRef,
           linearOffsets = Vector.fromList [],
           meta = NONE}
        end)
      val tbi : BioIndex.tbi = {
        format = format,
        zeroBasedHalfOpen = zeroBasedHalfOpen,
        seqCol = seqCol,
        begCol = begCol,
        endCol = endCol,
        metaChar = metaChar,
        skipLines = 0,
        names = Vector.fromList chromNames,
        refs = refs,
        noCoordUnmapped = NONE
      }
    in
      (bgBytes, tbi)
    end

  (* ---- 1. BioInterval ---- *)
  fun testBioInterval () =
    let
      val e1 = {region = mkReg ("chr1", "10", "30", BioCoord.Plus), data = "a"}
      val e2 = {region = mkReg ("chr1", "25", "50", BioCoord.Minus), data = "b"}
      val e3 = {region = mkReg ("chr1", "40", "45", BioCoord.Plus), data = "c"}
      val e4 = {region = mkReg ("chr1", "100", "120", BioCoord.Plus), data = "d"}
      val e5 = {region = mkReg ("chr2", "10", "20", BioCoord.Plus), data = "e"}
      val entries = [e4, e2, e5, e1, e3]
      val idx = BioInterval.build entries

      val qReg = mkReg ("chr1", "20", "42", BioCoord.Plus)
      val qHitsUnstranded = BioInterval.query {strandAware = false} (idx, qReg)
      val qHitsStranded = BioInterval.query {strandAware = true} (idx, qReg)
      val bruteUnstranded =
        BioInterval.sort (List.filter (fn e => BioCoord.regionOverlaps {strandAware = false} (#region e, qReg)) entries)
      val bruteStranded =
        BioInterval.sort (List.filter (fn e => BioCoord.regionOverlaps {strandAware = true} (#region e, qReg)) entries)

      val nearHit = BioInterval.nearest {strandAware = false} (idx, mkReg ("chr1", "70", "80", BioCoord.Plus))
      val regsA = [mkReg ("chr1", "10", "30", BioCoord.Plus), mkReg ("chr1", "35", "50", BioCoord.Minus)]
      val regsB = [mkReg ("chr1", "20", "40", BioCoord.Plus), mkReg ("chr1", "45", "60", BioCoord.Minus)]
      val merged0 = BioInterval.merge {maxDistance = i64 "0", strandAware = false} (List.map #region entries)
      val merged5 = BioInterval.merge {maxDistance = i64 "5", strandAware = false} regsA
      val clustered = BioInterval.cluster {maxDistance = i64 "5", strandAware = false} entries
      val inter = BioInterval.intersect {strandAware = false, minOverlapFracA = NONE, minOverlapFracB = NONE}
        (List.map (fn r => {region = r, data = ()}) regsA,
         List.map (fn r => {region = r, data = ()}) regsB)
      val subbed = BioInterval.subtract {strandAware = false} (regsA, regsB)
      val sizes : BioInterval.genome_sizes = [("chr1", i64 "200"), ("chr2", i64 "50")]
      val comp = BioInterval.complement (sizes, [mkReg ("chr1", "10", "30", BioCoord.Unstranded)])
      val closestHits = BioInterval.closest {strandAware = false, ignoreOverlaps = true} ([e1], [e4, e5])
      val winHits = BioInterval.window {upstream = i64 "15", downstream = i64 "15", strandAware = false} ([e1], [e2, e4])
      val cov = BioInterval.coverage {strandAware = false} ([e1], [e2])
      val jacc = BioInterval.jaccard {strandAware = false} (regsA, regsB)
      val flanked = BioInterval.flank {sizes = sizes, left = i64 "5", right = i64 "10", strandAware = true}
        [mkReg ("chr1", "10", "20", BioCoord.Plus), mkReg ("chr1", "10", "20", BioCoord.Minus)]
      val slopped = BioInterval.slop {sizes = sizes, left = i64 "15", right = i64 "20", strandAware = false}
        [mkReg ("chr1", "5", "190", BioCoord.Plus)]
      val shifted = BioInterval.shift {sizes = sizes, delta = i64 "10"}
        [mkReg ("chr2", "45", "50", BioCoord.Plus)]
      val tiled = BioInterval.tile {windowSize = i64 "100", stepSize = i64 "50"} [("chr1", i64 "150")]
      val jaccStrandA = [
        mkReg ("chr1", "10", "20", BioCoord.Minus),
        mkReg ("chr1", "30", "40", BioCoord.Plus)
      ]
      val jaccStrandB = [
        mkReg ("chr1", "30", "40", BioCoord.Plus)
      ]
      val jaccStrand = BioInterval.jaccard {strandAware = true} (jaccStrandA, jaccStrandB)
      val ptQuery = {region = mkReg ("chr1", "25", "25", BioCoord.Unstranded), data = "pt"}
      val ptClosest = BioInterval.closest {strandAware = false, ignoreOverlaps = true} ([ptQuery], entries)
      val ptGap = {region = mkReg ("chr1", "60", "60", BioCoord.Unstranded), data = "gap"}
      val ptGapClosest = BioInterval.closest {strandAware = false, ignoreOverlaps = true} ([ptGap], entries)
    in
      check ("BioInterval index metadata & NCList query vs brute force",
             BioInterval.size BioInterval.empty = 0
             andalso BioInterval.size idx = 5
             andalso BioInterval.chroms idx = ["chr1", "chr2"]
             andalso List.map #data qHitsUnstranded = List.map #data bruteUnstranded
             andalso List.map #data qHitsStranded = List.map #data bruteStranded
             andalso BioInterval.countOverlaps {strandAware = false} (idx, qReg) = List.length bruteUnstranded
             andalso (case nearHit of SOME (h, dist) => #data h = "b" andalso dist = i64 "20" | NONE => false));
      check ("BioInterval merge, cluster, intersect, subtract, complement",
             List.length merged0 = 3
             andalso List.length merged5 = 1
             andalso BioCoord.regionSpan (hd merged5) = BioCoord.fromZeroHalfOpen {start = i64 "10", stop = i64 "50"}
             andalso List.length clustered = 5
             andalso List.length inter = 3
             andalso List.length subbed = 2
             andalso List.length comp = 3);
      check ("BioInterval closest, window, coverage, jaccard, flank, slop, shift, tile",
             (case closestHits of [h] => #data (#target h) = "d" andalso #distance h = i64 "70" | _ => false)
             andalso List.length winHits = 1
             andalso (case cov of [c] => #overlapCount c = 1 andalso #coveredBases c = i64 "5" | _ => false)
             andalso #intersectionBases jacc = IntInf.fromInt 20
             andalso #unionBases jacc = IntInf.fromInt 50
             andalso approx (#jaccard jacc, 0.4)
             andalso #intersectionBases jaccStrand = IntInf.fromInt 10
             andalso #unionBases jaccStrand = IntInf.fromInt 20
             andalso approx (#jaccard jaccStrand, 0.5)
             andalso List.length ptClosest >= 1
             andalso (case ptGapClosest of [h] => #data (#target h) = "b" andalso #distance h = i64 "10" | _ => false)
             andalso List.length flanked = 4
             andalso BioCoord.regionSpan (hd slopped) = BioCoord.fromZeroHalfOpen {start = i64 "0", stop = i64 "200"}
             andalso List.length tiled >= 2);
      Expect.raises ("BioInterval.merge rejects negative maxDistance",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioInterval.merge {maxDistance = i64 "~1", strandAware = false} regsA);
      Expect.raises ("BioInterval.tile rejects zero windowSize",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioInterval.tile {windowSize = i64 "0", stepSize = i64 "10"} sizes)
    end

  (* ---- 2. BioBed ---- *)
  fun testBioBed () =
    let
      val bedText =
        "track name=demo\n" ^
        "# comment\n" ^
        "chr1\t10\t20\n" ^
        "chr1\t100\t200\tgeneA\t500\t+\t110\t190\t255,0,128\t2\t20,30\t0,70\n"
      val recs = BioBed.parse BioBed.defaultReadConfig bedText
      val roundText = BioBed.format recs
      val recs2 = BioBed.parse BioBed.defaultReadConfig roundText

      val (wSink, getWBytes) = ByteSink.toBytes ()
      val bw = BioBed.openWriter wSink
      val () = List.app (fn r => BioBed.writeRecord (bw, r)) recs
      val () = BioBed.closeWriter bw
      val sr = BioBed.openReader BioBed.defaultReadConfig (ByteSource.fromBytes (getWBytes ()))
      val sr1 = BioBed.nextRecord sr
      val sr2 = BioBed.nextRecord sr
      val sr3 = BioBed.nextRecord sr
      val () = BioBed.closeReader sr

      val blocks = BioBed.expandBlocks (List.nth (recs, 1))
      val bgText = "chr1\t0\t10\t1.5\nchr1\t10\t20\t2.75\n"
      val bgRecs = BioBed.parseBedGraph BioBed.defaultReadConfig bgText
      val bgRound = BioBed.parseBedGraph BioBed.defaultReadConfig (BioBed.formatBedGraph bgRecs)

      val npText = "chr1\t10\t110\tpeak1\t900\t+\t12.5\t3.2\t2.1\t50\n"
      val npRecs = BioBed.parseNarrowPeak BioBed.defaultReadConfig npText
      val npRound = BioBed.parseNarrowPeak BioBed.defaultReadConfig (BioBed.formatNarrowPeak npRecs)

      val bpText = "chr1\t20\t220\tbpeak1\t700\t.\t8.4\t2.0\t1.1\n"
      val bpRecs = BioBed.parseBroadPeak BioBed.defaultReadConfig bpText
      val bpRound = BioBed.parseBroadPeak BioBed.defaultReadConfig (BioBed.formatBroadPeak bpRecs)

      (* Tabix query *)
      val (bgzBed, tbiBed) = buildBgzipAndTabix {
        zeroBasedHalfOpen = true,
        format = BioIndex.TbiGeneric,
        seqCol = 1, begCol = 2, endCol = 3, metaChar = #"#",
        chromNames = ["chr1", "chr2"],
        lines = [
          ("chr1\t10\t50\titem1", 0, BioCoord.fromZeroHalfOpen {start = i64 "10", stop = i64 "50"}),
          ("chr1\t500\t600\titem2", 0, BioCoord.fromZeroHalfOpen {start = i64 "500", stop = i64 "600"}),
          ("chr2\t10\t50\titem3", 1, BioCoord.fromZeroHalfOpen {start = i64 "10", stop = i64 "50"})
        ]
      }
      val tbiHits = BioBed.queryTabix BioBed.defaultReadConfig {
        source = ByteSource.fromBytes bgzBed,
        index = tbiBed,
        region = mkReg ("chr1", "40", "100", BioCoord.Unstranded)
      }

      (* Regression: scientific float "1.e5", "1.", ".5" in bedGraph *)
      val sciBg = BioBed.parseBedGraph BioBed.defaultReadConfig
        "chr1\t0\t10\t1.e5\nchr1\t10\t20\t1.\nchr1\t20\t30\t.5\n"
    in
      check ("BioBed BED3/BED12 parse, format, stream, expandBlocks, toEntries",
             List.length recs = 2
             andalso List.length recs2 = 2
             andalso Option.isSome sr1 andalso Option.isSome sr2 andalso not (Option.isSome sr3)
             andalso List.length blocks = 2
             andalso BioCoord.regionSpan (List.nth (blocks, 0)) = BioCoord.fromZeroHalfOpen {start = i64 "100", stop = i64 "120"}
             andalso BioCoord.regionSpan (List.nth (blocks, 1)) = BioCoord.fromZeroHalfOpen {start = i64 "170", stop = i64 "200"}
             andalso List.length (BioBed.toEntries recs) = 2);
      check ("BioBed bedGraph, narrowPeak, broadPeak roundtrips",
             List.length bgRound = 2
             andalso approx (#value (List.nth (bgRound, 1)), 2.75)
             andalso List.length sciBg = 3
             andalso approx (#value (List.nth (sciBg, 0)), 100000.0)
             andalso approx (#value (List.nth (sciBg, 1)), 1.0)
             andalso approx (#value (List.nth (sciBg, 2)), 0.5)
             andalso List.length npRound = 1
             andalso #peakOffset (hd npRound) = SOME (i64 "50")
             andalso List.length bpRound = 1
             andalso #score (hd bpRound) = 700);
      check ("BioBed BGZF + Tabix query filters to overlapping region",
             List.length tbiHits = 1
             andalso #name (hd tbiHits) = SOME "item1");
      Expect.raises ("BioBed rejects SML tilde float ~1.5",
        isBioErrorKind BioError.Format,
        fn () => BioBed.parseBedGraph BioBed.defaultReadConfig "chr1\t0\t10\t~1.5\n");
      Expect.raises ("BioBed rejects inverted BED span chromStart > chromEnd",
        isBioErrorKind BioError.Coordinate,
        fn () => BioBed.parse BioBed.defaultReadConfig "chr1\t50\t20\n");
      Expect.raises ("BioBed rejects BED12 block out of bounds",
        isBioErrorKind BioError.Coordinate,
        fn () => BioBed.parse BioBed.defaultReadConfig
                   "chr1\t100\t150\tg\t0\t+\t100\t150\t0,0,0\t1\t60\t0\n");
      Expect.raises ("BioBed rejects narrowPeak peakOffset >= 0 on zero-length span",
        isBioErrorKind BioError.Coordinate,
        fn () => BioBed.parseNarrowPeak BioBed.defaultReadConfig
                   "chr1\t10\t10\tp\t100\t+\t1.0\t1.0\t1.0\t0\n")
    end

  (* ---- 3. BioGff ---- *)
  fun testBioGff () =
    let
      (* Reference fasta for transcript & CDS extraction *)
      val faText =
        ">chr1\n" ^
        "AAA" ^ (* 0..3 *)
        "ATGCCCTAG" ^ (* 3..12 = exon1/CDS1 (1-based 4..12) *)
        "GGGG" ^ (* 12..16 intron *)
        "TTTTTT" ^ (* 16..22 = exon2 / UTR *)
        "CATGGCTAA" ^ (* 22..31: RC of TTAGCCATG -> CAT... *)
        "CCC\n"
      val faIdx = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes faText))
      val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes (Byte.stringToBytes faText),
        fai = #fai faIdx,
        gzi = #gzi faIdx
      }

      val gff3Text =
        "##gff-version 3\n" ^
        "##sequence-region chr1 1 34\n" ^
        "chr1\tmanual\tgene\t4\t21\t.\t+\t.\tID=g1;Name=foo%3Bbar%2Cbaz\n" ^
        "chr1\tmanual\tmRNA\t4\t21\t.\t+\t.\tID=tx1;Parent=g1\n" ^
        "chr1\tmanual\texon\t4\t12\t.\t+\t.\tID=e1;Parent=tx1\n" ^
        "chr1\tmanual\tCDS\t4\t12\t.\t+\t0\tID=c1;Parent=tx1\n" ^
        "chr1\tmanual\texon\t17\t21\t.\t+\t.\tID=e2;Parent=tx1\n" ^
        "chr1\tmanual\tCDS\t17\t21\t.\t+\t1\tID=c2;Parent=tx1\n" ^
        "###\n" ^
        "##FASTA\n>chr1\nAAAA\n"
      val parsed3 = BioGff.parse BioGff.defaultGff3Config gff3Text
      val fmt3 = BioGff.format BioGff.Gff3 parsed3
      val parsed3b = BioGff.parse BioGff.defaultGff3Config fmt3
      val models3 = BioGff.buildGeneModels BioLimits.defaultLimits (#records parsed3b)
      val tx1 = hd (#transcripts (hd models3))
      val txSeq = BioGff.extractTranscriptSeq (fasta, tx1)
      val cdsSeq = BioGff.extractCdsSeq (fasta, tx1)

      (* Minus strand CDS with phase=1 *)
      val gffMinus =
        "chr1\tmanual\tgene\t23\t31\t.\t-\t.\tID=gm\n" ^
        "chr1\tmanual\tmRNA\t23\t31\t.\t-\t.\tID=txm;Parent=gm\n" ^
        "chr1\tmanual\texon\t23\t31\t.\t-\t.\tID=em;Parent=txm\n" ^
        "chr1\tmanual\tCDS\t23\t31\t.\t-\t1\tID=cm;Parent=txm\n"
      val modelsM = BioGff.buildGeneModels BioLimits.defaultLimits (#records (BioGff.parse BioGff.defaultGff3Config gffMinus))
      val txm = hd (#transcripts (hd modelsM))
      val cdsMinus = BioGff.extractCdsSeq (fasta, txm)
      val () = BioFasta.closeIndexed fasta

      (* GTF roundtrip *)
      val gtfText =
        "chr1\tmanual\texon\t4\t12\t10.0\t+\t.\tgene_id \"G1\"; transcript_id \"T1\";\n" ^
        "chr1\tmanual\tCDS\t4\t12\t.\t+\t0\tgene_id \"G1\"; transcript_id \"T1\";\n"
      val parsedGtf = BioGff.parse BioGff.defaultGtfConfig gtfText
      val fmtGtf = BioGff.format BioGff.Gtf parsedGtf
      val parsedGtf2 = BioGff.parse BioGff.defaultGtfConfig fmtGtf
      val modelsGtf = BioGff.buildGeneModels BioLimits.defaultLimits (#records parsedGtf2)

      (* Cycle detection *)
      val gffCycle =
        "chr1\tmanual\tmRNA\t1\t10\t.\t+\t.\tID=a;Parent=b\n" ^
        "chr1\tmanual\tmRNA\t1\t10\t.\t+\t.\tID=b;Parent=a\n"
      val cycleRecs = #records (BioGff.parse BioGff.defaultGff3Config gffCycle)

      (* Tabix query *)
      val (bgzGff, tbiGff) = buildBgzipAndTabix {
        zeroBasedHalfOpen = false,
        format = BioIndex.TbiGeneric,
        seqCol = 1, begCol = 4, endCol = 5, metaChar = #"#",
        chromNames = ["chr1"],
        lines = [
          ("chr1\tsrc\tgene\t10\t50\t.\t+\t.\tID=g1", 0, BioCoord.fromOneClosed {start = i64 "10", stop = i64 "50"}),
          ("chr1\tsrc\tgene\t500\t600\t.\t+\t.\tID=g2", 0, BioCoord.fromOneClosed {start = i64 "500", stop = i64 "600"})
        ]
      }
      val tbiGffHits = BioGff.queryTabix BioGff.defaultGff3Config {
        source = ByteSource.fromBytes bgzGff,
        index = tbiGff,
        region = mkReg ("chr1", "40", "100", BioCoord.Unstranded)
      }

      (* Regression: score "1.e5", %253B no double-decode, diamond DAG (not a cycle), depth limit *)
      val sciPctGff =
        BioGff.parse BioGff.defaultGff3Config
          "chr1\tsrc\tgene\t1\t10\t1.e5\t+\t.\tID=g1;Note=lit%253Bval\n"
      val sciPctRound =
        BioGff.parse BioGff.defaultGff3Config (BioGff.format BioGff.Gff3 sciPctGff)
      val diamondGff =
        "chr1\tsrc\tgene\t1\t100\t.\t+\t.\tID=g1\n" ^
        "chr1\tsrc\tmRNA\t1\t100\t.\t+\t.\tID=t1;Parent=g1\n" ^
        "chr1\tsrc\tmRNA\t1\t100\t.\t+\t.\tID=t2;Parent=g1\n" ^
        "chr1\tsrc\texon\t1\t50\t.\t+\t.\tID=e1;Parent=t1,t2\n"
      val diamondModels =
        BioGff.buildGeneModels BioLimits.defaultLimits (#records (BioGff.parse BioGff.defaultGff3Config diamondGff))
      val shallowLim : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = SOME 2,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
      val chainRecs = #records (BioGff.parse BioGff.defaultGff3Config
        ("chr1\ts\tg\t1\t10\t.\t+\t.\tID=n1\n" ^
         "chr1\ts\tm\t1\t10\t.\t+\t.\tID=n2;Parent=n1\n" ^
         "chr1\ts\te\t1\t10\t.\t+\t.\tID=n3;Parent=n2\n"))
    in
      check ("BioGff GFF3 parse/format, %XX decoding, stops at ##FASTA",
             List.length (#records parsed3) = 6
             andalso List.length (#records parsed3b) = 6
             andalso BioGff.attrFirst (hd (#records parsed3), "Name") = SOME "foo;bar,baz"
             andalso (case #score (hd (#records sciPctGff)) of SOME sc => approx (sc, 100000.0) | NONE => false)
             andalso BioGff.attrFirst (hd (#records sciPctGff), "Note") = SOME "lit%3Bval"
             andalso BioGff.attrFirst (hd (#records sciPctRound), "Note") = SOME "lit%3Bval"
             andalso List.length diamondModels = 1
             andalso List.length (BioGff.toEntries (#records parsed3)) = 6);
      check ("BioGff buildGeneModels, extractTranscriptSeq & extractCdsSeq (+/- & phase)",
             List.length models3 = 1
             andalso #name (hd models3) = SOME "foo;bar,baz"
             andalso BioSeq.toString txSeq = "ATGCCCTAGTTTTT"
             andalso BioSeq.toString cdsSeq = "ATGCCCTAGTTTTT"
             andalso BioSeq.toString cdsMinus = "TAGCCATG");
      check ("BioGff GTF roundtrip & gene_id/transcript_id assembly",
             List.length (#records parsedGtf2) = 2
             andalso List.length modelsGtf = 1
             andalso #id (hd (#transcripts (hd modelsGtf))) = "T1");
      check ("BioGff Tabix query returns overlapping record",
             List.length tbiGffHits = 1
             andalso BioGff.attrFirst (hd tbiGffHits, "ID") = SOME "g1");
      Expect.raises ("BioGff rejects SML tilde score ~1.5",
        isBioErrorKind BioError.Format,
        fn () => BioGff.parse BioGff.defaultGff3Config "chr1\ts\tg\t1\t10\t~1.5\t+\t.\tID=g1\n");
      Expect.raises ("BioGff.buildGeneModels enforces maxTreeDepth iteratively",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioGff.buildGeneModels shallowLim chainRecs);
      Expect.raises ("BioGff.buildGeneModels detects Parent cycle",
        isBioErrorKind BioError.Format,
        fn () => BioGff.buildGeneModels BioLimits.defaultLimits cycleRecs)
    end

  (* ---- 4. BioBigWig ---- *)
  fun testBioBigWig () =
    let
      val chromSizes : BioInterval.genome_sizes = [("chr1", i64 "1000"), ("chr2", i64 "500")]
      val cfg = BioBigWig.defaultWriteConfig chromSizes
      val wigItems : BioBigWig.wig_interval list = [
        {region = mkReg ("chr1", "0", "40", BioCoord.Unstranded), value = 2.0},
        {region = mkReg ("chr1", "40", "80", BioCoord.Unstranded), value = 6.0},
        {region = mkReg ("chr1", "80", "160", BioCoord.Unstranded), value = 4.0},
        {region = mkReg ("chr2", "10", "50", BioCoord.Unstranded), value = 3.0}
      ]
      val (bwSink, getBwBytes) = ByteSink.toBytes ()
      val () = BioBigWig.writeBigWig cfg (wigItems, bwSink)
      val bwBytes = getBwBytes ()

      val bwr = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromBytes bwBytes)
      val bwHdr = BioBigWig.headerOf bwr
      val qWig = BioBigWig.queryWig (bwr, mkReg ("chr1", "20", "100", BioCoord.Unstranded))
      val qBins = BioBigWig.queryWigBins {region = mkReg ("chr1", "0", "160", BioCoord.Unstranded), bins = 2} bwr

      (* BigBed roundtrip *)
      val bbRecs : BioBigWig.bigbed_record list = [
        {region = mkReg ("chr1", "10", "50", BioCoord.Unstranded), rest = "peakA\t100\t+"},
        {region = mkReg ("chr1", "100", "200", BioCoord.Unstranded), rest = "peakB\t200\t-"}
      ]
      val (bbSink, getBbBytes) = ByteSink.toBytes ()
      val () = BioBigWig.writeBigBed cfg {
        definedFieldCount = 6,
        fieldCount = 6,
        records = bbRecs,
        sink = bbSink
      }
      val bbBytes = getBbBytes ()
      val bbr = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromBytes bbBytes)
      val bbHdr = BioBigWig.headerOf bbr
      val qBb = BioBigWig.queryBigBed (bbr, mkReg ("chr1", "20", "120", BioCoord.Unstranded))

      (* Non-seekable sink check *)
      val nonSeekSink = ByteSink.toWriter {
        write = fn _ => (),
        seekAndWrite = NONE,
        flush = fn () => (),
        close = fn () => ()
      }
    in
      check ("BioBigWig write/open/queryWig/queryWigBins zoom roundtrip",
             #kind bwHdr = BioBigWig.BigWig
             andalso Vector.length (#chroms bwHdr) = 2
             andalso Vector.length (#zoomLevels bwHdr) >= 1
             andalso List.length qWig = 3
             andalso Vector.length qBins = 2
             andalso approx (#mean (Vector.sub (qBins, 0)), 4.0)
             andalso approx (#mean (Vector.sub (qBins, 1)), 4.0));
      check ("BioBigBed write/open/queryBigBed roundtrip",
             #kind bbHdr = BioBigWig.BigBed
             andalso #definedFieldCount bbHdr = 6
             andalso List.length qBb = 2
             andalso #rest (hd qBb) = "peakA\t100\t+");
      Expect.raises ("BioBigWig.queryBigBed rejects BigWig reader",
        isBioErrorKind BioError.Format,
        fn () => BioBigWig.queryBigBed (bwr, mkReg ("chr1", "0", "10", BioCoord.Unstranded)));
      Expect.raises ("BioBigWig.queryWig rejects BigBed reader",
        isBioErrorKind BioError.Format,
        fn () => BioBigWig.queryWig (bbr, mkReg ("chr1", "0", "10", BioCoord.Unstranded)));
      Expect.raises ("BioBigWig.writeBigWig rejects non-seekable sink",
        isBioError,
        fn () => BioBigWig.writeBigWig cfg (wigItems, nonSeekSink));
      BioBigWig.closeReader bwr;
      BioBigWig.closeReader bbr
    end

  (* ---- 5. BioGenBank ---- *)
  fun testBioGenBank () =
    let
      val loc1 = BioGenBank.parseLocation "complement(join(1..6,10..15))"
      val locFuzzy = BioGenBank.parseLocation "<5..>12"
      val locSite = BioGenBank.parseLocation "7^8"
      val spans1 = BioGenBank.locationSpans loc1

      val dnaStr = "ATGAAATTTCCCGGGAAATAA"
      val gbRec : BioGenBank.record = {
        locus = "DEMO01",
        moleculeType = "DNA",
        topology = BioGenBank.Linear,
        division = "BCT",
        date = SOME "20-DEC-2026",
        definition = "Synthetic demo gene.",
        accession = "DEMO01",
        version = SOME "DEMO01.1",
        keywords = ["synthetic", "test"],
        organism = SOME "Synthetic organism",
        taxonomy = ["Artificial sequences"],
        references = [{
          number = 1,
          span = SOME "bases 1 to 21",
          authors = SOME "Doe,J.",
          title = SOME "Demo entry",
          journal = SOME "Unpublished",
          pubmed = NONE
        }],
        comments = ["Test GenBank/EMBL roundtrip"],
        features = [{
          key = "CDS",
          location = BioGenBank.Join [
            BioGenBank.Span {accession = NONE, start = BioGenBank.Exact (i64 "0"), stop = BioGenBank.Exact (i64 "6"), betweenBases = false},
            BioGenBank.Span {accession = NONE, start = BioGenBank.Exact (i64 "12"), stop = BioGenBank.Exact (i64 "21"), betweenBases = false}
          ],
          qualifiers = [("gene", SOME "demoA"), ("pseudo", NONE)]
        }],
        seq = BioSeq.fromString BioSeq.Dna dnaStr
      }
      val gbText = BioGenBank.formatRecords BioGenBank.GenBank [gbRec]
      val gbRecs = BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.GenBank gbText
      val emblText = BioGenBank.formatRecords BioGenBank.Embl [gbRec]
      val emblRecs = BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.Embl emblText
      val featSeq = BioGenBank.extractFeatureSeq (hd gbRecs, hd (#features (hd gbRecs)))
      val gffRecs = BioGenBank.toGff3 (hd gbRecs)

      (* Regression: remote accession, 16-char feature key roundtrip, multi-line "" qualifier, ORIGIN length check *)
      val locRemote = BioGenBank.parseLocation "X12345.1:10..50"
      val longKeyRec : BioGenBank.record = {
        locus = "LONGKEY",
        moleculeType = "DNA",
        topology = BioGenBank.Linear,
        division = "BCT",
        date = NONE,
        definition = "Long feature key test.",
        accession = "LONGKEY",
        version = NONE,
        keywords = [],
        organism = NONE,
        taxonomy = [],
        references = [],
        comments = [],
        features = [{
          key = "regulatory_class",
          location = BioGenBank.Span {
            accession = NONE,
            start = BioGenBank.Exact (i64 "0"),
            stop = BioGenBank.Exact (i64 "4"),
            betweenBases = false
          },
          qualifiers = [("note", SOME "say \"hi\"")]
        }],
        seq = BioSeq.fromString BioSeq.Dna "ACGT"
      }
      val longKeyRound =
        BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.GenBank
          (BioGenBank.formatRecords BioGenBank.GenBank [longKeyRec])
      val mlQuoteGb =
        "LOCUS       MLQ                  4 bp    DNA     linear   UNA\n" ^
        "FEATURES             Location/Qualifiers\n" ^
        "     misc_feature    1..4\n" ^
        "                     /note=\"hello \"\"world\"\"\n" ^
        "                     \"\n" ^
        "ORIGIN\n" ^
        "        1 acgt\n" ^
        "//\n"
      val mlQuoteRecs = BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.GenBank mlQuoteGb
      val badLenGb =
        "LOCUS       BADLEN              10 bp    DNA     linear   UNA\n" ^
        "ORIGIN\n" ^
        "        1 acgt\n" ^
        "//\n"
    in
      check ("BioGenBank location AST parse/format/spans",
             BioGenBank.formatLocation loc1 = "complement(join(1..6,10..15))"
             andalso BioGenBank.formatLocation locFuzzy = "<5..>12"
             andalso BioGenBank.formatLocation locSite = "7^8"
             andalso BioGenBank.formatLocation locRemote = "X12345.1:10..50"
             andalso List.length spans1 = 2
             andalso #2 (hd spans1) = BioCoord.Minus);
      check ("BioGenBank GenBank & EMBL roundtrips, extractFeatureSeq, toGff3",
             List.length gbRecs = 1
             andalso List.length emblRecs = 1
             andalso #accession (hd gbRecs) = "DEMO01"
             andalso #accession (hd emblRecs) = "DEMO01"
             andalso BioSeq.toString (#seq (hd gbRecs)) = dnaStr
             andalso BioSeq.toString (#seq (hd emblRecs)) = dnaStr
             andalso BioSeq.toString featSeq = "ATGAAAGGGAAATAA"
             andalso List.length gffRecs >= 1
             andalso #key (hd (#features (hd longKeyRound))) = "regulatory_class"
             andalso #qualifiers (hd (#features (hd longKeyRound))) = [("note", SOME "say \"hi\"")]
             andalso #qualifiers (hd (#features (hd mlQuoteRecs))) = [("note", SOME "hello \"world\"")]);
      Expect.raises ("BioGenBank.parseLocation rejects nested remote accessions",
        isBioErrorKind BioError.Format,
        fn () => BioGenBank.parseLocation "A1:B2:1..5");
      Expect.raises ("BioGenBank.parse rejects LOCUS vs ORIGIN length mismatch in Strict mode",
        isBioErrorKind BioError.Format,
        fn () => BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.GenBank badLenGb)
    end

  (* ---- 6. Slice A Regressions for BioPaf, BioGfa, BioPhyloXml, BioPretty ---- *)
  fun testSliceAExtra () =
    let
      (* BioPaf: scientific float 1.e-2, residueMatches > alignBlockLen, cs intron <= 0 *)
      val pafOk = BioPaf.parse BioPaf.defaultReadConfig
        "q1\t100\t0\t80\t+\tt1\t200\t10\t90\t75\t80\t60\tdv:f:1.e-2\tcg:Z:80M\n"
      val pafDvOk =
        case #tags (hd pafOk) of
          ("dv", BioSam.AuxFloat x) :: _ => approx (x, 0.01)
        | _ => false

      (* BioGfa: scientific float 1.e5, containment overflow guard *)
      val gfaSci = BioGfa.parse BioGfa.defaultReadConfig
        "H\tVN:Z:1.0\nS\ts1\tACGT\tfc:f:1.e5\n"
      val gfaFloatOk =
        case #tags (Vector.sub (#segments gfaSci, 0)) of
          [("fc", BioSam.AuxFloat x)] => approx (x, 100000.0)
        | _ => false
      val gfaOverflowCont : BioGfa.graph = {
        version = BioGfa.Gfa1_0,
        headerTags = [],
        segments = Vector.fromList [
          {name = "s1", length = SOME (i64 "10"), seq = NONE, tags = []},
          {name = "s2", length = SOME (i64 "4"), seq = NONE, tags = []}
        ],
        links = Vector.fromList [],
        containments = Vector.fromList [{
          container = "s1", containerOrient = BioGfa.Fwd,
          contained = "s2", containedOrient = BioGfa.Fwd,
          pos = i64 "9223372036854775807",
          overlap = [BioSam.Match 4],
          tags = []
        }],
        paths = Vector.fromList [],
        walks = Vector.fromList [],
        edges2 = Vector.fromList [],
        gaps2 = Vector.fromList [],
        comments = []
      }

      (* BioPhyloXml: scientific float 1.e-2, namespace filtering, non-finite rejection *)
      val pxXml =
        "<phyloxml xmlns=\"http://www.phyloxml.org\" xmlns:ext=\"http://example.org/ext\">" ^
        "<phylogeny rooted=\"true\"><clade>" ^
        "<ext:name>WRONG</ext:name><name>ROOT</name>" ^
        "<clade><name>A</name><branch_length>1.e-2</branch_length></clade>" ^
        "</clade></phylogeny></phyloxml>"
      val pxRecs = BioPhyloXml.parse BioLimits.defaultLimits pxXml
      val pxRoot = #root (#tree (hd pxRecs))
      val pxOk =
        case pxRoot of
          BioPhylo.Node {name = SOME "ROOT", children = [BioPhylo.Node {branchLength = SOME bl, ...}], ...} =>
            approx (bl, 0.01)
        | _ => false

      (* BioPretty: NaN/Inf branch lengths, huge maxWidth, control char sanitization, deep iterative JSON *)
      val nanTree : BioPhylo.tree = {
        name = SOME "t\027[31m\nbad",
        rooted = true,
        root = BioPhylo.Node {
          id = 0, name = NONE, branchLength = NONE, support = NONE, meta = [],
          children = [
            BioPhylo.Node {id = 1, name = SOME "leaf\027A", branchLength = SOME (0.0 / 0.0), support = NONE, meta = [], children = []},
            BioPhylo.Node {id = 2, name = SOME "leaf\tB", branchLength = SOME (1.0 / 0.0), support = NONE, meta = [], children = []}
          ]
        }
      }
      val cladStr = Pretty.render 80 (BioPretty.cladogramDoc {
        maxWidth = 1000000, showSupport = true, showLengths = true
      } nanTree)
      val hasEsc = CharVector.exists (fn c => Char.ord c = 27) cladStr

      (* Deep 200-level caterpillar tree for iterative phyloToJson *)
      fun mkChain (0, acc) = acc
        | mkChain (k, acc) =
            mkChain (k - 1, BioPhylo.Node {
              id = k, name = NONE, branchLength = SOME 0.1, support = NONE, meta = [],
              children = [acc]
            })
      val deepTree : BioPhylo.tree = {
        name = SOME "chain",
        rooted = true,
        root = mkChain (200, BioPhylo.Node {id = 0, name = SOME "tip", branchLength = SOME 0.1, support = NONE, meta = [], children = []})
      }
      val deepJson = Json.encode (BioPretty.phyloToJson deepTree)
    in
      check ("BioPaf, BioGfa, BioPhyloXml, BioPretty audit regressions",
             pafDvOk
             andalso gfaFloatOk
             andalso pxOk
             andalso String.size cladStr > 0
             andalso not hasEsc
             andalso String.size deepJson > 100);
      Expect.raises ("BioPaf rejects residueMatches > alignBlockLen",
        isBioErrorKind BioError.Format,
        fn () => BioPaf.parse BioPaf.defaultReadConfig
                   "q1\t100\t0\t80\t+\tt1\t200\t10\t90\t85\t80\t60\n");
      Expect.raises ("BioPaf rejects trailing junk in float tag",
        isBioErrorKind BioError.Format,
        fn () => BioPaf.parse BioPaf.defaultReadConfig
                   "q1\t100\t0\t80\t+\tt1\t200\t10\t90\t75\t80\t60\tdv:f:1.5abc\n");
      Expect.raises ("BioPaf.parseCs rejects non-positive intron length",
        isBioErrorKind BioError.Format,
        fn () => BioPaf.parseCs "~gt0ag");
      Expect.raises ("BioGfa rejects segment name '*'",
        isBioErrorKind BioError.Format,
        fn () => BioGfa.parse BioGfa.defaultReadConfig "H\tVN:Z:1.0\nS\t*\tACGT\n");
      Expect.raises ("BioGfa.validate rejects containment pos+len overflow as Format",
        isBioErrorKind BioError.Format,
        fn () => BioGfa.validate gfaOverflowCont);
      Expect.raises ("BioPhyloXml rejects wrong root namespace",
        isBioErrorKind BioError.Format,
        fn () => BioPhyloXml.parse BioLimits.defaultLimits
                   "<phyloxml xmlns=\"http://example.org/other\"><phylogeny><clade/></phylogeny></phyloxml>");
      Expect.raises ("BioPhyloXml rejects negative event counts",
        isBioErrorKind BioError.Format,
        fn () => BioPhyloXml.parse BioLimits.defaultLimits
                   "<phyloxml><phylogeny><clade><events><duplications>-1</duplications></events></clade></phylogeny></phyloxml>");
      Expect.raises ("BioPhyloXml.format rejects NaN branchLength",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioPhyloXml.format [BioPhyloXml.fromTree nanTree])
    end

  val tests =
    Test.describe "bio/intervals_formats"
      [Test.it "BioInterval" testBioInterval,
       Test.it "BioBed" testBioBed,
       Test.it "BioGff" testBioGff,
       Test.it "BioBigWig" testBioBigWig,
       Test.it "BioGenBank" testBioGenBank,
       Test.it "SliceAExtra" testSliceAExtra]
end

structure BioIntervalsFormatsMain = Main (struct val name = "bio/intervals_formats" val tests = BioIntervalsFormatsTests.tests end)
val () = BioIntervalsFormatsMain.main ()
