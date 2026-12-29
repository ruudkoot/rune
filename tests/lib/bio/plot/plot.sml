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

  fun raisesBioKind (expectedKind : BioError.kind) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle BioError.BioError {kind, ...} => kind = expectedKind

  (* ---- 5. BioVizPhylo Hardening ---- *)
  fun testBioVizPhyloHardening () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val baseCfg = BioVizPhylo.defaultConfig

      (* Deep caterpillar tree (2500 levels) — tests iterative layout (no stack overflow, O(N) cladogram) *)
      fun buildDeepTree (depth : int) : BioPhylo.tree =
        let
          fun loop (k, acc) =
            if k >= depth then acc
            else
              let
                val leaf = BioPhylo.Node {
                  id = 2 * k + 1, name = SOME ("T" ^ Int.toString k),
                  branchLength = SOME 0.1, support = NONE, meta = [], children = []
                }
                val internal = BioPhylo.Node {
                  id = 2 * k + 2, name = NONE,
                  branchLength = SOME 0.05, support = NONE, meta = [], children = [leaf, acc]
                }
              in
                loop (k + 1, internal)
              end
          val tip0 = BioPhylo.Node {
            id = 0, name = SOME "T0", branchLength = SOME 0.1, support = NONE, meta = [], children = []
          }
        in
          {name = SOME "deep", rooted = true, root = loop (0, tip0)}
        end
      val deepTree = buildDeepTree 1500
      val deepCladCfg : BioVizPhylo.config = {
        layout = BioVizPhylo.Rectangular,
        useBranchLengths = false,
        widthPt = 400.0,
        heightPt = 300.0,
        title = NONE,
        showTipLabels = false,
        showSupport = false,
        minSupportToShow = 0.0,
        showScaleBar = false,
        highlights = [],
        collapsedNodes = [],
        tipColors = [],
        theme = BioVizTheme.publication
      }
      val deepBlCfg : BioVizPhylo.config = {
        layout = BioVizPhylo.Rectangular,
        useBranchLengths = true,
        widthPt = 400.0,
        heightPt = 300.0,
        title = NONE,
        showTipLabels = false,
        showSupport = false,
        minSupportToShow = 0.0,
        showScaleBar = true,
        highlights = [],
        collapsedNodes = [],
        tipColors = [],
        theme = BioVizTheme.publication
      }
      val scDeepClad = BioVizPhylo.toDraw (book, deepCladCfg, deepTree)
      val scDeepBl = BioVizPhylo.toDraw (book, deepBlCfg, deepTree)

      (* Single-leaf tree, polytomy, NaN/+Inf/negative/zero branch lengths, huge support *)
      val soloTree : BioPhylo.tree = {
        name = NONE, rooted = true,
        root = BioPhylo.Node {
          id = 0, name = SOME "Solo", branchLength = SOME 0.5, support = NONE, meta = [], children = []
        }
      }
      val weirdTree : BioPhylo.tree = {
        name = NONE, rooted = true,
        root = BioPhylo.Node {
          id = 0, name = NONE, branchLength = NONE, support = SOME posInf, meta = [],
          children = [
            BioPhylo.Node {id = 1, name = SOME "A", branchLength = SOME nan, support = NONE, meta = [], children = []},
            BioPhylo.Node {id = 2, name = SOME "B", branchLength = SOME posInf, support = NONE, meta = [], children = []},
            BioPhylo.Node {id = 3, name = SOME "C", branchLength = SOME ~2.5, support = NONE, meta = [], children = []},
            BioPhylo.Node {id = 4, name = NONE, branchLength = SOME 0.0, support = SOME 1.0e20, meta = [], children = [
              BioPhylo.Node {id = 5, name = SOME "D", branchLength = SOME 0.0, support = NONE, meta = [], children = []}
            ]}
          ]
        }
      }
      val emptyPalTheme : BioVizTheme.t = {
        base = #base BioVizTheme.publication,
        nucleotideColor = #nucleotideColor BioVizTheme.publication,
        proteinColor = #proteinColor BioVizTheme.publication,
        qualColor = #qualColor BioVizTheme.publication,
        exonFill = #exonFill BioVizTheme.publication,
        cdsFill = #cdsFill BioVizTheme.publication,
        utrFill = #utrFill BioVizTheme.publication,
        intronStroke = #intronStroke BioVizTheme.publication,
        plusStrandFill = #plusStrandFill BioVizTheme.publication,
        minusStrandFill = #minusStrandFill BioVizTheme.publication,
        mismatchFill = #mismatchFill BioVizTheme.publication,
        indelStroke = #indelStroke BioVizTheme.publication,
        branchStroke = #branchStroke BioVizTheme.publication,
        cladePalette = Vector.fromList []
      }
      val collapseCfg : BioVizPhylo.config = {
        layout = BioVizPhylo.Circular,
        useBranchLengths = true,
        widthPt = 360.0,
        heightPt = 360.0,
        title = SOME "Weird",
        showTipLabels = true,
        showSupport = true,
        minSupportToShow = 0.0,
        showScaleBar = true,
        highlights = [{nodeId = 0, label = SOME "Root", fill = Color.black}],
        collapsedNodes = [(4, "Clade4")],
        tipColors = [],
        theme = emptyPalTheme
      }
      val scSolo = BioVizPhylo.toDraw (book, baseCfg, soloTree)
      val scWeirdRect = BioVizPhylo.toDraw (book, baseCfg, weirdTree)
      val scWeirdCirc = BioVizPhylo.toDraw (book, collapseCfg, weirdTree)

      (* Invalid Fan sweepDeg / NaN angles rejected cleanly *)
      val badFanOk =
        raisesBioKind BioError.InvalidArgument (fn () =>
          BioVizPhylo.toDraw (book, {
            layout = BioVizPhylo.Fan {startDeg = 0.0, sweepDeg = 1.0e9},
            useBranchLengths = true, widthPt = 300.0, heightPt = 300.0,
            title = NONE, showTipLabels = false, showSupport = false,
            minSupportToShow = 0.0, showScaleBar = false,
            highlights = [], collapsedNodes = [], tipColors = [],
            theme = BioVizTheme.publication
          }, soloTree))
        andalso raisesBioKind BioError.InvalidArgument (fn () =>
          BioVizPhylo.toDraw (book, {
            layout = BioVizPhylo.Fan {startDeg = nan, sweepDeg = 180.0},
            useBranchLengths = true, widthPt = 300.0, heightPt = 300.0,
            title = NONE, showTipLabels = false, showSupport = false,
            minSupportToShow = 0.0, showScaleBar = false,
            highlights = [], collapsedNodes = [], tipColors = [],
            theme = BioVizTheme.publication
          }, soloTree))
    in
      check ("BioVizPhylo deep tree (1500 depth) renders without stack overflow in cladogram and phylogram modes",
        #widthPt scDeepClad > 0.0 andalso #widthPt scDeepBl > 0.0);
      check ("BioVizPhylo handles single-leaf, polytomy, NaN/+Inf/neg/zero branches, huge support, and empty cladePalette",
        #widthPt scSolo > 0.0 andalso #widthPt scWeirdRect > 0.0 andalso #widthPt scWeirdCirc > 0.0);
      check ("BioVizPhylo rejects excessive or NaN Fan angles", badFanOk)
    end

  (* ---- 6. BioVizTrack Hardening ---- *)
  fun testBioVizTrackHardening () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val win = mkReg ("chr1", "0", "10000", BioCoord.Unstranded)
      val cfg0 = BioVizTrack.defaultConfig win
      val emptyPalTheme : BioVizTheme.t = {
        base = #base BioVizTheme.publication,
        nucleotideColor = #nucleotideColor BioVizTheme.publication,
        proteinColor = #proteinColor BioVizTheme.publication,
        qualColor = #qualColor BioVizTheme.publication,
        exonFill = #exonFill BioVizTheme.publication,
        cdsFill = #cdsFill BioVizTheme.publication,
        utrFill = #utrFill BioVizTheme.publication,
        intronStroke = #intronStroke BioVizTheme.publication,
        plusStrandFill = #plusStrandFill BioVizTheme.publication,
        minusStrandFill = #minusStrandFill BioVizTheme.publication,
        mismatchFill = #mismatchFill BioVizTheme.publication,
        indelStroke = #indelStroke BioVizTheme.publication,
        branchStroke = #branchStroke BioVizTheme.publication,
        cladePalette = Vector.fromList []
      }
      val cfgEmptyPal : BioVizTrack.config = {
        window = win, widthPt = 500.0, title = SOME "Hardening",
        trackGapPt = 6.0, theme = emptyPalTheme
      }

      (* Dense 5000-item signal (with NaN/Inf) + pileup (with neg depth) + variants (with NaN qual) *)
      val sigDense =
        {region = mkReg ("chr1", "0", "10", BioCoord.Unstranded), value = nan} ::
        {region = mkReg ("chr1", "10", "20", BioCoord.Unstranded), value = posInf} ::
        {region = mkReg ("chr1", "20", "30", BioCoord.Unstranded), value = negInf} ::
        List.tabulate (5000, fn i =>
          let
            val s = Int.toString (i * 2)
            val e = Int.toString (i * 2 + 2)
          in {region = mkReg ("chr1", s, e, BioCoord.Unstranded), value = Real.fromInt (i mod 20)} end)
      val pileDense =
        List.tabulate (5000, fn i => {
          refId = 0, chrom = "chr1", pos = BioCoord.posFromZero (Int64.fromInt (i * 2)),
          refBase = SOME #"A", depth = if i = 0 then ~5 else i mod 30,
          calls = Vector.fromList []
        })
      val vcfDense =
        List.tabulate (5000, fn i => {
          chrom = "chr1", pos = BioCoord.posFromZero (Int64.fromInt (i * 2)),
          ids = ["rs" ^ Int.toString i], refAllele = "A", altAlleles = [BioVcf.AltBases "G"],
          qual = if i = 0 then SOME nan else SOME 40.0,
          filters = ["PASS"], info = [], formatKeys = [], samples = Vector.fromList []
        })

      (* Huge 100000000M CIGAR op against short ref — must complete in O(1), not loop 100M times *)
      val samHdr : BioSam.header = {
        version = "1.6", sortOrder = BioSam.SortCoordinate, groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = i64 "200000000", md5 = NONE, uri = NONE, extra = []}],
        readGroups = [], programs = [], comments = []
      }
      val hugeCigarRec : BioSam.record = {
        qname = "hugeCigar", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "0")),
        mapq = SOME 60, cigar = [BioSam.Match 100000000], mateRefId = NONE, matePos = NONE,
        tlen = i64 "0", seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGT"),
        qual = NONE, aux = []
      }
      val refSeq = BioSeq.fromString BioSeq.Dna "TTTTACGTACGTACGT"

      val sc = BioVizTrack.toDraw (book, cfgEmptyPal, [
        BioVizTrack.RulerTrack {label = "chr1"},
        BioVizTrack.SignalTrack {label = "DenseSig", intervals = sigDense, yRange = NONE, fill = NONE, heightPt = 36.0},
        BioVizTrack.PileupTrack {label = "DensePile", columns = pileDense, heightPt = 36.0},
        BioVizTrack.AlignmentTrack {
          label = "HugeCigar", header = samHdr, records = [hugeCigarRec],
          reference = SOME refSeq, maxRows = 100000, heightPt = 36.0
        },
        BioVizTrack.VariantTrack {label = "DenseVar", records = vcfDense, heightPt = 30.0}
      ])

      val badArgsOk =
        raisesBioKind BioError.InvalidArgument (fn () =>
          BioVizTrack.toDraw (book, {
            window = win, widthPt = 500.0, title = NONE, trackGapPt = posInf, theme = BioVizTheme.publication
          }, []))
        andalso raisesBioKind BioError.InvalidArgument (fn () =>
          BioVizTrack.toDraw (book, cfg0, [
            BioVizTrack.SignalTrack {label = "Bad", intervals = [], yRange = SOME (nan, 1.0), fill = NONE, heightPt = 36.0}
          ]))
        andalso raisesBioKind BioError.InvalidArgument (fn () =>
          BioVizTrack.toDraw (book, cfg0, [
            BioVizTrack.BedTrack {label = "BadH", records = [], heightPt = posInf}
          ]))
    in
      check ("BioVizTrack handles NaN/Inf signals, dense 5k binned tracks, 100M CIGAR op, and empty cladePalette",
        #widthPt sc > 0.0 andalso #heightPt sc > 0.0 andalso Real.isFinite (#heightPt sc));
      check ("BioVizTrack rejects non-finite trackGapPt, yRange, and track heightPt", badArgsOk)
    end

  (* ---- 7. BioVizPlot Hardening ---- *)
  fun testBioVizPlotHardening () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0

      (* 1. Dotplot homopolymer OOM bomb raises LimitExceeded; empty/short sequence renders cleanly *)
      val homo = BioSeq.fromString BioSeq.Dna (CharVector.tabulate (600, fn _ => #"A"))
      val dpBombOk = raisesBioKind BioError.LimitExceeded (fn () =>
        BioVizPlot.dotplot ({
          title = NONE, xLabel = "X", yLabel = "Y", kmerSize = 4, checkRevComp = false,
          widthPt = 200.0, heightPt = 200.0, theme = BioVizTheme.publication
        }, homo, homo))
      val shortSeq = BioSeq.fromString BioSeq.Dna "AC"
      val dpShort = BioVizPlot.dotplot ({
        title = NONE, xLabel = "X", yLabel = "Y", kmerSize = 5, checkRevComp = true,
        widthPt = 200.0, heightPt = 200.0, theme = BioVizTheme.publication
      }, shortSeq, shortSeq)
      val dpShortSc = Plot.toDraw book (Plot.single dpShort)

      (* 2. MSA Logo: all-gap columns (no 0*log2(0)=NaN), inverted slice, Custom alphabet, huge MSA limit *)
      val gapMsa = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [
          {id = "s1", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "--AC--"},
          {id = "s2", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "--AG--"}
        ],
        meta = NONE
      }
      val gapSc = BioVizPlot.msaLogoToDraw (book, {
        title = SOME "Gaps", startCol = 0, endCol = NONE,
        showLogo = true, showConservation = true,
        proteinPalette = BioVizTheme.ClustalX, widthPt = 260.0, theme = BioVizTheme.publication
      }, gapMsa)
      val invSliceSc = BioVizPlot.msaLogoToDraw (book, {
        title = NONE, startCol = 5, endCol = SOME 2,
        showLogo = true, showConservation = true,
        proteinPalette = BioVizTheme.ClustalX, widthPt = 260.0, theme = BioVizTheme.publication
      }, gapMsa)
      val wideRow = BioSeq.fromString BioSeq.Dna (CharVector.tabulate (20001, fn _ => #"A"))
      val wideMsa = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [{id = "r1", description = NONE, aligned = wideRow}],
        meta = NONE
      }
      val msaLimitOk = raisesBioKind BioError.LimitExceeded (fn () =>
        BioVizPlot.msaLogoToDraw (book, {
          title = NONE, startCol = 0, endCol = NONE,
          showLogo = true, showConservation = false,
          proteinPalette = BioVizTheme.ClustalX, widthPt = 300.0, theme = BioVizTheme.publication
        }, wideMsa))
      (* Windowed slice of wideMsa succeeds cleanly! *)
      val msaSlicedSc = BioVizPlot.msaLogoToDraw (book, {
        title = NONE, startCol = 10, endCol = SOME 30,
        showLogo = true, showConservation = true,
        proteinPalette = BioVizTheme.ClustalX, widthPt = 300.0, theme = BioVizTheme.publication
      }, wideMsa)

      (* 3. Volcano: pValue = 0.0 clamped finite; NaN / negative / >1 pValue skipped (not mapped to 300.0!) *)
      val volSanitize = BioVizPlot.volcanoPlot ({
        title = SOME "Volcano NaN Filter", fcThreshold = 1.0, pThreshold = 0.05,
        annotateTopN = 2, widthPt = 260.0, heightPt = 200.0, theme = BioVizTheme.publication
      }, [
        {label = SOME "GOOD", log2Fc = 2.0, pValue = 0.01},
        {label = SOME "BAD_NAN", log2Fc = 3.0, pValue = nan},
        {label = SOME "BAD_NEG", log2Fc = ~3.0, pValue = ~0.5},
        {label = SOME "BAD_INF", log2Fc = posInf, pValue = 0.001}
      ])
      val cfVol = Plot.compile book (Plot.single volSanitize)
      val (_, volYHi) = #yLim (Vector.sub (#panels2d cfVol, 0))
      val volZeroP = BioVizPlot.volcanoPlot ({
        title = SOME "Volcano p=0", fcThreshold = 1.0, pThreshold = 0.05,
        annotateTopN = 1, widthPt = 260.0, heightPt = 200.0, theme = BioVizTheme.publication
      }, [{label = SOME "ZERO_P", log2Fc = 3.0, pValue = 0.0}])
      val scVolZeroP = Plot.toDraw book (Plot.single volZeroP)
      val badVolThOk = raisesBioKind BioError.InvalidArgument (fn () =>
        BioVizPlot.volcanoPlot ({
          title = NONE, fcThreshold = 1.0, pThreshold = nan,
          annotateTopN = 0, widthPt = 260.0, heightPt = 200.0, theme = BioVizTheme.publication
        }, []))

      (* 4. Manhattan: empty, pValue=0 (+Inf negLog10P clamped), NaN hits skipped, bad thresholds rejected *)
      val manEdge = BioVizPlot.manhattanPlot ({
        title = SOME "Manhattan Edge", genomeWideP = 5.0e~8, suggestiveP = 1.0e~5,
        annotateTopN = 2, widthPt = 320.0, heightPt = 180.0, theme = BioVizTheme.publication
      }, [
        {chrom = "1", pos = BioCoord.posFromZero (i64 "100"), id = SOME "zeroP",
         beta = 0.5, se = 0.1, stat = 50.0, pValue = 0.0, negLog10P = posInf, maf = 0.2, nSamples = 100},
        {chrom = "2", pos = BioCoord.posFromZero (i64 "200"), id = SOME "nanHit",
         beta = 0.0, se = 0.1, stat = 0.0, pValue = nan, negLog10P = nan, maf = 0.2, nSamples = 100}
      ])
      val scManEdge = Plot.toDraw book (Plot.single manEdge)
      val scManEmpty = Plot.toDraw book (Plot.single (BioVizPlot.manhattanPlot ({
        title = NONE, genomeWideP = 5.0e~8, suggestiveP = 1.0e~5,
        annotateTopN = 0, widthPt = 320.0, heightPt = 180.0, theme = BioVizTheme.publication
      }, [])))
      val badManThOk = raisesBioKind BioError.InvalidArgument (fn () =>
        BioVizPlot.manhattanPlot ({
          title = NONE, genomeWideP = 0.0, suggestiveP = 1.0e~5,
          annotateTopN = 0, widthPt = 320.0, heightPt = 180.0, theme = BioVizTheme.publication
        }, []))

      (* 5. GWAS Q-Q: empty, all-NaN, and p=0.0/p=1.0/NaN mixed *)
      val qqEmpty = Plot.toDraw book (Plot.single (BioVizPlot.gwasQqPlot {
        title = NONE, widthPt = 220.0, heightPt = 220.0, theme = BioVizTheme.publication
      } (Vector.fromList [])))
      val qqMixed = Plot.toDraw book (Plot.single (BioVizPlot.gwasQqPlot {
        title = SOME "QQ Edge", widthPt = 220.0, heightPt = 220.0, theme = BioVizTheme.publication
      } (Vector.fromList [0.0, nan, ~0.2, 0.5, 1.0, 2.0, posInf])))
    in
      check ("dotplot enforces match limit on homopolymer bomb and handles short sequences",
        dpBombOk andalso #widthPt dpShortSc > 0.0);
      check ("msaLogoToDraw handles all-gap columns, inverted slices, column caps, and windowed wide MSAs",
        #widthPt gapSc > 0.0 andalso #widthPt invSliceSc > 0.0 andalso msaLimitOk andalso #widthPt msaSlicedSc > 0.0);
      check ("volcanoPlot skips NaN/negative p-values (no 300.0 spike), clamps p=0 finite, and validates thresholds",
        volYHi < 10.0 andalso #widthPt scVolZeroP > 0.0 andalso badVolThOk);
      check ("manhattanPlot clamps p=0/+Inf finite, skips NaN hits, handles empty, and validates thresholds",
        #widthPt scManEdge > 0.0 andalso #widthPt scManEmpty > 0.0 andalso badManThOk);
      check ("gwasQqPlot handles empty and mixed 0/1/NaN/Inf/out-of-range p-values",
        #widthPt qqEmpty > 0.0 andalso #widthPt qqMixed > 0.0)
    end

  val tests =
    Test.describe "bio/plot"
      [Test.it "BioVizTheme" testBioVizTheme,
       Test.it "BioVizPhylo" testBioVizPhylo,
       Test.it "BioVizTrack" testBioVizTrack,
       Test.it "BioVizPlot" testBioVizPlot,
       Test.it "BioVizPhylo-hardening" testBioVizPhyloHardening,
       Test.it "BioVizTrack-hardening" testBioVizTrackHardening,
       Test.it "BioVizPlot-hardening" testBioVizPlotHardening]
end

structure BioPlotMain = Main (struct val name = "bio/plot" val tests = BioPlotTests.tests end)
val () = BioPlotMain.main ()
