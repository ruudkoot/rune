(* libraries: test/unit bio bio/io bio/plot color font draw svg svg/draw viz plot *)
(* Unit tests for lib/bio/plot: BioVizTheme, BioVizPhylo, BioVizTrack, and BioVizPlot. *)
structure BioPlotTests =
struct
  val check = Expect.that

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

  (* ---- 1. BioVizTheme ---- *)
  fun testBioVizTheme () =
    let
      val themes : BioVizTheme.t list = [
        BioVizTheme.publication,
        BioVizTheme.dark,
        BioVizTheme.grayscale,
        BioVizTheme.withBase VizTheme.dark BioVizTheme.publication
      ]
      val bases = [#"A", #"C", #"G", #"T", #"U", #"N"]
      val aas = [#"A", #"D", #"E", #"K", #"R", #"F", #"W", #"X"]
      val palettes = [BioVizTheme.ClustalX, BioVizTheme.RasMol, BioVizTheme.Hydrophobicity, BioVizTheme.Zappo]
      val darkRebased = BioVizTheme.withBase VizTheme.dark BioVizTheme.publication
    in
      check ("BioVizTheme presets, withBase, nucleotideColor, proteinColor, qualColor, cladePalette",
             #name (#base darkRebased) = "dark"
             andalso Color.contrastRatio (#background (#base darkRebased), #branchStroke darkRebased) >= 3.0
             andalso List.all (fn th =>
               Vector.length (#cladePalette th) >= 4
               andalso List.all (fn b => let val _ = #nucleotideColor th b in true end) bases
               andalso List.all (fn pal =>
                 List.all (fn aa => let val _ = #proteinColor th pal aa in true end) aas) palettes
               andalso (let val _ = #qualColor th 0 val _ = #qualColor th 30 in true end))
               themes)
    end

  (* ---- 2. BioVizPhylo ---- *)
  fun testBioVizPhylo () =
    let
      val book = FontBook.default ()
      val t = BioPhylo.parseNewick BioLimits.defaultLimits "((A:0.1,B:0.2)95:0.3,(C:0.4,D:0.5)80:0.6);"
      val layouts = [
        BioVizPhylo.Rectangular,
        BioVizPhylo.Slanted,
        BioVizPhylo.Circular,
        BioVizPhylo.Fan {startDeg = 15.0, sweepDeg = 270.0}
      ]
      val baseCfg = BioVizPhylo.defaultConfig
      fun renderLayout lay =
        let
          val cfg : BioVizPhylo.config = {
            layout = lay,
            useBranchLengths = true,
            widthPt = #widthPt baseCfg,
            heightPt = #heightPt baseCfg,
            title = SOME "Tree",
            showTipLabels = true,
            showSupport = true,
            minSupportToShow = 50.0,
            showScaleBar = true,
            highlights = [],
            collapsedNodes = [],
            tipColors = [("A", Color.black)],
            theme = BioVizTheme.publication
          }
          val sc = BioVizPhylo.toDraw (book, cfg, t)
          val pan = BioVizPhylo.toPanel (cfg, t)
          val panSc = VizFigure.toDraw book (VizFigure.single pan)
          val svgDoc = SvgDraw.fromDraw sc
          val svgStr = Svg.toString svgDoc
        in
          #widthPt sc > 0.0 andalso #heightPt sc > 0.0
          andalso Option.isSome (#background sc)
          andalso #widthPt panSc > 0.0
          andalso SvgValidate.isValid Svg.Svg2 svgDoc
          andalso String.isSubstring "<svg" svgStr
          andalso String.isSubstring "<path" svgStr
        end
    in
      check ("BioVizPhylo all 4 layouts render to Draw.scene, VizFigure.panel, and SvgDraw SVG",
             List.all renderLayout layouts)
    end

  (* ---- 3. BioVizTrack ---- *)
  fun testBioVizTrack () =
    let
      val book = FontBook.default ()
      val win = mkReg ("chr1", "0", "100", BioCoord.Unstranded)
      val cfg = BioVizTrack.defaultConfig win

      val gffRecs = #records (BioGff.parse BioGff.defaultGff3Config
        "chr1\tsrc\tgene\t10\t90\t.\t+\t.\tID=g1;Name=GENE1\n\
        \chr1\tsrc\tmRNA\t10\t90\t.\t+\t.\tID=tx1;Parent=g1\n\
        \chr1\tsrc\texon\t10\t30\t.\t+\t.\tID=e1;Parent=tx1\n\
        \chr1\tsrc\tCDS\t15\t30\t.\t+\t0\tID=c1;Parent=tx1\n\
        \chr1\tsrc\texon\t60\t90\t.\t+\t.\tID=e2;Parent=tx1\n")
      val models = BioGff.buildGeneModels BioLimits.defaultLimits gffRecs
      val bedRecs = BioBed.parse BioBed.defaultReadConfig "chr1\t10\t40\tpeak1\t500\t+\n"
      val sigItems : BioBigWig.wig_interval list = [
        {region = mkReg ("chr1", "0", "50", BioCoord.Unstranded), value = 4.5},
        {region = mkReg ("chr1", "50", "100", BioCoord.Unstranded), value = 9.0}
      ]
      val pileCols : BioPileup.column list = [{
        refId = 0, chrom = "chr1", pos = BioCoord.posFromZero (i64 "25"),
        refBase = SOME #"A", depth = 2,
        calls = Vector.fromList [
          {base = SOME #"A", qual = 35, mapq = 60, strand = BioCoord.Plus, isReadStart = false, isReadEnd = false, indelAfter = NONE},
          {base = SOME #"G", qual = 35, mapq = 60, strand = BioCoord.Minus, isReadStart = false, isReadEnd = false, indelAfter = NONE}
        ]
      }]
      val samHdr : BioSam.header = {
        version = "1.6", sortOrder = BioSam.SortCoordinate, groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = i64 "100", md5 = NONE, uri = NONE, extra = []}],
        readGroups = [], programs = [], comments = []
      }
      val samRecs : BioSam.record list = [{
        qname = "r1", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "10")),
        mapq = SOME 60, cigar = BioSam.parseCigar "20M", mateRefId = NONE, matePos = NONE,
        tlen = i64 "0", seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGTACGT"),
        qual = NONE, aux = []
      }]
      val vcfRecs : BioVcf.record list = [{
        chrom = "chr1", pos = BioCoord.posFromZero (i64 "25"), ids = ["rs1"],
        refAllele = "A", altAlleles = [BioVcf.AltBases "G"], qual = SOME 50.0,
        filters = ["PASS"], info = [], formatKeys = [], samples = Vector.fromList []
      }]

      val tracks = [
        BioVizTrack.RulerTrack {label = "chr1"},
        BioVizTrack.GeneTrack {label = "Genes", models = models, heightPt = 40.0},
        BioVizTrack.BedTrack {label = "BED", records = bedRecs, heightPt = 24.0},
        BioVizTrack.SignalTrack {label = "Coverage", intervals = sigItems, yRange = SOME (0.0, 10.0), fill = NONE, heightPt = 40.0},
        BioVizTrack.PileupTrack {label = "Pileup", columns = pileCols, heightPt = 36.0},
        BioVizTrack.AlignmentTrack {label = "Reads", header = samHdr, records = samRecs, reference = NONE, maxRows = 5, heightPt = 40.0},
        BioVizTrack.VariantTrack {label = "Variants", records = vcfRecs, heightPt = 30.0}
      ]
      val sc = BioVizTrack.toDraw (book, cfg, tracks)
      val panSc = VizFigure.toDraw book (VizFigure.single (BioVizTrack.toPanel (cfg, tracks)))
      val svgDoc = SvgDraw.fromDraw sc
      val svgStr = Svg.toString svgDoc
    in
      check ("BioVizTrack all 7 track types render cleanly to Draw, Panel, and SvgDraw SVG",
             #widthPt sc > 0.0 andalso #heightPt sc > 0.0
             andalso Option.isSome (#background sc)
             andalso #heightPt panSc > 0.0
             andalso SvgValidate.isValid Svg.Svg2 svgDoc
             andalso String.isSubstring "<svg" svgStr
             andalso String.isSubstring "<path" svgStr)
    end

  (* ---- 4. BioVizPlot ---- *)
  fun testBioVizPlot () =
    let
      val book = FontBook.default ()
      val seqX = BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGT"
      val seqY = BioSeq.fromString BioSeq.Dna "ACGTACGTTTACGTACGT"
      val dp = BioVizPlot.dotplot ({
        title = SOME "Dotplot", xLabel = "X", yLabel = "Y",
        kmerSize = 4, checkRevComp = true,
        widthPt = 240.0, heightPt = 240.0, theme = BioVizTheme.publication
      }, seqX, seqY)
      val dpSc = VizFigure.toDraw book (VizFigure.single (Plot.toPanel dp))

      val msa = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [
          {id = "s1", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGTACGT"},
          {id = "s2", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGTAGGT"},
          {id = "s3", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGTACGT"}
        ],
        meta = NONE
      }
      val logoCfg : BioVizPlot.msa_logo_config = {
        title = SOME "MSA Logo",
        startCol = 0, endCol = NONE,
        showLogo = true, showConservation = true,
        proteinPalette = BioVizTheme.ClustalX,
        widthPt = 320.0, theme = BioVizTheme.publication
      }
      val logoSc = BioVizPlot.msaLogoToDraw (book, logoCfg, msa)
      val logoPanSc = VizFigure.toDraw book (VizFigure.single (BioVizPlot.msaLogoToPanel (logoCfg, msa)))

      val hits : BioPopGen.gwas_hit list = [
        {chrom = "1", pos = BioCoord.posFromZero (i64 "100"), id = SOME "rs1", beta = 0.5, se = 0.1, stat = 5.0, pValue = 1.0E~9, negLog10P = 9.0, maf = 0.2, nSamples = 1000},
        {chrom = "1", pos = BioCoord.posFromZero (i64 "500"), id = SOME "rs2", beta = 0.1, se = 0.1, stat = 1.0, pValue = 0.3, negLog10P = 0.52, maf = 0.3, nSamples = 1000},
        {chrom = "2", pos = BioCoord.posFromZero (i64 "200"), id = SOME "rs3", beta = ~0.4, se = 0.1, stat = ~4.0, pValue = 1.0E~6, negLog10P = 6.0, maf = 0.15, nSamples = 1000}
      ]
      val manPlot = BioVizPlot.manhattanPlot ({
        title = SOME "Manhattan", genomeWideP = 5.0E~8, suggestiveP = 1.0E~5,
        annotateTopN = 1, widthPt = 400.0, heightPt = 200.0, theme = BioVizTheme.publication
      }, hits)
      val manSc = VizFigure.toDraw book (VizFigure.single (Plot.toPanel manPlot))

      val volPts : BioVizPlot.volcano_point list = [
        {label = SOME "GENE1", log2Fc = 2.5, pValue = 1.0E~5},
        {label = SOME "GENE2", log2Fc = ~2.0, pValue = 1.0E~4},
        {label = NONE, log2Fc = 0.2, pValue = 0.4}
      ]
      val volPlot = BioVizPlot.volcanoPlot ({
        title = SOME "Volcano", fcThreshold = 1.0, pThreshold = 0.01,
        annotateTopN = 2, widthPt = 280.0, heightPt = 240.0, theme = BioVizTheme.publication
      }, volPts)
      val volSc = VizFigure.toDraw book (VizFigure.single (Plot.toPanel volPlot))

      val qqPlot = BioVizPlot.gwasQqPlot {
        title = SOME "QQ", widthPt = 240.0, heightPt = 240.0, theme = BioVizTheme.publication
      } (Vector.fromList [1.0E~9, 1.0E~6, 0.05, 0.3, 0.8])
      val qqSc = VizFigure.toDraw book (VizFigure.single (Plot.toPanel qqPlot))
    in
      check ("BioVizPlot dotplot, msaLogo, Manhattan, Volcano, QQ render non-empty scenes",
             #widthPt dpSc > 0.0
             andalso #widthPt logoSc > 0.0 andalso Option.isSome (#background logoSc)
             andalso #widthPt logoPanSc > 0.0
             andalso #widthPt manSc > 0.0
             andalso #widthPt volSc > 0.0
             andalso #widthPt qqSc > 0.0)
    end

  val tests =
    Test.describe "bio/plot"
      [Test.it "BioVizTheme" testBioVizTheme,
       Test.it "BioVizPhylo" testBioVizPhylo,
       Test.it "BioVizTrack" testBioVizTrack,
       Test.it "BioVizPlot" testBioVizPlot]
end

structure BioPlotMain = Main (struct val name = "bio/plot" val tests = BioPlotTests.tests end)
val () = BioPlotMain.main ()
