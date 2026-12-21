(* Standalone Rune-only example: Population Genetics, GWAS & Relational Join.
   Demonstrates:
     - Multi-sample VCF 4.3 parsing & binary BCF 2.2 roundtrip (BioVcf, BioBcf)
     - BioPopGen exact Wigginton-Abecasis HWE, sliding-window pi / Watterson's
       theta / Tajima's D, Weir-Cockerham & Hudson F_ST, LD, GWAS, and lambda_GC
     - BioRel relational DataFrame bridges (vcfToRel, vcfGenotypesToRel,
       gwasHitsToRel, gffToRel, popGenDiversityToRel) + Rel.equijoin & Rel.groupBy
       joining GWAS hits with GFF3 genes
     - BioVizPlot Manhattan, Volcano, and Q-Q (lambda_GC) plots rendered to SVG 2 *)
structure PopgenGwasRelationalExample =
struct
  infix 1 |>
  fun x |> f = f x

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("popgen_gwas_relational failed: " ^ msg)

  fun i64 (n : int) : Int64.int = Int64.fromInt n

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

  fun mkReg (c : string, a : int, b : int) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = c,
      span = BioCoord.fromZeroHalfOpen {start = i64 a, stop = i64 b},
      strand = BioCoord.Unstranded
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

  fun plotToValidatedSvg (book : FontBook.t, p : Plot.plot2d) : string =
    let
      val sc = Plot.toDraw book (Plot.single p)
      val doc = SvgDraw.fromDraw sc
      val () = need (SvgValidate.isValid Svg.Svg2 doc, "plot SVG failed SvgValidate")
      val s = Svg.toString doc
      val () = need (String.isSubstring "<svg" s, "missing <svg root tag")
    in
      s
    end

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Multi-sample VCF 4.3 cohort (12 samples: POP1 = S1..S6, POP2 = S7..S12) *)
        val vcfText =
          "##fileformat=VCFv4.3\n" ^
          "##contig=<ID=chr1,length=5000>\n" ^
          "##contig=<ID=chr2,length=5000>\n" ^
          "##INFO=<ID=DP,Number=1,Type=Integer,Description=\"Total Depth\">\n" ^
          "##FORMAT=<ID=GT,Number=1,Type=String,Description=\"Genotype\">\n" ^
          "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\t" ^
          "S1\tS2\tS3\tS4\tS5\tS6\tS7\tS8\tS9\tS10\tS11\tS12\n" ^
          (* chr1: causal variant inside GENE_A (1000..2500), strongly correlated with trait *)
          "chr1\t1200\trs101\tA\tG\t99\tPASS\tDP=240\tGT\t0/0\t0/0\t0/0\t0/1\t0/1\t0/1\t0/1\t1/1\t1/1\t1/1\t1/1\t1/1\n" ^
          "chr1\t1450\trs102\tC\tT\t95\tPASS\tDP=220\tGT\t0/0\t0/0\t0/1\t0/1\t0/1\t0/1\t0/1\t1/1\t1/1\t1/1\t1/1\t1/1\n" ^
          "chr1\t1800\trs103\tG\tA\t85\tPASS\tDP=210\tGT\t0/1\t0/0\t0/1\t0/0\t0/1\t0/0\t0/1\t0/0\t0/1\t0/0\t0/1\t0/0\n" ^
          (* chr1: balanced HWE locus *)
          "chr1\t2200\trs104\tT\tC\t88\tPASS\tDP=230\tGT\t0/0\t0/0\t0/0\t0/1\t0/1\t0/1\t0/1\t0/1\t0/1\t1/1\t1/1\t1/1\n" ^
          (* chr1: strong heterozygote-deficit locus (out of HWE) *)
          "chr1\t3200\trs105\tA\tC\t75\tPASS\tDP=180\tGT\t0/0\t0/0\t0/0\t0/0\t0/0\t0/0\t1/1\t1/1\t1/1\t1/1\t1/1\t1/1\n" ^
          "chr1\t3600\trs106\tG\tT\t80\tPASS\tDP=195\tGT\t0/0\t0/1\t0/0\t0/1\t1/1\t0/0\t0/1\t0/0\t0/1\t1/1\t0/0\t0/1\n" ^
          (* chr2: variants inside GENE_B (500..2200) and intergenic *)
          "chr2\t800\trs201\tC\tA\t92\tPASS\tDP=250\tGT\t1/1\t1/1\t0/1\t0/1\t0/1\t0/0\t0/0\t0/0\t0/1\t0/0\t0/0\t0/0\n" ^
          "chr2\t1100\trs202\tA\tT\t90\tPASS\tDP=205\tGT\t0/1\t1/1\t0/1\t0/0\t0/1\t0/0\t0/1\t0/0\t0/0\t0/1\t0/0\t0/0\n" ^
          "chr2\t1600\trs203\tG\tC\t82\tPASS\tDP=215\tGT\t0/0\t0/1\t0/1\t0/0\t1/1\t0/1\t0/0\t0/1\t0/0\t0/1\t0/0\t1/1\n" ^
          "chr2\t3000\trs204\tT\tG\t78\tPASS\tDP=190\tGT\t0/1\t0/0\t1/1\t0/1\t0/0\t0/1\t0/0\t0/1\t1/1\t0/0\t0/1\t0/0\n"

        val vr = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes vcfText))
        val vcfHdr = BioVcf.headerOf vr
        fun readAllVcf acc =
          case BioVcf.nextRecord vr of
            NONE => (BioVcf.closeReader vr; List.rev acc)
          | SOME r => readAllVcf (r :: acc)
        val vcfRecs = readAllVcf []
        val () = need (List.length vcfRecs = 10, "expected 10 VCF records")

        (* Roundtrip through binary BCF 2.2 + .csi index *)
        val (bcfSink, getBcfBytes) = ByteSink.toBytes ()
        val bcfCfg : BioBcf.write_config = {
          level = #level BioBcf.defaultWriteConfig,
          buildCsi = SOME {minShift = 14, depth = 5}
        }
        val bw = BioBcf.openWriter bcfCfg (vcfHdr, bcfSink)
        val () = List.app (fn r => BioBcf.writeRecord (bw, r)) vcfRecs
        val csiOpt = BioBcf.finishWriter bw
        val () = need (Option.isSome csiOpt, "expected BCF .csi index")
        val bcfBytes = getBcfBytes ()
        val br = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfBytes)
        fun readAllBcf acc =
          case BioBcf.nextRecord br of
            NONE => List.rev acc
          | SOME r => readAllBcf (r :: acc)
        val bcfRecs = readAllBcf []
        val qChr2 = BioBcf.queryRegion (br, valOf csiOpt, mkReg ("chr2", 0, 2000))
        val () = BioBcf.closeReader br
        val () = need (List.length bcfRecs = 10, "BCF roundtrip record count mismatch")
        val () = need (List.length qChr2 = 3, "expected 3 BCF records in chr2:0-2000 via CSI")

        (* 2. Population Genetics & GWAS Analytics (BioPopGen) *)
        val hweBalanced = BioPopGen.siteStats (List.nth (bcfRecs, 3)) (* rs104: 3 homRef, 6 het, 3 homAlt *)
        val hweDeficit = BioPopGen.siteStats (List.nth (bcfRecs, 4))  (* rs105: 6 homRef, 0 het, 6 homAlt *)
        val () = need (case (#hwePValue hweBalanced, #hwePValue hweDeficit) of
                         (SOME pBal, SOME pDef) => pBal > 0.5 andalso pDef < 0.005
                       | _ => false,
                       "expected balanced HWE p > 0.5 and deficit HWE p < 0.005")

        val chromSizes : BioInterval.genome_sizes = [("chr1", i64 5000), ("chr2", i64 5000)]
        val divWindows = BioPopGen.slidingWindowDiversity {
          windowSize = i64 2500, stepSize = i64 2500, chromSizes = chromSizes
        } bcfRecs
        val () = need (List.length divWindows = 4, "expected 4 diversity windows across chr1 & chr2")

        val fstRes = BioPopGen.fst {
          pop1Samples = [0, 1, 2, 3, 4, 5],
          pop2Samples = [6, 7, 8, 9, 10, 11]
        } bcfRecs
        val () = need (#weirCockerham fstRes > 0.1 andalso #hudson fstRes > 0.1 andalso #sitesUsed fstRes = 10,
                       "unexpected F_ST result between POP1 and POP2")

        val ldOpt = BioPopGen.linkageDisequilibrium (List.nth (bcfRecs, 0), List.nth (bcfRecs, 1))
        val ldR2 =
          case ldOpt of
            SOME ld => (need (#rSquared ld > 0.5, "expected high LD r^2 between rs101 and rs102");
                        #rSquared ld)
          | NONE => raise Fail "expected LD calculation for rs101/rs102"

        (* Quantitative trait ascending across samples, tightly linked to rs101/rs102 *)
        val phenotypes = Vector.fromList [
          SOME 1.1, SOME 1.3, SOME 1.6, SOME 2.0, SOME 2.2, SOME 2.4,
          SOME 2.6, SOME 3.5, SOME 3.7, SOME 3.9, SOME 4.1, SOME 4.3
        ]
        val gwasHits = BioPopGen.gwasQuantitative {phenotypes = phenotypes, minMaf = 0.05} bcfRecs
        val () = need (List.length gwasHits = 10, "expected 10 GWAS hits")
        val pVec = Vector.fromList (List.map #pValue gwasHits)
        val lambdaGc = BioPopGen.genomicInflationLambda pVec
        val () = need (Real.isFinite lambdaGc andalso lambdaGc >= 0.0, "invalid lambda_GC")

        (* 3. Join Variants & GWAS Hits with GFF3 Genes in lib/relation (BioRel) *)
        val gffText =
          "##gff-version 3\n" ^
          "chr1\tensembl\tgene\t1000\t2500\t.\t+\t.\tID=GENE_A;Name=GENE_A\n" ^
          "chr2\tensembl\tgene\t500\t2200\t.\t-\t.\tID=GENE_B;Name=GENE_B\n"
        val gffRecs = #records (BioGff.parse BioGff.defaultGff3Config gffText)

        val relGff = BioRel.gffToRel gffRecs
        val relVcf = BioRel.vcfToRel bcfRecs
        val relGt = BioRel.vcfGenotypesToRel (vcfHdr, bcfRecs)
        val relGwas = BioRel.gwasHitsToRel gwasHits
        val relDiv = BioRel.popGenDiversityToRel divWindows

        val () = need (Rel.nrows relVcf = 10 andalso Rel.nrows relGt = 120 andalso Rel.nrows relDiv = 4,
                       "unexpected BioRel table row counts")

        (* Rename GFF gene id to gene_id and equijoin GWAS hits on chrom, filtering start <= pos < stop *)
        val colGeneId = RelCol.string "gene_id"
        val colNegLog10P = RelCol.real "neg_log10_p"
        val genesSlim =
          relGff
          |> Rel.renameCols [("id", "gene_id")]
          |> Rel.project [RelCol.any BioRel.colChrom, RelCol.any BioRel.colStart,
                          RelCol.any BioRel.colStop, RelCol.any colGeneId]
        val hitsInGenes =
          Rel.equijoin [RelCol.any BioRel.colChrom] (relGwas, genesSlim)
          |> Rel.select (RelExpr.andb
               (RelExpr.ge (RelExpr.col BioRel.colPos, RelExpr.col BioRel.colStart),
                RelExpr.lt (RelExpr.col BioRel.colPos, RelExpr.col BioRel.colStop)))

        val cHitCount = RelCol.int "hit_count"
        val cMaxNegLog10P = RelCol.real "max_neg_log10_p"
        val geneSummary =
          hitsInGenes
          |> Rel.groupBy [RelCol.any colGeneId] [
               RelExpr.Agg.count cHitCount,
               RelExpr.Agg.max (cMaxNegLog10P, colNegLog10P)
             ]
        val geneSummaryOrd =
          Rel.orderBy [RelExpr.Order.desc cMaxNegLog10P] geneSummary
        val () = need (Rel.nrows hitsInGenes = 7,
                       "expected 7 GWAS hits inside GENE_A (4) + GENE_B (3), got " ^ Int.toString (Rel.nrows hitsInGenes))
        val () = need (Rel.orderedNrows geneSummaryOrd = 2, "expected 2 genes in summary")
        val summaryStr = RelFmt.toString geneSummary
        val () = need (String.isSubstring "GENE_A" summaryStr andalso String.isSubstring "GENE_B" summaryStr,
                       "RelFmt summary missing gene IDs")

        (* 4. Manhattan, Volcano & Q-Q Plots via BioVizPlot -> SVG 2 *)
        val book = FontBook.default ()
        val manPlot = BioVizPlot.manhattanPlot ({
          title = SOME "Cohort GWAS Manhattan",
          genomeWideP = 1.0E~4,
          suggestiveP = 1.0E~2,
          annotateTopN = 2,
          widthPt = 440.0,
          heightPt = 220.0,
          theme = BioVizTheme.publication
        }, gwasHits)
        val volcanoPts : BioVizPlot.volcano_point list =
          List.map (fn (h : BioPopGen.gwas_hit) => {
            label = #id h,
            log2Fc = #beta h,
            pValue = #pValue h
          }) gwasHits
        val volPlot = BioVizPlot.volcanoPlot ({
          title = SOME "Effect Size vs Significance",
          fcThreshold = 0.5,
          pThreshold = 0.05,
          annotateTopN = 2,
          widthPt = 300.0,
          heightPt = 240.0,
          theme = BioVizTheme.publication
        }, volcanoPts)
        val qqPlot = BioVizPlot.gwasQqPlot {
          title = SOME "GWAS Q-Q Plot",
          widthPt = 260.0,
          heightPt = 240.0,
          theme = BioVizTheme.publication
        } pVec

        val manSvg = plotToValidatedSvg (book, manPlot)
        val volSvg = plotToValidatedSvg (book, volPlot)
        val qqSvg = plotToValidatedSvg (book, qqPlot)

        val () = writeText (OS.Path.concat (dir, "manhattan.svg"), manSvg)
        val () = writeText (OS.Path.concat (dir, "volcano.svg"), volSvg)
        val () = writeText (OS.Path.concat (dir, "qq.svg"), qqSvg)

        val () =
          print ("Population Genetics, GWAS & Relational Join Summary\n" ^
                 "  VCF/BCF cohort: " ^ Int.toString (List.length bcfRecs) ^
                 " variants x " ^ Int.toString (Vector.length (#samples vcfHdr)) ^
                 " samples (BCF bytes=" ^ Int.toString (Word8Vector.length bcfBytes) ^ ")\n" ^
                 "  BioPopGen: HWE(rs104)=" ^ fmt2 (valOf (#hwePValue hweBalanced)) ^
                 ", F_ST(WC)=" ^ fmt2 (#weirCockerham fstRes) ^
                 ", LD(rs101,rs102) r^2=" ^ fmt2 ldR2 ^
                 ", lambda_GC=" ^ fmt2 lambdaGc ^ "\n" ^
                 "  BioRel join: genotyped rows=" ^ Int.toString (Rel.nrows relGt) ^
                 ", genic GWAS hits=" ^ Int.toString (Rel.nrows hitsInGenes) ^ "\n" ^
                 "  Gene summary:\n" ^ summaryStr ^ "\n" ^
                 "  BioVizPlot SVGs validated: manhattan=" ^ Int.toString (String.size manSvg) ^
                 " B, volcano=" ^ Int.toString (String.size volSvg) ^
                 " B, qq=" ^ Int.toString (String.size qqSvg) ^ " B\n")
        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (manhattan.svg, volcano.svg, qq.svg)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: popgen_gwas_relational [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PopgenGwasRelationalExample.main ()
