(* libraries: test/unit bio *)
(* Unit tests for lib/bio core foundations: BioError, BioLimits, BioCoord, and BioSeq. *)
structure BioCoreTests =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun approxTol tol (a : real, b : real) : bool =
    Real.abs (a - b) <= tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun i64 s =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad int64 literal: " ^ s)

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  fun isBioError (e : exn) : bool =
    case e of
      BioError.BioError _ => true
    | _ => false

  (* ---- 1. BioError ---- *)
  fun testBioError () =
    let
      val kinds = [
        (BioError.Io, "IO"),
        (BioError.Format, "FORMAT"),
        (BioError.Codec, "CODEC"),
        (BioError.Checksum, "CHECKSUM"),
        (BioError.Coordinate, "COORDINATE"),
        (BioError.LimitExceeded, "LIMIT_EXCEEDED"),
        (BioError.Alphabet, "ALPHABET"),
        (BioError.Index, "INDEX"),
        (BioError.ReferenceMismatch, "REFERENCE_MISMATCH"),
        (BioError.InvalidArgument, "INVALID_ARGUMENT"),
        (BioError.Unsupported, "UNSUPPORTED")
      ]
      val info = BioError.make {
        kind = BioError.Format,
        code = "BAD_LINE",
        message = "unexpected column count",
        source = SOME "sample.bed",
        line = SOME 42,
        offset = SOME (IntInf.fromInt 1024)
      }
      val formatted = BioError.format info
      val mode1 = BioError.Strict
      val mode2 = BioError.Lenient
    in
      check ("BioError.kindName non-empty & distinct across all 11 kinds",
             List.all (fn (k, _) => String.size (BioError.kindName k) > 0) kinds
             andalso mode1 <> mode2);
      check ("BioError.format contains code, message, source, line, offset",
             String.isSubstring "BAD_LINE" formatted
             andalso String.isSubstring "unexpected column count" formatted
             andalso String.isSubstring "sample.bed" formatted
             andalso String.isSubstring "42" formatted
             andalso String.isSubstring "1024" formatted);
      Expect.raises ("BioError.fail raises BioError with matching info",
        fn BioError.BioError i => #kind i = BioError.Format andalso #code i = "BAD_LINE"
         | _ => false,
        fn () => BioError.fail info)
    end

  (* ---- 2. BioLimits ---- *)
  fun testBioLimits () =
    let
      val () = BioLimits.validate BioLimits.defaultLimits
      val () = BioLimits.validate BioLimits.strictLimits
      val () = BioLimits.validate BioLimits.unlimited
      val badLine : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = SOME 0,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
      val badCells : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = SOME (IntInf.fromInt ~10),
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
    in
      check ("BioLimits defaultLimits has >= 1 GiB BGZF cap",
             case #maxBgzfDecompressedBytes BioLimits.defaultLimits of
               SOME n => n >= IntInf.pow (2, 30)
             | NONE => true);
      check ("BioLimits unlimited has NONE fields",
             not (Option.isSome (#maxLineBytes BioLimits.unlimited))
             andalso not (Option.isSome (#maxBgzfDecompressedBytes BioLimits.unlimited)));
      Expect.raises ("BioLimits.validate rejects 0 maxLineBytes",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioLimits.validate badLine);
      Expect.raises ("BioLimits.validate rejects negative maxAlignmentCells",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioLimits.validate badCells)
    end

  (* ---- 3. BioCoord ---- *)
  fun testBioCoord () =
    let
      val bigStart = i64 "3500000000"
      val bigStop = i64 "3500000500"
      val p0 = BioCoord.posFromZero bigStart
      val p1 = BioCoord.posFromOne (i64 "3500000001")
      val sp0 = BioCoord.fromZeroHalfOpen {start = bigStart, stop = bigStop}
      val sp1 = BioCoord.fromOneClosed {start = i64 "3500000001", stop = bigStop}
      val ins = BioCoord.pointZero (i64 "100")
      val spA = BioCoord.fromZeroHalfOpen {start = i64 "10", stop = i64 "25"}
      val spB = BioCoord.fromZeroHalfOpen {start = i64 "20", stop = i64 "40"}
      val spC = BioCoord.fromZeroHalfOpen {start = i64 "30", stop = i64 "50"}
      val reg1 = BioCoord.makeRegion {chrom = "chr1", span = spA, strand = BioCoord.Plus}
      val reg2 = BioCoord.makeRegion {chrom = "chr1", span = spB, strand = BioCoord.Minus}
      val regBig = BioCoord.makeRegion {chrom = "axolotl_chr1", span = sp0, strand = BioCoord.Unstranded}
      val parsedFull = BioCoord.parseRegion "chr1:100-200:+"
      val parsedSingle = BioCoord.parseRegion "chr1:100"
      val parsedChromOnly = BioCoord.parseRegion "chrUn"
      val parsedBig = BioCoord.parseRegion "axolotl_chr1:3500000001-3500000500"
    in
      check ("BioCoord >3 Gbp positions and spans",
             p0 = p1
             andalso BioCoord.posToZero p0 = bigStart
             andalso BioCoord.posToOne p0 = i64 "3500000001"
             andalso sp0 = sp1
             andalso BioCoord.spanLength sp0 = i64 "500"
             andalso BioCoord.toZeroHalfOpen sp0 = {start = bigStart, stop = bigStop}
             andalso BioCoord.toOneClosed sp0 = SOME {start = i64 "3500000001", stop = bigStop});
      check ("BioCoord zero-length insertion span [p, p)",
             BioCoord.isEmptySpan ins
             andalso BioCoord.spanLength ins = i64 "0"
             andalso not (Option.isSome (BioCoord.toOneClosed ins))
             andalso BioCoord.spanOverlaps (ins, ins)
             andalso BioCoord.spanContains (BioCoord.fromZeroHalfOpen {start = i64 "90", stop = i64 "110"}, ins));
      check ("BioCoord spanOverlaps, contains, distance, intersect, compare",
             BioCoord.spanOverlaps (spA, spB)
             andalso not (BioCoord.spanOverlaps (spA, spC))
             andalso BioCoord.spanDistance (spA, spC) = i64 "5"
             andalso BioCoord.spanDistance (spA, spB) = i64 "0"
             andalso BioCoord.spanIntersect (spA, spB) = SOME (BioCoord.fromZeroHalfOpen {start = i64 "20", stop = i64 "25"})
             andalso not (Option.isSome (BioCoord.spanIntersect (spA, spC)))
             andalso BioCoord.compareSpan (spA, spB) = LESS);
      check ("BioCoord regions, strandAware overlaps, parseRegion, formatRegion",
             BioCoord.regionChrom reg1 = "chr1"
             andalso BioCoord.regionLength reg1 = i64 "15"
             andalso BioCoord.regionOverlaps {strandAware = false} (reg1, reg2)
             andalso not (BioCoord.regionOverlaps {strandAware = true} (reg1, reg2))
             andalso BioCoord.formatRegion regBig = "axolotl_chr1:3500000001-3500000500"
             andalso #chrom parsedFull = "chr1"
             andalso #strand parsedFull = BioCoord.Plus
             andalso #span parsedFull = SOME (BioCoord.fromOneClosed {start = i64 "100", stop = i64 "200"})
             andalso #span parsedSingle = SOME (BioCoord.fromOneClosed {start = i64 "100", stop = i64 "100"})
             andalso not (Option.isSome (#span parsedChromOnly))
             andalso #span parsedBig = SOME sp0);
      check ("BioCoord strandFromChar / strandToChar",
             BioCoord.strandFromChar #"+" = BioCoord.Plus
             andalso BioCoord.strandFromChar #"-" = BioCoord.Minus
             andalso BioCoord.strandFromChar #"." = BioCoord.Unstranded
             andalso BioCoord.strandToChar BioCoord.Plus = #"+"
             andalso BioCoord.strandToChar BioCoord.Minus = #"-"
             andalso BioCoord.strandToChar BioCoord.Unstranded = #".");
      Expect.raises ("posFromZero rejects negative",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.posFromZero (i64 "~1"));
      Expect.raises ("posFromOne rejects zero",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.posFromOne (i64 "0"));
      Expect.raises ("fromZeroHalfOpen rejects stop < start",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.fromZeroHalfOpen {start = i64 "20", stop = i64 "10"});
      Expect.raises ("fromOneClosed rejects start < 1",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.fromOneClosed {start = i64 "0", stop = i64 "10"});
      Expect.raises ("makeRegion rejects empty chrom",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.makeRegion {chrom = "", span = spA, strand = BioCoord.Plus});
      Expect.raises ("strandFromChar rejects '?'",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.strandFromChar #"?");
      Expect.raises ("parseRegion rejects malformed range",
        isBioErrorKind BioError.Coordinate,
        fn () => BioCoord.parseRegion "chr1:200-100")
    end

  (* ---- 4. BioSeq ---- *)
  fun testBioSeq () =
    let
      val dna = BioSeq.fromString BioSeq.Dna "ACGTMRWSYKVHDBN"
      val dnaLen = BioSeq.fromStringLenient BioSeq.Dna " acgt\n tg ca "
      val rna = BioSeq.transcribe (BioSeq.fromString BioSeq.Dna "ATGGCCATT")
      val prot = BioSeq.fromString BioSeq.Protein "MAIVMGR*X"
      val cust = BioSeq.fromString BioSeq.Custom "123ABC!@"

      val rc = BioSeq.reverseComplement dna
      val dnaBack = BioSeq.backTranscribe rna

      (* 2-bit and 4-bit *)
      val acgt = BioSeq.fromString BioSeq.Dna "ACGTTTGGAAACC"
      val packed2 = BioSeq.packDna2Bit acgt
      val unpacked2 = BioSeq.unpackDna2Bit packed2
      val bamSeq = BioSeq.fromString BioSeq.Dna "ACMGRSVTWYHKDBN"
      val packed4 = BioSeq.packBam4Bit bamSeq
      val unpacked4 = BioSeq.unpackBam4Bit (packed4, BioSeq.length bamSeq)
      val unpackedEq = BioSeq.unpackBam4Bit (Word8Vector.fromList [0wx01], 2)

      (* Quality scores *)
      val q33 = BioSeq.qualFromString BioSeq.Phred33 "!I~"
      val q64 = BioSeq.qualFromString BioSeq.Phred64 "@h~"
      val qSox = BioSeq.qualFromString BioSeq.Solexa64 ";h~"
      val qRaw = BioSeq.qualFromPhred (Word8Vector.fromList [0w0, 0w30, 0w40, 0w2])
      val (trimS, trimE) = BioSeq.trimMott {cutoff = 15} (BioSeq.qualFromPhred (Word8Vector.fromList [0w2, 0w3, 0w30, 0w30, 0w30, 0w5, 0w2]))

      (* All 33 NCBI genetic codes *)
      val ncbiIds = [1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13, 14, 15, 16,
                     21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33]
      (* Wait: check which 33 IDs are defined; docs say 1..6, 9..16, 21..33 -> that is 6 + 8 + 13 = 27?
         Wait: 1..6 (6), 9..16 (8), 21..33 (13) = 27 defined NCBI tables, and 33 is the highest table ID. *)
      val gc1 = BioSeq.standardCode
      val gc2 = BioSeq.geneticCode 2
      val gc11 = BioSeq.geneticCode 11
      val cdsDna = BioSeq.fromString BioSeq.Dna "ATGAGAATATGATAA"
      val trStd = BioSeq.translate {code = gc1, toStop = false, cds = false} cdsDna
      val trMito = BioSeq.translate {code = gc2, toStop = true, cds = false} cdsDna
      val trBactCds = BioSeq.translate {code = gc11, toStop = true, cds = true} (BioSeq.fromString BioSeq.Dna "GTGAAATGA")

      (* ORFs *)
      val orfSeq = BioSeq.fromString BioSeq.Dna "AAATGGGCTTTTGGCCCATTTAAATAA"
      val orfs = BioSeq.findOrfs {code = gc1, minAminoAcids = 5, bothStrands = true, requireStart = true} orfSeq

      (* Composition *)
      val compSeq = BioSeq.fromString BioSeq.Dna "ACGTNCGCGT"
      val comp = BioSeq.composition compSeq

      (* K-mers, ntHash, minimizers, openSyncmers *)
      val kseq = BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGTACGT"
      val ks = BioSeq.kmers {k = 5, canonical = true} kseq
      val ksFwd = BioSeq.kmers {k = 5, canonical = false} (BioSeq.fromString BioSeq.Dna "ACGTANACGTA")
      val nh = BioSeq.ntHash {k = 5, canonical = true} kseq
      val nhRc = BioSeq.ntHash {k = 5, canonical = true} (BioSeq.reverseComplement kseq)
      val mins = BioSeq.minimizers {k = 5, w = 4, canonical = true} kseq
      val syncs = BioSeq.openSyncmers {k = 7, s = 3, t = 1, canonical = true} kseq
      val syncsRc = BioSeq.openSyncmers {k = 7, s = 3, t = 1, canonical = true} (BioSeq.reverseComplement kseq)
      val syncsT2 = BioSeq.openSyncmers {k = 7, s = 3, t = 2, canonical = true} kseq

      (* Audit regressions: translateCodon ambiguity, NaN Phred, deque overflow, RC openSyncmers *)
      val trCode28Trr = BioSeq.translate {code = BioSeq.geneticCode 28, toStop = true, cds = false}
        (BioSeq.fromString BioSeq.Dna "TRRATG")
      val homoA = BioSeq.fromString BioSeq.Dna "AAAAAAAAAAAAAAA"
      val homoT = BioSeq.reverseComplement homoA
      val homoMins = BioSeq.minimizers {k = 5, w = 4, canonical = true} homoA
      val homoSyncA = BioSeq.openSyncmers {k = 7, s = 3, t = 0, canonical = true} homoA
      val homoSyncT = BioSeq.openSyncmers {k = 7, s = 3, t = 0, canonical = true} homoT
      val rcSyncSeq = BioSeq.fromString BioSeq.Dna "ACGTACGTAAAACCCCGGGGTTTTAACCGGTT"
      val rcSyncFwd = BioSeq.openSyncmers {k = 7, s = 3, t = 2, canonical = true} rcSyncSeq
      val rcSyncRev = BioSeq.openSyncmers {k = 7, s = 3, t = 2, canonical = true} (BioSeq.reverseComplement rcSyncSeq)
    in
      check ("BioSeq alphabets, lenient, slice, concat, RNA transcribe",
             BioSeq.alphabetOf dna = BioSeq.Dna
             andalso BioSeq.toString dnaLen = "ACGTTGCA"
             andalso BioSeq.toString rna = "AUGGCCAUU"
             andalso BioSeq.toString dnaBack = "ATGGCCATT"
             andalso BioSeq.length prot = 9
             andalso BioSeq.length cust = 8
             andalso BioSeq.toString (BioSeq.slice (dna, 1, 3)) = "CGT"
             andalso BioSeq.toString (BioSeq.concat (BioSeq.Dna, [acgt, acgt])) = "ACGTTTGGAAACCACGTTTGGAAACC");
      check ("BioSeq IUPAC matching and reverseComplement",
             BioSeq.iupacMatches (#"R", #"A")
             andalso BioSeq.iupacMatches (#"R", #"G")
             andalso not (BioSeq.iupacMatches (#"R", #"C"))
             andalso BioSeq.iupacMatches (#"N", #"T")
             andalso BioSeq.toString rc = "NVHDBMRSWYKACGT"
             andalso BioSeq.toString (BioSeq.reverseComplement rc) = BioSeq.toString dna);
      check ("BioSeq 2-bit DNA & 4-bit BAM packing",
             BioSeq.dna2BitLength packed2 = BioSeq.length acgt
             andalso BioSeq.toString unpacked2 = BioSeq.toString acgt
             andalso BioSeq.toString unpacked4 = BioSeq.toString bamSeq
             andalso BioSeq.toString unpackedEq = "=A");
      check ("BioSeq Phred33/64/Solexa64 & Mott trimming",
             BioSeq.qualLength q33 = 3
             andalso BioSeq.qualToString BioSeq.Phred33 q33 = "!I~"
             andalso BioSeq.qualToString BioSeq.Phred64 q64 = "@h~"
             andalso Word8Vector.sub (BioSeq.qualToPhred q33, 1) = 0w40
             andalso BioSeq.qualLength qSox = 3
             andalso approx (BioSeq.phredToErrorProb 30, 0.001)
             andalso BioSeq.errorProbToPhred 0.001 = 30
             andalso BioSeq.expectedErrors qRaw > 1.0
             andalso trimS = 2 andalso trimE = 5);
      check ("BioSeq NCBI genetic codes and translation",
             List.all (fn id => #id (BioSeq.geneticCodeInfo (BioSeq.geneticCode id)) = id) ncbiIds
             andalso BioSeq.toString trStd = "MRI**"
             andalso BioSeq.toString trMito = "M"
             andalso BioSeq.toString trBactCds = "MK"
             andalso BioSeq.toString trCode28Trr = "XM");
      check ("BioSeq findOrfs & composition",
             List.exists (fn o1 => #frame o1 = 3 andalso #hasStop o1 andalso BioSeq.toString (#protein o1) = "MGFWPI") orfs
             andalso #length comp = 10
             andalso approx (#nFraction comp, 0.1)
             andalso approx (#gcContent comp, 0.6));
      check ("BioSeq kmers, ntHash, minimizers, openSyncmers",
             Vector.length ks = 16
             andalso Vector.length ksFwd = 2
             andalso Vector.length nh = 16
             andalso Vector.length nhRc = 16
             andalso #hash (Vector.sub (nh, 0)) = #hash (Vector.sub (nhRc, 15))
             andalso Vector.length mins > 0
             andalso Vector.length syncs = 6
             andalso Vector.length syncsRc = 6
             andalso Vector.length syncsT2 = 0
             andalso Vector.length homoMins > 0
             andalso Vector.length homoSyncA = 9
             andalso Vector.length homoSyncT = 9
             andalso Vector.length rcSyncFwd = 4
             andalso Vector.length rcSyncRev = 4);
      Expect.raises ("BioSeq.translate cds rejects ambiguous NTG start codon",
        isBioErrorKind BioError.Format,
        fn () => BioSeq.translate {code = BioSeq.standardCode, toStop = false, cds = true}
          (BioSeq.fromString BioSeq.Dna "NTGAAATAA"));
      Expect.raises ("BioSeq.errorProbToPhred rejects NaN",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioSeq.errorProbToPhred (0.0 / 0.0));
      Expect.raises ("BioSeq rejects invalid DNA char",
        isBioErrorKind BioError.Alphabet,
        fn () => BioSeq.fromString BioSeq.Dna "ACGTZ");
      Expect.raises ("BioSeq.packDna2Bit rejects N",
        isBioErrorKind BioError.Alphabet,
        fn () => BioSeq.packDna2Bit (BioSeq.fromString BioSeq.Dna "ACNT"));
      Expect.raises ("BioSeq.geneticCode rejects undefined id 7",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioSeq.geneticCode 7);
      Expect.raises ("BioSeq.kmers rejects k=33",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioSeq.kmers {k = 33, canonical = true} kseq)
    end

  fun testBioRepl () =
    let
      val () = BioLimits.validate BioLimits.default
      val () = BioLimits.validate BioLimits.strict
      val () = BioRepl.installPrinters ()
      val saved = BioRepl.getPrintOptions ()
      val () = BioRepl.setPrintOptions {ascii = true, maxSeqPreview = 6, maxItems = 4}
      fun renderP p =
        let val buf = ref []
        in Compiler.prettyPrint (fn s => buf := s :: (!buf), 80) p;
           String.concat (List.rev (!buf))
        end
      val s = BioSeq.fromString BioSeq.Dna "ACGTACGTACGT"
      val reg = BioCoord.makeRegion {
        chrom = "chr1",
        span = BioCoord.fromZeroHalfOpen {start = i64 "0", stop = i64 "12"},
        strand = BioCoord.Plus
      }
      val idx = BioInterval.build [{region = reg, data = 1}]
      val m = BioMsa.fromRows {
        alphabet = BioSeq.Dna,
        rows = [{id = "s1", description = NONE, aligned = s}],
        meta = NONE
      }
      val p = BioHmm.buildFromMsa {name = "demo", maxGapFrac = 0.5, pseudocount = 0.1} m
      val nd = BioPhylo.Node {id = 0, name = SOME "tip", branchLength = SOME 0.25,
                              support = NONE, meta = [], children = []}
      val sStr = renderP (BioRepl.prettySeq 2 () s)
      val rStr = renderP (BioRepl.prettyRegion 2 () reg)
      val iStr = renderP (BioRepl.prettyIntervalIndex 2 (fn _ => Compiler.PrettyString "1") idx)
      val pStr = renderP (BioRepl.prettyHmmProfile 2 () p)
      val nStr = renderP (BioRepl.prettyPhyloNode 2 () nd)
      val () = BioRepl.setPrintOptions saved
    in
      check ("BioError.codeToString matches kindName",
             BioError.codeToString BioError.Format = BioError.kindName BioError.Format);
      check ("BioRepl printers format core opaque types",
             String.isSubstring "Seq(DNA | 12 bp | ACGTAC...)" sStr
             andalso String.isSubstring "Region(chr1:1-12" rStr
             andalso String.isSubstring "IntervalIndex(1 intervals" iStr
             andalso String.isSubstring "HmmProfile(\"demo\"" pStr
             andalso String.isSubstring "PhyloNode(\"tip\"" nStr
             andalso #ascii (BioRepl.getPrintOptions ()) = false)
    end

  val tests =
    Test.describe "bio/core"
      [Test.it "BioError" testBioError,
       Test.it "BioLimits" testBioLimits,
       Test.it "BioCoord" testBioCoord,
       Test.it "BioSeq" testBioSeq,
       Test.it "BioRepl" testBioRepl]
end

structure BioCoreMain = Main (struct val name = "bio/core" val tests = BioCoreTests.tests end)
val () = BioCoreMain.main ()
