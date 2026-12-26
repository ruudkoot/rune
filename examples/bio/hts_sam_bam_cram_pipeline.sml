(* Standalone Rune-only example: End-to-End HTS SAM / BAM / CRAM 3.1 Pipeline.
   Demonstrates:
     - Synthetic FASTA reference (.fai + MD5) and paired-end FASTQ streaming
       (BioFastq.openPairedReader, summarizeReader, BioPretty.fastqQcDoc)
     - Read alignment using BioAlign Myers bit-parallel edit distance + WFA
     - Streaming SAM, coordinate-sorted BAM (.bai), and CRAM 3.1 (.crai,
       ProfileNormal with IndexedFasta) writing and indexed region querying
     - BioBam.computeFlagstat, BioBam.idxstats, and exact record-for-record
       identity verification across SAM, BAM, and CRAM 3.1
     - Streaming BioPileup diploid calling (callLocus -> locusCallToVcf),
       BioVcf.normalize, and binary BioBcf (.csi) roundtrip *)
structure HtsSamBamCramPipelineExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("hts_sam_bam_cram_pipeline failed: " ^ msg)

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

  fun mutateBase (s : string, idx : int, ch : char) : string =
    CharVector.tabulate (String.size s, fn i => if i = idx then ch else String.sub (s, i))

  fun mkQual (n : int, qChar : char) : BioSeq.qual =
    BioSeq.qualFromString BioSeq.Phred33 (String.implode (List.tabulate (n, fn _ => qChar)))

  fun mkReg (c : string, a : int, b : int) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = c,
      span = BioCoord.fromZeroHalfOpen {start = i64 a, stop = i64 b},
      strand = BioCoord.Unstranded
    }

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

  fun optEq eq (NONE, NONE) = true
    | optEq eq (SOME a, SOME b) = eq (a, b)
    | optEq _ _ = false

  fun diffRecordCore (a : BioSam.record, b : BioSam.record) : string option =
    if #qname a <> #qname b then SOME ("qname: " ^ #qname a ^ " vs " ^ #qname b)
    else if #flag a <> #flag b then SOME ("flag: " ^ Word16.toString (#flag a) ^ " vs " ^ Word16.toString (#flag b))
    else if #refId a <> #refId b then SOME "refId"
    else if #pos a <> #pos b then SOME "pos"
    else if #mapq a <> #mapq b then SOME "mapq"
    else if #cigar a <> #cigar b then SOME ("cigar: " ^ BioSam.formatCigar (#cigar a) ^ " vs " ^ BioSam.formatCigar (#cigar b))
    else if #mateRefId a <> #mateRefId b then SOME "mateRefId"
    else if #matePos a <> #matePos b then SOME "matePos"
    else if #tlen a <> #tlen b then SOME ("tlen: " ^ Int64.toString (#tlen a) ^ " vs " ^ Int64.toString (#tlen b))
    else if not (optEq (fn (x, y) => BioSeq.toString x = BioSeq.toString y) (#seq a, #seq b)) then SOME "seq"
    else if not (optEq (fn (x, y) => BioSeq.qualToPhred x = BioSeq.qualToPhred y) (#qual a, #qual b)) then SOME "qual"
    else NONE

  fun sameRecordCore (a : BioSam.record, b : BioSam.record) : bool =
    not (Option.isSome (diffRecordCore (a, b)))

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Synthetic 2-contig Reference FASTA + MD5 + .fai Index *)
        val chr1Str =
          "ACTGACCTGAAGCCTAGATCAGTTCGGATCAAGCTAGCTTAGGCCATTGCAATGCCGTAACGTAGGCTAGTTCAGGACTA" ^
          "GTTAACCGATTCGATGCTAGCATCGATCGATGGCTAGCGAAAGCTTTCGCCACAAATAAACCCGGGTTTAAACCGGTTAA"
        val chr2Str =
          "CCGGTTAAGCTACGTACGTACGATGCTAGCATCGATCGATGCTAGCATGCTAGCATCGATCGATGCTAGCTAGCATCGAT" ^
          "AATTCCGGTTAACCGGAATTCCGGTTAACCGGAATTCCGG"
        val () = need (String.size chr1Str = 160 andalso String.size chr2Str = 120,
                       "unexpected reference contig lengths")
        val chr1Seq = BioSeq.fromString BioSeq.Dna chr1Str
        val chr2Seq = BioSeq.fromString BioSeq.Dna chr2Str

        val faPath = OS.Path.concat (dir, "ref.fa")
        val faSink = ByteSink.toFile faPath
        val fw = BioFasta.openWriter {lineWidth = SOME 80} faSink
        val () = BioFasta.writeRecord (fw, {id = "chr1", description = NONE, seq = chr1Seq})
        val () = BioFasta.writeRecord (fw, {id = "chr2", description = NONE, seq = chr2Seq})
        val () = BioFasta.closeWriter fw

        val {fai, gzi} = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromFile faPath)
        val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
          source = ByteSource.fromFile faPath,
          fai = fai,
          gzi = gzi
        }

        (* 2. Paired-End FASTQ Streams (4 templates on chr1 covering pos 50, 2 on chr2) *)
        val snvPos = 50
        val refBaseAtSnv = String.sub (chr1Str, snvPos)
        val altBaseAtSnv = if refBaseAtSnv = #"A" then #"G" else #"A"

        (* Template fragments on chr1: [25..95), [30..100), [35..105), [40..110),
           plus 2 fragments on chr2: [10..80), [20..90). Read length = 30 bp. *)
        val r1Specs = [
          ("frag1", 0, 25, false),
          ("frag2", 0, 30, true),
          ("frag3", 0, 35, true),
          ("frag4", 0, 40, true),
          ("frag5", 1, 10, false),
          ("frag6", 1, 20, false)
        ]
        val r2Specs = [
          ("frag1", 0, 65, false),
          ("frag2", 0, 70, false),
          ("frag3", 0, 75, false),
          ("frag4", 0, 80, false),
          ("frag5", 1, 50, false),
          ("frag6", 1, 60, false)
        ]

        fun makeReadSeq (refId, pos0, isAlt) =
          let
            val refStr = if refId = 0 then chr1Str else chr2Str
            val sub = String.substring (refStr, pos0, 30)
            val mutated =
              if isAlt andalso refId = 0 andalso snvPos >= pos0 andalso snvPos < pos0 + 30 then
                mutateBase (sub, snvPos - pos0, altBaseAtSnv)
              else sub
          in
            BioSeq.fromString BioSeq.Dna mutated
          end

        val fq1Path = OS.Path.concat (dir, "reads_R1.fq")
        val fq2Path = OS.Path.concat (dir, "reads_R2.fq")
        val fq1W = BioFastq.openWriter BioSeq.Phred33 (ByteSink.toFile fq1Path)
        val fq2W = BioFastq.openWriter BioSeq.Phred33 (ByteSink.toFile fq2Path)
        val q30 = mkQual (30, #"I")
        val () = List.app (fn (nm, rid, p0, isAlt) =>
          BioFastq.writeRecord (fq1W, {
            id = nm ^ "/1", description = NONE,
            seq = makeReadSeq (rid, p0, isAlt), qual = q30
          })) r1Specs
        val () = List.app (fn (nm, rid, p0, isAlt) =>
          let
            val fwdSeq = makeReadSeq (rid, p0, isAlt)
            val r2Seq = BioSeq.reverseComplement fwdSeq
          in
            BioFastq.writeRecord (fq2W, {
              id = nm ^ "/2", description = NONE,
              seq = r2Seq, qual = q30
            })
          end) r2Specs
        val () = BioFastq.closeWriter fq1W
        val () = BioFastq.closeWriter fq2W

        (* Streaming FastQC summary on R1 *)
        val qcR = BioFastq.openReader BioFastq.defaultReadConfig (ByteSource.fromFile fq1Path)
        val qcSum = BioFastq.summarizeReader qcR
        val () = BioFastq.closeReader qcR
        val qcStr = Pretty.render 72 (BioPretty.fastqQcDoc qcSum)
        val () = need (#readCount qcSum = IntInf.fromInt 6 andalso #totalBases qcSum = IntInf.fromInt 180,
                       "unexpected FASTQ QC read/base count")

        (* Paired-end synchronized FASTQ reading + Myers + WFA alignment *)
        val pr = BioFastq.openPairedReader BioFastq.defaultReadConfig
          (ByteSource.fromFile fq1Path, ByteSource.fromFile fq2Path)
        fun readPairs acc =
          case BioFastq.nextPair pr of
            NONE => (BioFastq.closePairedReader pr; List.rev acc)
          | SOME pair => readPairs (pair :: acc)
        val pairs = readPairs []
        val () = need (List.length pairs = 6, "expected 6 paired-end read pairs")

        val wfaMatrix = BioAlign.dnaSimple {match = 2, mismatch = ~4}
        val wfaGaps = BioAlign.AffineGap {openCost = 4, extendCost = 2}

        fun cigarToSamM (ops : BioSam.cigar_op list) : BioSam.cigar_op list =
          let
            fun step (BioSam.SeqMatch n, acc) = step (BioSam.Match n, acc)
              | step (BioSam.SeqDiff n, acc) = step (BioSam.Match n, acc)
              | step (BioSam.Match n, BioSam.Match m :: rest) = BioSam.Match (m + n) :: rest
              | step (op1, acc) = op1 :: acc
          in
            List.rev (List.foldl step [] ops)
          end

        fun alignRead (readSeq : BioSeq.seq, refId : int) : int * BioSam.cigar_op list * int =
          let
            val targetSeq = if refId = 0 then chr1Seq else chr2Seq
            val myersHit =
              case BioAlign.myersEditDistance {
                mode = BioAlign.MyersInfix, maxDistance = SOME 3, findCigar = true
              } (readSeq, targetSeq) of
                SOME h => h
              | NONE => raise Fail "Myers failed to align synthetic read"
            val winSlice = BioSeq.slice (targetSeq, #targetStart myersHit,
                                         #targetStop myersHit - #targetStart myersHit)
            val wfaAln = BioAlign.align {
              mode = BioAlign.Global,
              matrix = wfaMatrix,
              gaps = wfaGaps,
              strategy = BioAlign.Wavefront,
              limits = BioLimits.defaultLimits
            } (readSeq, winSlice)
            val () = need (#mismatches wfaAln + #gaps wfaAln = #editDistance myersHit,
                           "WFA and Myers edit distance disagreement")
          in
            (#targetStart myersHit, cigarToSamM (#cigar wfaAln), #editDistance myersHit)
          end

        fun stripPairSuffix s =
          if String.isSuffix "/1" s orelse String.isSuffix "/2" s then
            String.substring (s, 0, String.size s - 2)
          else s

        val allSpecs = ListPair.zip (r1Specs, r2Specs)
        val alignedRecsRev =
          List.foldl (fn (((r1 : BioFastq.record, r2 : BioFastq.record),
                           ((_, rid1, _, _), (_, rid2, _, _))), acc) =>
            let
              val qname = stripPairSuffix (#id r1)
              val (pos1, cig1, nm1) = alignRead (#seq r1, rid1)
              val r2Fwd = BioSeq.reverseComplement (#seq r2)
              val r2QualRev = BioSeq.qualFromPhred (Word8Vector.fromList (List.rev (Word8Vector.foldr (op ::) [] (BioSeq.qualToPhred (#qual r2)))))
              val (pos2, cig2, nm2) = alignRead (r2Fwd, rid2)
              val tlen1 = Int64.fromInt (pos2 + 30 - pos1)
              val rec1 : BioSam.record = {
                qname = qname,
                flag = Word16.orb (BioSam.flagPaired,
                         Word16.orb (BioSam.flagProperPair,
                           Word16.orb (BioSam.flagMateReverse, BioSam.flagRead1))),
                refId = SOME rid1,
                pos = SOME (BioCoord.posFromZero (i64 pos1)),
                mapq = SOME 60,
                cigar = cig1,
                mateRefId = SOME rid2,
                matePos = SOME (BioCoord.posFromZero (i64 pos2)),
                tlen = tlen1,
                seq = SOME (#seq r1),
                qual = SOME (#qual r1),
                aux = [("NM", BioSam.AuxInt (i64 nm1)), ("RG", BioSam.AuxString "rg1")]
              }
              val rec2 : BioSam.record = {
                qname = qname,
                flag = Word16.orb (BioSam.flagPaired,
                         Word16.orb (BioSam.flagProperPair,
                           Word16.orb (BioSam.flagReverse, BioSam.flagRead2))),
                refId = SOME rid2,
                pos = SOME (BioCoord.posFromZero (i64 pos2)),
                mapq = SOME 60,
                cigar = cig2,
                mateRefId = SOME rid1,
                matePos = SOME (BioCoord.posFromZero (i64 pos1)),
                tlen = Int64.~ tlen1,
                seq = SOME r2Fwd,
                qual = SOME r2QualRev,
                aux = [("NM", BioSam.AuxInt (i64 nm2)), ("RG", BioSam.AuxString "rg1")]
              }
            in
              rec2 :: rec1 :: acc
            end) [] (ListPair.zip (pairs, allSpecs))

        fun cmpRec (a : BioSam.record, b : BioSam.record) : order =
          let
            val ra = Option.getOpt (#refId a, 1000000)
            val rb = Option.getOpt (#refId b, 1000000)
          in
            case Int.compare (ra, rb) of
              EQUAL =>
                let
                  val pa = case #pos a of SOME p => BioCoord.posToZero p | NONE => i64 0
                  val pb = case #pos b of SOME p => BioCoord.posToZero p | NONE => i64 0
                in
                  case Int64.compare (pa, pb) of
                    EQUAL => String.compare (#qname a, #qname b)
                  | ord => ord
                end
            | ord => ord
          end

        fun insertSorted (x, []) = [x]
          | insertSorted (x, y :: ys) =
              if cmpRec (x, y) <> GREATER then x :: y :: ys
              else y :: insertSorted (x, ys)
        val sortedRecs = List.foldl insertSorted [] (List.rev alignedRecsRev)
        val () = need (List.length sortedRecs = 12, "expected 12 aligned records")

        val samHeader : BioSam.header = {
          version = "1.6",
          sortOrder = BioSam.SortCoordinate,
          groupOrder = NONE,
          refSeqs = Vector.fromList [
            {name = "chr1", length = i64 160, md5 = SOME (BioFasta.seqMd5 chr1Seq), uri = NONE, extra = []},
            {name = "chr2", length = i64 120, md5 = SOME (BioFasta.seqMd5 chr2Seq), uri = NONE, extra = []}
          ],
          readGroups = [{id = "rg1", tags = [("SM", "SAMPLE1"), ("PL", "ILLUMINA")]}],
          programs = [{id = "rune_align", tags = [("PN", "BioAlign"), ("VN", "1.0")]}],
          comments = ["Synthetic SAM/BAM/CRAM 3.1 pipeline"]
        }

        (* 3. Write & Read SAM, BAM (.bai), and CRAM 3.1 (.crai) *)
        val samPath = OS.Path.concat (dir, "aligned.sam")
        val samW = BioSam.openWriter (samHeader, ByteSink.toFile samPath)
        val () = List.app (fn r => BioSam.writeRecord (samW, r)) sortedRecs
        val () = BioSam.closeWriter samW

        val samR = BioSam.openReader BioSam.defaultReadConfig (ByteSource.fromFile samPath)
        fun readSam acc =
          case BioSam.nextRecord samR of
            NONE => (BioSam.closeReader samR; List.rev acc)
          | SOME r => readSam (r :: acc)
        val samRecs = readSam []

        val bamPath = OS.Path.concat (dir, "aligned.bam")
        val bamW = BioBam.openWriter {
          level = #level BioBam.defaultWriteConfig,
          index = BioBam.WriteIndexBai
        } (samHeader, ByteSink.toFile bamPath)
        val () = List.app (fn r => BioBam.writeRecord (bamW, r)) sortedRecs
        val bai =
          case BioBam.finishWriter bamW of
            BioBam.BuiltBai b => b
          | _ => raise Fail "expected BuiltBai from BAM writer"

        val bamR1 = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile bamPath)
        fun readBam acc =
          case BioBam.nextRecord bamR1 of
            NONE => (BioBam.closeReader bamR1; List.rev acc)
          | SOME r => readBam (r :: acc)
        val bamRecs = readBam []

        val bamR2 = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile bamPath)
        val fs = BioBam.computeFlagstat bamR2
        val () = BioBam.closeReader bamR2
        val fsStr = Pretty.render 72 (BioPretty.flagstatDoc fs)
        val () = need (#total fs = IntInf.fromInt 12 andalso #properlyPaired fs = IntInf.fromInt 12,
                       "unexpected BAM flagstat totals")

        val idxRows = BioBam.idxstats (samHeader, BioBam.BaiIndex bai)
        val idxStr = Pretty.render 72 (BioPretty.idxstatsDoc idxRows)
        val bamR3 = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile bamPath)
        val bamChr2 = BioBam.queryRegion (bamR3, BioBam.BaiIndex bai, mkReg ("chr2", 0, 120))
        val () = BioBam.closeReader bamR3
        val () = need (List.length bamChr2 = 4, "expected 4 BAM records on chr2 via BAI")

        val cramPath = OS.Path.concat (dir, "aligned.cram")
        val cramWCfg : BioCram.write_config = {
          version = BioCram.Cram3_1,
          profile = BioCram.ProfileNormal,
          reference = BioCram.IndexedFasta fasta,
          embedReference = false,
          recordsPerSlice = 6,
          slicesPerContainer = 1,
          buildCrai = true
        }
        val cramW = BioCram.openWriter cramWCfg (samHeader, ByteSink.toFile cramPath)
        val () = List.app (fn r => BioCram.writeRecord (cramW, r)) sortedRecs
        val crai =
          case BioCram.finishWriter cramW of
            SOME c => c
          | NONE => raise Fail "expected .crai from CRAM 3.1 writer"

        val cramR1 = BioCram.openReader (BioCram.defaultReadConfig (BioCram.IndexedFasta fasta))
          (ByteSource.fromFile cramPath)
        val () = need (BioCram.versionOf cramR1 = BioCram.Cram3_1, "expected CRAM 3.1 version")
        fun readCram acc =
          case BioCram.nextRecord cramR1 of
            NONE => (BioCram.closeReader cramR1; List.rev acc)
          | SOME r => readCram (r :: acc)
        val cramRecs = readCram []

        val cramR2 = BioCram.openReader (BioCram.defaultReadConfig (BioCram.IndexedFasta fasta))
          (ByteSource.fromFile cramPath)
        val cramChr2 = BioCram.queryRegion (cramR2, crai, mkReg ("chr2", 0, 120))
        val () = BioCram.closeReader cramR2
        val () = need (List.length cramChr2 = 4, "expected 4 CRAM records on chr2 via CRAI")

        (* 4. Exact Record-for-Record Parity Across SAM, BAM, and CRAM 3.1 *)
        val () = need (List.length samRecs = 12
                       andalso List.length bamRecs = 12
                       andalso List.length cramRecs = 12,
                       "SAM/BAM/CRAM record count mismatch")
        val () = List.app (fn (s, b) =>
          case diffRecordCore (s, b) of
            NONE => ()
          | SOME d => raise Fail ("SAM != BAM (" ^ #qname s ^ "): " ^ d))
          (ListPair.zip (samRecs, bamRecs))
        val () = List.app (fn (s, c) =>
          case diffRecordCore (s, c) of
            NONE => ()
          | SOME d => raise Fail ("SAM != CRAM 3.1 (" ^ #qname s ^ "): " ^ d))
          (ListPair.zip (samRecs, cramRecs))

        (* 5. Streaming BioPileup Diploid Calling -> Normalized BioVcf & BioBcf (.csi) *)
        val cramPileR = BioCram.openReader (BioCram.defaultReadConfig (BioCram.IndexedFasta fasta))
          (ByteSource.fromFile cramPath)
        val pileCfg : BioPileup.config = {
          minMapq = 20,
          minBaseQual = 20,
          excludeFlags = #excludeFlags BioPileup.defaultConfig,
          maxDepth = 1000,
          skipZeroDepth = true,
          reference = SOME (BioFasta.toRefSource fasta)
        }
        val eng1 = BioPileup.openEngine pileCfg {
          header = BioCram.headerOf cramPileR,
          nextRecord = fn () => BioCram.nextRecord cramPileR
        }
        fun collectCalls acc =
          case BioPileup.nextColumn eng1 of
            NONE => List.rev acc
          | SOME col =>
              let
                val lc = BioPileup.callLocus {priorHet = 0.001} col
              in
                if not (List.null (#altBases lc)) then collectCalls (lc :: acc)
                else collectCalls acc
              end
        val variantCalls = collectCalls []
        val () = BioCram.closeReader cramPileR
        val () = need (List.length variantCalls = 1,
                       "expected 1 heterozygous SNV call at chr1:50, got " ^ Int.toString (List.length variantCalls))
        val snvCall = hd variantCalls
        val () = need (BioCoord.posToZero (#pos snvCall) = i64 snvPos,
                       "called SNV at unexpected position")

        val cramDepthR = BioCram.openReader (BioCram.defaultReadConfig (BioCram.IndexedFasta fasta))
          (ByteSource.fromFile cramPath)
        val engDepth = BioPileup.openEngine pileCfg {
          header = BioCram.headerOf cramDepthR,
          nextRecord = fn () => BioCram.nextRecord cramDepthR
        }
        val depthSum = BioPileup.summarizeDepth {thresholds = [1, 3]} (engDepth, mkReg ("chr1", 0, 160))
        val () = BioCram.closeReader cramDepthR
        val () = need (#maxDepth depthSum = 4 andalso #coveredBases depthSum = i64 85,
                       "unexpected CRAM pileup depth summary")

        val vcfHdr : BioVcf.header = {
          fileFormat = "VCFv4.3",
          contigs = Vector.fromList [
            {id = "chr1", length = SOME (i64 160), extra = []},
            {id = "chr2", length = SOME (i64 120), extra = []}
          ],
          filters = [{id = "PASS", description = "All filters passed", extra = []}],
          infos = [
            {id = "DP", number = BioVcf.NumFixed 1, fieldType = BioVcf.TypeInteger, description = "Total read depth", extra = []}
          ],
          formats = [
            {id = "GT", number = BioVcf.NumFixed 1, fieldType = BioVcf.TypeString, description = "Genotype", extra = []},
            {id = "DP", number = BioVcf.NumFixed 1, fieldType = BioVcf.TypeInteger, description = "Read depth", extra = []},
            {id = "GQ", number = BioVcf.NumFixed 1, fieldType = BioVcf.TypeInteger, description = "Genotype quality", extra = []},
            {id = "PL", number = BioVcf.NumGenotype, fieldType = BioVcf.TypeInteger, description = "Phred-scaled likelihoods", extra = []}
          ],
          alts = [],
          otherMeta = [],
          samples = Vector.fromList ["SAMPLE1"]
        }
        val rawVcfRec = BioPileup.locusCallToVcf (vcfHdr, "SAMPLE1", snvCall)
        val normVcfRec = BioVcf.normalize (fasta, rawVcfRec)
        val () = need (BioCoord.posToZero (#pos normVcfRec) = i64 snvPos, "normalized pos mismatch")

        val vcfPath = OS.Path.concat (dir, "calls.vcf")
        val vw = BioVcf.openWriter (vcfHdr, ByteSink.toFile vcfPath)
        val () = BioVcf.writeRecord (vw, normVcfRec)
        val () = BioVcf.closeWriter vw

        val bcfPath = OS.Path.concat (dir, "calls.bcf")
        val bw = BioBcf.openWriter {
          level = #level BioBcf.defaultWriteConfig,
          buildCsi = SOME {minShift = 14, depth = 5}
        } (vcfHdr, ByteSink.toFile bcfPath)
        val () = BioBcf.writeRecord (bw, normVcfRec)
        val bcfCsi =
          case BioBcf.finishWriter bw of
            SOME c => c
          | NONE => raise Fail "expected .csi from BCF writer"

        val br = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromFile bcfPath)
        val bcfHits = BioBcf.queryRegion (br, bcfCsi, mkReg ("chr1", 40, 60))
        val () = BioBcf.closeReader br
        val () = need (List.length bcfHits = 1
                       andalso BioCoord.posToZero (#pos (hd bcfHits)) = i64 snvPos,
                       "BCF .csi query failed to return normalized SNV")

        val () = BioFasta.closeIndexed fasta
        val _ = approx

        val () =
          print ("HTS SAM / BAM / CRAM 3.1 Pipeline Summary\n" ^
                 "  FASTQ QC: " ^ IntInf.toString (#readCount qcSum) ^ " R1 reads, " ^
                 IntInf.toString (#totalBases qcSum) ^ " bp, meanLen=" ^ fmt2 (#meanLength qcSum) ^ "\n" ^
                 "  Alignment (Myers + WFA): 12 paired reads aligned -> SAM=BAM=CRAM 3.1 (100% parity)\n" ^
                 "  BAI chr2 query=" ^ Int.toString (List.length bamChr2) ^
                 ", CRAI chr2 query=" ^ Int.toString (List.length cramChr2) ^ "\n" ^
                 "  Pileup (chr1): covered=" ^ Int64.toString (#coveredBases depthSum) ^
                 " bp, maxDepth=" ^ Int.toString (#maxDepth depthSum) ^
                 ", called SNV at chr1:" ^ Int64.toString (BioCoord.posToOne (#pos normVcfRec)) ^
                 " (" ^ #refAllele normVcfRec ^ " -> " ^ str altBaseAtSnv ^ ")\n" ^
                 "  BCF (.csi) query hits: " ^ Int.toString (List.length bcfHits) ^ "\n" ^
                 "  QC snippet:\n" ^ qcStr ^ "\n" ^
                 "  BAM flagstat:\n" ^ fsStr ^ "\n" ^
                 "  BAM idxstats:\n" ^ idxStr ^ "\n")
        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (ref.fa, reads_R1.fq, reads_R2.fq, aligned.{sam,bam,cram}, calls.{vcf,bcf})\n")
      in
        ()
      end)

  fun main () : unit =
    (case parseArgs (CommandLine.arguments ()) of
       Help => print "Usage: hts_sam_bam_cram_pipeline [--out DIR]\n"
     | Run outOpt => runExample outOpt)
    handle BioError.BioError info => raise Fail ("BioError: " ^ BioError.format info)
end

val () = HtsSamBamCramPipelineExample.main ()
