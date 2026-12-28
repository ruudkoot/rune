(* libraries: test/unit test/property random collections binary checksum compress io bio bio/io *)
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

  (* ---- 5. Slice B Audit Regressions (FQZComp, Codecs, Features, Aux, CRAI) ---- *)
  fun testCramAuditRegressions () =
    let
      (* Helper: ITF8 writer for crafting exact CRAM containers/blocks *)
      fun pushItf8 (buf : ByteBuf.t, x : int) : unit =
        let
          val u : Word32.word =
            if x >= 0 then Word32.fromInt x
            else Word32.- (0w0 : Word32.word, Word32.fromInt (~x))
          fun pb w = ByteBuf.pushIntByte (buf, Word32.toInt (Word32.andb (w, 0wxff : Word32.word)))
        in
          if Word32.< (u, 0wx80 : Word32.word) then pb u
          else if Word32.< (u, 0wx4000 : Word32.word) then
            (pb (Word32.orb (0wx80 : Word32.word, Word32.>> (u, 0w8))); pb u)
          else if Word32.< (u, 0wx200000 : Word32.word) then
            (pb (Word32.orb (0wxc0 : Word32.word, Word32.>> (u, 0w16)));
             pb (Word32.>> (u, 0w8)); pb u)
          else if Word32.< (u, 0wx10000000 : Word32.word) then
            (pb (Word32.orb (0wxe0 : Word32.word, Word32.>> (u, 0w24)));
             pb (Word32.>> (u, 0w16)); pb (Word32.>> (u, 0w8)); pb u)
          else
            (pb (Word32.orb (0wxf0 : Word32.word, Word32.>> (u, 0w28)));
             pb (Word32.>> (u, 0w20)); pb (Word32.>> (u, 0w12));
             pb (Word32.>> (u, 0w4)); pb (Word32.andb (u, 0wx0f : Word32.word)))
        end

      fun mkBlock (meth : int, ctype : int, cid : int, usize : int, payload : Word8Vector.vector) : Word8Vector.vector =
        let
          val b = ByteBuf.new (16 + Word8Vector.length payload)
          val () = ByteBuf.pushIntByte (b, meth)
          val () = ByteBuf.pushIntByte (b, ctype)
          val () = pushItf8 (b, cid)
          val () = pushItf8 (b, Word8Vector.length payload)
          val () = pushItf8 (b, usize)
          val () = ByteBuf.pushBytes (b, payload)
          val crc = Crc32.compute (ByteBuf.toVector b)
        in
          ByteBuf.pushU32LE (b, crc);
          ByteBuf.toVector b
        end

      fun mkCont (refId : int, aStart : int, aSpan : int, nRec : int, nBlks : int, lands : int list, body : Word8Vector.vector) : Word8Vector.vector =
        let
          val h = ByteBuf.new 64
          val () = ByteBuf.pushU32LE (h, Word32.fromInt (Word8Vector.length body))
          val () = pushItf8 (h, refId)
          val () = pushItf8 (h, aStart)
          val () = pushItf8 (h, aSpan)
          val () = pushItf8 (h, nRec)
          val () = ByteBuf.pushByte (h, 0w0) (* recCounter LTF8 = 0 *)
          val () = ByteBuf.pushByte (h, 0w0) (* bases LTF8 = 0 *)
          val () = pushItf8 (h, nBlks)
          val () = pushItf8 (h, List.length lands)
          val () = List.app (fn l => pushItf8 (h, l)) lands
          val crc = Crc32.compute (ByteBuf.toVector h)
        in
          ByteBuf.pushU32LE (h, crc);
          ByteBuf.pushBytes (h, body);
          ByteBuf.toVector h
        end

      val eofCont = Word8Vector.fromList [
        0wx0f, 0wx00, 0wx00, 0wx00,
        0wxff, 0wxff, 0wxff, 0wxff, 0wx0f,
        0wxe0, 0wx45, 0wx4f, 0wx46,
        0wx00, 0wx00, 0wx00, 0wx00, 0wx01, 0wx00,
        0wx05, 0wxbd, 0wxd9, 0wx4f,
        0wx00, 0wx01, 0wx00, 0wx06, 0wx06, 0wx01, 0wx00, 0wx01, 0wx00, 0wx01, 0wx00,
        0wxee, 0wx63, 0wx01, 0wx4b
      ]

      fun mkCramFile (samHdrText : string, dataCont : Word8Vector.vector) : Word8Vector.vector =
        let
          val out = ByteBuf.new (128 + Word8Vector.length dataCont)
          val () = ByteBuf.pushString (out, "CRAM")
          val () = ByteBuf.pushIntByte (out, 3)
          val () = ByteBuf.pushIntByte (out, 1)
          val () = ByteBuf.pushZeros (out, 20)
          val samBytes = Byte.stringToBytes samHdrText
          val hb = ByteBuf.new (4 + Word8Vector.length samBytes)
          val () = ByteBuf.pushU32LE (hb, Word32.fromInt (Word8Vector.length samBytes))
          val () = ByteBuf.pushBytes (hb, samBytes)
          val hRaw = ByteBuf.toVector hb
          val hBlk = mkBlock (0, 0, 0, Word8Vector.length hRaw, hRaw)
          val hCont = mkCont (0, 0, 0, 0, 1, [0], hBlk)
        in
          ByteBuf.pushBytes (out, hCont);
          ByteBuf.pushBytes (out, dataCont);
          ByteBuf.pushBytes (out, eofCont);
          ByteBuf.toVector out
        end

      fun mkSimpleCompHdr (dsEntries : (string * int * Word8Vector.vector) list,
                           tdBytes : Word8Vector.vector,
                           teEntries : (int * int * Word8Vector.vector) list) : Word8Vector.vector =
        let
          val pm = ByteBuf.new 64
          val () = pushItf8 (pm, 5)
          val () = (ByteBuf.pushString (pm, "RN"); ByteBuf.pushByte (pm, 0w1))
          val () = (ByteBuf.pushString (pm, "AP"); ByteBuf.pushByte (pm, 0w1))
          val () = (ByteBuf.pushString (pm, "RR"); ByteBuf.pushByte (pm, 0w1))
          val () = (ByteBuf.pushString (pm, "SM"); ByteBuf.pushBytes (pm, Word8Vector.tabulate (5, fn _ => 0wx1b)))
          val () = (ByteBuf.pushString (pm, "TD"); pushItf8 (pm, Word8Vector.length tdBytes); ByteBuf.pushBytes (pm, tdBytes))
          val pmVec = ByteBuf.toVector pm

          val ds = ByteBuf.new 128
          val () = pushItf8 (ds, List.length dsEntries)
          val () = List.app (fn (k, cod, args) =>
            (ByteBuf.pushString (ds, k);
             pushItf8 (ds, cod);
             pushItf8 (ds, Word8Vector.length args);
             ByteBuf.pushBytes (ds, args))) dsEntries
          val dsVec = ByteBuf.toVector ds

          val te = ByteBuf.new 64
          val () = pushItf8 (te, List.length teEntries)
          val () = List.app (fn (tk, cod, args) =>
            (pushItf8 (te, tk);
             pushItf8 (te, cod);
             pushItf8 (te, Word8Vector.length args);
             ByteBuf.pushBytes (te, args))) teEntries
          val teVec = ByteBuf.toVector te

          val ch = ByteBuf.new (Word8Vector.length pmVec + Word8Vector.length dsVec + Word8Vector.length teVec + 16)
        in
          pushItf8 (ch, Word8Vector.length pmVec); ByteBuf.pushBytes (ch, pmVec);
          pushItf8 (ch, Word8Vector.length dsVec); ByteBuf.pushBytes (ch, dsVec);
          pushItf8 (ch, Word8Vector.length teVec); ByteBuf.pushBytes (ch, teVec);
          ByteBuf.toVector ch
        end

      fun extArg cid =
        let val b = ByteBuf.new 4 in pushItf8 (b, cid); ByteBuf.toVector b end

      fun stopArg (stopB, cid) =
        let val b = ByteBuf.new 5 in ByteBuf.pushIntByte (b, stopB); pushItf8 (b, cid); ByteBuf.toVector b end

      fun mkSliceHdr (refId, aStart, aSpan, nRec, cids : int list) : Word8Vector.vector =
        let
          val b = ByteBuf.new 64
        in
          pushItf8 (b, refId);
          pushItf8 (b, aStart);
          pushItf8 (b, aSpan);
          pushItf8 (b, nRec);
          ByteBuf.pushByte (b, 0w0); (* recCounter *)
          pushItf8 (b, 1 + List.length cids); (* nBlocks = core + exts *)
          pushItf8 (b, List.length cids);
          List.app (fn c => pushItf8 (b, c)) cids;
          pushItf8 (b, ~1); (* refBaseId = -1 *)
          ByteBuf.pushZeros (b, 16); (* zero MD5 *)
          ByteBuf.toVector b
        end

      fun mkDataCont (refId, aStart, aSpan, nRec, chRaw, shRaw, coreRaw, exts : (int * int * int * Word8Vector.vector) list) =
        let
          val chBlk = mkBlock (0, 1, 0, Word8Vector.length chRaw, chRaw)
          val shBlk = mkBlock (0, 2, 0, Word8Vector.length shRaw, shRaw)
          val coreBlk = mkBlock (0, 5, 0, Word8Vector.length coreRaw, coreRaw)
          val extBlks = List.map (fn (m, cid, u, p) => mkBlock (m, 4, cid, u, p)) exts
          val body = ByteBuf.new 512
          val () = ByteBuf.pushBytes (body, chBlk)
          val () = ByteBuf.pushBytes (body, shBlk)
          val () = ByteBuf.pushBytes (body, coreBlk)
          val () = List.app (fn eb => ByteBuf.pushBytes (body, eb)) extBlks
          val bodyVec = ByteBuf.toVector body
        in
          mkCont (refId, aStart, aSpan, nRec, 3 + List.length extBlks, [Word8Vector.length chBlk], bodyVec)
        end

      val stdSamHdr = "@HD\tVN:1.6\tSO:coordinate\n@SQ\tSN:chr1\tLN:800\n"
      val ref800 = String.concat (List.tabulate (200, fn _ => "ACGT"))
      val (fa800, md5_800, _) = openRefFasta (ref800, refChr2Str)
      val hdr800 = mkHeader (800, md5_800, String.size refChr2Str, BioFasta.seqMd5 (BioSeq.fromString BioSeq.Dna refChr2Str))

      (* 5a. Long reads (>= 420 bp) through CRAM 3.1 ProfileSmall (FQZComp 255-continuation ptab) *)
      val qPat = "!5IJ"
      val long420Recs : BioSam.record list = List.tabulate (4, fn i =>
        let
          val qStr = String.implode (List.tabulate (420, fn j => String.sub (qPat, (i + j) mod 4)))
          val flag = if i mod 2 = 1 then BioSam.flagReverse else 0w0
        in
          {qname = "long420_" ^ Int.toString i,
           flag = flag,
           refId = SOME 0,
           pos = SOME (BioCoord.posFromZero (Int64.fromInt (i * 4))),
           mapq = SOME 60,
           cigar = [BioSam.Match 420],
           mateRefId = NONE, matePos = NONE, tlen = i64 "0",
           seq = SOME (BioSeq.fromString BioSeq.Dna (String.substring (ref800, i * 4, 420))),
           qual = SOME (BioSeq.qualFromString BioSeq.Phred33 qStr),
           aux = []}
        end)
      val (cram420, _) = writeCram ({
        version = BioCram.Cram3_1, profile = BioCram.ProfileSmall,
        reference = BioCram.IndexedFasta fa800,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
      }, hdr800, long420Recs)
      val (_, _, got420) = readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800), cram420)

      (* 5b. Live samtools CRAM 3.1 FQZComp v5 KAT (62-byte block -> 40 reads x 400bp = 16000 quals,
             exercises HAVE_STAB max_sel=3 -> numSel=4, HAVE_QMAP, and 255-continuation stab & ptab!) *)
      val samtoolsFqzKat = Word8Vector.fromList [
        0wxfd, 0wx00, 0wx05, 0wx06, 0wx03, 0wxff, 0wx01, 0wx00, 0wx00, 0wx7e, 0wx04, 0wx22,
        0wx0d, 0wxaf, 0wx00, 0wx14, 0wx28, 0wx29, 0wx20, 0wx20, 0wx01, 0wxff, 0wxff, 0wx01,
        0wxa3, 0wx02, 0wx06, 0wx0a, 0wxee, 0wx00, 0wxe4, 0wx00, 0wx3f, 0wx6c, 0wxff, 0wxf9,
        0wx6f, 0wxa4, 0wx44, 0wxe6, 0wxb7, 0wx03, 0wx89, 0wx30, 0wx81, 0wx2f, 0wx38, 0wx6d,
        0wx0a, 0wx5c, 0wx6b, 0wxe4, 0wx08, 0wx04, 0wx01, 0wxc0, 0wx10, 0wxf7, 0wx64, 0wxaf,
        0wx9d, 0wx25
      ]
      val katCh = mkSimpleCompHdr (
        [("BF", 1, extArg 15), ("CF", 1, extArg 16), ("RL", 1, extArg 19), ("AP", 1, extArg 17),
         ("RG", 1, extArg 24), ("RN", 5, stopArg (0, 11)), ("TL", 1, extArg 25),
         ("FN", 1, extArg 26), ("MQ", 1, extArg 30), ("QS", 1, extArg 12)],
        Word8Vector.fromList [0w0], [])
      fun repItf8 (n, x) =
        let val b = ByteBuf.new (n * 2)
            fun go i = if i >= n then () else (pushItf8 (b, x); go (i + 1))
        in go 0; ByteBuf.toVector b
        end
      val katAp =
        let val b = ByteBuf.new 40
            val () = pushItf8 (b, 0)
            fun go i = if i >= 39 then () else (pushItf8 (b, 1); go (i + 1))
        in go 0; ByteBuf.toVector b
        end
      val katRn =
        let val b = ByteBuf.new 200
            fun go i =
              if i >= 40 then ()
              else (ByteBuf.pushString (b, "r" ^ Int.toString i); ByteBuf.pushByte (b, 0w0); go (i + 1))
        in go 0; ByteBuf.toVector b
        end
      val katSh = mkSliceHdr (0, 1, 439, 40, [15, 16, 17, 19, 24, 11, 25, 26, 30, 12])
      val katCont = mkDataCont (0, 1, 439, 40, katCh, katSh, Word8Vector.fromList [],
        [(0, 15, 40, repItf8 (40, 0)),
         (0, 16, 40, repItf8 (40, 1)),
         (0, 17, Word8Vector.length katAp, katAp),
         (0, 19, 80, repItf8 (40, 400)),
         (0, 24, 200, repItf8 (40, ~1)),
         (0, 11, Word8Vector.length katRn, katRn),
         (0, 25, 40, repItf8 (40, 0)),
         (0, 26, 40, repItf8 (40, 0)),
         (0, 30, 40, repItf8 (40, 60)),
         (7, 12, 16000, samtoolsFqzKat)])
      val katCram = mkCramFile (stdSamHdr, katCont)
      val (_, _, katRecs) = readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800), katCram)
      val katQVals = Vector.fromList [0w0 : Word8.word, 0w20, 0w40, 0w41]
      val katOk =
        List.length katRecs = 40
        andalso let
          fun checkRecs (_, []) = true
            | checkRecs (i, (r : BioSam.record) :: rest) =
                (case #qual r of
                   NONE => false
                 | SOME q =>
                     let
                       val ph = BioSeq.qualToPhred q
                       fun checkJ j =
                         j >= 400 orelse
                         (Word8Vector.sub (ph, j) = Vector.sub (katQVals, (i + j) mod 4)
                          andalso checkJ (j + 1))
                     in
                       Word8Vector.length ph = 400 andalso checkJ 0
                     end)
                andalso checkRecs (i + 1, rest)
        in
          checkRecs (0, katRecs)
        end

      (* 5c. Unmapped placed read preserves pos across CRAM 3.0 & CRAM 3.1, plus pointZero queryRegion *)
      val placedUnmapped : BioSam.record = {
        qname = "placed_unmapped",
        flag = Word16.orb (BioSam.flagPaired, BioSam.flagUnmapped),
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "42")),
        mapq = NONE, cigar = [],
        mateRefId = SOME 0, matePos = SOME (BioCoord.posFromZero (i64 "42")),
        tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACGTACGT"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIII"),
        aux = []
      }
      val mappedAt42 : BioSam.record = {
        qname = "mapped_mate",
        flag = Word16.orb (BioSam.flagPaired, BioSam.flagMateUnmapped),
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (i64 "42")),
        mapq = SOME 60, cigar = [BioSam.Match 10],
        mateRefId = SOME 0, matePos = SOME (BioCoord.posFromZero (i64 "42")),
        tlen = i64 "0",
        seq = SOME (BioSeq.fromString BioSeq.Dna (String.substring (ref800, 42, 10))),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIII"),
        aux = []
      }
      val (placed30, craiPlacedOpt) = writeCram ({
        version = BioCram.Cram3_0, profile = BioCram.ProfileNormal,
        reference = BioCram.IndexedFasta fa800,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = true
      }, hdr800, [mappedAt42, placedUnmapped])
      val (_, _, gotPlaced30) = readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800), placed30)
      val (placed31, _) = writeCram ({
        version = BioCram.Cram3_1, profile = BioCram.ProfileNormal,
        reference = BioCram.IndexedFasta fa800,
        embedReference = false, recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
      }, hdr800, [mappedAt42, placedUnmapped])
      val (_, _, gotPlaced31) = readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800), placed31)

      val crPt = BioCram.openReader (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800)) (ByteSource.fromBytes placed30)
      val ptHits = BioCram.queryRegion (crPt, valOf craiPlacedOpt,
        BioCoord.makeRegion {chrom = "chr1", span = BioCoord.pointZero (i64 "42"), strand = BioCoord.Plus})
      val () = BioCram.closeReader crPt

      (* 5d. Large slice (120 records) exercising O(1) sliceBufLen, IntMap/StringMap, and writer validation *)
      val batch120 : BioSam.record list = List.tabulate (120, fn i =>
        {qname = "batch_" ^ Int.toString i,
         flag = 0w0, refId = SOME 0, pos = SOME (BioCoord.posFromZero (Int64.fromInt i)),
         mapq = SOME 60, cigar = [BioSam.Match 8],
         mateRefId = NONE, matePos = NONE, tlen = i64 "0",
         seq = SOME (BioSeq.fromString BioSeq.Dna (String.substring (ref800, i, 8))),
         qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIIIIIII"),
         aux = [("RG", BioSam.AuxString "rg1"), ("NM", BioSam.AuxInt (Int64.fromInt (i mod 3)))]})
      val (cram120, _) = writeCram ({
        version = BioCram.Cram3_1, profile = BioCram.ProfileFast,
        reference = BioCram.IndexedFasta fa800,
        embedReference = false, recordsPerSlice = 120, slicesPerContainer = 1, buildCrai = false
      }, hdr800, batch120)
      val (_, _, got120) = readAllCram (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800), cram120)

      val () = Expect.raises ("BioCram writer rejects out-of-range ArrI8",
        isBioErrorKind BioError.InvalidArgument,
        fn () => writeCram ({
          version = BioCram.Cram3_0, profile = BioCram.ProfileFast,
          reference = BioCram.NoReference, embedReference = false,
          recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
        }, hdr800, [{
          qname = "r1", flag = BioSam.flagUnmapped, refId = NONE, pos = NONE,
          mapq = NONE, cigar = [], mateRefId = NONE, matePos = NONE, tlen = i64 "0",
          seq = NONE, qual = NONE,
          aux = [("XA", BioSam.AuxArray (BioSam.ArrI8 (Vector.fromList [200])))]
        }]))
      val () = Expect.raises ("BioCram writer rejects embedded NUL in qname",
        isBioErrorKind BioError.InvalidArgument,
        fn () => writeCram ({
          version = BioCram.Cram3_0, profile = BioCram.ProfileFast,
          reference = BioCram.NoReference, embedReference = false,
          recordsPerSlice = 10, slicesPerContainer = 1, buildCrai = false
        }, hdr800, [{
          qname = "bad\000name", flag = BioSam.flagUnmapped, refId = NONE, pos = NONE,
          mapq = NONE, cigar = [], mateRefId = NONE, matePos = NONE, tlen = i64 "0",
          seq = NONE, qual = NONE, aux = []
        }]))

      (* 5e. Crafted malformed codec payloads fed through CRAM external block cid=99 *)
      fun mkCodecBombCram (meth : int, usize : int, payload : Word8Vector.vector) : Word8Vector.vector =
        let
          val ch = mkSimpleCompHdr ([("BF", 1, extArg 15)], Word8Vector.fromList [0w0], [])
          val sh = mkSliceHdr (~1, 0, 0, 1, [99])
          val cont = mkDataCont (~1, 0, 0, 1, ch, sh, Word8Vector.fromList [], [(meth, 99, usize, payload)])
        in
          mkCramFile (stdSamHdr, cont)
        end

      fun runBomb (cfg, cramBs) =
        readAllCram (cfg, cramBs)

      val noRefCfg = BioCram.defaultReadConfig BioCram.NoReference

      (* rANS 4x8: bad freq sum (<> 4096), duplicate symbol, zero initial state *)
      val rans4BadSum = Word8Vector.fromList (
        [0w0, 0w19, 0w0, 0w0, 0w0, 0w4, 0w0, 0w0, 0w0, 0w65, 0w100, 0w0] @
        List.tabulate (16, fn i => if i mod 4 = 2 then 0wx80 else 0w0))
      val rans4DupSym = Word8Vector.fromList [
        0w0, 0w6, 0w0, 0w0, 0w0, 0w4, 0w0, 0w0, 0w0, 0w65, 0w100, 0w65, 0w100, 0w0, 0w0
      ]
      val rans4ZeroState = Word8Vector.fromList (
        [0w0, 0w20, 0w0, 0w0, 0w0, 0w4, 0w0, 0w0, 0w0, 0w65, 0wx90, 0w0, 0w0] @
        List.tabulate (16, fn _ => 0w0))

      (* rANS Nx16: duplicate symbol, invalid PACK nSym=0, nested STRIPE depth>8, zero state *)
      val rans16DupSym = Word8Vector.fromList [0w0, 0w4, 0w65, 0w65, 0w0]
      val rans16BadPack = Word8Vector.fromList [0w128, 0w4, 0w0]
      val rans16ZeroState = Word8Vector.fromList ([0w0, 0w4, 0w65, 0w0, 0w1] @ List.tabulate (16, fn _ => 0w0))
      fun nestStripe (0, inner) = inner
        | nestStripe (d, inner) =
            let
              val b = ByteBuf.new (8 + Word8Vector.length inner)
              val () = ByteBuf.pushIntByte (b, 8) (* flagStripe *)
              val () = ByteBuf.pushIntByte (b, 4) (* outSz = 4 *)
              val () = ByteBuf.pushIntByte (b, 1) (* nStripes = 1 *)
              val () = ByteBuf.pushIntByte (b, Word8Vector.length inner)
              val () = ByteBuf.pushBytes (b, inner)
            in
              nestStripe (d - 1, ByteBuf.toVector b)
            end
      val deepStripeBomb = nestStripe (10, Word8Vector.fromList [0w32, 0w4, 0w65, 0w66, 0w67, 0w68])

      (* Arith: empty range coder, invalid PACK nSym=0, nested STRIPE depth>8 *)
      val arithEmptyRc = Word8Vector.fromList [0w0, 0w4, 0w4]
      val arithBadPack = Word8Vector.fromList [0w128, 0w4, 0w0]

      (* FQZComp: zero fixed-length record bomb (would infinite-loop without guard) *)
      val fqzZeroLenBomb = Word8Vector.fromList [
        0w100, 0w5, 0w0, 0w0, 0w0, 0w4, 0w1, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0
      ]

      (* Tok3: missing newColFlag (curCol = ~1), and token-grid OOM bomb *)
      val tok3BadCol = Word8Vector.fromList [
        0w4, 0w0, 0w0, 0w0, 0w1, 0w0, 0w0, 0w0, 0w0, 0w0
      ]
      val tok3GridBomb =
        let
          val b = ByteBuf.new 128
          val () = ByteBuf.pushU32LE (b, Word32.fromInt 60000)
          val () = ByteBuf.pushU32LE (b, Word32.fromInt 50000)
          val () = ByteBuf.pushByte (b, 0w0) (* useArith = false *)
          fun pushEmptyCols 0 = ()
            | pushEmptyCols k =
                (ByteBuf.pushIntByte (b, 128); (* newColFlag | tokType *)
                 ByteBuf.pushIntByte (b, 2);   (* slen = 2 *)
                 ByteBuf.pushIntByte (b, 32);  (* rANS16 CAT *)
                 ByteBuf.pushIntByte (b, 0);   (* outSz = 0 *)
                 pushEmptyCols (k - 1))
        in
          pushEmptyCols 15;
          ByteBuf.toVector b
        end
      val tight64kCfg : BioCram.read_config = {
        reference = BioCram.NoReference, verifySliceMd5 = false, mode = BioError.Strict,
        limits = {
          maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
          maxRecordBytes = SOME (IntInf.fromInt 65536),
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
      }

      (* CRAM Huffman empty alphabet and over-subscribed tree *)
      val huffEmptyCh = mkSimpleCompHdr ([("BF", 3, Word8Vector.fromList [0w0, 0w0])], Word8Vector.fromList [0w0], [])
      val huffOverCh = mkSimpleCompHdr (
        [("BF", 3, Word8Vector.fromList [0w3, 0w0, 0w1, 0w2, 0w3, 0w1, 0w1, 0w1])],
        Word8Vector.fromList [0w0], [])
      val dummySh = mkSliceHdr (~1, 0, 0, 1, [])
      val huffEmptyCram = mkCramFile (stdSamHdr, mkDataCont (~1, 0, 0, 1, huffEmptyCh, dummySh, Word8Vector.fromList [], []))
      val huffOverCram = mkCramFile (stdSamHdr, mkDataCont (~1, 0, 0, 1, huffOverCh, dummySh, Word8Vector.fromList [], []))

      (* CRAM B: aux array count OOM bomb (cnt = 500,000,000 in 9-byte payload) *)
      val tkXaB = Char.ord #"X" * 65536 + Char.ord #"A" * 256 + Char.ord #"B"
      val tagArgXaB =
        let
          val a = ByteBuf.new 16
          val ea = extArg tkXaB
          val () = pushItf8 (a, 1) (* lenCod = EXTERNAL *)
          val () = pushItf8 (a, Word8Vector.length ea)
          val () = ByteBuf.pushBytes (a, ea)
          val () = pushItf8 (a, 1) (* valCod = EXTERNAL *)
          val () = pushItf8 (a, Word8Vector.length ea)
          val () = ByteBuf.pushBytes (a, ea)
        in
          ByteBuf.toVector a
        end
      val bombAuxCh = mkSimpleCompHdr (
        [("BF", 1, extArg 15), ("CF", 1, extArg 16), ("RL", 1, extArg 19), ("AP", 1, extArg 17),
         ("RG", 1, extArg 24), ("RN", 5, stopArg (0, 11)), ("TL", 1, extArg 25)],
        Byte.stringToBytes "XAB\000",
        [(tkXaB, 4, tagArgXaB)])
      val bombAuxPayload = Word8Vector.fromList [
        0w9, (* ITF8 length = 9 *)
        Word8.fromInt (Char.ord #"i"),
        0wx00, 0wx65, 0wxcd, 0wx1d, (* cnt = 500,000,000 *)
        0w0, 0w0, 0w0, 0w0
      ]
      val bombAuxSh = mkSliceHdr (~1, 0, 0, 1, [15, 16, 17, 19, 24, 11, 25, tkXaB])
      val bombAuxCram = mkCramFile (stdSamHdr, mkDataCont (~1, 0, 0, 1, bombAuxCh, bombAuxSh, Word8Vector.fromList [],
        [(0, 15, 1, Word8Vector.fromList [0w4]), (* flagUnmapped *)
         (0, 16, 1, Word8Vector.fromList [0w8]), (* noSeq *)
         (0, 17, 1, Word8Vector.fromList [0w0]),
         (0, 19, 1, Word8Vector.fromList [0w0]),
         (0, 24, 5, repItf8 (1, ~1)),
         (0, 11, 2, Byte.stringToBytes "r\000"),
         (0, 25, 1, Word8Vector.fromList [0w0]),
         (0, tkXaB, Word8Vector.length bombAuxPayload, bombAuxPayload)]))

      (* CRAM fpDelta = 1,000,000,000 CPU DoS on 10bp mapped read *)
      val fpBombCh = mkSimpleCompHdr (
        [("BF", 1, extArg 15), ("CF", 1, extArg 16), ("RL", 1, extArg 19), ("AP", 1, extArg 17),
         ("RG", 1, extArg 24), ("RN", 5, stopArg (0, 11)), ("TL", 1, extArg 25),
         ("FN", 1, extArg 26), ("FC", 1, extArg 27), ("FP", 1, extArg 28),
         ("DL", 1, extArg 29), ("MQ", 1, extArg 30)],
        Word8Vector.fromList [0w0], [])
      val fpBig = repItf8 (1, 1000000000)
      val fpBombSh = mkSliceHdr (0, 1, 10, 1, [15, 16, 17, 19, 24, 11, 25, 26, 27, 28, 29, 30])
      val fpBombCram = mkCramFile (stdSamHdr, mkDataCont (0, 1, 10, 1, fpBombCh, fpBombSh, Word8Vector.fromList [],
        [(0, 15, 1, Word8Vector.fromList [0w0]),
         (0, 16, 1, Word8Vector.fromList [0w0]),
         (0, 17, 1, Word8Vector.fromList [0w0]),
         (0, 19, 1, Word8Vector.fromList [0w10]),
         (0, 24, 5, repItf8 (1, ~1)),
         (0, 11, 2, Byte.stringToBytes "r\000"),
         (0, 25, 1, Word8Vector.fromList [0w0]),
         (0, 26, 1, Word8Vector.fromList [0w1]),
         (0, 27, 1, Word8Vector.fromList [Word8.fromInt (Char.ord #"D")]),
         (0, 28, Word8Vector.length fpBig, fpBig),
         (0, 29, 1, Word8Vector.fromList [0w1]),
         (0, 30, 1, Word8Vector.fromList [0w60])]))

      (* buildCrai tight maxHeaderBytes & negative csize *)
      val tightHdrLim : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = SOME (IntInf.fromInt 10),
        maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
      val negCsizeBody = Word8Vector.fromList [
        0w0, 0w4, 0w1,
        0wxff, 0wxff, 0wxff, 0wxff, 0wx0f, (* csize = -1 *)
        0w0, 0w0, 0w0, 0w0, 0w0
      ]
      val negCsizeCram = mkCramFile (stdSamHdr, mkCont (0, 1, 10, 1, 1, [], negCsizeBody))
    in
      check (describeDiff ("CRAM 3.1 ProfileSmall 420bp FQZComp 255-continuation roundtrip", got420, long420Recs),
             listEq samRecordEq (got420, long420Recs));
      check ("Live samtools CRAM 3.1 FQZComp v5 KAT (HAVE_STAB/HAVE_QMAP/255-ptab) decodes 16,000 quals bit-exact",
             katOk);
      check ("CRAM 3.0 & 3.1 preserve pos on unmapped placed reads and support pointZero queryRegion",
             listEq samRecordEq (gotPlaced30, [mappedAt42, placedUnmapped])
             andalso listEq samRecordEq (gotPlaced31, [mappedAt42, placedUnmapped])
             andalso List.length ptHits >= 1);
      check (describeDiff ("CRAM 3.1 120-record large slice roundtrip", got120, batch120),
             listEq samRecordEq (got120, batch120));
      Expect.raises ("rANS 4x8 rejects frequency sum <> 4096",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (4, 4, rans4BadSum)));
      Expect.raises ("rANS 4x8 rejects duplicate symbol",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (4, 4, rans4DupSym)));
      Expect.raises ("rANS 4x8 rejects zero initial state",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (4, 4, rans4ZeroState)));
      Expect.raises ("rANS Nx16 rejects duplicate symbol",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (5, 4, rans16DupSym)));
      Expect.raises ("rANS Nx16 rejects PACK nSym=0",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (5, 4, rans16BadPack)));
      Expect.raises ("rANS Nx16 rejects zero initial state",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (5, 4, rans16ZeroState)));
      Expect.raises ("rANS Nx16 rejects nested STRIPE depth > 8",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (5, 4, deepStripeBomb)));
      Expect.raises ("Arith rejects empty range coder stream",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (6, 4, arithEmptyRc)));
      Expect.raises ("Arith rejects PACK nSym=0",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (6, 4, arithBadPack)));
      Expect.raises ("Arith rejects nested STRIPE depth > 8",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (6, 4, deepStripeBomb)));
      Expect.raises ("FQZComp rejects zero fixed-length record bomb",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (7, 100, fqzZeroLenBomb)));
      Expect.raises ("Tok3 rejects missing initial new-column flag",
        isBioErrorKind BioError.Codec,
        fn () => runBomb (noRefCfg, mkCodecBombCram (8, 4, tok3BadCol)));
      Expect.raises ("Tok3 rejects token-grid OOM bomb before allocation",
        isBioErrorKind BioError.LimitExceeded,
        fn () => runBomb (tight64kCfg, mkCodecBombCram (8, 60000, tok3GridBomb)));
      Expect.raises ("CRAM rejects empty Huffman alphabet",
        isBioErrorKind BioError.Format,
        fn () => runBomb (noRefCfg, huffEmptyCram));
      Expect.raises ("CRAM rejects over-subscribed Huffman tree",
        isBioErrorKind BioError.Format,
        fn () => runBomb (noRefCfg, huffOverCram));
      Expect.raises ("CRAM rejects B: aux array count OOM bomb",
        isBioErrorKind BioError.Format,
        fn () => runBomb (noRefCfg, bombAuxCram));
      Expect.raises ("CRAM rejects huge fpDelta CPU DoS",
        isBioErrorKind BioError.Format,
        fn () => runBomb (BioCram.defaultReadConfig (BioCram.IndexedFasta fa800), fpBombCram));
      Expect.raises ("BioCram.buildCrai enforces caller maxHeaderBytes",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioCram.buildCrai tightHdrLim (ByteSource.fromBytes placed30));
      Expect.raises ("BioCram.buildCrai rejects negative block csize",
        isBioErrorKind BioError.Format,
        fn () => BioCram.buildCrai BioLimits.defaultLimits (ByteSource.fromBytes negCsizeCram));
      BioFasta.closeIndexed fa800
    end

  val tests =
    Test.describe "bio/cram"
      [Test.it "SAM-BAM-CRAM-3.0-and-3.1-roundtrip" testSamBamCramRoundtrip,
       Test.it "reference-modes-embedded-and-crai" testReferenceModesAndCrai,
       Test.it "md5-mismatch-and-limit-bombs" testErrorsAndLimits,
       Test.property "random-streams-cram-3.0-and-3.1-roundtrip" propCramRandomRoundtrip,
       Test.it "SliceB-cram-audit-regressions" testCramAuditRegressions]
end

structure BioCramMain = Main (struct val name = "bio/cram" val tests = BioCramTests.tests end)
val () = BioCramMain.main ()
