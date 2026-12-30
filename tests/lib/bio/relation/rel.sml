(* libraries: test/unit relation collections io bio bio/io bio/relation *)
(* Unit tests for lib/bio/relation: BioRel format->Rel.t bridges, Rel joins/groupBy,
   relToBed/relToIntervals roundtrips, and invalid coord / missing column error checks. *)
structure BioRelTests =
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

  fun isBioError (e : exn) : bool =
    case e of
      BioError.BioError _ => true
    | _ => false

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  (* ---- 1. All 10 format -> Rel.t bridges ---- *)
  fun testAllTenBridges () =
    let
      val bedRecs = BioBed.parse BioBed.defaultReadConfig
        "chr1\t10\t50\tfeatA\t100\t+\nchr2\t20\t40\tfeatB\t200\t-\n"
      val rBed = BioRel.bedToRel bedRecs

      val bgRecs = BioBed.parseBedGraph BioBed.defaultReadConfig "chr1\t0\t10\t1.5\nchr1\t10\t20\t3.5\n"
      val rBg = BioRel.bedGraphToRel bgRecs

      val gffRecs = #records (BioGff.parse BioGff.defaultGff3Config
        "chr1\tsrc\tgene\t11\t50\t12.5\t+\t.\tID=g1;Name=G1\n")
      val rGff = BioRel.gffToRel gffRecs

      val vcfText =
        "##fileformat=VCFv4.3\n" ^
        "##contig=<ID=chr1,length=1000>\n" ^
        "##FORMAT=<ID=GT,Number=1,Type=String,Description=\"GT\">\n" ^
        "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tS1\tS2\n" ^
        "chr1\t15\trs1\tA\tG\t50\tPASS\t.\tGT\t0/1\t1/1\n"
      val vr = BioVcf.openReader BioVcf.defaultReadConfig (ByteSource.fromBytes (Byte.stringToBytes vcfText))
      val vcfHdr = BioVcf.headerOf vr
      val vcfRecs = [valOf (BioVcf.nextRecord vr)]
      val () = BioVcf.closeReader vr
      val rVcf = BioRel.vcfToRel vcfRecs
      val rGt = BioRel.vcfGenotypesToRel (vcfHdr, vcfRecs)

      val samHdr : BioSam.header = {
        version = "1.6", sortOrder = BioSam.SortCoordinate, groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = i64 "1000", md5 = NONE, uri = NONE, extra = []}],
        readGroups = [], programs = [], comments = []
      }
      val samRecs : BioSam.record list = [{
        qname = "r1", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "10")),
        mapq = SOME 60, cigar = BioSam.parseCigar "10M", mateRefId = NONE, matePos = NONE,
        tlen = i64 "0", seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGTAC"), qual = NONE, aux = []
      }]
      val rSam = BioRel.samToRel (samHdr, samRecs)

      val pafRecs = BioPaf.parse BioPaf.defaultReadConfig "q1\t100\t0\t50\t+\tt1\t500\t10\t60\t48\t50\t60\n"
      val rPaf = BioRel.pafToRel pafRecs

      val pileCols : BioPileup.column list = [{
        refId = 0, chrom = "chr1", pos = BioCoord.posFromZero (i64 "10"),
        refBase = SOME #"A", depth = 12, calls = Vector.fromList []
      }]
      val rPile = BioRel.pileupToRel pileCols

      val divStats : BioPopGen.diversity_stats list = [{
        region = mkReg ("chr1", "0", "100", BioCoord.Unstranded),
        segregatingSites = 3, sampleChromosomes = 10, pi = 1.5, piPerSite = 0.015,
        wattersonTheta = 1.4, tajimasD = SOME 0.2
      }]
      val rDiv = BioRel.popGenDiversityToRel divStats

      val gwasHits : BioPopGen.gwas_hit list = [{
        chrom = "chr1", pos = BioCoord.posFromZero (i64 "14"), id = SOME "rs1",
        beta = 0.5, se = 0.1, stat = 5.0, pValue = 1.0E~6, negLog10P = 6.0,
        maf = 0.25, nSamples = 100
      }]
      val rGwas = BioRel.gwasHitsToRel gwasHits
    in
      check ("BioRel all 10 format->Rel.t bridges produce expected row counts and columns",
             Rel.nrows rBed = 2
             andalso Rel.hasCol (rBed, RelCol.name BioRel.colChrom)
             andalso Rel.hasCol (rBed, RelCol.name BioRel.colStart)
             andalso Rel.hasCol (rBed, RelCol.name BioRel.colStop)
             andalso Rel.hasCol (rBed, RelCol.name BioRel.colStrand)
             andalso Rel.hasCol (rBed, RelCol.name BioRel.colName)
             andalso Rel.hasCol (rBed, RelCol.name BioRel.colScore)
             andalso Rel.nrows rBg = 2
             andalso Rel.nrows rGff = 1
             andalso Rel.nrows rVcf = 1
             andalso Rel.hasCol (rVcf, RelCol.name BioRel.colPos)
             andalso Rel.hasCol (rVcf, RelCol.name BioRel.colRef)
             andalso Rel.hasCol (rVcf, RelCol.name BioRel.colAlt)
             andalso Rel.hasCol (rVcf, RelCol.name BioRel.colQual)
             andalso Rel.nrows rGt = 2
             andalso Rel.nrows rSam = 1
             andalso Rel.nrows rPaf = 1
             andalso Rel.nrows rPile = 1
             andalso Rel.nrows rDiv = 1
             andalso Rel.nrows rGwas = 1)
    end

  (* ---- 2. Rel joins, groupBy, roundtrips & error handling ---- *)
  fun testRelAlgebraAndRoundtrips () =
    let
      val bedRecs = BioBed.parse BioBed.defaultReadConfig
        "chr1\t10\t50\tf1\t100\t+\n\
        \chr1\t60\t90\tf2\t200\t-\n\
        \chr2\t5\t25\tf3\t300\t+\n"
      val rBed = BioRel.bedToRel bedRecs
      val bedBack = BioRel.relToBed rBed
      val ivsBack = BioRel.relToIntervals rBed

      val rAnn = Rel.fromColumns [
        RelCol.fromList BioRel.colChrom ["chr1", "chr2"],
        RelCol.fromList (RelCol.int "arm") [1, 2]
      ]
      val joined = Rel.equijoin [RelCol.any BioRel.colChrom] (rBed, rAnn)
      val cCnt = RelCol.int "cnt"
      val cSumScore = RelCol.real "sum_score"
      val grouped = Rel.groupBy [RelCol.any BioRel.colChrom]
        [RelExpr.Agg.count cCnt, RelExpr.Agg.sum (cSumScore, BioRel.colScore)] rBed
      val grpOrd = Rel.orderBy [RelExpr.Order.asc BioRel.colChrom] grouped

      val missingColRel = Rel.fromColumns [
        RelCol.fromList BioRel.colChrom ["chr1"],
        RelCol.fromList BioRel.colStart [i64 "0"]
      ]
      val negStartRel = Rel.fromColumns [
        RelCol.fromList BioRel.colChrom ["chr1"],
        RelCol.fromList BioRel.colStart [i64 "~1"],
        RelCol.fromList BioRel.colStop [i64 "10"]
      ]
      val invertedRel = Rel.fromColumns [
        RelCol.fromList BioRel.colChrom ["chr1"],
        RelCol.fromList BioRel.colStart [i64 "20"],
        RelCol.fromList BioRel.colStop [i64 "10"]
      ]
    in
      check ("BioRel relToBed and relToIntervals roundtrip",
             List.length bedBack = 3
             andalso #region (hd bedBack) = #region (hd bedRecs)
             andalso #name (hd bedBack) = SOME "f1"
             andalso List.length ivsBack = 3
             andalso hd ivsBack = #region (hd bedRecs));
      check ("BioRel supports Rel.equijoin and Rel.groupBy",
             Rel.nrows joined = 3
             andalso Vector.length (Rel.orderedGetCol cCnt grpOrd) = 2
             andalso Vector.sub (Rel.orderedGetCol cCnt grpOrd, 0) = 2
             andalso approx (Vector.sub (Rel.orderedGetCol cSumScore grpOrd, 0), 300.0)
             andalso Vector.sub (Rel.orderedGetCol cCnt grpOrd, 1) = 1);
      Expect.raises ("BioRel.relToBed rejects missing stop column",
        isBioErrorKind BioError.Format,
        fn () => BioRel.relToBed missingColRel);
      Expect.raises ("BioRel.relToIntervals rejects negative start coordinate",
        isBioErrorKind BioError.Coordinate,
        fn () => BioRel.relToIntervals negStartRel);
      Expect.raises ("BioRel.relToBed rejects stop < start",
        isBioErrorKind BioError.Coordinate,
        fn () => BioRel.relToBed invertedRel);

      (* Audit regressions: empty bridges, Int/Int64 score acceptance, NaN score rejection, invalid strand & null coords *)
      let
        val rIntScore = Rel.fromColumns [
          RelCol.fromList BioRel.colChrom ["chr1", "chr2"],
          RelCol.fromList (RelCol.int "start") [0, 10],
          RelCol.fromList (RelCol.int "stop") [5, 25],
          RelCol.fromOptList (RelCol.int "score") [SOME 500, NONE],
          RelCol.fromOptList BioRel.colStrand [SOME "+", NONE]
        ]
        val bedFromInt = BioRel.relToBed rIntScore
        val rInt64Score = Rel.fromColumns [
          RelCol.fromList BioRel.colChrom ["chr1"],
          RelCol.fromList BioRel.colStart [i64 "0"],
          RelCol.fromList BioRel.colStop [i64 "10"],
          RelCol.fromList (RelCol.int64 "score") [i64 "750"]
        ]
        val bedFromInt64 = BioRel.relToBed rInt64Score
        val nanScoreRel = Rel.fromColumns [
          RelCol.fromList BioRel.colChrom ["chr1"],
          RelCol.fromList BioRel.colStart [i64 "0"],
          RelCol.fromList BioRel.colStop [i64 "10"],
          RelCol.fromList BioRel.colScore [0.0 / 0.0]
        ]
        val badStrandRel = Rel.fromColumns [
          RelCol.fromList BioRel.colChrom ["chr1"],
          RelCol.fromList BioRel.colStart [i64 "0"],
          RelCol.fromList BioRel.colStop [i64 "10"],
          RelCol.fromList BioRel.colStrand ["++"]
        ]
        val nullStartRel = Rel.fromColumns [
          RelCol.fromList BioRel.colChrom ["chr1"],
          RelCol.fromOptList BioRel.colStart [NONE],
          RelCol.fromList BioRel.colStop [i64 "10"]
        ]
        val emptyBedRel = BioRel.bedToRel []
        val emptyVcfRel = BioRel.vcfToRel []
        val emptyPafRel = BioRel.pafToRel []
      in
        check ("relToBed accepts KInt and KInt64 score columns and NULL strand as Unstranded",
               List.length bedFromInt = 2
               andalso (case #score (hd bedFromInt) of SOME sc => approx (sc, 500.0) | NONE => false)
               andalso (case #score (List.nth (bedFromInt, 1)) of NONE => true | SOME _ => false)
               andalso BioCoord.regionStrand (#region (List.nth (bedFromInt, 1))) = BioCoord.Unstranded
               andalso List.length bedFromInt64 = 1
               andalso (case #score (hd bedFromInt64) of SOME sc => approx (sc, 750.0) | NONE => false));
        check ("empty list inputs produce 0-row relations with full schema",
               Rel.nrows emptyBedRel = 0 andalso Rel.ncols emptyBedRel = 6
               andalso Rel.nrows emptyVcfRel = 0 andalso Rel.ncols emptyVcfRel = 8
               andalso Rel.nrows emptyPafRel = 0 andalso Rel.ncols emptyPafRel = 11);
        Expect.raises ("relToBed rejects NaN score",
          isBioErrorKind BioError.Format,
          fn () => BioRel.relToBed nanScoreRel);
        Expect.raises ("relToIntervals rejects multi-char strand",
          isBioErrorKind BioError.Coordinate,
          fn () => BioRel.relToIntervals badStrandRel);
        Expect.raises ("relToBed rejects NULL start coordinate",
          isBioErrorKind BioError.Format,
          fn () => BioRel.relToBed nullStartRel)
      end
    end

  val tests =
    Test.describe "bio/relation"
      [Test.it "all-10-format-bridges" testAllTenBridges,
       Test.it "joins-groupBy-roundtrips-and-errors" testRelAlgebraAndRoundtrips]
end

structure BioRelMain = Main (struct val name = "bio/relation" val tests = BioRelTests.tests end)
val () = BioRelMain.main ()
