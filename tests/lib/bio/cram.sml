(* libraries: test/unit test/property random collections compress io bio bio/io *)
(* Unit and QuickCheck tests for BioCram (CRAM 3.0 & CRAM 3.1, reference modes,
   .crai indexing, limits/bombs, and SAM == BAM == CRAM 3.0 == CRAM 3.1). *)
structure BioCramTests =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~5 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun i64 s =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad int64: " ^ s)

  fun mkReg (c : string, a : string, b : string) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = c,
      span = BioCoord.fromZeroHalfOpen {start = i64 a, stop = i64 b},
      strand = BioCoord.Unstranded
    }

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  fun isBioError (e : exn) : bool =
    case e of
      BioError.BioError _ => true
    | _ => false

  fun optEq eqFn (NONE, NONE) = true
    | optEq eqFn (SOME a, SOME b) = eqFn (a, b)
    | optEq _ _ = false

  fun listEq eqFn ([], []) = true
    | listEq eqFn (x :: xs, y :: ys) = eqFn (x, y) andalso listEq eqFn (xs, ys)
    | listEq _ _ = false

  fun vecEq eqFn (a, b) =
    Vector.length a = Vector.length b
    andalso let
      val n = Vector.length a
      fun go i = i >= n orelse (eqFn (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      go 0
    end

  fun auxArrayEq (BioSam.ArrI8 a, BioSam.ArrI8 b) = a = b
    | auxArrayEq (BioSam.ArrU8 a, BioSam.ArrU8 b) = a = b
    | auxArrayEq (BioSam.ArrI16 a, BioSam.ArrI16 b) = a = b
    | auxArrayEq (BioSam.ArrU16 a, BioSam.ArrU16 b) = a = b
    | auxArrayEq (BioSam.ArrI32 a, BioSam.ArrI32 b) = a = b
    | auxArrayEq (BioSam.ArrU32 a, BioSam.ArrU32 b) = a = b
    | auxArrayEq (BioSam.ArrF32 a, BioSam.ArrF32 b) = vecEq approx (a, b)
    | auxArrayEq _ = false

  fun auxValEq (BioSam.AuxChar a, BioSam.AuxChar b) = a = b
    | auxValEq (BioSam.AuxInt a, BioSam.AuxInt b) = a = b
    | auxValEq (BioSam.AuxFloat a, BioSam.AuxFloat b) = approx (a, b)
    | auxValEq (BioSam.AuxString a, BioSam.AuxString b) = a = b
    | auxValEq (BioSam.AuxHex a, BioSam.AuxHex b) = a = b
    | auxValEq (BioSam.AuxArray a, BioSam.AuxArray b) = auxArrayEq (a, b)
    | auxValEq _ = false

  fun auxListEq (xs : BioSam.aux_tag list, ys : BioSam.aux_tag list) : bool =
    List.length xs = List.length ys
    andalso List.all (fn (k, v) =>
      case List.find (fn (k2, _) => k2 = k) ys of
        SOME (_, v2) => auxValEq (v, v2)
      | NONE => false) xs

  fun samRecordEq (a : BioSam.record, b : BioSam.record) : bool =
    #qname a = #qname b
    andalso #flag a = #flag b
    andalso #refId a = #refId b
    andalso #pos a = #pos b
    andalso #mapq a = #mapq b
    andalso #cigar a = #cigar b
    andalso #mateRefId a = #mateRefId b
    andalso #matePos a = #matePos b
    andalso #tlen a = #tlen b
    andalso optEq (fn (s1, s2) => BioSeq.toString s1 = BioSeq.toString s2) (#seq a, #seq b)
    andalso optEq (fn (q1, q2) => BioSeq.qualToPhred q1 = BioSeq.qualToPhred q2) (#qual a, #qual b)
    andalso auxListEq (#aux a, #aux b)

  fun describeDiff (tag : string, xs : BioSam.record list, ys : BioSam.record list) : string =
    let
      fun go (i, [], []) = tag ^ ": equal"
        | go (i, _, []) = tag ^ ": extra left at " ^ Int.toString i
        | go (i, [], _) = tag ^ ": extra right at " ^ Int.toString i
        | go (i, a :: xs', b :: ys') =
            if samRecordEq (a, b) then go (i + 1, xs', ys')
            else
              tag ^ " rec[" ^ Int.toString i ^ "]:" ^
              (if #qname a <> #qname b then " qname(" ^ #qname a ^ " vs " ^ #qname b ^ ")" else "") ^
              (if #flag a <> #flag b then " flag(" ^ Word16.toString (#flag a) ^ " vs " ^ Word16.toString (#flag b) ^ ")" else "") ^
              (if #refId a <> #refId b then " refId" else "") ^
              (if #pos a <> #pos b then " pos" else "") ^
              (if #mapq a <> #mapq b then " mapq" else "") ^
              (if #cigar a <> #cigar b then " cigar(" ^ BioSam.formatCigar (#cigar a) ^ " vs " ^ BioSam.formatCigar (#cigar b) ^ ")" else "") ^
              (if #mateRefId a <> #mateRefId b then " mateRefId" else "") ^
              (if #matePos a <> #matePos b then " matePos" else "") ^
              (if #tlen a <> #tlen b then " tlen" else "") ^
              (if not (optEq (fn (s1, s2) => BioSeq.toString s1 = BioSeq.toString s2) (#seq a, #seq b)) then " seq" else "") ^
              (if not (optEq (fn (q1, q2) => BioSeq.qualToPhred q1 = BioSeq.qualToPhred q2) (#qual a, #qual b)) then " qual" else "") ^
              (if not (auxListEq (#aux a, #aux b)) then " aux(" ^ Int.toString (List.length (#aux a)) ^ " vs " ^ Int.toString (List.length (#aux b)) ^ ")" else "")
    in
      go (0, xs, ys)
    end

  val refChr1Str =
    "ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT" ^
    "TTTTCCCCAAAAGGGGTTTTCCCCAAAAGGGGTTTTCCCCAAAAGGGGTTTTCCCCAAAA" ^
    "GCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTAGCTA" ^
    "ACGTACGTACGTACGTACGT"

  val refChr2Str =
    "GGGGAAAACCCCAAAATTTTGGGGAAAACCCCAAAATTTTGGGGAAAACCCCAAAATTTT" ^
    "ACACACACACGTGTGTGTGTACACACACACGTGTGTGTGTACACACACACGTGTGTGTGT" ^
    "TTGGCCAATTGGCCAATTGGCCAATTGGCC"

  fun openRefFasta (chr1 : string, chr2 : string) : BioFasta.indexed * string * string =
    let
      val faText = ">chr1\n" ^ chr1 ^ "\n>chr2\n" ^ chr2 ^ "\n"
      val faBytes = Byte.stringToBytes faText
      val idx = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes faBytes)
      val h = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes faBytes,
        fai = #fai idx,
        gzi = #gzi idx
      }
      val md5_1 = BioFasta.seqMd5 (BioSeq.fromString BioSeq.Dna chr1)
      val md5_2 = BioFasta.seqMd5 (BioSeq.fromString BioSeq.Dna chr2)
    in
      (h, md5_1, md5_2)
    end

  fun mkHeader (len1 : int, md5_1 : string, len2 : int, md5_2 : string) : BioSam.header = {
    version = "1.6",
    sortOrder = BioSam.SortCoordinate,
    groupOrder = NONE,
    refSeqs = Vector.fromList [
      {name = "chr1", length = Int64.fromInt len1, md5 = SOME md5_1, uri = NONE, extra = []},
      {name = "chr2", length = Int64.fromInt len2, md5 = SOME md5_2, uri = NONE, extra = []}
    ],
    readGroups = [{id = "rg1", tags = [("SM", "S1")]}],
    programs = [{id = "test", tags = [("PN", "cram-test")]}],
    comments = ["CRAM 3.0 and 3.1 test"]
  }

  fun readAllCram (cfg : BioCram.read_config, bytes : Word8Vector.vector)
      : BioCram.version * BioSam.header * BioSam.record list =
    let
      val r = BioCram.openReader cfg (ByteSource.fromBytes bytes)
      val ver = BioCram.versionOf r
      val hdr = BioCram.headerOf r
      fun loop acc =
        case BioCram.nextRecord r of
          NONE => (BioCram.closeReader r; (ver, hdr, List.rev acc))
        | SOME item => loop (item :: acc)
    in
      loop []
    end

  fun writeCram (cfg : BioCram.write_config, hdr : BioSam.header, recs : BioSam.record list)
      : Word8Vector.vector * BioIndex.crai option =
    let
      val (sink, getBytes) = ByteSink.toBytes ()
      val w = BioCram.openWriter cfg (hdr, sink)
      val () = List.app (fn r => BioCram.writeRecord (w, r)) recs
      val craiOpt = BioCram.finishWriter w
    in
      (getBytes (), craiOpt)
    end

  (* ---- 1. SAM == BAM == CRAM 3.0 == CRAM 3.1 ---- *)
  fun testSamBamCramRoundtrip () =
    let
      val (fasta, md5_1, md5_2) = openRefFasta (refChr1Str, refChr2Str)
      val hdr = mkHeader (String.size refChr1Str, md5_1, String.size refChr2Str, md5_2)

      (* Diverse records exercising M/I/D/N/S/H, missing qual, and all aux tag types *)
      val rec1 : BioSam.record = {
        qname = "r_complex_1",
        flag = Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagProperPair, BioSam.flagRead1)),
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "4")),
        mapq = SOME 60,
        cigar = BioSam.parseCigar "2S8M1I2M1D3M2N3M1H",
        (* Query consumed: 2 + 4 + 1 + 3 + 1 + 2 + 3 + 3 = 19 bases; Ref consumed: 4+1+3+2+1+3+2+3 = 19 *)
        mateRefId = SOME 0,
        matePos = SOME (BioCoord.posFromZero (i64 "60")),
        tlen = i64 "75",
        seq = SOME (BioSeq.fromString BioSeq.Dna "TTACGTCCGTAAACGTCTA"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIHHHHGGGGFFFFF"),
        aux = [
          ("RG", BioSam.AuxString "rg1"),
          ("XC", BioSam.AuxChar #"Z"),
          ("XI", BioSam.AuxInt (i64 "~42")),
          ("XF", BioSam.AuxFloat 2.75),
          ("XH", BioSam.AuxHex (Word8Vector.fromList [0wxDE, 0wxAD, 0wxBE, 0wxEF])),
          ("XA", BioSam.AuxArray (BioSam.ArrI32 (Vector.fromList [Int32.fromInt 1, Int32.fromInt ~7, Int32.fromInt 99]))),
          ("XB", BioSam.AuxArray (BioSam.ArrU8 (Word8Vector.fromList [0w1, 0w2, 0w255]))),
          ("XD", BioSam.AuxArray (BioSam.ArrF32 (Vector.fromList [0.5, 1.5])))
        ]
      }
      val rec2 : BioSam.record = {
        qname = "r_noqual_rev_2",
        flag = Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagReverse, BioSam.flagRead2)),
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "60")),
        mapq = SOME 42,
        cigar = BioSam.parseCigar "15M",
        mateRefId = SOME 0,
        matePos = SOME (BioCoord.posFromZero (i64 "4")),
        tlen = i64 "~75",
        seq = SOME (BioSeq.fromString BioSeq.Dna "TTTTCCCCAAAAGGG"),
        qual = NONE,
        aux = [("NM", BioSam.AuxInt (i64 "0"))]
      }
      val rec3 : BioSam.record = {
        qname = "r_chr2_3",
        flag = 0w0,
        refId = SOME 1,
        pos = SOME (BioCoord.posFromZero (i64 "10")),
        mapq = SOME 55,
        cigar = BioSam.parseCigar "12M",
        mateRefId = NONE,
        matePos = NONE,
        tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "CCAAAATTTTGG"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIIIII"),
        aux = []
      }
      val rec4 : BioSam.record = {
        qname = "r_unmapped_4",
        flag = BioSam.flagUnmapped,
        refId = NONE,
        pos = NONE,
        mapq = NONE,
        cigar = [],
        mateRefId = NONE,
        matePos = NONE,
        tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACTGACTG"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "HHHHHHHH"),
        aux = [("RG", BioSam.AuxString "rg1")]
      }
      val recs = [rec1, rec2, rec3, rec4]

      (* SAM roundtrip *)
      val (samSink, getSamBytes) = ByteSink.toBytes ()
      val sw = BioSam.openWriter (hdr, samSink)
      val () = List.app (fn r => BioSam.writeRecord (sw, r)) recs
      val () = BioSam.closeWriter sw
      val sr = BioSam.openReader BioSam.defaultReadConfig (ByteSource.fromBytes (getSamBytes ()))
      fun drainSam acc =
        case BioSam.nextRecord sr of
          NONE => (BioSam.closeReader sr; List.rev acc)
        | SOME x => drainSam (x :: acc)
      val samRecs = drainSam []

      (* BAM roundtrip *)
      val (bamSink, getBamBytes) = ByteSink.toBytes ()
      val bw = BioBam.openWriter BioBam.defaultWriteConfig (hdr, bamSink)
      val () = List.app (fn r => BioBam.writeRecord (bw, r)) recs
      val _ = BioBam.finishWriter bw
      val br = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes (getBamBytes ()))
      fun drainBam acc =
        case BioBam.nextRecord br of
          NONE => (BioBam.closeReader br; List.rev acc)
        | SOME x => drainBam (x :: acc)
      val bamRecs = drainBam []

      (* CRAM 3.0 Fast & Normal, CRAM 3.1 Normal & Small *)
      val refSrc = BioCram.IndexedFasta fasta
      val rCfg = BioCram.defaultReadConfig refSrc
      fun runCram (ver, prof) =
        let
          val wCfg : BioCram.write_config = {
            version = ver, profile = prof, reference = refSrc,
            embedReference = false, recordsPerSlice = 100, slicesPerContainer = 1,
            buildCrai = false
          }
          val (bs, _) = writeCram (wCfg, hdr, recs)
          val (gotVer, _, gotRecs) = readAllCram (rCfg, bs)
        in
          (gotVer, gotRecs)
        end
      val (v30f, c30Fast) = runCram (BioCram.Cram3_0, BioCram.ProfileFast)
      val (v30n, c30Norm) = runCram (BioCram.Cram3_0, BioCram.ProfileNormal)
      val (v30s, c30Small) = runCram (BioCram.Cram3_0, BioCram.ProfileSmall)
      val (v31n, c31Norm) = runCram (BioCram.Cram3_1, BioCram.ProfileNormal)
      val (v31s, c31Small) = runCram (BioCram.Cram3_1, BioCram.ProfileSmall)

      (* CRAM 3.1 ProfileSmall with soft-clip, mismatch, and ambiguous 'B' features (CramFqzComp + B features) *)
      val ambigRecs : BioSam.record list = [
        {qname = "r_ambig_1", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "4")),
         mapq = SOME 60, cigar = BioSam.parseCigar "2S10M",
         mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "TTACGTABGTAC"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "!#%&'()*+,-."),
         aux = [("RG", BioSam.AuxString "rg1")]},
        {qname = "r_ambig_2", flag = BioSam.flagReverse, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "12")),
         mapq = SOME 50, cigar = BioSam.parseCigar "1S10M2S",
         mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "GACGTABGTACTT"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIIIIII"),
         aux = [("NM", BioSam.AuxInt (i64 "2"))]}
      ]
      val (bs31Ambig, _) = writeCram ({
        version = BioCram.Cram3_1, profile = BioCram.ProfileSmall, reference = refSrc,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
      }, hdr, ambigRecs)
      val (_, _, got31Ambig) = readAllCram (rCfg, bs31Ambig)

      (* =/X CIGAR input preserves exact bases & ref/query lengths through CRAM *)
      val eqxRec : BioSam.record = {
        qname = "r_eqx",
        flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "4")),
        mapq = SOME 60, cigar = BioSam.parseCigar "4=1X3=",
        mateRefId = NONE, matePos = NONE, tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTCCGT"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIII"),
        aux = []
      }
      val (bs30Eqx, _) = writeCram ({
        version = BioCram.Cram3_0, profile = BioCram.ProfileNormal, reference = refSrc,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
      }, hdr, [eqxRec])
      val (_, _, eqx30) = readAllCram (rCfg, bs30Eqx)
      val (bs31Eqx, _) = writeCram ({
        version = BioCram.Cram3_1, profile = BioCram.ProfileNormal, reference = refSrc,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
      }, hdr, [eqxRec])
      val (_, _, eqx31) = readAllCram (rCfg, bs31Eqx)
      val () = BioFasta.closeIndexed fasta
    in
      check ("CRAM versions match",
             v30f = BioCram.Cram3_0 andalso v30n = BioCram.Cram3_0
             andalso v30s = BioCram.Cram3_0
             andalso v31n = BioCram.Cram3_1 andalso v31s = BioCram.Cram3_1);
      check ("SAM roundtrip matches input", listEq samRecordEq (samRecs, recs));
      check ("BAM matches SAM", listEq samRecordEq (bamRecs, samRecs));
      check (describeDiff ("CRAM 3.0 Fast matches SAM", c30Fast, samRecs), listEq samRecordEq (c30Fast, samRecs));
      check (describeDiff ("CRAM 3.0 Normal matches SAM", c30Norm, samRecs), listEq samRecordEq (c30Norm, samRecs));
      check (describeDiff ("CRAM 3.0 Small matches SAM", c30Small, samRecs), listEq samRecordEq (c30Small, samRecs));
      check (describeDiff ("CRAM 3.1 Normal matches SAM", c31Norm, samRecs), listEq samRecordEq (c31Norm, samRecs));
      check (describeDiff ("CRAM 3.1 Small matches SAM", c31Small, samRecs), listEq samRecordEq (c31Small, samRecs));
      check (describeDiff ("CRAM 3.1 Small soft-clip/mismatch/'B' features roundtrip", got31Ambig, ambigRecs),
             listEq samRecordEq (got31Ambig, ambigRecs));
      check ("CRAM =/X CIGAR preserves exact sequence and canonical 8M CIGAR",
             List.length eqx30 = 1 andalso List.length eqx31 = 1
             andalso BioSeq.toString (valOf (#seq (hd eqx30))) = "ACGTCCGT"
             andalso BioSeq.toString (valOf (#seq (hd eqx31))) = "ACGTCCGT"
             andalso BioSam.formatCigar (#cigar (hd eqx30)) = "8M"
             andalso BioSam.formatCigar (#cigar (hd eqx31)) = "8M")
    end

  (* ---- 2. Reference Modes, Embedded Ref, Multi-Slice & .crai Query ---- *)
  fun testReferenceModesAndCrai () =
    let
      val (fasta, md5_1, md5_2) = openRefFasta (refChr1Str, refChr2Str)
      val hdr = mkHeader (String.size refChr1Str, md5_1, String.size refChr2Str, md5_2)
      val recs : BioSam.record list = [
        {qname = "a1", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "5")),
         mapq = SOME 60, cigar = BioSam.parseCigar "10M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "CGTACGTACG"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"), aux = []},
        {qname = "a2", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "80")),
         mapq = SOME 60, cigar = BioSam.parseCigar "10M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "AAAAGGGGTT"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"), aux = []},
        {qname = "a3", flag = 0w0, refId = SOME 1, pos = SOME (BioCoord.posFromZero (i64 "20")),
         mapq = SOME 50, cigar = BioSam.parseCigar "10M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "TTTTGGGGAA"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "HHHHHHHHHH"), aux = []},
        {qname = "u1", flag = BioSam.flagUnmapped, refId = NONE, pos = NONE,
         mapq = NONE, cigar = [], mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGT"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIII"), aux = []}
      ]

      (* Multi-slice CRAM 3.1 with buildCrai = true *)
      val (cramBytes, craiOpt) = writeCram ({
        version = BioCram.Cram3_1, profile = BioCram.ProfileNormal,
        reference = BioCram.IndexedFasta fasta,
        embedReference = false, recordsPerSlice = 1, slicesPerContainer = 1,
        buildCrai = true
      }, hdr, recs)
      val craiBuilt = valOf craiOpt
      val craiScanned = BioCram.buildCrai BioLimits.defaultLimits (ByteSource.fromBytes cramBytes)

      (* RefResolver mode *)
      val resolver = BioCram.RefResolver (fn (nm, _) =>
        if nm = "chr1" then SOME (BioSeq.fromString BioSeq.Dna refChr1Str)
        else if nm = "chr2" then SOME (BioSeq.fromString BioSeq.Dna refChr2Str)
        else NONE)
      val (_, _, resRecs) = readAllCram (BioCram.defaultReadConfig resolver, cramBytes)

      (* queryRegion via .crai *)
      val cr = BioCram.openReader (BioCram.defaultReadConfig (BioCram.IndexedFasta fasta))
        (ByteSource.fromBytes cramBytes)
      val q1 = BioCram.queryRegion (cr, craiBuilt, mkReg ("chr1", "75", "95"))
      val q2 = BioCram.queryRegion (cr, craiScanned, mkReg ("chr2", "15", "35"))
      val () = BioCram.closeReader cr

      (* Embedded reference written & read back with NoReference! *)
      val (embBytes, _) = writeCram ({
        version = BioCram.Cram3_0, profile = BioCram.ProfileNormal,
        reference = BioCram.IndexedFasta fasta,
        embedReference = true, recordsPerSlice = 2, slicesPerContainer = 2,
        buildCrai = false
      }, hdr, recs)
      val (_, _, embRecs) = readAllCram (BioCram.defaultReadConfig BioCram.NoReference, embBytes)
      val () = BioFasta.closeIndexed fasta
    in
      check ("BioCram RefResolver, embedded reference (NoReference), multi-slice .crai build & queryRegion",
             listEq samRecordEq (resRecs, recs)
             andalso listEq samRecordEq (embRecs, recs)
             andalso Vector.length (#entries craiBuilt) >= 3
             andalso Vector.length (#entries craiScanned) = Vector.length (#entries craiBuilt)
             andalso List.length q1 = 1 andalso #qname (hd q1) = "a2"
             andalso List.length q2 = 1 andalso #qname (hd q2) = "a3")
    end

  (* ---- 3. MD5 Mismatch & Limit/Bomb Checks ---- *)
  fun testErrorsAndLimits () =
    let
      val (fasta, md5_1, md5_2) = openRefFasta (refChr1Str, refChr2Str)
      val hdr = mkHeader (String.size refChr1Str, md5_1, String.size refChr2Str, md5_2)
      val recs : BioSam.record list = [
        {qname = "r1", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "0")),
         mapq = SOME 60, cigar = BioSam.parseCigar "10M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGTAC"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"), aux = []},
        {qname = "r2", flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (i64 "20")),
         mapq = SOME 60, cigar = BioSam.parseCigar "10M", mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGTAC"),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"), aux = []}
      ]
      val (cramBytes, craiOpt) = writeCram ({
        version = BioCram.Cram3_0, profile = BioCram.ProfileNormal,
        reference = BioCram.IndexedFasta fasta,
        embedReference = false, recordsPerSlice = 1, slicesPerContainer = 1,
        buildCrai = true
      }, hdr, recs)
      val craiBytes = BioIndex.encodeCrai (valOf craiOpt)

      (* Mutated chr1 to trigger reference MD5 mismatch *)
      val badChr1 = "TTTT" ^ String.extract (refChr1Str, 4, NONE)
      val (badFasta, _, _) = openRefFasta (badChr1, refChr2Str)

      fun withLimits {sliceRecs, recBytes, hdrBytes, idxBins} : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = recBytes,
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = hdrBytes,
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = sliceRecs,
        maxIndexBins = idxBins,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }

      val (cramSingleSlice, _) = writeCram ({
        version = BioCram.Cram3_0, profile = BioCram.ProfileFast,
        reference = BioCram.IndexedFasta fasta,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1,
        buildCrai = false
      }, hdr, recs)

      val limSlice : BioCram.read_config = {
        reference = BioCram.IndexedFasta fasta, verifySliceMd5 = true,
        mode = BioError.Strict,
        limits = withLimits {
          sliceRecs = SOME 1,
          recBytes = #maxRecordBytes BioLimits.defaultLimits,
          hdrBytes = #maxHeaderBytes BioLimits.defaultLimits,
          idxBins = #maxIndexBins BioLimits.defaultLimits
        }
      }
      val limRec : BioCram.read_config = {
        reference = BioCram.IndexedFasta fasta, verifySliceMd5 = true,
        mode = BioError.Strict,
        limits = withLimits {
          sliceRecs = #maxCramSliceRecords BioLimits.defaultLimits,
          recBytes = SOME (IntInf.fromInt 5),
          hdrBytes = #maxHeaderBytes BioLimits.defaultLimits,
          idxBins = #maxIndexBins BioLimits.defaultLimits
        }
      }
      val limHdr : BioCram.read_config = {
        reference = BioCram.IndexedFasta fasta, verifySliceMd5 = true,
        mode = BioError.Strict,
        limits = withLimits {
          sliceRecs = #maxCramSliceRecords BioLimits.defaultLimits,
          recBytes = #maxRecordBytes BioLimits.defaultLimits,
          hdrBytes = SOME (IntInf.fromInt 10),
          idxBins = #maxIndexBins BioLimits.defaultLimits
        }
      }
      val limBins = withLimits {
        sliceRecs = #maxCramSliceRecords BioLimits.defaultLimits,
        recBytes = #maxRecordBytes BioLimits.defaultLimits,
        hdrBytes = #maxHeaderBytes BioLimits.defaultLimits,
        idxBins = SOME 1
      }
    in
      Expect.raises ("BioCram rejects slice reference MD5 mismatch",
        fn e => isBioErrorKind BioError.ReferenceMismatch e orelse isBioErrorKind BioError.Checksum e,
        fn () => readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta badFasta), cramSingleSlice));
      Expect.raises ("BioCram enforces maxCramSliceRecords",
        isBioErrorKind BioError.LimitExceeded,
        fn () => readAllCram (limSlice, cramSingleSlice));
      Expect.raises ("BioCram enforces maxRecordBytes",
        isBioErrorKind BioError.LimitExceeded,
        fn () => readAllCram (limRec, cramSingleSlice));
      Expect.raises ("BioCram enforces maxHeaderBytes",
        isBioErrorKind BioError.LimitExceeded,
        fn () => readAllCram (limHdr, cramSingleSlice));
      Expect.raises ("BioCram.buildCrai enforces maxIndexBins",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioCram.buildCrai limBins (ByteSource.fromBytes cramBytes));
      Expect.raises ("BioIndex.decodeCrai enforces maxIndexBins",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioIndex.decodeCrai limBins craiBytes);
      Expect.raises ("BioCram rejects truncated CRAM payload",
        isBioError,
        fn () => readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta fasta),
                              Word8VectorSlice.vector (Word8VectorSlice.slice (cramBytes, 0, SOME 40))));
      BioFasta.closeIndexed fasta;
      BioFasta.closeIndexed badFasta
    end

  (* ---- 4. QuickCheck Random BioSam.record Streams Through CRAM 3.0 & 3.1 ---- *)
  fun propCramRandomRoundtrip () =
    let
      val (fasta, md5_1, md5_2) = openRefFasta (refChr1Str, refChr2Str)
      val hdr = mkHeader (String.size refChr1Str, md5_1, String.size refChr2Str, md5_2)

      val genBase : char Gen.gen = Gen.elements (Vector.fromList [#"A", #"C", #"G", #"T"])
      val genQualChar : char Gen.gen =
        Gen.map (fn q => Char.chr (q + 33)) (Gen.intRange (2, 41))

      val genRec : BioSam.record Gen.gen =
        Gen.bind (Gen.intRange (0, 2)) (fn kind =>
          Gen.bind (Gen.intRange (10, 24)) (fn len =>
            Gen.bind (Gen.intRange (0, 120)) (fn pos0 =>
              Gen.bind (Gen.pair (Gen.bool, Gen.pair (Gen.bool, Gen.intRange (0, 60))))
                (fn (isRev, (hasQual, mapq)) =>
                  Gen.map2 (fn (bases, qchars) =>
                    let
                      val seq = BioSeq.fromString BioSeq.Dna (String.implode bases)
                      val qual =
                        if hasQual then SOME (BioSeq.qualFromString BioSeq.Phred33 (String.implode qchars))
                        else NONE
                      val baseFlag = if isRev then BioSam.flagReverse else 0w0
                    in
                      if kind = 2 then
                        {qname = "rand_" ^ Int.toString pos0,
                         flag = BioSam.flagUnmapped,
                         refId = NONE, pos = NONE, mapq = NONE, cigar = [],
                         mateRefId = NONE, matePos = NONE, tlen = i64 "0",
                         seq = SOME seq, qual = qual,
                         aux = [("RG", BioSam.AuxString "rg1")]}
                      else
                        let
                          val cig =
                            if len >= 12 then [BioSam.Match 4, BioSam.Ins 1, BioSam.Match (len - 5)]
                            else [BioSam.Match len]
                        in
                          {qname = "rand_" ^ Int.toString kind ^ "_" ^ Int.toString pos0,
                           flag = baseFlag,
                           refId = SOME kind,
                           pos = SOME (BioCoord.posFromZero (Int64.fromInt pos0)),
                           mapq = SOME mapq,
                           cigar = cig,
                           mateRefId = NONE, matePos = NONE, tlen = i64 "0",
                           seq = SOME seq, qual = qual,
                           aux = [("RG", BioSam.AuxString "rg1"),
                                  ("NM", BioSam.AuxInt (Int64.fromInt (pos0 mod 5)))]}
                        end
                    end)
                    (Gen.listOf (Gen.return len) genBase,
                     Gen.listOf (Gen.return len) genQualChar)))))

      val genStream = Gen.listOf (Gen.intRange (0, 6)) genRec

      fun sortRecs (xs : BioSam.record list) : BioSam.record list =
        let
          fun cmpOptInt (NONE, NONE) = EQUAL
            | cmpOptInt (NONE, SOME _) = GREATER
            | cmpOptInt (SOME _, NONE) = LESS
            | cmpOptInt (SOME a, SOME b) = Int.compare (a, b)
          fun cmpOptPos (NONE, NONE) = EQUAL
            | cmpOptPos (NONE, SOME _) = GREATER
            | cmpOptPos (SOME _, NONE) = LESS
            | cmpOptPos (SOME a, SOME b) = Int64.compare (BioCoord.posToZero a, BioCoord.posToZero b)
        in
          ListSort.sort (fn (r1, r2) =>
            case cmpOptInt (#refId r1, #refId r2) of
              EQUAL => cmpOptPos (#pos r1, #pos r2)
            | ord => ord) xs
        end
    in
      Prop.forAllGen
        (genStream, fn rs => "n=" ^ Int.toString (List.length rs))
        (fn rawRecs =>
          let
            val recs = sortRecs rawRecs
            val refSrc = BioCram.IndexedFasta fasta
            val rCfg = BioCram.defaultReadConfig refSrc
            val (b30, _) = writeCram ({
              version = BioCram.Cram3_0, profile = BioCram.ProfileNormal,
              reference = refSrc, embedReference = false,
              recordsPerSlice = 3, slicesPerContainer = 1, buildCrai = false
            }, hdr, recs)
            val (b31, _) = writeCram ({
              version = BioCram.Cram3_1, profile = BioCram.ProfileNormal,
              reference = refSrc, embedReference = false,
              recordsPerSlice = 3, slicesPerContainer = 1, buildCrai = false
            }, hdr, recs)
            val (_, _, got30) = readAllCram (rCfg, b30)
            val (_, _, got31) = readAllCram (rCfg, b31)
          in
            Prop.holds (listEq samRecordEq (got30, recs) andalso listEq samRecordEq (got31, recs))
          end)
    end

  val tests =
    Test.describe "bio/cram"
      [Test.it "SAM-BAM-CRAM-3.0-and-3.1-roundtrip" testSamBamCramRoundtrip,
       Test.it "reference-modes-embedded-and-crai" testReferenceModesAndCrai,
       Test.it "md5-mismatch-and-limit-bombs" testErrorsAndLimits,
       Test.property "random-streams-cram-3.0-and-3.1-roundtrip" propCramRandomRoundtrip]
end

structure BioCramMain = Main (struct val name = "bio/cram" val tests = BioCramTests.tests end)
val () = BioCramMain.main ()
