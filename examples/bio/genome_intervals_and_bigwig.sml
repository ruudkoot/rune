(* Standalone Rune-only example: Genome Intervals, Gene Models & BigWig.
   Demonstrates:
     - BioFasta indexed reference construction and subsequence fetching
     - BioGff GFF3 parsing, cycle-safe gene model assembly, spliced transcript
       and phase-aware CDS extraction (plus & minus strands) + BioSeq.translate
     - BioBed BED6 peak parsing and BioGenBank flat-file parsing / feature
       sequence extraction / GFF3 projection
     - BioInterval spatial index + intersect / subtract / jaccard / coverage
     - BioBigWig binary BigWig writing, zoom-level inspection, and queryWigBins
     - BioVizTrack multi-track genome browser rendering to SVG 2 + SvgValidate *)
structure GenomeIntervalsAndBigWigExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("genome_intervals_and_bigwig failed: " ^ msg)

  fun i64 (s : string) : Int64.int =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("invalid Int64: " ^ s)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0E~5 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun fmt2 (x : real) : string =
    let
      val raw = Real.fmt (StringCvt.FIX (SOME 2)) x
    in
      CharVector.tabulate (String.size raw, fn i =>
        let val c = String.sub (raw, i) in if c = #"~" then #"-" else c end)
    end

  fun mkReg (c : string, a : int, b : int, st : BioCoord.strand) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = c,
      span = BioCoord.fromZeroHalfOpen {start = Int64.fromInt a, stop = Int64.fromInt b},
      strand = st
    }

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

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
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

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Synthetic 2-chromosome reference FASTA:
              chr1 (200 bp):
                [0..20)   upstream (20 bp)
                [20..26)  5'UTR (6 bp: CCCCCC)
                [26..44)  exon1/CDS1 (18 bp: ATGGCTAGCGAAAGCTTT -> M A S E S F)
                [44..64)  intron (20 bp: GGGGG...TTTTT)
                [64..76)  exon2/CDS2 (12 bp: CGCCACAAATAA -> R H K stop)
                [76..86)  3'UTR (10 bp: AAAAAAAAAA)
                [86..120) intergenic (34 bp)
                [120..138) minus-strand single-exon gene (18 bp):
                          RC("ATGCCCAAAGGGTTTTAA") = "TTAAAACCCTTTGGGCAT" -> M P K G F *
                [138..200) downstream (62 bp)
              chr2 (120 bp) *)
        val chr1SeqStr =
          "TTTTTTTTTTTTTTTTTTTT" ^ (* 0..20 *)
          "CCCCCC" ^               (* 20..26 *)
          "ATGGCTAGCGAAAGCTTT" ^   (* 26..44 *)
          "GGGGGGGGGGGGGGGGGGGG" ^ (* 44..64 *)
          "CGCCACAAATAA" ^         (* 64..76 *)
          "AAAAAAAAAA" ^           (* 76..86 *)
          "ACACACACACACACACACACACACACACACACAC" ^ (* 86..120 (34 bp) *)
          "TTAAAACCCTTTGGGCAT" ^   (* 120..138 (18 bp) *)
          "CGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCGCG" (* 138..200 (62 bp) *)
        val () = need (String.size chr1SeqStr = 200, "chr1 reference length must be 200")
        val chr2SeqStr =
          "ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT" ^
          "TGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATG"
        val faText = ">chr1\n" ^ chr1SeqStr ^ "\n>chr2\n" ^ chr2SeqStr ^ "\n"
        val faBytes = Byte.stringToBytes faText
        val {fai, gzi} = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes faBytes)
        val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
          source = ByteSource.fromBytes faBytes,
          fai = fai,
          gzi = gzi
        }

        (* 2. GFF3 Gene Models + Spliced CDS Translation *)
        val gff3Text =
          "##gff-version 3\n" ^
          "##sequence-region chr1 1 200\n" ^
          "chr1\trefseq\tgene\t21\t86\t.\t+\t.\tID=gene1;Name=ALPHA1\n" ^
          "chr1\trefseq\tmRNA\t21\t86\t.\t+\t.\tID=tx1;Parent=gene1\n" ^
          "chr1\trefseq\tfive_prime_UTR\t21\t26\t.\t+\t.\tID=u5_1;Parent=tx1\n" ^
          "chr1\trefseq\texon\t21\t44\t.\t+\t.\tID=e1;Parent=tx1\n" ^
          "chr1\trefseq\tCDS\t27\t44\t.\t+\t0\tID=c1;Parent=tx1\n" ^
          "chr1\trefseq\texon\t65\t86\t.\t+\t.\tID=e2;Parent=tx1\n" ^
          "chr1\trefseq\tCDS\t65\t76\t.\t+\t0\tID=c2;Parent=tx1\n" ^
          "chr1\trefseq\tthree_prime_UTR\t77\t86\t.\t+\t.\tID=u3_1;Parent=tx1\n" ^
          "chr1\trefseq\tgene\t121\t138\t.\t-\t.\tID=gene2;Name=BETA2\n" ^
          "chr1\trefseq\tmRNA\t121\t138\t.\t-\t.\tID=tx2;Parent=gene2\n" ^
          "chr1\trefseq\texon\t121\t138\t.\t-\t.\tID=e3;Parent=tx2\n" ^
          "chr1\trefseq\tCDS\t121\t138\t.\t-\t0\tID=c3;Parent=tx2\n"
        val gffParsed = BioGff.parse BioGff.defaultGff3Config gff3Text
        val geneModels = BioGff.buildGeneModels BioLimits.defaultLimits (#records gffParsed)
        val () = need (List.length geneModels = 2, "expected 2 GFF3 gene models")
        val gm1 = List.nth (geneModels, 0)
        val gm2 = List.nth (geneModels, 1)
        val tx1 = hd (#transcripts gm1)
        val tx2 = hd (#transcripts gm2)
        val tx1Seq = BioGff.extractTranscriptSeq (fasta, tx1)
        val cds1Seq = BioGff.extractCdsSeq (fasta, tx1)
        val cds2Seq = BioGff.extractCdsSeq (fasta, tx2)
        val prot1 = BioSeq.translate {code = BioSeq.standardCode, toStop = true, cds = true} cds1Seq
        val prot2 = BioSeq.translate {code = BioSeq.standardCode, toStop = true, cds = true} cds2Seq
        val () = need (BioSeq.toString cds1Seq = "ATGGCTAGCGAAAGCTTTCGCCACAAATAA",
                       "unexpected spliced CDS1: " ^ BioSeq.toString cds1Seq)
        val () = need (BioSeq.toString prot1 = "MASESFRHK",
                       "unexpected translated protein 1: " ^ BioSeq.toString prot1)
        val () = need (BioSeq.toString cds2Seq = "ATGCCCAAAGGGTTTTAA",
                       "unexpected minus-strand CDS2: " ^ BioSeq.toString cds2Seq)
        val () = need (BioSeq.toString prot2 = "MPKGF",
                       "unexpected translated protein 2: " ^ BioSeq.toString prot2)
        val () = BioFasta.closeIndexed fasta

        (* 3. BED Peaks + GenBank Feature Extraction *)
        val bedText =
          "chr1\t15\t40\tpeak_promoter1\t850\t+\n" ^
          "chr1\t60\t80\tpeak_exon2\t620\t+\n" ^
          "chr1\t130\t160\tpeak_beta2\t740\t-\n" ^
          "chr2\t10\t50\tpeak_chr2\t500\t+\n"
        val bedRecs = BioBed.parse BioBed.defaultReadConfig bedText
        val () = need (List.length bedRecs = 4, "expected 4 BED peaks")

        val gbRec : BioGenBank.record = {
          locus = "SYNCHR1",
          moleculeType = "DNA",
          topology = BioGenBank.Linear,
          division = "SYN",
          date = SOME "21-DEC-2026",
          definition = "Synthetic locus containing ALPHA1.",
          accession = "chr1",
          version = SOME "chr1.1",
          keywords = ["synthetic", "genomics"],
          organism = SOME "Synthetic test",
          taxonomy = ["Artificial sequences"],
          references = [],
          comments = ["GenBank feature table projection demo"],
          features = [{
            key = "CDS",
            location = BioGenBank.Join [
              BioGenBank.Span {accession = NONE, start = BioGenBank.Exact (i64 "26"), stop = BioGenBank.Exact (i64 "44"), betweenBases = false},
              BioGenBank.Span {accession = NONE, start = BioGenBank.Exact (i64 "64"), stop = BioGenBank.Exact (i64 "76"), betweenBases = false}
            ],
            qualifiers = [("gene", SOME "ALPHA1"), ("product", SOME "alpha-1 factor")]
          }],
          seq = BioSeq.fromString BioSeq.Dna chr1SeqStr
        }
        val gbText = BioGenBank.formatRecords BioGenBank.GenBank [gbRec]
        val gbParsed = BioGenBank.parse BioGenBank.defaultReadConfig BioGenBank.GenBank gbText
        val () = need (List.length gbParsed = 1, "expected 1 GenBank record")
        val gbFeatSeq = BioGenBank.extractFeatureSeq (hd gbParsed, hd (#features (hd gbParsed)))
        val () = need (BioSeq.toString gbFeatSeq = BioSeq.toString cds1Seq,
                       "GenBank extractFeatureSeq mismatch against GFF3 CDS")
        val gbAsGff = BioGenBank.toGff3 (hd gbParsed)
        val () = need (not (List.null gbAsGff), "GenBank toGff3 returned empty")

        (* 4. BioInterval Algebra: Spatial Index, Intersect, Subtract, Jaccard, Coverage *)
        val exonRecs = List.filter (fn (r : BioGff.record) => #featureType r = "exon") (#records gffParsed)
        val exonEntries = BioGff.toEntries exonRecs
        val peakEntries = BioBed.toEntries bedRecs
        val exonRegs = List.map #region exonEntries
        val peakRegs = List.map #region peakEntries

        val exonIdx = BioInterval.build exonEntries
        val hitsWin = BioInterval.query {strandAware = false} (exonIdx, mkReg ("chr1", 0, 100, BioCoord.Unstranded))
        val () = need (List.length hitsWin = 2, "expected 2 exons in chr1:0-100")

        val isects = BioInterval.intersect {strandAware = false, minOverlapFracA = NONE, minOverlapFracB = NONE}
          (exonEntries, peakEntries)
        val subRegs = BioInterval.subtract {strandAware = false} (exonRegs, peakRegs)
        val jacc = BioInterval.jaccard {strandAware = false} (exonRegs, peakRegs)
        val cov = BioInterval.coverage {strandAware = false} (exonEntries, peakEntries)
        (* Exon1: [20, 44) = 24 bp; Peak1: [15, 40) -> overlap [20, 40) = 20 bp.
           Exon2: [64, 86) = 22 bp; Peak2: [60, 80) -> overlap [64, 80) = 16 bp.
           Exon3: [120, 138) = 18 bp; Peak3: [130, 160) -> overlap [130, 138) = 8 bp.
           Total exon bp = 64; Total peak bp = 25+20+30+40 = 115; Intersection = 44 bp; Union = 135 bp. *)
        val () = need (List.length isects = 3, "expected 3 exon-peak intersections")
        val () = need (#intersectionBases jacc = IntInf.fromInt 44,
                       "expected 44 intersection bases, got " ^ IntInf.toString (#intersectionBases jacc))
        val () = need (#unionBases jacc = IntInf.fromInt 135,
                       "expected 135 union bases, got " ^ IntInf.toString (#unionBases jacc))
        val () = need (approx (#jaccard jacc, 44.0 / 135.0), "unexpected jaccard similarity")
        val () = need (not (List.null subRegs) andalso List.length cov = 3, "expected non-empty subtract & coverage")

        (* 5. Binary BigWig Write + Zoom Queries *)
        val chromSizes : BioInterval.genome_sizes = [("chr1", i64 "200"), ("chr2", i64 "120")]
        val bwCfg = BioBigWig.defaultWriteConfig chromSizes
        val wigSignal : BioBigWig.wig_interval list = [
          {region = mkReg ("chr1", 0, 20, BioCoord.Unstranded), value = 2.0},
          {region = mkReg ("chr1", 20, 40, BioCoord.Unstranded), value = 18.0},
          {region = mkReg ("chr1", 40, 60, BioCoord.Unstranded), value = 4.0},
          {region = mkReg ("chr1", 60, 80, BioCoord.Unstranded), value = 14.0},
          {region = mkReg ("chr1", 80, 120, BioCoord.Unstranded), value = 3.0},
          {region = mkReg ("chr1", 120, 160, BioCoord.Unstranded), value = 16.0},
          {region = mkReg ("chr1", 160, 200, BioCoord.Unstranded), value = 2.0},
          {region = mkReg ("chr2", 0, 60, BioCoord.Unstranded), value = 8.0}
        ]
        val bwPath = OS.Path.concat (dir, "signal.bw")
        val bwSink = ByteSink.toFile bwPath
        val () = BioBigWig.writeBigWig bwCfg (wigSignal, bwSink)
        val () = ByteSink.close bwSink

        val bwReader = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromFile bwPath)
        val bwHdr = BioBigWig.headerOf bwReader
        val () = need (#kind bwHdr = BioBigWig.BigWig, "expected BigWig kind")
        val () = need (Vector.length (#zoomLevels bwHdr) >= 1, "expected at least 1 zoom level")
        val qWig = BioBigWig.queryWig (bwReader, mkReg ("chr1", 0, 200, BioCoord.Unstranded))
        val qBins = BioBigWig.queryWigBins {
          region = mkReg ("chr1", 0, 160, BioCoord.Unstranded),
          bins = 4
        } bwReader
        (* Bin0 [0,40): (20*2 + 20*18)/40 = 10.0; Bin1 [40,80): (20*4 + 20*14)/40 = 9.0;
           Bin2 [80,120): 3.0; Bin3 [120,160): 16.0 *)
        val () = need (List.length qWig = 7, "expected 7 BigWig intervals on chr1")
        val () = need (Vector.length qBins = 4, "expected 4 summary bins")
        val () = need (approx (#mean (Vector.sub (qBins, 0)), 10.0)
                       andalso approx (#mean (Vector.sub (qBins, 1)), 9.0)
                       andalso approx (#mean (Vector.sub (qBins, 2)), 3.0)
                       andalso approx (#mean (Vector.sub (qBins, 3)), 16.0),
                       "BigWig zoom bin means mismatch")
        val () = BioBigWig.closeReader bwReader

        (* 6. Multi-Track Genome Browser Rendering via BioVizTrack -> SVG 2 *)
        val book = FontBook.default ()
        val win = mkReg ("chr1", 0, 200, BioCoord.Unstranded)
        val trackCfg = BioVizTrack.defaultConfig win
        val tracks = [
          BioVizTrack.RulerTrack {label = "chr1:1-200"},
          BioVizTrack.GeneTrack {label = "RefSeq Genes", models = geneModels, heightPt = 48.0},
          BioVizTrack.BedTrack {label = "ChIP Peaks", records = List.take (bedRecs, 3), heightPt = 26.0},
          BioVizTrack.SignalTrack {
            label = "BigWig Coverage",
            intervals = qWig,
            yRange = SOME (0.0, 20.0),
            fill = NONE,
            heightPt = 44.0
          }
        ]
        val svgDoc = BioVizTrack.toSvg (book, trackCfg, tracks)
        val () = need (SvgValidate.isValid Svg.Svg2 svgDoc, "BioVizTrack SVG failed SvgValidate")
        val svgText = Svg.toString svgDoc
        val () = need (String.isSubstring "<svg" svgText
                       andalso String.isSubstring "ALPHA1" svgText
                       andalso String.isSubstring "BigWig Coverage" svgText,
                       "rendered SVG missing expected track labels")

        val scene = BioVizTrack.toDraw (book, trackCfg, tracks)
        val svgFromDraw = SvgDraw.fromDraw scene
        val () = need (SvgValidate.isValid Svg.Svg2 svgFromDraw, "SvgDraw.fromDraw SVG failed SvgValidate")

        val svgPath = OS.Path.concat (dir, "genome_tracks.svg")
        val () = writeText (svgPath, svgText)

        val () =
          print ("Genome Intervals, Gene Models & BigWig Summary\n" ^
                 "  GFF3 gene models: " ^ Int.toString (List.length geneModels) ^
                 " (tx1=" ^ Int.toString (BioSeq.length tx1Seq) ^ " nt, CDS1=" ^ BioSeq.toString prot1 ^
                 ", CDS2=" ^ BioSeq.toString prot2 ^ ")\n" ^
                 "  GenBank feature extraction matches GFF3 CDS (" ^ Int.toString (BioSeq.length gbFeatSeq) ^ " nt)\n" ^
                 "  BioInterval: intersections=" ^ Int.toString (List.length isects) ^
                 ", Jaccard=" ^ fmt2 (#jaccard jacc) ^
                 " (" ^ IntInf.toString (#intersectionBases jacc) ^ "/" ^ IntInf.toString (#unionBases jacc) ^ " bp)\n" ^
                 "  BigWig: zoomLevels=" ^ Int.toString (Vector.length (#zoomLevels bwHdr)) ^
                 ", chr1 bins=[" ^ fmt2 (#mean (Vector.sub (qBins, 0))) ^ ", " ^
                 fmt2 (#mean (Vector.sub (qBins, 1))) ^ ", " ^
                 fmt2 (#mean (Vector.sub (qBins, 2))) ^ ", " ^
                 fmt2 (#mean (Vector.sub (qBins, 3))) ^ "]\n" ^
                 "  Multi-track SVG 2: " ^ Int.toString (String.size svgText) ^
                 " bytes (SvgValidate OK)\n")
        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (signal.bw, genome_tracks.svg)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: genome_intervals_and_bigwig [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GenomeIntervalsAndBigWigExample.main ()
