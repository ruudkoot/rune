(* M19 16 MiB fixed-heap DoS bomb & O(1)-memory streaming proof for lib/bio:
   Verifies all 12 adversarial bomb classes are rejected cleanly with BioError
   (LimitExceeded / Format / Codec / Checksum, zero OOM/crash) AND streams
   1,000,000 FASTQ reads, 1,000,000 BAM records, and 1,000,000 BCF records
   inside a strict 16 MiB fixed VM heap (--heap-size 16777216 --heap-limit 16777216). *)
structure BioBombBound =
struct
  val repeatStr = BombHarness.repeatStr

  fun expectBio (name : string, allowed : BioError.kind list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn BioError.BioError info => List.exists (fn k => #kind info = k) allowed
                    | _ => false
    }

  fun withLimits {maxBgzf, maxLine, maxRec, maxHdr, maxSliceRecs, maxIdxBins, maxDepth, maxCells, maxZooms}
      : BioLimits.limits = {
    maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
    maxRecordBytes = maxRec,
    maxLineBytes = maxLine,
    maxHeaderBytes = maxHdr,
    maxBgzfDecompressedBytes = maxBgzf,
    maxCramSliceRecords = maxSliceRecs,
    maxIndexBins = maxIdxBins,
    maxTreeDepth = maxDepth,
    maxAlignmentCells = maxCells,
    maxBigWigZoomLevels = maxZooms,
    maxAuxTags = #maxAuxTags BioLimits.defaultLimits
  }

  fun defaultPlus {maxBgzf, maxLine, maxRec, maxSliceRecs} : BioLimits.limits =
    withLimits {
      maxBgzf = case maxBgzf of SOME v => SOME v | NONE => #maxBgzfDecompressedBytes BioLimits.defaultLimits,
      maxLine = case maxLine of SOME v => SOME v | NONE => #maxLineBytes BioLimits.defaultLimits,
      maxRec = case maxRec of SOME v => SOME v | NONE => #maxRecordBytes BioLimits.defaultLimits,
      maxHdr = #maxHeaderBytes BioLimits.defaultLimits,
      maxSliceRecs = case maxSliceRecs of SOME v => SOME v | NONE => #maxCramSliceRecords BioLimits.defaultLimits,
      maxIdxBins = #maxIndexBins BioLimits.defaultLimits,
      maxDepth = #maxTreeDepth BioLimits.defaultLimits,
      maxCells = #maxAlignmentCells BioLimits.defaultLimits,
      maxZooms = #maxBigWigZoomLevels BioLimits.defaultLimits
    }

  fun sampleLiveBytes () : int =
    (Runtime.collect (); #live (Runtime.stats ()))

  fun withTmpFile (suffix : string, f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val path = base ^ suffix
      val () = OS.FileSys.remove path handle OS.SysErr _ => ()
      val res = f path handle ex => ((OS.FileSys.remove path handle OS.SysErr _ => ()); raise ex)
      val () = OS.FileSys.remove path handle OS.SysErr _ => ()
    in
      res
    end

  fun drainReader (nextFn : 'r -> 'a option, closeFn : 'r -> unit, r : 'r) : unit =
    let
      fun lp () =
        case nextFn r of
          NONE => closeFn r
        | SOME _ => lp ()
    in
      lp () handle ex => ((closeFn r handle _ => ()); raise ex)
    end

  (* ---- Bomb 1: BGZF decompression bomb ---- *)

  fun testBomb1Bgzf () : bool =
    let
      val payload = Word8Vector.tabulate (256 * 1024, fn _ => 0w0)
      val bgzfBomb = BioBgzf.compress Deflate.Default payload
      val lim = defaultPlus {
        maxBgzf = SOME (IntInf.fromInt 16384),
        maxLine = NONE, maxRec = NONE, maxSliceRecs = NONE
      }
      val okDecomp =
        expectBio ("bgzf-decomp-cap", [BioError.LimitExceeded],
                   fn () => BioBgzf.decompress lim bgzfBomb)
      val okStream =
        expectBio ("bgzf-stream-cap", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioBgzf.openReader lim (ByteSource.fromBytes bgzfBomb)
                       fun lp () =
                         let val v = BioBgzf.readBytes (r, 8192)
                         in if Word8Vector.length v = 0 then BioBgzf.closeReader r else lp () end
                     in
                       lp () handle ex => ((BioBgzf.closeReader r handle _ => ()); raise ex)
                     end)
    in
      okDecomp andalso okStream
    end

  (* ---- Bomb 2: Standard GZIP bomb wrapped as FASTQ / VCF / GFF3 ---- *)

  fun testBomb2GzipAutoReader () : bool =
    let
      val lim = defaultPlus {
        maxBgzf = SOME (IntInf.fromInt 8192),
        maxLine = NONE, maxRec = NONE, maxSliceRecs = NONE
      }
      val fastqText = repeatStr ("@r\nACGTACGT\n+\nIIIIIIII\n", 4000)
      val fastqGz = Gzip.compress Deflate.Default (Byte.stringToBytes fastqText)
      val okFastq =
        expectBio ("gzip-fastq-bomb", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioFastq.openReader {
                         alphabet = BioSeq.Dna,
                         qualEncoding = BioSeq.Phred33,
                         mode = BioError.Strict,
                         limits = lim
                       } (ByteSource.fromBytes fastqGz)
                     in
                       drainReader (BioFastq.nextRecord, BioFastq.closeReader, r)
                     end)

      val vcfText =
        "##fileformat=VCFv4.2\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n" ^
        repeatStr ("chr1\t10\t.\tA\tG\t30\tPASS\t.\n", 3000)
      val vcfGz = Gzip.compress Deflate.Default (Byte.stringToBytes vcfText)
      val okVcf =
        expectBio ("gzip-vcf-bomb", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioVcf.openReader {mode = BioError.Strict, limits = lim}
                                 (ByteSource.fromBytes vcfGz)
                     in
                       drainReader (BioVcf.nextRecord, BioVcf.closeReader, r)
                     end)

      val gffText = "##gff-version 3\n" ^ repeatStr ("chr1\t.\texon\t1\t10\t.\t+\t.\tID=e1\n", 2500)
      val gffGz = Gzip.compress Deflate.Default (Byte.stringToBytes gffText)
      val okGff =
        expectBio ("gzip-gff-bomb", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioGff.openReader {
                         dialect = BioGff.Gff3,
                         mode = BioError.Strict,
                         limits = lim
                       } (ByteSource.fromBytes gffGz)
                     in
                       drainReader (BioGff.nextRecord, BioGff.closeReader, r)
                     end)
    in
      okFastq andalso okVcf andalso okGff
    end

  (* ---- Bomb 3: Malformed BAM header declaring n_ref = 2^30 or l_text = 2^30 ---- *)

  fun testBomb3BamHeader () : bool =
    let
      val bigVal : Word32.word = 0wx40000000 (* 2^30 *)
      val bLtext =
        let val buf = ByteBuf.new 16
        in
          ByteBuf.pushString (buf, "BAM\001");
          ByteBuf.pushU32LE (buf, bigVal);
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
          BioBgzf.compress Deflate.Fast (ByteBuf.toVector buf)
        end
      val bNref =
        let val buf = ByteBuf.new 16
        in
          ByteBuf.pushString (buf, "BAM\001");
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
          ByteBuf.pushU32LE (buf, bigVal);
          BioBgzf.compress Deflate.Fast (ByteBuf.toVector buf)
        end
      val okLtext =
        expectBio ("bam-header-ltext-2p30", [BioError.LimitExceeded],
                   fn () => BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bLtext))
      val okNref =
        expectBio ("bam-header-nref-2p30", [BioError.LimitExceeded],
                   fn () => BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bNref))
    in
      okLtext andalso okNref
    end

  (* ---- Bomb 4: BAM/SAM record n_cigar_op/l_seq mismatch or oversized B: aux ---- *)

  fun testBomb4BamSamRecord () : bool =
    let
      (* 4a. BAM record with cigar = 10M (10 query bases) but l_seq = 4 *)
      val bamCigarMismatch =
        let
          val buf = ByteBuf.new 128
          val refName = "chr1\000"
          val qname = "r1\000"
          val blockSize = 32 + String.size qname + 4 + 2 + 4
        in
          ByteBuf.pushString (buf, "BAM\001");
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word); (* l_text *)
          ByteBuf.pushU32LE (buf, 0w1 : Word32.word); (* n_ref *)
          ByteBuf.pushU32LE (buf, Word32.fromInt (String.size refName));
          ByteBuf.pushString (buf, refName);
          ByteBuf.pushU32LE (buf, 0w1000 : Word32.word);
          (* alignment record *)
          ByteBuf.pushU32LE (buf, Word32.fromInt blockSize);
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word); (* refID = 0 *)
          ByteBuf.pushU32LE (buf, 0w10 : Word32.word); (* pos = 10 *)
          ByteBuf.pushByte (buf, Word8.fromInt (String.size qname)); (* l_read_name *)
          ByteBuf.pushByte (buf, 0w60); (* mapq *)
          ByteBuf.pushU16LE (buf, 4680); (* bin *)
          ByteBuf.pushU16LE (buf, 1); (* n_cigar_op *)
          ByteBuf.pushU16LE (buf, 0); (* flag *)
          ByteBuf.pushU32LE (buf, 0w4 : Word32.word); (* l_seq = 4 *)
          ByteBuf.pushU32LE (buf, 0wxFFFFFFFF : Word32.word); (* next_refID = -1 *)
          ByteBuf.pushU32LE (buf, 0wxFFFFFFFF : Word32.word); (* next_pos = -1 *)
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word); (* tlen *)
          ByteBuf.pushString (buf, qname);
          ByteBuf.pushU32LE (buf, 0wx000000A0 : Word32.word); (* (10 << 4) | 0 = 10M *)
          ByteBuf.pushByte (buf, 0wx12); (* A, C *)
          ByteBuf.pushByte (buf, 0wx48); (* G, T *)
          ByteBuf.pushBytes (buf, Word8Vector.tabulate (4, fn _ => 0w30));
          BioBgzf.compress Deflate.Fast (ByteBuf.toVector buf)
        end
      val okBamMismatch =
        expectBio ("bam-cigar-lseq-mismatch", [BioError.Format],
                   fn () =>
                     let
                       val r = BioBam.openReader BioBam.defaultReadConfig
                                 (ByteSource.fromBytes bamCigarMismatch)
                     in
                       drainReader (BioBam.nextRecord, BioBam.closeReader, r)
                     end)

      (* 4b. BAM record with oversized B:i aux array exceeding maxRecordBytes *)
      val hdr : BioSam.header = {
        version = "1.6",
        sortOrder = BioSam.SortCoordinate,
        groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = Int64.fromInt 1000, md5 = NONE, uri = NONE, extra = []}],
        readGroups = [],
        programs = [],
        comments = []
      }
      val bigArr = Vector.tabulate (200, fn i => Int32.fromInt i)
      val bigAuxRec : BioSam.record = {
        qname = "r_bigaux",
        flag = 0w0,
        refId = SOME 0,
        pos = SOME (BioCoord.posFromZero (Int64.fromInt 10)),
        mapq = SOME 60,
        cigar = [BioSam.Match 4],
        mateRefId = NONE,
        matePos = NONE,
        tlen = Int64.fromInt 0,
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACGT"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIII"),
        aux = [("XB", BioSam.AuxArray (BioSam.ArrI32 bigArr))]
      }
      val (bamSink, getBamBytes) = ByteSink.toBytes ()
      val bw = BioBam.openWriter {level = Deflate.Fast, index = BioBam.WriteIndexNone} (hdr, bamSink)
      val () = BioBam.writeRecord (bw, bigAuxRec)
      val _ = BioBam.finishWriter bw
      val bamBigAuxBytes = getBamBytes ()
      val tightRecLim = defaultPlus {
        maxBgzf = NONE, maxLine = NONE,
        maxRec = SOME (IntInf.fromInt 128),
        maxSliceRecs = NONE
      }
      val okBamAux =
        expectBio ("bam-oversized-b-aux", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioBam.openReader {mode = BioError.Strict, limits = tightRecLim}
                                 (ByteSource.fromBytes bamBigAuxBytes)
                     in
                       drainReader (BioBam.nextRecord, BioBam.closeReader, r)
                     end)

      (* 4c. SAM text CIGAR/SEQ mismatch and oversized B: aux *)
      val samMismatchText =
        "@HD\tVN:1.6\n@SQ\tSN:chr1\tLN:1000\n" ^
        "r1\t0\tchr1\t1\t60\t10M\t*\t0\t0\tACGT\tIIII\n"
      val okSamMismatch =
        expectBio ("sam-cigar-seq-mismatch", [BioError.Format],
                   fn () =>
                     let
                       val r = BioSam.openReader BioSam.defaultReadConfig
                                 (ByteSource.fromBytes (Byte.stringToBytes samMismatchText))
                     in
                       drainReader (BioSam.nextRecord, BioSam.closeReader, r)
                     end)
      val samBigAuxText =
        "@HD\tVN:1.6\n@SQ\tSN:chr1\tLN:1000\n" ^
        "r1\t0\tchr1\t1\t60\t4M\t*\t0\t0\tACGT\tIIII\tXB:B:i" ^
        repeatStr (",42", 100) ^ "\n"
      val okSamAux =
        expectBio ("sam-oversized-b-aux", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioSam.openReader {mode = BioError.Strict, limits = tightRecLim}
                                 (ByteSource.fromBytes (Byte.stringToBytes samBigAuxText))
                     in
                       drainReader (BioSam.nextRecord, BioSam.closeReader, r)
                     end)
    in
      okBamMismatch andalso okBamAux andalso okSamMismatch andalso okSamAux
    end

  (* ---- Bomb 5: CRAM slice num_records = 10^9 & decompression bomb ---- *)

  fun pushItf8 (buf : ByteBuf.t, n : Word32.word) : unit =
    if Word32.< (n, 0w128 : Word32.word) then
      ByteBuf.pushByte (buf, Word8.fromLarge (Word32.toLarge n))
    else if Word32.< (n, 0w16384 : Word32.word) then
      (ByteBuf.pushByte (buf, Word8.fromInt (128 + Word32.toInt (Word32.>> (n, 0w8))));
       ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (n, 0wxff : Word32.word)))))
    else
      (ByteBuf.pushByte (buf, Word8.fromInt (240 + Word32.toInt (Word32.andb (Word32.>> (n, 0w28), 0wxf : Word32.word))));
       ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (n, 0w20), 0wxff : Word32.word))));
       ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (n, 0w12), 0wxff : Word32.word))));
       ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (n, 0w4), 0wxff : Word32.word))));
       ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (n, 0wxf : Word32.word)))))

  fun cramBlock (method : int, ctype : int, cid : int, payload : Word8Vector.vector, rawLen : int) : Word8Vector.vector =
    let
      val buf = ByteBuf.new (32 + Word8Vector.length payload)
    in
      ByteBuf.pushByte (buf, Word8.fromInt method);
      ByteBuf.pushByte (buf, Word8.fromInt ctype);
      pushItf8 (buf, Word32.fromInt cid);
      pushItf8 (buf, Word32.fromInt (Word8Vector.length payload));
      pushItf8 (buf, Word32.fromInt rawLen);
      ByteBuf.pushBytes (buf, payload);
      let
        val body = ByteBuf.toVector buf
        val crc = Crc32.compute body
        val out = ByteBuf.new (Word8Vector.length body + 4)
      in
        ByteBuf.pushBytes (out, body);
        ByteBuf.pushU32LE (out, crc);
        ByteBuf.toVector out
      end
    end

  fun cramContainer (nRecs : Word32.word, blocks : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdrBuf = ByteBuf.new 48
    in
      ByteBuf.pushU32LE (hdrBuf, Word32.fromInt (Word8Vector.length blocks));
      pushItf8 (hdrBuf, 0w0 : Word32.word); (* refId *)
      pushItf8 (hdrBuf, 0w1 : Word32.word); (* start *)
      pushItf8 (hdrBuf, 0w1 : Word32.word); (* span *)
      pushItf8 (hdrBuf, nRecs);
      ByteBuf.pushByte (hdrBuf, 0w0); (* rec_counter = 0 *)
      ByteBuf.pushByte (hdrBuf, 0w1); (* bases = 1 *)
      ByteBuf.pushByte (hdrBuf, 0w1); (* n_blocks = 1 *)
      pushItf8 (hdrBuf, 0w1 : Word32.word); (* landmarks count = 1 *)
      pushItf8 (hdrBuf, 0w0 : Word32.word); (* landmark[0] = 0 *)
      let
        val hdrBody = ByteBuf.toVector hdrBuf
        val crc = Crc32.compute hdrBody
        val out = ByteBuf.new (Word8Vector.length hdrBody + 4 + Word8Vector.length blocks)
      in
        ByteBuf.pushBytes (out, hdrBody);
        ByteBuf.pushU32LE (out, crc);
        ByteBuf.pushBytes (out, blocks);
        ByteBuf.toVector out
      end
    end

  fun testBomb5CramSlice () : bool =
    let
      (* Build a valid minimal CRAM 3.0 stream header using BioCram writer, then append malicious container *)
      val hdr : BioSam.header = {
        version = "1.6",
        sortOrder = BioSam.SortCoordinate,
        groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = Int64.fromInt 1000, md5 = NONE, uri = NONE, extra = []}],
        readGroups = [], programs = [], comments = []
      }
      val rec1 : BioSam.record = {
        qname = "r1",
        flag = BioSam.flagUnmapped,
        refId = NONE, pos = NONE, mapq = NONE, cigar = [],
        mateRefId = NONE, matePos = NONE, tlen = Int64.fromInt 0,
        seq = SOME (BioSeq.fromString BioSeq.Dna "ACGT"),
        qual = SOME (BioSeq.qualFromString BioSeq.Phred33 "IIII"),
        aux = []
      }
      val wCfg : BioCram.write_config = {
        version = BioCram.Cram3_0,
        profile = BioCram.ProfileNormal,
        reference = BioCram.NoReference,
        embedReference = false,
        recordsPerSlice = 10,
        slicesPerContainer = 1,
        buildCrai = false
      }
      val (sink, getBytes) = ByteSink.toBytes ()
      val cw = BioCram.openWriter wCfg (hdr, sink)
      val () = BioCram.writeRecord (cw, rec1)
      val () = BioCram.writeRecord (cw, rec1)
      val _ = BioCram.finishWriter cw
      val validCram = getBytes ()

      (* 5a. Enforce maxCramSliceRecords = 1 on 2-record slice *)
      val tightSliceLim = defaultPlus {
        maxBgzf = NONE, maxLine = NONE, maxRec = NONE, maxSliceRecs = SOME 1
      }
      val okSliceCap =
        expectBio ("cram-slice-records-cap", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioCram.openReader {
                         reference = BioCram.NoReference,
                         verifySliceMd5 = false,
                         mode = BioError.Strict,
                         limits = tightSliceLim
                       } (ByteSource.fromBytes validCram)
                     in
                       drainReader (BioCram.nextRecord, BioCram.closeReader, r)
                     end)

      (* 5b. Craft CRAM container with slice header claiming num_records = 10^9 under defaultLimits *)
      val prefixBuf = ByteBuf.new 512
      val () =
        let
          (* Extract valid file def (26 bytes) + SAM header container (skip EOF container at end) *)
          val samHdrStr = BioSam.formatHeader hdr
          val samRaw =
            let val b = ByteBuf.new (4 + String.size samHdrStr)
            in
              ByteBuf.pushU32LE (b, Word32.fromInt (String.size samHdrStr));
              ByteBuf.pushString (b, samHdrStr);
              ByteBuf.toVector b
            end
          val samBlk = cramBlock (0, 0, 0, samRaw, Word8Vector.length samRaw)
          val samCont = cramContainer (0w0 : Word32.word, samBlk)
          (* Minimal compression header block: preservation map, DS map, tag map (each len=1, count=0) *)
          val compHdrRaw = Word8Vector.fromList [0w1, 0w0, 0w1, 0w0, 0w1, 0w0]
          val compHdrBlk = cramBlock (0, 1, 0, compHdrRaw, 6)
          (* Slice header claiming 10^9 records *)
          val shBuf = ByteBuf.new 48
          val billion : Word32.word = 0wx3B9ACA00
          val () = (
            pushItf8 (shBuf, 0w0 : Word32.word); (* refId = 0 *)
            pushItf8 (shBuf, 0w1 : Word32.word); (* alignStart = 1 *)
            pushItf8 (shBuf, 0w1 : Word32.word); (* alignSpan = 1 *)
            pushItf8 (shBuf, billion);           (* nRecords = 10^9 *)
            ByteBuf.pushByte (shBuf, 0w0);       (* rec_counter = 0 *)
            ByteBuf.pushByte (shBuf, 0w0);       (* n_blocks = 0 *)
            ByteBuf.pushByte (shBuf, 0w0);       (* n_cids = 0 *)
            ByteBuf.pushByte (shBuf, 0w0);       (* embed_ref_id = 0 *)
            ByteBuf.pushZeros (shBuf, 16)        (* md5 *)
          )
          val shRaw = ByteBuf.toVector shBuf
          val shBlk = cramBlock (0, 2, 0, shRaw, Word8Vector.length shRaw)
          val sliceCont = cramContainer (billion,
            Word8Vector.concat [compHdrBlk, shBlk])
        in
          ByteBuf.pushString (prefixBuf, "CRAM\003\000");
          ByteBuf.pushZeros (prefixBuf, 20);
          ByteBuf.pushBytes (prefixBuf, samCont);
          ByteBuf.pushBytes (prefixBuf, sliceCont)
        end
      val billionCram = ByteBuf.toVector prefixBuf
      val okBillion =
        expectBio ("cram-slice-1e9-records", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioCram.openReader (BioCram.defaultReadConfig BioCram.NoReference)
                                 (ByteSource.fromBytes billionCram)
                     in
                       drainReader (BioCram.nextRecord, BioCram.closeReader, r)
                     end)

      (* 5c. CRAM gzip block decompression bomb exceeding maxRecordBytes *)
      val tightRecLim = defaultPlus {
        maxBgzf = NONE, maxLine = NONE,
        maxRec = SOME (IntInf.fromInt 16),
        maxSliceRecs = NONE
      }
      val okBlockBomb =
        expectBio ("cram-block-max-record-bytes", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioCram.openReader {
                         reference = BioCram.NoReference,
                         verifySliceMd5 = false,
                         mode = BioError.Strict,
                         limits = tightRecLim
                       } (ByteSource.fromBytes validCram)
                     in
                       drainReader (BioCram.nextRecord, BioCram.closeReader, r)
                     end)
    in
      okSliceCap andalso okBillion andalso okBlockBomb
    end

  (* ---- Bomb 6: Corrupt .bai / .csi / .tbi declaring n_bin = 10^8 ---- *)

  fun testBomb6IndexBins () : bool =
    let
      val hundredMillion : Word32.word = 0wx05F5E100
      val baiBytes =
        let val b = ByteBuf.new 20
        in
          ByteBuf.pushString (b, "BAI\001");
          ByteBuf.pushU32LE (b, 0w1 : Word32.word); (* n_ref *)
          ByteBuf.pushU32LE (b, hundredMillion);     (* n_bin = 10^8 *)
          ByteBuf.pushU32LE (b, 0w0 : Word32.word); (* n_intv *)
          ByteBuf.toVector b
        end
      val csiRaw =
        let val b = ByteBuf.new 28
        in
          ByteBuf.pushString (b, "CSI\001");
          ByteBuf.pushU32LE (b, 0w14 : Word32.word); (* min_shift *)
          ByteBuf.pushU32LE (b, 0w5 : Word32.word);  (* depth *)
          ByteBuf.pushU32LE (b, 0w0 : Word32.word);  (* l_aux *)
          ByteBuf.pushU32LE (b, 0w1 : Word32.word);  (* n_ref *)
          ByteBuf.pushU32LE (b, hundredMillion);     (* n_bin = 10^8 *)
          ByteBuf.pushU32LE (b, 0w0 : Word32.word);
          ByteBuf.toVector b
        end
      val csiBytes = BioBgzf.compress Deflate.Fast csiRaw
      val tbiRaw =
        let val b = ByteBuf.new 52
        in
          ByteBuf.pushString (b, "TBI\001");
          ByteBuf.pushU32LE (b, 0w1 : Word32.word);  (* n_ref *)
          ByteBuf.pushU32LE (b, 0w0 : Word32.word);  (* format *)
          ByteBuf.pushU32LE (b, 0w1 : Word32.word);  (* col_seq *)
          ByteBuf.pushU32LE (b, 0w2 : Word32.word);  (* col_beg *)
          ByteBuf.pushU32LE (b, 0w3 : Word32.word);  (* col_end *)
          ByteBuf.pushU32LE (b, 0w35 : Word32.word); (* meta '#' *)
          ByteBuf.pushU32LE (b, 0w0 : Word32.word);  (* skip *)
          ByteBuf.pushU32LE (b, 0w5 : Word32.word);  (* l_nm *)
          ByteBuf.pushString (b, "chr1\000");
          ByteBuf.pushU32LE (b, hundredMillion);     (* n_bin = 10^8 *)
          ByteBuf.pushU32LE (b, 0w0 : Word32.word);  (* n_intv *)
          ByteBuf.toVector b
        end
      val tbiBytes = BioBgzf.compress Deflate.Fast tbiRaw
      val okBai =
        expectBio ("bai-1e8-bins", [BioError.LimitExceeded],
                   fn () => BioIndex.decodeBai BioLimits.defaultLimits baiBytes)
      val okCsi =
        expectBio ("csi-1e8-bins", [BioError.LimitExceeded],
                   fn () => BioIndex.decodeCsi BioLimits.defaultLimits csiBytes)
      val okTbi =
        expectBio ("tbi-1e8-bins", [BioError.LimitExceeded],
                   fn () => BioIndex.decodeTbi BioLimits.defaultLimits tbiBytes)
    in
      okBai andalso okCsi andalso okTbi
    end

  (* ---- Bomb 7: Cyclic GFF3 Parent graph & 10,000-deep chain ---- *)

  fun testBomb7GffCycleAndDepth () : bool =
    let
      fun mkGffRec (id : string, parentOpt : string option) : BioGff.record =
        let
          val attrs =
            case parentOpt of
              NONE => [("ID", [id])]
            | SOME p => [("ID", [id]), ("Parent", [p])]
        in
          {region = BioCoord.makeRegion {
             chrom = "chr1",
             span = BioCoord.fromZeroHalfOpen {start = Int64.fromInt 0, stop = Int64.fromInt 100},
             strand = BioCoord.Plus
           },
           source = ".",
           featureType = "mRNA",
           score = NONE,
           phase = NONE,
           attributes = attrs}
        end
      val cyclicRecs = [mkGffRec ("A", SOME "B"), mkGffRec ("B", SOME "A")]
      val okCycle =
        expectBio ("gff3-parent-cycle", [BioError.Format],
                   fn () => BioGff.buildGeneModels BioLimits.defaultLimits cyclicRecs)

      val deepRecs =
        List.tabulate (10000, fn i =>
          if i = 0 then
            {region = BioCoord.makeRegion {
               chrom = "chr1",
               span = BioCoord.fromZeroHalfOpen {start = Int64.fromInt 0, stop = Int64.fromInt 100},
               strand = BioCoord.Plus
             },
             source = ".", featureType = "gene", score = NONE, phase = NONE,
             attributes = [("ID", ["n0"])]}
          else
            mkGffRec ("n" ^ Int.toString i, SOME ("n" ^ Int.toString (i - 1))))
      val okDepth =
        expectBio ("gff3-10k-depth", [BioError.LimitExceeded],
                   fn () => BioGff.buildGeneModels BioLimits.defaultLimits deepRecs)
    in
      okCycle andalso okDepth
    end

  (* ---- Bomb 8: Deeply nested Newick (depth 20,000) & recursive NEXUS comment ---- *)

  fun testBomb8PhyloDepth () : bool =
    let
      val newickBomb = repeatStr ("(", 20000) ^ "A,B" ^ repeatStr (")", 20000) ^ ";"
      val okNewick =
        expectBio ("newick-depth-20k", [BioError.LimitExceeded],
                   fn () => BioPhylo.parseNewick BioLimits.defaultLimits newickBomb)

      val nexusBomb =
        "#NEXUS\n" ^ repeatStr ("[", 20000) ^ repeatStr ("]", 20000) ^
        "BEGIN TAXA; DIMENSIONS NTAX=1; TAXLABELS A; END;\n"
      val okNexus =
        expectBio ("nexus-comment-depth-20k", [BioError.LimitExceeded],
                   fn () => BioPhylo.parseNexus BioLimits.defaultLimits nexusBomb)
    in
      okNewick andalso okNexus
    end

  (* ---- Bomb 9: BigWig zoomLevels = 65535, ZLIB inflation bomb, cyclic R-tree ---- *)

  fun testBomb9BigWig () : bool =
    let
      (* 9a. Header declaring zoomLevels = 65535 *)
      val zoomBomb =
        let val b = ByteBuf.new 64
        in
          ByteBuf.pushU32LE (b, 0wx888FFC26 : Word32.word); (* BigWig magic *)
          ByteBuf.pushU16LE (b, 4);     (* version *)
          ByteBuf.pushU16LE (b, 65535); (* zoomLevels *)
          ByteBuf.pushZeros (b, 56);
          ByteBuf.toVector b
        end
      val okZoom =
        expectBio ("bigwig-zoom-65535", [BioError.LimitExceeded],
                   fn () => BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromBytes zoomBomb))

      (* Write a small valid BigWig to mutate for 9b & 9c *)
      val wCfg = BioBigWig.defaultWriteConfig [("chr1", Int64.fromInt 100000)]
      val ivs = List.tabulate (40, fn i =>
        {region = BioCoord.makeRegion {
           chrom = "chr1",
           span = BioCoord.fromZeroHalfOpen {
             start = Int64.fromInt (i * 100),
             stop = Int64.fromInt (i * 100 + 50)
           },
           strand = BioCoord.Unstranded
         },
         value = Real.fromInt (i + 1)})
      val (bwSink, getBwBytes) = ByteSink.toBytes ()
      val () = BioBigWig.writeBigWig wCfg (ivs, bwSink)
      val bwBytes = getBwBytes ()

      (* 9b. Cyclic R-tree node pointer *)
      val idxOff = IntInf.toInt (Binary.getU64LE (bwBytes, 24))
      val rootOff = idxOff + 48
      val cyclicArr = Word8Array.tabulate (Word8Vector.length bwBytes, fn i => Word8Vector.sub (bwBytes, i))
      val () = (
        Binary.setU8 (cyclicArr, rootOff, 0); (* isLeaf = false *)
        Binary.setU8 (cyclicArr, rootOff + 1, 0);
        Binary.setU16LE (cyclicArr, rootOff + 2, 1); (* count = 1 *)
        Binary.setU32LE (cyclicArr, rootOff + 4, 0w0 : Word32.word); (* startChrom *)
        Binary.setU32LE (cyclicArr, rootOff + 8, 0w0 : Word32.word); (* startBase *)
        Binary.setU32LE (cyclicArr, rootOff + 12, 0w0 : Word32.word); (* endChrom *)
        Binary.setU32LE (cyclicArr, rootOff + 16, 0w100000 : Word32.word); (* endBase *)
        Binary.setU64LE (cyclicArr, rootOff + 20, IntInf.fromInt rootOff) (* cyclic self pointer! *)
      )
      val cyclicBytes = Word8Array.vector cyclicArr
      val queryReg = BioCoord.makeRegion {
        chrom = "chr1",
        span = BioCoord.fromZeroHalfOpen {start = Int64.fromInt 0, stop = Int64.fromInt 1000},
        strand = BioCoord.Unstranded
      }
      val okCyclic =
        expectBio ("bigwig-cyclic-rtree", [BioError.Format, BioError.LimitExceeded],
                   fn () =>
                     let val r = BioBigWig.openReader BioLimits.defaultLimits (ByteSource.fromBytes cyclicBytes)
                     in
                       (ignore (BioBigWig.queryWig (r, queryReg)); BioBigWig.closeReader r)
                       handle ex => ((BioBigWig.closeReader r handle _ => ()); raise ex)
                     end)

      (* 9c. BigWig ZLIB block inflating past tight maxRecordBytes *)
      val tightRecLim = defaultPlus {
        maxBgzf = NONE, maxLine = NONE,
        maxRec = SOME (IntInf.fromInt 64),
        maxSliceRecs = NONE
      }
      val okZlibCap =
        expectBio ("bigwig-zlib-cap", [BioError.LimitExceeded],
                   fn () =>
                     let val r = BioBigWig.openReader tightRecLim (ByteSource.fromBytes bwBytes)
                     in
                       (ignore (BioBigWig.queryWig (r, queryReg)); BioBigWig.closeReader r)
                       handle ex => ((BioBigWig.closeReader r handle _ => ()); raise ex)
                     end)
    in
      okZoom andalso okCyclic andalso okZlibCap
    end

  (* ---- Bomb 10: Oversized single-line FASTA / FASTQ / VCF exceeding maxLineBytes ---- *)

  fun testBomb10SingleLine () : bool =
    let
      val lim = defaultPlus {
        maxBgzf = NONE,
        maxLine = SOME 4096,
        maxRec = NONE, maxSliceRecs = NONE
      }
      val longSeq = repeatStr ("A", 16384)
      val fastaText = ">chr1\n" ^ longSeq ^ "\n"
      val okFasta =
        expectBio ("fasta-line-cap", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioFasta.openReader {
                         alphabet = BioSeq.Dna, mode = BioError.Strict, limits = lim
                       } (ByteSource.fromBytes (Byte.stringToBytes fastaText))
                     in
                       drainReader (BioFasta.nextRecord, BioFasta.closeReader, r)
                     end)

      val longQual = repeatStr ("I", 16384)
      val fastqText = "@r1\n" ^ longSeq ^ "\n+\n" ^ longQual ^ "\n"
      val okFastq =
        expectBio ("fastq-line-cap", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioFastq.openReader {
                         alphabet = BioSeq.Dna,
                         qualEncoding = BioSeq.Phred33,
                         mode = BioError.Strict,
                         limits = lim
                       } (ByteSource.fromBytes (Byte.stringToBytes fastqText))
                     in
                       drainReader (BioFastq.nextRecord, BioFastq.closeReader, r)
                     end)

      val vcfText =
        "##fileformat=VCFv4.2\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n" ^
        "chr1\t10\t.\tA\tG\t30\tPASS\tDP=" ^ repeatStr ("9", 16384) ^ "\n"
      val okVcf =
        expectBio ("vcf-line-cap", [BioError.LimitExceeded],
                   fn () =>
                     let
                       val r = BioVcf.openReader {mode = BioError.Strict, limits = lim}
                                 (ByteSource.fromBytes (Byte.stringToBytes vcfText))
                     in
                       drainReader (BioVcf.nextRecord, BioVcf.closeReader, r)
                     end)
    in
      okFasta andalso okFastq andalso okVcf
    end

  (* ---- Bomb 11: Dense pairwise alignment m * n > maxAlignmentCells ---- *)

  fun testBomb11AlignCells () : bool =
    let
      val seq20k = BioSeq.fromString BioSeq.Dna (repeatStr ("ACGT", 5000)) (* 20,000 bp -> 4e8 cells > 1e8 *)
      val cfg : BioAlign.align_config = {
        mode = BioAlign.Global,
        matrix = BioAlign.ednafull,
        gaps = BioAlign.LinearGap 1,
        strategy = BioAlign.ExactDp,
        limits = BioLimits.defaultLimits
      }
    in
      expectBio ("align-cells-4e8-precheck", [BioError.LimitExceeded],
                 fn () => BioAlign.align cfg (seq20k, seq20k))
    end

  (* ---- Bomb 12: Truncated or CRC-corrupted BGZF / BAM / BCF / CRAM ---- *)

  fun flipByte (v : Word8Vector.vector, idx : int) : Word8Vector.vector =
    Word8Vector.tabulate (Word8Vector.length v, fn i =>
      if i = idx then Word8.xorb (Word8Vector.sub (v, i), 0wxFF)
      else Word8Vector.sub (v, i))

  fun prefixBytes (v : Word8Vector.vector, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME (Int.min (len, Word8Vector.length v))))

  fun testBomb12CorruptTruncated () : bool =
    let
      (* 12a. BGZF CRC corruption *)
      val bg = BioBgzf.compress Deflate.Default (Byte.stringToBytes "hello bgzf payload")
      val bgBadCrc = flipByte (bg, Word8Vector.length bg - 28 - 6)
      val okBgzfCrc =
        expectBio ("bgzf-crc-corrupt", [BioError.Checksum, BioError.Codec],
                   fn () => BioBgzf.decompress BioLimits.defaultLimits bgBadCrc)

      (* 12b. Truncated BAM *)
      val samHdr : BioSam.header = {
        version = "1.6", sortOrder = BioSam.SortCoordinate, groupOrder = NONE,
        refSeqs = Vector.fromList [{name = "chr1", length = Int64.fromInt 1000, md5 = NONE, uri = NONE, extra = []}],
        readGroups = [], programs = [], comments = []
      }
      val (bamSink, getBam) = ByteSink.toBytes ()
      val bw = BioBam.openWriter BioBam.defaultWriteConfig (samHdr, bamSink)
      val _ = BioBam.finishWriter bw
      val bamTrunc = prefixBytes (getBam (), 12)
      val okBamTrunc =
        expectBio ("bam-truncated", [BioError.Format, BioError.Codec, BioError.Checksum],
                   fn () => BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamTrunc))

      (* 12c. Truncated & CRC-corrupted BCF *)
      val vcfHdr : BioVcf.header = {
        fileFormat = "VCFv4.2",
        contigs = Vector.fromList [{id = "chr1", length = SOME (Int64.fromInt 1000), extra = []}],
        filters = [], infos = [], formats = [], alts = [], otherMeta = [],
        samples = Vector.fromList []
      }
      val (bcfSink, getBcf) = ByteSink.toBytes ()
      val bcfW = BioBcf.openWriter BioBcf.defaultWriteConfig (vcfHdr, bcfSink)
      val _ = BioBcf.finishWriter bcfW
      val bcfBytes = getBcf ()
      val bcfTrunc = prefixBytes (bcfBytes, 14)
      val bcfBadCrc = flipByte (bcfBytes, Word8Vector.length bcfBytes - 28 - 6)
      val okBcf =
        expectBio ("bcf-truncated", [BioError.Format, BioError.Codec, BioError.Checksum],
                   fn () => BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfTrunc))
        andalso
        expectBio ("bcf-crc-corrupt", [BioError.Checksum, BioError.Codec],
                   fn () => BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromBytes bcfBadCrc))

      (* 12d. Truncated CRAM *)
      val (cramSink, getCram) = ByteSink.toBytes ()
      val cw = BioCram.openWriter (BioCram.defaultWriteConfig BioCram.NoReference) (samHdr, cramSink)
      val _ = BioCram.finishWriter cw
      val cramTrunc = prefixBytes (getCram (), 30)
      val okCram =
        expectBio ("cram-truncated", [BioError.Format, BioError.Codec, BioError.Checksum],
                   fn () => BioCram.openReader (BioCram.defaultReadConfig BioCram.NoReference)
                              (ByteSource.fromBytes cramTrunc))
    in
      okBgzfCrc andalso okBamTrunc andalso okBcf andalso okCram
    end

  (* ---- Streaming Proof 1: 1,000,000 FASTQ reads in 16 MiB fixed heap ---- *)

  fun testStream1Fastq1M () : bool * int * real =
    withTmpFile ("_bio_1m.fq", fn path =>
      let
        val t0 = Time.now ()
        val oneRead = "@r\nACGTACGTACGTACGTACGT\n+\nIIIIIIIIIIIIIIIIIIII\n"
        val chunk100 = repeatStr (oneRead, 100) (* 100 reads = 4800 bytes *)
        val sink = ByteSink.toFile path
        fun writeLoop 0 = ()
          | writeLoop n = (ByteSink.writeString (sink, chunk100); writeLoop (n - 1))
        val () = writeLoop 10000 (* 100 * 10,000 = 1,000,000 reads *)
        val () = ByteSink.close sink

        val live1 = sampleLiveBytes ()
        val r = BioFastq.openReader BioFastq.defaultReadConfig (ByteSource.fromFile path)
        val summary =
          (BioFastq.summarizeReader r)
          handle ex => ((BioFastq.closeReader r handle _ => ()); raise ex)
        val () = BioFastq.closeReader r
        val live2 = sampleLiveBytes ()
        val maxLive = Int.max (live1, live2)
        val dtSec = Real.fromLargeInt (Time.toMilliseconds (Time.- (Time.now (), t0))) / 1000.0
        val ok =
          #readCount summary = IntInf.fromInt 1000000
          andalso #totalBases summary = IntInf.fromInt 20000000
          andalso maxLive < 16 * 1024 * 1024
      in
        (ok, maxLive, dtSec)
      end)

  (* ---- Streaming Proof 2: 1,000,000 BAM records in 16 MiB fixed heap ---- *)

  fun testStream2Bam1M () : bool * int * real =
    withTmpFile ("_bio_1m.bam", fn path =>
      let
        val t0 = Time.now ()
        val hdr : BioSam.header = {
          version = "1.6",
          sortOrder = BioSam.SortCoordinate,
          groupOrder = NONE,
          refSeqs = Vector.fromList [{name = "chr1", length = Int64.fromInt 50000000, md5 = NONE, uri = NONE, extra = []}],
          readGroups = [],
          programs = [],
          comments = []
        }
        val readSeq = BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGTACGT"
        val readQual = BioSeq.qualFromString BioSeq.Phred33 "IIIIIIIIIIIIIIIIIIII"
        val tmplRec : BioSam.record = {
          qname = "r",
          flag = 0w0,
          refId = SOME 0,
          pos = SOME (BioCoord.posFromZero (Int64.fromInt 100)),
          mapq = SOME 60,
          cigar = [BioSam.Match 20],
          mateRefId = NONE,
          matePos = NONE,
          tlen = Int64.fromInt 0,
          seq = SOME readSeq,
          qual = SOME readQual,
          aux = []
        }
        val sink = ByteSink.toFile path
        val w = BioBam.openWriter {level = Deflate.Store, index = BioBam.WriteIndexNone} (hdr, sink)
        fun writeLoop 0 = ()
          | writeLoop n = (BioBam.writeRecord (w, tmplRec); writeLoop (n - 1))
        val () = writeLoop 1000000
        val _ = BioBam.finishWriter w

        val live1 = sampleLiveBytes ()
        val r = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromFile path)
        val fs =
          (BioBam.computeFlagstat r)
          handle ex => ((BioBam.closeReader r handle _ => ()); raise ex)
        val () = BioBam.closeReader r
        val live2 = sampleLiveBytes ()
        val maxLive = Int.max (live1, live2)
        val dtSec = Real.fromLargeInt (Time.toMilliseconds (Time.- (Time.now (), t0))) / 1000.0
        val ok =
          #total fs = IntInf.fromInt 1000000
          andalso #mapped fs = IntInf.fromInt 1000000
          andalso maxLive < 16 * 1024 * 1024
      in
        (ok, maxLive, dtSec)
      end)

  (* ---- Streaming Proof 3: 1,000,000 BCF records in 16 MiB fixed heap ---- *)

  fun testStream3Bcf1M () : bool * int * real =
    withTmpFile ("_bio_1m.bcf", fn path =>
      let
        val t0 = Time.now ()
        val vcfHdr : BioVcf.header = {
          fileFormat = "VCFv4.2",
          contigs = Vector.fromList [{id = "chr1", length = SOME (Int64.fromInt 50000000), extra = []}],
          filters = [], infos = [], formats = [], alts = [], otherMeta = [],
          samples = Vector.fromList []
        }
        val tmplRec : BioVcf.record = {
          chrom = "chr1",
          pos = BioCoord.posFromZero (Int64.fromInt 100),
          ids = [],
          refAllele = "A",
          altAlleles = [BioVcf.AltBases "G"],
          qual = SOME 30.0,
          filters = [],
          info = [],
          formatKeys = [],
          samples = Vector.fromList []
        }
        val sink = ByteSink.toFile path
        val w = BioBcf.openWriter {level = Deflate.Store, buildCsi = NONE} (vcfHdr, sink)
        fun writeLoop 0 = ()
          | writeLoop n = (BioBcf.writeRecord (w, tmplRec); writeLoop (n - 1))
        val () = writeLoop 1000000
        val _ = BioBcf.finishWriter w

        val live1 = sampleLiveBytes ()
        val r = BioBcf.openReader BioBcf.defaultReadConfig (ByteSource.fromFile path)
        fun countLoop (acc : int) : int =
          case BioBcf.nextRecord r of
            NONE => acc
          | SOME _ => countLoop (acc + 1)
        val nRead =
          (countLoop 0)
          handle ex => ((BioBcf.closeReader r handle _ => ()); raise ex)
        val () = BioBcf.closeReader r
        val live2 = sampleLiveBytes ()
        val maxLive = Int.max (live1, live2)
        val dtSec = Real.fromLargeInt (Time.toMilliseconds (Time.- (Time.now (), t0))) / 1000.0
        val ok =
          nRead = 1000000
          andalso maxLive < 16 * 1024 * 1024
      in
        (ok, maxLive, dtSec)
      end)

  fun fmtMiB (b : int) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) (Real.fromInt b / 1048576.0)

  fun fmtSec (s : real) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) s

  fun main () : unit =
    let
      val (s1Ok, s1Live, s1Sec) = testStream1Fastq1M ()
      val (s2Ok, s2Live, s2Sec) = testStream2Bam1M ()
      val (s3Ok, s3Live, s3Sec) = testStream3Bcf1M ()
      val maxLive = Int.max (s1Live, Int.max (s2Live, s3Live))
    in
      BombHarness.runSuite {
        suite = "bio-bomb-bound",
        checks = [
          ("bgzf-bomb", testBomb1Bgzf),
          ("gzip-auto-reader-bomb", testBomb2GzipAutoReader),
          ("bam-header-bomb", testBomb3BamHeader),
          ("bam-sam-record-bomb", testBomb4BamSamRecord),
          ("cram-slice-bomb", testBomb5CramSlice),
          ("index-bins-bomb", testBomb6IndexBins),
          ("gff3-cycle-and-depth", testBomb7GffCycleAndDepth),
          ("phylo-depth-bomb", testBomb8PhyloDepth),
          ("bigwig-bomb", testBomb9BigWig),
          ("single-line-bomb", testBomb10SingleLine),
          ("alignment-cells-bomb", testBomb11AlignCells),
          ("corrupt-truncated-hts", testBomb12CorruptTruncated),
          ("stream-1m-fastq", fn () => s1Ok),
          ("stream-1m-bam", fn () => s2Ok),
          ("stream-1m-bcf", fn () => s3Ok)
        ]
      };
      print ("INFO bio-bomb-bound: maxLive=" ^ fmtMiB maxLive ^ " MiB" ^
             " (fastq1M=" ^ fmtMiB s1Live ^ " MiB in " ^ fmtSec s1Sec ^ "s, " ^
             "bam1M=" ^ fmtMiB s2Live ^ " MiB in " ^ fmtSec s2Sec ^ "s, " ^
             "bcf1M=" ^ fmtMiB s3Live ^ " MiB in " ^ fmtSec s3Sec ^ "s)\n")
    end
end

val () = BioBombBound.main ()
