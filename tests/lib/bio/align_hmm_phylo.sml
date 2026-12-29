(* libraries: test/unit math/float tensor pretty json xml bio bio/io *)
(* Unit tests for BioMsa, BioAlign, BioFmIndex, BioHmm, BioPhylo, BioPhyloXml,
   BioPhyloInfer, and BioPretty. *)
structure BioAlignHmmPhyloTests =
struct
  val check = Expect.that

  fun approxTol tol (a : real, b : real) : bool =
    Real.abs (a - b) <= tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun approx (a : real, b : real) : bool = approxTol 1.0E~5 (a, b)

  fun i64 s =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad int64: " ^ s)

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  (* ---- 1. BioMsa ---- *)
  fun testBioMsa () =
    let
      val rows : BioMsa.row list = [
        {id = "seq1", description = SOME "first", aligned = BioSeq.fromString BioSeq.Dna "ACGT--ACGT"},
        {id = "seq2", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGTAAACGT"},
        {id = "seq3", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGG--ACGT"}
      ]
      val meta : BioMsa.stockholm_meta = {
        gf = [("ID", "demo_aln"), ("DE", "test")],
        gc = [("SS_cons", "....xx....")],
        gs = [("seq1", "WT", "1.0")],
        gr = [("seq1", "PP", "9999..9999")]
      }
      val m = BioMsa.fromRows {alphabet = BioSeq.Dna, rows = rows, meta = SOME meta}
      val fmts = [
        BioMsa.AlignedFasta,
        BioMsa.PhylipSequential,
        BioMsa.PhylipInterleaved,
        BioMsa.Stockholm,
        BioMsa.Clustal
      ]
      val roundAll = List.map (fn f =>
        let
          val txt = BioMsa.formatMsa f m
          val m2 = BioMsa.parse {format = f, alphabet = BioSeq.Dna, limits = BioLimits.defaultLimits} txt
        in
          (BioMsa.rowCount m2, BioMsa.columnCount m2, BioMsa.stockholmMeta m2)
        end) fmts
      val profs = BioMsa.columnProfiles m
      val cons = BioMsa.consensus {gapThreshold = 0.5} m
      val idMat = BioMsa.pairwiseIdentityMatrix m
      val stripped = BioMsa.stripGapColumns {maxGapFraction = 0.5} m
      val sliced = BioMsa.sliceColumns (m, 0, 4)

      (* Relaxed multi-block interleaved PHYLIP with >10-char taxon IDs *)
      val relaxedPhy =
        " 2 10\n" ^
        "long_taxon_id_alpha ACGTA\n" ^
        "long_taxon_id_beta  ACGTT\n" ^
        "\n" ^
        "CGTAC\n" ^
        "CGTTT\n"
      val mRelaxed = BioMsa.parse {
        format = BioMsa.PhylipInterleaved,
        alphabet = BioSeq.Dna,
        limits = BioLimits.defaultLimits
      } relaxedPhy
      val relaxedRows = BioMsa.rows mRelaxed
    in
      check ("BioMsa all 5 format roundtrips",
             List.all (fn (rc, cc, _) => rc = 3 andalso cc = 10) roundAll
             andalso (case #3 (List.nth (roundAll, 3)) of
                        SOME sm => List.length (#gf sm) >= 1 andalso List.length (#gc sm) >= 1
                      | NONE => false));
      check ("BioMsa columnProfiles, consensus, pairwiseIdentityMatrix, stripGapColumns, slice",
             BioMsa.alphabetOf m = BioSeq.Dna
             andalso Vector.length profs = 10
             andalso approx (#shannonEntropyBits (Vector.sub (profs, 0)), 0.0)
             andalso #shannonEntropyBits (Vector.sub (profs, 3)) > 0.5
             andalso #informationBits (Vector.sub (profs, 0)) > 0.0
             andalso BioSeq.length cons = 10
             andalso approx (Tensor.get (idMat, [0, 0]), 1.0)
             andalso approx (Tensor.get (idMat, [0, 2]), 7.0 / 8.0)
             andalso BioMsa.columnCount stripped = 8
             andalso BioMsa.columnCount sliced = 4
             andalso BioMsa.rowCount mRelaxed = 2
             andalso BioMsa.columnCount mRelaxed = 10
             andalso #id (Vector.sub (relaxedRows, 0)) = "long_taxon_id_alpha"
             andalso BioSeq.toString (#aligned (Vector.sub (relaxedRows, 1))) = "ACGTTCGTTT");
      Expect.raises ("BioMsa PHYLIP rejects header OOM bomb before allocation",
        isBioErrorKind BioError.Format,
        fn () => BioMsa.parse {
          format = BioMsa.PhylipSequential,
          alphabet = BioSeq.Dna,
          limits = BioLimits.unlimited
        } " 1000 50000000\na A\n");
      Expect.raises ("BioMsa.sliceColumns rejects out-of-bounds length",
        isBioErrorKind BioError.Coordinate,
        fn () => BioMsa.sliceColumns (m, 5, 1000000))
    end

  (* ---- 2. BioAlign ---- *)
  fun evalCigarScore {matrix : BioAlign.subst_matrix, gaps : BioAlign.gap_model,
                      query : BioSeq.seq, target : BioSeq.seq,
                      cigar : BioSam.cigar_op list} : int option =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target
      fun gapPenalty (len : int) : int =
        case gaps of
          BioAlign.LinearGap ext => len * ext
        | BioAlign.AffineGap {openCost, extendCost} => openCost + len * extendCost
        | BioAlign.DualAffineGap {open1, extend1, open2, extend2} =>
            Int.min (open1 + len * extend1, open2 + len * extend2)
      fun walk ([], qi, ti, score) =
            if qi = m andalso ti = n then SOME score else NONE
        | walk (opVal :: rest, qi, ti, score) =
            case opVal of
              BioSam.Match k => walkMatch (k, rest, qi, ti, score)
            | BioSam.SeqMatch k => walkMatch (k, rest, qi, ti, score)
            | BioSam.SeqDiff k => walkMatch (k, rest, qi, ti, score)
            | BioSam.Ins k =>
                if k <= 0 orelse qi + k > m then NONE
                else walk (rest, qi + k, ti, score - gapPenalty k)
            | BioSam.Del k =>
                if k <= 0 orelse ti + k > n then NONE
                else walk (rest, qi, ti + k, score - gapPenalty k)
            | _ => NONE
      and walkMatch (0, rest, qi, ti, score) = walk (rest, qi, ti, score)
        | walkMatch (k, rest, qi, ti, score) =
            if k < 0 orelse qi >= m orelse ti >= n then NONE
            else
              let val sc = BioAlign.substScore (matrix, BioSeq.sub (query, qi), BioSeq.sub (target, ti)) in
                walkMatch (k - 1, rest, qi + 1, ti + 1, score + sc)
              end
    in
      walk (cigar, 0, 0, 0)
    end

  fun testBioAlign () =
    let
      val mats = [
        BioAlign.ednafull, BioAlign.hoxd70,
        BioAlign.blosum45, BioAlign.blosum50, BioAlign.blosum62, BioAlign.blosum80, BioAlign.blosum90,
        BioAlign.pam30, BioAlign.pam70, BioAlign.pam120, BioAlign.pam250
      ]
      val cust = BioAlign.customMatrix {
        alphabet = BioSeq.Dna,
        scores = [(#"A", #"A", 5), (#"C", #"C", 5)],
        defaultScore = ~2
      }
      val q = BioSeq.fromString BioSeq.Dna "ACGTTTACGT"
      val t = BioSeq.fromString BioSeq.Dna "ACCACGTACGT"
      val editMat = BioAlign.dnaSimple {match = 0, mismatch = ~1}

      fun runAln (mode, gaps, strategy) =
        BioAlign.align {
          mode = mode,
          matrix = editMat,
          gaps = gaps,
          strategy = strategy,
          limits = BioLimits.defaultLimits
        } (q, t)

      val exactLin = runAln (BioAlign.Global, BioAlign.LinearGap 1, BioAlign.ExactDp)
      val hirschLin = runAln (BioAlign.Global, BioAlign.LinearGap 1, BioAlign.Hirschberg)
      val myersGlob = valOf (BioAlign.myersEditDistance {
        mode = BioAlign.MyersGlobal, maxDistance = NONE, findCigar = true
      } (q, t))

      val exactGotoh = runAln (BioAlign.Global, BioAlign.AffineGap {openCost = 2, extendCost = 1}, BioAlign.ExactDp)
      val hirschGotoh = runAln (BioAlign.Global, BioAlign.AffineGap {openCost = 2, extendCost = 1}, BioAlign.Hirschberg)
      val wfaGotoh = runAln (BioAlign.Global, BioAlign.AffineGap {openCost = 2, extendCost = 1}, BioAlign.Wavefront)

      (* Regression counterexamples for Hirschberg LinearGap and AffineGap CIGAR + score *)
      val cx1Q = BioSeq.fromString BioSeq.Dna "A"
      val cx1T = BioSeq.fromString BioSeq.Dna "CA"
      val cx1Mat = BioAlign.dnaSimple {match = 1, mismatch = ~5}
      val cx1Gap = BioAlign.LinearGap 1
      val cx1Dp = BioAlign.align {
        mode = BioAlign.Global, matrix = cx1Mat, gaps = cx1Gap,
        strategy = BioAlign.ExactDp, limits = BioLimits.defaultLimits
      } (cx1Q, cx1T)
      val cx1Hir = BioAlign.align {
        mode = BioAlign.Global, matrix = cx1Mat, gaps = cx1Gap,
        strategy = BioAlign.Hirschberg, limits = BioLimits.defaultLimits
      } (cx1Q, cx1T)

      val cx2Q = BioSeq.fromString BioSeq.Dna "AAACBBBB"
      val cx2T = BioSeq.fromString BioSeq.Dna "AAAACCCCCCC"
      val cx2Mat = BioAlign.dnaSimple {match = 2, mismatch = ~6}
      val cx2Gap = BioAlign.AffineGap {openCost = 10, extendCost = 1}
      val cx2Dp = BioAlign.align {
        mode = BioAlign.Global, matrix = cx2Mat, gaps = cx2Gap,
        strategy = BioAlign.ExactDp, limits = BioLimits.defaultLimits
      } (cx2Q, cx2T)
      val cx2Hir = BioAlign.align {
        mode = BioAlign.Global, matrix = cx2Mat, gaps = cx2Gap,
        strategy = BioAlign.Hirschberg, limits = BioLimits.defaultLimits
      } (cx2Q, cx2T)

      val dualAln = runAln (BioAlign.Global, BioAlign.DualAffineGap {open1 = 2, extend1 = 1, open2 = 6, extend2 = 1}, BioAlign.ExactDp)
      val bandAln = runAln (BioAlign.Global, BioAlign.LinearGap 1, BioAlign.Banded {bandwidth = 5})
      val localAln = BioAlign.align {
        mode = BioAlign.Local,
        matrix = BioAlign.dnaSimple {match = 2, mismatch = ~1},
        gaps = BioAlign.AffineGap {openCost = 2, extendCost = 1},
        strategy = BioAlign.ExactDp,
        limits = BioLimits.defaultLimits
      } (q, t)
      val xdropAln = BioAlign.align {
        mode = BioAlign.Local,
        matrix = BioAlign.dnaSimple {match = 2, mismatch = ~1},
        gaps = BioAlign.LinearGap 1,
        strategy = BioAlign.XDrop {drop = 6},
        limits = BioLimits.defaultLimits
      } (q, t)

      (* Infix & Prefix Myers vs SemiGlobal ExactDp *)
      val qIn = BioSeq.fromString BioSeq.Dna "ACGTAC"
      val tIn = BioSeq.fromString BioSeq.Dna "TTTTACGAACGGGG"
      val myersIn = valOf (BioAlign.myersEditDistance {
        mode = BioAlign.MyersInfix, maxDistance = NONE, findCigar = true
      } (qIn, tIn))
      val semiDp = BioAlign.align {
        mode = BioAlign.SemiGlobal,
        matrix = editMat,
        gaps = BioAlign.LinearGap 1,
        strategy = BioAlign.ExactDp,
        limits = BioLimits.defaultLimits
      } (qIn, tIn)
      val myersPre = valOf (BioAlign.myersEditDistance {
        mode = BioAlign.MyersPrefix, maxDistance = NONE, findCigar = false
      } (BioSeq.fromString BioSeq.Dna "ACGT", BioSeq.fromString BioSeq.Dna "ACGATTTT"))

      val rendered = BioAlign.renderPairwise (q, t, exactGotoh)
      val ka = BioAlign.karlinAltschul {
        matrix = BioAlign.blosum62,
        rawScore = 100,
        queryLen = IntInf.fromInt 200,
        dbLen = IntInf.fromInt 1000000
      }

      (* Audit regressions: Wavefront on non-uniform HOXD70 & BLOSUM62, Karlin-Altschul lattice span, hoxd70 U alias *)
      val hoxQ = BioSeq.fromString BioSeq.Dna "GAGATGCTACTGA"
      val hoxT = BioSeq.fromString BioSeq.Dna "ATCGGGA"
      val hoxGap = BioAlign.AffineGap {openCost = 400, extendCost = 30}
      val hoxDp = BioAlign.align {
        mode = BioAlign.SemiGlobal, matrix = BioAlign.hoxd70, gaps = hoxGap,
        strategy = BioAlign.ExactDp, limits = BioLimits.defaultLimits
      } (hoxQ, hoxT)
      val hoxWfa = BioAlign.align {
        mode = BioAlign.SemiGlobal, matrix = BioAlign.hoxd70, gaps = hoxGap,
        strategy = BioAlign.Wavefront, limits = BioLimits.defaultLimits
      } (hoxQ, hoxT)
      val pQ = BioSeq.fromString BioSeq.Protein "ACDEFGHIK"
      val pT = BioSeq.fromString BioSeq.Protein "ADEYGHK"
      val pGap = BioAlign.AffineGap {openCost = 11, extendCost = 1}
      val pDp = BioAlign.align {
        mode = BioAlign.Global, matrix = BioAlign.blosum62, gaps = pGap,
        strategy = BioAlign.ExactDp, limits = BioLimits.defaultLimits
      } (pQ, pT)
      val pWfa = BioAlign.align {
        mode = BioAlign.Global, matrix = BioAlign.blosum62, gaps = pGap,
        strategy = BioAlign.Wavefront, limits = BioLimits.defaultLimits
      } (pQ, pT)
      val kaUnit = BioAlign.karlinAltschul {
        matrix = BioAlign.dnaSimple {match = 1, mismatch = ~3},
        rawScore = 20, queryLen = IntInf.fromInt 100, dbLen = IntInf.fromInt 10000
      }
      val kaScaled = BioAlign.karlinAltschul {
        matrix = BioAlign.dnaSimple {match = 2, mismatch = ~6},
        rawScore = 40, queryLen = IntInf.fromInt 100, dbLen = IntInf.fromInt 10000
      }
      val progMsa = BioAlign.progressiveMsa {
        matrix = BioAlign.dnaSimple {match = 2, mismatch = ~1},
        gaps = BioAlign.AffineGap {openCost = 2, extendCost = 1},
        refineIters = 2,
        limits = BioLimits.defaultLimits
      } [
        ("s1", BioSeq.fromString BioSeq.Dna "ACGTACGT"),
        ("s2", BioSeq.fromString BioSeq.Dna "ACGTCGT"),
        ("s3", BioSeq.fromString BioSeq.Dna "ACGTACGGT")
      ]

      val tightCells : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = SOME (IntInf.fromInt 25),
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
    in
      check ("BioAlign scoring matrices & customMatrix",
             List.length mats = 11
             andalso BioAlign.substScore (BioAlign.blosum62, #"W", #"W") = 11
             andalso BioAlign.substScore (cust, #"A", #"A") = 5
             andalso BioAlign.substScore (cust, #"A", #"G") = ~2);
      check ("BioAlign Myers NW/HW/SHW, Hirschberg, Wavefront match ExactDp",
             #editDistance myersGlob = ~(#score exactLin)
             andalso Option.isSome (#cigar myersGlob)
             andalso #score hirschLin = #score exactLin
             andalso evalCigarScore {matrix = editMat, gaps = BioAlign.LinearGap 1, query = q, target = t, cigar = #cigar hirschLin} = SOME (#score hirschLin)
             andalso #score hirschGotoh = #score exactGotoh
             andalso evalCigarScore {matrix = editMat, gaps = BioAlign.AffineGap {openCost = 2, extendCost = 1}, query = q, target = t, cigar = #cigar hirschGotoh} = SOME (#score hirschGotoh)
             andalso #score wfaGotoh = #score exactGotoh
             andalso #editDistance myersIn = ~(#score semiDp)
             andalso #editDistance myersPre = 1);
      check ("BioAlign Hirschberg counterexamples (\"A\",\"CA\") and (\"AAACBBBB\",\"AAAACCCCCCC\") CIGAR+score",
             #score cx1Dp = 0 andalso #score cx1Hir = 0
             andalso evalCigarScore {matrix = cx1Mat, gaps = cx1Gap, query = cx1Q, target = cx1T, cigar = #cigar cx1Dp} = SOME (#score cx1Dp)
             andalso evalCigarScore {matrix = cx1Mat, gaps = cx1Gap, query = cx1Q, target = cx1T, cigar = #cigar cx1Hir} = SOME (#score cx1Hir)
             andalso #score cx2Hir = #score cx2Dp
             andalso evalCigarScore {matrix = cx2Mat, gaps = cx2Gap, query = cx2Q, target = cx2T, cigar = #cigar cx2Dp} = SOME (#score cx2Dp)
             andalso evalCigarScore {matrix = cx2Mat, gaps = cx2Gap, query = cx2Q, target = cx2T, cigar = #cigar cx2Hir} = SOME (#score cx2Hir));
      check ("BioAlign DualAffineGap, Banded, Local, XDrop, render, Karlin-Altschul, progressiveMsa",
             #score dualAln <= 0
             andalso #score bandAln = #score exactLin
             andalso #score localAln > 0
             andalso #score xdropAln > 0
             andalso String.size (#alignedQuery rendered) = String.size (#alignedTarget rendered)
             andalso #lambda ka > 0.0 andalso #eValue ka > 0.0
             andalso BioMsa.rowCount progMsa = 3);
      check ("BioAlign non-uniform Wavefront (HOXD70/BLOSUM62), Karlin-Altschul lattice span, hoxd70 U alias",
             #score hoxDp = ~409
             andalso #score hoxWfa = #score hoxDp
             andalso #score pWfa = #score pDp
             andalso evalCigarScore {matrix = BioAlign.blosum62, gaps = pGap, query = pQ, target = pT, cigar = #cigar pWfa} = SOME (#score pWfa)
             andalso approxTol 1.0E~4 (#k kaUnit, #k kaScaled)
             andalso approxTol 1.0E~4 (#lambda kaUnit, 2.0 * #lambda kaScaled)
             andalso approxTol 1.0E~4 (#bitScore kaUnit, #bitScore kaScaled)
             andalso BioAlign.substScore (BioAlign.hoxd70, #"U", #"U") = BioAlign.substScore (BioAlign.hoxd70, #"T", #"T"));
      Expect.raises ("BioAlign Banded SemiGlobal rejects bandwidth < m - n",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioAlign.align {
          mode = BioAlign.SemiGlobal,
          matrix = editMat,
          gaps = BioAlign.LinearGap 1,
          strategy = BioAlign.Banded {bandwidth = 2},
          limits = BioLimits.defaultLimits
        } (BioSeq.fromString BioSeq.Dna "ACGTACGT", BioSeq.fromString BioSeq.Dna "AC"));
      Expect.raises ("BioAlign.align enforces maxAlignmentCells before allocation",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioAlign.align {
          mode = BioAlign.Global,
          matrix = editMat,
          gaps = BioAlign.LinearGap 1,
          strategy = BioAlign.ExactDp,
          limits = tightCells
        } (q, t))
    end

  (* ---- 3. BioFmIndex ---- *)
  fun testBioFmIndex () =
    let
      val textStr = "BANANA_BANANA$"
      val textBytes = Byte.stringToBytes textStr
      val sa = BioFmIndex.suffixArray textBytes
      val lcp = BioFmIndex.lcpArray (textBytes, sa)

      (* Naive suffix array & LCP *)
      val n = String.size textStr
      fun cmpSuf (i, j) = String.compare (String.extract (textStr, i, NONE), String.extract (textStr, j, NONE))
      val naiveArr = Array.tabulate (n, fn i => i)
      fun sortNaive i =
        if i >= n then ()
        else
          let
            fun ins j =
              if j <= 0 then ()
              else
                let val a = Array.sub (naiveArr, j - 1) val b = Array.sub (naiveArr, j) in
                  if cmpSuf (a, b) = GREATER then (Array.update (naiveArr, j - 1, b); Array.update (naiveArr, j, a); ins (j - 1))
                  else ()
                end
          in
            ins i; sortNaive (i + 1)
          end
      val () = sortNaive 1
      val naiveSa = Array.vector naiveArr

      val bwtRes = BioFmIndex.bwt textBytes
      val inv = BioFmIndex.invertBwt bwtRes

      val refSeq = BioSeq.fromString BioSeq.Dna "ACGTACGTGGGGACGTATTTACGT"
      val fm = BioFmIndex.buildFmIndex {occSampleRate = 4, saSampleRate = 4} refSeq
      val pat = BioSeq.fromString BioSeq.Dna "ACGT"
      val locs = BioFmIndex.fmLocate (fm, pat)
      val approxHits = BioFmIndex.fmSearchApprox {maxEdits = 1, checkRevComp = true}
        (fm, BioSeq.fromString BioSeq.Dna "ACGG")

      val midx = BioFmIndex.buildMinimizerIndex {k = 5, w = 3, canonical = true} (Vector.fromList [refSeq])
      val mhits = BioFmIndex.queryMinimizers (midx, BioSeq.fromString BioSeq.Dna "ACGTACGT")

      val bg = [(#"A", 0.25), (#"C", 0.25), (#"G", 0.25), (#"T", 0.25)]
      val pwm = BioFmIndex.pwmFromCounts {
        alphabet = BioSeq.Dna,
        counts = Vector.fromList [
          [(#"A", 10.0), (#"C", 0.0), (#"G", 0.0), (#"T", 0.0)],
          [(#"A", 0.0), (#"C", 10.0), (#"G", 0.0), (#"T", 0.0)],
          [(#"A", 0.0), (#"C", 0.0), (#"G", 10.0), (#"T", 0.0)],
          [(#"A", 0.0), (#"C", 0.0), (#"G", 0.0), (#"T", 10.0)]
        ],
        background = bg,
        pseudocount = 0.1
      }
      val thresh = BioFmIndex.pwmThresholdForPValue (pwm, 0.01)
      val thresh10 = BioFmIndex.pwmThresholdForPValue (pwm, 0.10)
      val motifHits = BioFmIndex.scanPwm {pValueThreshold = 0.01, bothStrands = true} (pwm, refSeq)

      (* Audit regression: discretized PWM DP p-value must never underflow to 0.0 on attainable hits *)
      val colA = [(#"A", 6.0), (#"C", 1.0), (#"G", 1.0), (#"T", 1.0)]
      val pwm8 = BioFmIndex.pwmFromCounts {
        alphabet = BioSeq.Dna,
        counts = Vector.tabulate (8, fn _ => colA),
        background = bg,
        pseudocount = 0.2
      }
      val hits8 = BioFmIndex.scanPwm {pValueThreshold = 0.001, bothStrands = false}
        (pwm8, BioSeq.fromString BioSeq.Dna "AAAAAAAA")
    in
      check ("BioFmIndex SA-IS & Kasai LCP match naive",
             sa = naiveSa
             andalso Vector.length lcp = n
             andalso Vector.sub (lcp, 0) = 0
             andalso inv = textBytes);
      check ("BioFmIndex fmCount/fmLocate/fmSearchApprox & minimizer index",
             BioFmIndex.fmLength fm = BioSeq.length refSeq
             andalso BioFmIndex.fmCount (fm, pat) = 4
             andalso List.length locs = 4
             andalso List.exists (fn p => p = 0) locs
             andalso List.exists (fn p => p = 12) locs
             andalso List.length approxHits >= 4
             andalso List.length mhits >= 1);
      check ("BioFmIndex PWM threshold & scanPwm exact discretized p-value",
             BioFmIndex.pwmLength pwm = 4
             andalso thresh >= thresh10
             andalso List.length motifHits >= 4
             andalso List.length hits8 = 1
             andalso #pValue (hd hits8) > 0.0
             andalso approxTol 1.0E~3 (#pValue (hd hits8), 1.0 / 65536.0));
      Expect.raises ("BioFmIndex.pwmFromCounts rejects non-finite pseudocount",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioFmIndex.pwmFromCounts {
          alphabet = BioSeq.Dna,
          counts = Vector.fromList [colA],
          background = bg,
          pseudocount = Real.posInf
        })
    end

  (* ---- 4. BioHmm ---- *)
  fun testBioHmm () =
    let
      val m = BioMsa.fromRows {
        alphabet = BioSeq.Protein,
        rows = [
          {id = "p1", description = NONE, aligned = BioSeq.fromString BioSeq.Protein "ACDEFGHIK"},
          {id = "p2", description = NONE, aligned = BioSeq.fromString BioSeq.Protein "ACDEFGHIK"},
          {id = "p3", description = NONE, aligned = BioSeq.fromString BioSeq.Protein "ACDEYGHIK"}
        ],
        meta = NONE
      }
      val hmm = BioHmm.buildFromMsa {name = "demo_prot", maxGapFrac = 0.5, pseudocount = 1.0} m
      val hmmText = BioHmm.formatHmmer3 hmm
      val parsed = BioHmm.parseHmmer3 BioLimits.defaultLimits hmmText
      val hmm2 = hd parsed

      val testSeq = BioSeq.fromString BioSeq.Protein "MMMAAACDEFGHIKWWW"
      val vit = BioHmm.viterbi BioHmm.LocalUniHit (hmm2, testSeq)
      val fwd = BioHmm.forward BioHmm.LocalUniHit (hmm2, testSeq)
      val fb = BioHmm.forwardBackward BioHmm.LocalUniHit (hmm2, testSeq)
      val bwRes = BioHmm.baumWelch {mode = BioHmm.GlocalUniHit, maxIters = 3, tol = 1.0E~4}
        (hmm2, [BioSeq.fromString BioSeq.Protein "ACDEFGHIK", BioSeq.fromString BioSeq.Protein "ACDEYGHIK"])

      (* Audit regressions: baumWelch must re-encode emissions across iterations, parseHmmer3 LENG OOM bomb *)
      val dnaMsaInit = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [{id = "a1", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "AAAA"}],
        meta = NONE
      }
      val dnaHmmInit = BioHmm.buildFromMsa {name = "dna_init", maxGapFrac = 0.5, pseudocount = 0.5} dnaMsaInit
      val trainSeq = BioSeq.fromString BioSeq.Dna "GGCCCCGG"
      val fwdBefore = BioHmm.forward BioHmm.LocalUniHit (dnaHmmInit, trainSeq)
      val bwDna = BioHmm.baumWelch {mode = BioHmm.LocalUniHit, maxIters = 6, tol = 1.0E~6}
        (dnaHmmInit, [trainSeq, trainSeq, trainSeq])
      val fwdAfter = BioHmm.forward BioHmm.LocalUniHit (#profile bwDna, trainSeq)
      val hmmBomb =
        "HMMER3/f [test]\n" ^
        "NAME  bomb\n" ^
        "LENG  50000000\n" ^
        "ALPH  dna\n" ^
        "HMM          A        C        G        T\n" ^
        "            m->m     m->i     m->d     i->m     i->i     d->m     d->d\n" ^
        "  COMPO  1.38629  1.38629  1.38629  1.38629\n" ^
        "         1.38629  1.38629  1.38629  1.38629\n" ^
        "         0.05129  *        2.99573  0.69315  0.69315  *        *\n" ^
        "//\n"
    in
      check ("BioHmm buildFromMsa & HMMER3 .hmm roundtrip",
             BioHmm.nameOf hmm2 = "demo_prot"
             andalso BioHmm.alphabetOf hmm2 = BioSeq.Protein
             andalso BioHmm.modelLength hmm2 = 9);
      check ("BioHmm Viterbi <= Forward, ForwardBackward, Baum-Welch updates emissions across iterations",
             #logOddsBits vit <= fwd + 1.0E~6
             andalso approx (#forwardLogOddsBits fb, fwd)
             andalso Vector.length (#posteriorMatchProbs fb) = BioSeq.length testSeq
             andalso #iterations bwRes >= 1
             andalso #iterations bwDna >= 2
             andalso fwdAfter > fwdBefore + 1.0);
      Expect.raises ("BioHmm.parseHmmer3 rejects huge LENG OOM bomb before allocation",
        isBioErrorKind BioError.Format,
        fn () => BioHmm.parseHmmer3 BioLimits.unlimited hmmBomb)
    end

  (* ---- 5. BioPhylo & BioPhyloXml ---- *)
  fun testBioPhyloAndXml () =
    let
      val nwk = "((A:0.1,B:0.2)95[&&NHX:S=hum]:0.3,(C:0.4,D:0.5)[&rate=1.2]:0.6);"
      val t1 = BioPhylo.parseNewick BioLimits.defaultLimits nwk
      val nwk2 = BioPhylo.formatNewick {includeMeta = true, precision = 4} t1
      val t1b = BioPhylo.parseNewick BioLimits.defaultLimits nwk2
      val lcaIdx = BioPhylo.buildLca t1
      val abLca = BioPhylo.lca (lcaIdx, "A", "B")
      val acLca = BioPhylo.lca (lcaIdx, "A", "C")
      val patDist = BioPhylo.patristicDistance (t1, "A", "B")
      val patMat = BioPhylo.patristicMatrix t1
      val rerooted = BioPhylo.rerootOutgroup (t1, "D")
      val mid = BioPhylo.rerootMidpoint t1
      val rfSelf = BioPhylo.robinsonFoulds (t1, rerooted)
      val tAlt = BioPhylo.parseNewick BioLimits.defaultLimits "((A:0.1,C:0.2):0.3,(B:0.4,D:0.5):0.6);"
      val rfDiff = BioPhylo.robinsonFoulds (t1, tAlt)
      val pruned = BioPhylo.pruneLeaves (t1, ["A", "C", "D"])
      val ladd = BioPhylo.ladderize {ascending = true} t1
      val cons = BioPhylo.consensus BioPhylo.MajorityRule [t1, t1b, rerooted]

      (* NEXUS roundtrip *)
      val nexText =
        "#NEXUS\n" ^
        "BEGIN TAXA;\nDIMENSIONS NTAX=4;\nTAXLABELS A B C D;\nEND;\n" ^
        "BEGIN TREES;\nTRANSLATE 1 A, 2 B, 3 C, 4 D;\nTREE t1 = ((1:0.1,2:0.2):0.3,(3:0.4,4:0.5):0.6);\nEND;\n"
      val nexDoc = BioPhylo.parseNexus BioLimits.defaultLimits nexText
      val nexOut = BioPhylo.formatNexus nexDoc
      val nexDoc2 = BioPhylo.parseNexus BioLimits.defaultLimits nexOut

      (* PhyloXML 1.10 roundtrip *)
      val pxRec = BioPhyloXml.fromTree t1
      val pxXml = BioPhyloXml.toXml [pxRec]
      val pxText = BioPhyloXml.format [pxRec]
      val pxBack = BioPhyloXml.parse BioLimits.defaultLimits pxText
      val pxFromXml = BioPhyloXml.fromXml BioLimits.defaultLimits pxXml

      (* Audit regressions: parseNewickMany [&U]/[&R], comment before internal label, BEAST comma meta roundtrip, NEXUS DISTANCES OOM bomb *)
      val manyTrees = BioPhylo.parseNewickMany BioLimits.defaultLimits "[&U] (A:0.1,B:0.2); [&R] (C:0.3,D:0.4);"
      val tCommentBeforeLbl = BioPhylo.parseNewick BioLimits.defaultLimits "(A:0.1,B:0.2)[&x=1]95:0.3;"
      val BioPhylo.Node {support = cblSup, meta = cblMeta, ...} = #root tCommentBeforeLbl
      val tMetaComma = BioPhylo.parseNewick BioLimits.defaultLimits "(A:0.1,B:0.2)[&tag=\"a,b\",k=2]:0.3;"
      val tMetaRound = BioPhylo.parseNewick BioLimits.defaultLimits
        (BioPhylo.formatNewick {includeMeta = true, precision = 4} tMetaComma)
      val BioPhylo.Node {meta = roundMeta, ...} = #root tMetaRound
      val nexDistBomb =
        "#NEXUS\nBEGIN DISTANCES;\nDIMENSIONS NTAX=100000;\nMATRIX\nA 0.0\n;\nEND;\n"
    in
      check ("BioPhylo Newick/NHX/BEAST, Euler LCA, patristic, reroot, RF, prune, ladderize, consensus",
             BioPhylo.leafNames t1b = ["A", "B", "C", "D"]
             andalso abLca <> acLca
             andalso approx (patDist, 0.3)
             andalso Vector.length (#labels patMat) = 4
             andalso #rf rfSelf = 0
             andalso approx (BioPhylo.totalBranchLength rerooted,
                           BioPhylo.totalBranchLength t1)
             andalso #rf (BioPhylo.robinsonFoulds (t1, mid)) = 0
             andalso #rf rfDiff > 0
             andalso List.length (BioPhylo.leafNames pruned) = 3
             andalso List.length (BioPhylo.leafNames ladd) = 4
             andalso List.length (BioPhylo.splits t1) >= 4
             andalso List.length (BioPhylo.leafNames cons) = 4
             andalso List.length manyTrees = 2
             andalso not (#rooted (List.nth (manyTrees, 0)))
             andalso #rooted (List.nth (manyTrees, 1))
             andalso (case cblSup of SOME s => approx (s, 95.0) | NONE => false)
             andalso cblMeta = [("x", "1")]
             andalso roundMeta = [("tag", "a,b"), ("k", "2")]);
      check ("BioPhylo NEXUS roundtrip",
             Vector.length (#taxa nexDoc2) = 4
             andalso List.length (#trees nexDoc2) = 1
             andalso BioPhylo.leafNames (hd (#trees nexDoc2)) = ["A", "B", "C", "D"]);
      check ("BioPhyloXml 1.10 roundtrip",
             List.length pxBack = 1
             andalso List.length pxFromXml = 1
             andalso BioPhylo.leafNames (#tree (hd pxBack)) = ["A", "B", "C", "D"]);
      Expect.raises ("BioPhylo.parseNexus rejects DISTANCES NTAX OOM bomb before allocation",
        isBioErrorKind BioError.Format,
        fn () => BioPhylo.parseNexus BioLimits.unlimited nexDistBomb)
    end

  (* ---- 6. BioPhyloInfer ---- *)
  fun testBioPhyloInfer () =
    let
      val dnaMsa = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [
          {id = "t1", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGT"},
          {id = "t2", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGG"},
          {id = "t3", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "TCGTACGTACGTACTT"},
          {id = "t4", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "TTTTTTTTCCCCCCCC"}
        ],
        meta = NONE
      }
      val dmJc = BioPhyloInfer.distanceMatrix BioPhyloInfer.Jc69 dnaMsa
      val dmK80 = BioPhyloInfer.distanceMatrix BioPhyloInfer.K80 dnaMsa
      val dmTn93 = BioPhyloInfer.distanceMatrix BioPhyloInfer.Tn93 dnaMsa
      val tUpgma = BioPhyloInfer.upgma dmJc
      val tNj = BioPhyloInfer.neighborJoining dmK80
      val tBioNj = BioPhyloInfer.bioNj dmTn93

      val fitchScore = BioPhyloInfer.parsimonyScoreFitch (tNj, dnaMsa)
      val sankoffScore = BioPhyloInfer.parsimonyScoreSankoff {
        stepCost = fn (a, b) => if a = b then 0 else 1
      } (tNj, dnaMsa)
      val parsRes = BioPhyloInfer.inferParsimony {seed = 0w42, restarts = 2} dnaMsa

      val llJc = BioPhyloInfer.logLikelihood {model = BioPhyloInfer.MlJc69, rates = BioPhyloInfer.uniformRates} (tNj, dnaMsa)
      val llGtrG = BioPhyloInfer.logLikelihood {
        model = BioPhyloInfer.MlGtr {
          rates = {ac = 1.0, ag = 2.0, at = 1.0, cg = 1.0, ct = 2.0, gt = 1.0},
          freqs = (0.25, 0.25, 0.25, 0.25)
        },
        rates = {gammaCategories = 4, alpha = 0.8, propInvariant = 0.1}
      } (tNj, dnaMsa)
      val mlRes = BioPhyloInfer.inferMl {
        model = BioPhyloInfer.MlHky85 {kappa = 2.0, freqs = (0.25, 0.25, 0.25, 0.25)},
        rates = BioPhyloInfer.uniformRates,
        search = BioPhyloInfer.SearchNni,
        optimizeModel = true,
        startTree = SOME tNj,
        maxIters = 10,
        tol = 1.0E~4
      } dnaMsa
      val boot = BioPhyloInfer.bootstrap {
        replicates = 5,
        seed = 0w7,
        infer = fn m => BioPhyloInfer.neighborJoining (BioPhyloInfer.distanceMatrix BioPhyloInfer.Jc69 m)
      } (tNj, dnaMsa)

      val protMsa = BioMsa.fromRows {
        alphabet = BioSeq.Protein,
        rows = [
          {id = "p1", description = NONE, aligned = BioSeq.fromString BioSeq.Protein "ACDEFGHIKLM"},
          {id = "p2", description = NONE, aligned = BioSeq.fromString BioSeq.Protein "ACDEFGHIKLW"}
        ],
        meta = NONE
      }
      val dmJtt = BioPhyloInfer.distanceMatrix BioPhyloInfer.Jtt protMsa
      val dmWag = BioPhyloInfer.distanceMatrix BioPhyloInfer.Wag protMsa

      (* Audit regressions: Sankoff IUPAC ambiguity, LogDet identical homopolymer, NJ/BioNJ swap symmetry *)
      val ambigMsa = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [
          {id = "t1", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "AAAA"},
          {id = "t2", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "RRRR"},
          {id = "t3", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "AAAA"},
          {id = "t4", description = NONE, aligned = BioSeq.fromString BioSeq.Dna "AAAA"}
        ],
        meta = NONE
      }
      val ambigFitch = BioPhyloInfer.parsimonyScoreFitch (tNj, ambigMsa)
      val ambigSankoff = BioPhyloInfer.parsimonyScoreSankoff {
        stepCost = fn (a, b) => if a = b then 0 else 1
      } (tNj, ambigMsa)
      val dmLogDetIdent = BioPhyloInfer.distanceMatrix BioPhyloInfer.LogDet ambigMsa

      val raw5 = Vector.fromList [
        Vector.fromList [0.0, 0.8, 10.0, 10.0, 10.0],
        Vector.fromList [0.8, 0.0,  2.0,  2.0,  2.0],
        Vector.fromList [10.0, 2.0, 0.0,  4.0,  5.0],
        Vector.fromList [10.0, 2.0, 4.0,  0.0,  6.0],
        Vector.fromList [10.0, 2.0, 5.0,  6.0,  0.0]
      ]
      fun mkDm5 (perm : int vector, labs : string list) : BioPhyloInfer.dist_matrix = {
        labels = Vector.fromList labs,
        matrix = Tensor.tabulate TensorDtype.f64 ([5, 5], fn [i, j] =>
          Vector.sub (Vector.sub (raw5, Vector.sub (perm, i)), Vector.sub (perm, j)) | _ => 0.0)
      }
      val dm5A = mkDm5 (Vector.fromList [0, 1, 2, 3, 4], ["A", "B", "C", "D", "E"])
      val dm5B = mkDm5 (Vector.fromList [1, 0, 2, 3, 4], ["B", "A", "C", "D", "E"])
      val nj5A = BioPhyloInfer.neighborJoining dm5A
      val nj5B = BioPhyloInfer.neighborJoining dm5B
      val bionj5A = BioPhyloInfer.bioNj dm5A
      val bionj5B = BioPhyloInfer.bioNj dm5B
    in
      check ("BioPhyloInfer distances (JC69/K80/TN93/LogDet/JTT/WAG) & UPGMA/NJ/BioNJ symmetry",
             List.length (BioPhylo.leafNames tUpgma) = 4
             andalso List.length (BioPhylo.leafNames tNj) = 4
             andalso List.length (BioPhylo.leafNames tBioNj) = 4
             andalso Tensor.get (#matrix dmJtt, [0, 1]) > 0.0
             andalso Tensor.get (#matrix dmWag, [0, 1]) > 0.0
             andalso approx (Tensor.get (#matrix dmLogDetIdent, [0, 2]), 0.0)
             andalso approx (BioPhylo.patristicDistance (nj5A, "A", "B"),
                             BioPhylo.patristicDistance (nj5B, "A", "B"))
             andalso approx (BioPhylo.totalBranchLength nj5A, BioPhylo.totalBranchLength nj5B)
             andalso approx (BioPhylo.patristicDistance (bionj5A, "A", "B"),
                             BioPhylo.patristicDistance (bionj5B, "A", "B"))
             andalso approx (BioPhylo.totalBranchLength bionj5A, BioPhylo.totalBranchLength bionj5B));
      check ("BioPhyloInfer Fitch = Sankoff (0/1 stepCost + IUPAC ambiguity) & inferParsimony",
             fitchScore = sankoffScore
             andalso ambigFitch = 0
             andalso ambigSankoff = 0
             andalso #score parsRes <= fitchScore);
      check ("BioPhyloInfer Felsenstein ML (JC69, GTR+G+I, inferMl, bootstrap)",
             llJc < 0.0
             andalso llGtrG < 0.0
             andalso #logLikelihood mlRes >= llJc - 10.0
             andalso List.length (#replicateTrees boot) = 5)
    end

  (* ---- 7. BioPretty ---- *)
  fun testBioPretty () =
    let
      val q = BioSeq.fromString BioSeq.Dna "ACGTACGT"
      val t = BioSeq.fromString BioSeq.Dna "ACGTACGT"
      val aln = BioAlign.align {
        mode = BioAlign.Global,
        matrix = BioAlign.dnaSimple {match = 1, mismatch = ~1},
        gaps = BioAlign.LinearGap 1,
        strategy = BioAlign.ExactDp,
        limits = BioLimits.defaultLimits
      } (q, t)
      val alnStr = Pretty.render 80 (BioPretty.alignmentDoc {lineWidth = 40, queryName = "q", targetName = "t"} (q, t, aln))

      val m = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [
          {id = "s1", description = NONE, aligned = q},
          {id = "s2", description = NONE, aligned = t}
        ],
        meta = NONE
      }
      val msaStr = Pretty.render 80 (BioPretty.msaDoc {blockWidth = 40} m)

      val fs : BioBam.flagstat = {
        total = IntInf.fromInt 10, primary = IntInf.fromInt 10, secondary = IntInf.fromInt 0,
        supplementary = IntInf.fromInt 0, duplicates = IntInf.fromInt 0, mapped = IntInf.fromInt 9,
        paired = IntInf.fromInt 10, read1 = IntInf.fromInt 5, read2 = IntInf.fromInt 5,
        properlyPaired = IntInf.fromInt 8, withItselfAndMateMapped = IntInf.fromInt 8,
        singletons = IntInf.fromInt 1, mateDiffChr = IntInf.fromInt 0, qcFailed = IntInf.fromInt 0
      }
      val fsStr = Pretty.render 80 (BioPretty.flagstatDoc fs)
      val idxStr = Pretty.render 80 (BioPretty.idxstatsDoc [{refName = "chr1", refLength = i64 "100", mapped = 0w9, unmapped = 0w1}])
      val qc : BioFastq.qc_summary = {
        readCount = IntInf.fromInt 2, totalBases = IntInf.fromInt 16, minLength = 8, maxLength = 8,
        meanLength = 8.0, gcFraction = 0.5, q20Fraction = 1.0, q30Fraction = 1.0,
        perCycle = Vector.fromList []
      }
      val qcStr = Pretty.render 80 (BioPretty.fastqQcDoc qc)
      val tree = BioPhylo.parseNewick BioLimits.defaultLimits "((A:0.1,B:0.2)90:0.3,C:0.4);"
      val cladStr = Pretty.render 80 (BioPretty.cladogramDoc {maxWidth = 60, showSupport = true, showLengths = true} tree)
      val divStat : BioPopGen.diversity_stats = {
        region = BioCoord.makeRegion {chrom = "chr1", span = BioCoord.fromZeroHalfOpen {start = i64 "0", stop = i64 "100"}, strand = BioCoord.Unstranded},
        segregatingSites = 3, sampleChromosomes = 10, pi = 1.2, piPerSite = 0.012,
        wattersonTheta = 1.1, tajimasD = SOME 0.25
      }
      val divStr = Pretty.render 80 (BioPretty.diversityDoc [divStat])

      val vcfRec : BioVcf.record = {
        chrom = "chr1", pos = BioCoord.posFromZero (i64 "9"), ids = ["rs1"],
        refAllele = "A", altAlleles = [BioVcf.AltBases "G"], qual = SOME 50.0,
        filters = ["PASS"], info = [], formatKeys = [], samples = Vector.fromList []
      }
      val gwasHit : BioPopGen.gwas_hit = {
        chrom = "chr1", pos = BioCoord.posFromZero (i64 "9"), id = SOME "rs1",
        beta = 0.5, se = 0.1, stat = 5.0, pValue = 1.0E~6, negLog10P = 6.0,
        maf = 0.25, nSamples = 100
      }
      val jFs = Json.encode (BioPretty.flagstatToJson fs)
      val jQc = Json.encode (BioPretty.fastqQcToJson qc)
      val jVcf = Json.encode (BioPretty.vcfRecordToJson vcfRec)
      val jPhylo = Json.encode (BioPretty.phyloToJson tree)
      val jGwas = Json.encode (BioPretty.gwasHitToJson gwasHit)
    in
      check ("BioPretty all 7 Pretty.doc formatters & all 5 JSON exports non-empty",
             String.size alnStr > 0 andalso String.size msaStr > 0
             andalso String.size fsStr > 0 andalso String.size idxStr > 0
             andalso String.size qcStr > 0 andalso String.size cladStr > 0
             andalso String.size divStr > 0
             andalso String.isSubstring "10" jFs
             andalso String.isSubstring "16" jQc
             andalso String.isSubstring "rs1" jVcf
             andalso String.isSubstring "A" jPhylo
             andalso String.isSubstring "chr1" jGwas)
    end

  val tests =
    Test.describe "bio/align_hmm_phylo"
      [Test.it "BioMsa" testBioMsa,
       Test.it "BioAlign" testBioAlign,
       Test.it "BioFmIndex" testBioFmIndex,
       Test.it "BioHmm" testBioHmm,
       Test.it "BioPhylo-and-BioPhyloXml" testBioPhyloAndXml,
       Test.it "BioPhyloInfer" testBioPhyloInfer,
       Test.it "BioPretty" testBioPretty]
end

structure BioAlignHmmPhyloMain = Main (struct val name = "bio/align_hmm_phylo" val tests = BioAlignHmmPhyloTests.tests end)
val () = BioAlignHmmPhyloMain.main ()
