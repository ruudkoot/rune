(* libraries: test/unit binary checksum compress io bio bio/io *)
(* Unit tests for BioBgzf, BioIndex, BioFasta, and BioFastq. *)
structure BioBgzfFastxTests =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun i64 s =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad int64: " ^ s)

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  fun isBioError (e : exn) : bool =
    case e of
      BioError.BioError _ => true
    | _ => false

  (* Deterministic pseudo-random incompressible byte vector via LCG *)
  fun pseudoRandomBytes (n : int) : Word8Vector.vector =
    let
      val state = ref (0w123456789 : Word32.word)
      val mul : Word32.word = 0w1664525
      val add : Word32.word = 0w1013904223
    in
      Word8Vector.tabulate (n, fn _ =>
        let
          val s = Word32.+ (Word32.* (!state, mul), add)
          val () = state := s
        in
          Word8.fromLarge (Word32.toLarge (Word32.>> (s, 0w24)))
        end)
    end

  (* ---- 1. BioBgzf ---- *)
  fun testBioBgzf () =
    let
      (* Multi-block splitting on >64 KB incompressible data *)
      val rawBig = pseudoRandomBytes 150000
      val bgzfBig = BioBgzf.compress Deflate.Default rawBig
      val roundBig = BioBgzf.decompress BioLimits.defaultLimits bgzfBig

      (* Streaming writer + GZI + seekVoffset *)
      val (sink, getBytes) = ByteSink.toBytes ()
      val w = BioBgzf.openWriter {level = Deflate.Default, buildGzi = true} sink
      val vo0 = BioBgzf.writerVoffset w
      val () = BioBgzf.writeString (w, "line-one\n")
      val () = BioBgzf.flushBlock w
      val vo1 = BioBgzf.writerVoffset w
      val () = BioBgzf.writeBytes (w, Byte.stringToBytes "line-two\r\n")
      val () = BioBgzf.writeSlice (w, Word8VectorSlice.full (Byte.stringToBytes "line-three\n"))
      val gziOpt = BioBgzf.finishWriter w
      val gzi = case gziOpt of SOME g => g | NONE => raise Fail "expected gzi"
      val bgzfBytes = getBytes ()

      (* GZI roundtrip + buildGzi + uncompressedToVoffset *)
      val gziEnc = BioBgzf.encodeGzi gzi
      val gziDec = BioBgzf.decodeGzi gziEnc
      val gziBuilt = BioBgzf.buildGzi BioLimits.defaultLimits (ByteSource.fromBytes bgzfBytes)
      val voAt9 = BioBgzf.uncompressedToVoffset (gziDec, IntInf.fromInt 9)

      (* Reader sequential + seekVoffset *)
      val r = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromBytes bgzfBytes)
      val hasEof = BioBgzf.hasEofMarker r
      val l1 = BioBgzf.readLine r
      val l2 = BioBgzf.readLine r
      val l3 = BioBgzf.readLine r
      val lEof = BioBgzf.readLine r
      val () = BioBgzf.seekVoffset (r, vo1)
      val curVo = BioBgzf.currentVoffset r
      val l2Again = BioBgzf.readLine r
      val () = BioBgzf.seekVoffset (r, vo0)
      val exactHead = BioBgzf.readExact (r, 8)
      val () = BioBgzf.closeReader r

      (* openAutoReader: Plain, Gzip, Bgzf *)
      val txt = "alpha\nbeta\ngamma\n"
      val txtBytes = Byte.stringToBytes txt
      val gzBytes = Gzip.compress Deflate.Default txtBytes
      val bgBytes = BioBgzf.compress Deflate.Default txtBytes

      fun drainAuto (srcBytes : Word8Vector.vector) =
        let
          val ar = BioBgzf.openAutoReader BioLimits.defaultLimits (ByteSource.fromBytes srcBytes)
          val k = BioBgzf.autoKind ar
          val a = BioBgzf.autoReadLine ar
          val b = BioBgzf.autoReadLine ar
          val c = BioBgzf.autoReadBytes (ar, 100)
          val () = BioBgzf.autoClose ar
        in
          (k, a, b, Byte.bytesToString c)
        end
      val resPlain = drainAuto txtBytes
      val resGzip = drainAuto gzBytes
      val resBgzf = drainAuto bgBytes

      (* Bomb / tight limit check *)
      val tightLim : BioLimits.limits = {
        maxSequenceBytes = #maxSequenceBytes BioLimits.defaultLimits,
        maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
        maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
        maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
        maxBgzfDecompressedBytes = SOME (IntInf.fromInt 1000),
        maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
        maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
        maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
        maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
        maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
        maxAuxTags = #maxAuxTags BioLimits.defaultLimits
      }
      (* Regression: writerVoffset sampled across >32KB incompressible blocks (incl. 32768..65536) *)
      val (splitSink, getSplitBytes) = ByteSink.toBytes ()
      val sw = BioBgzf.openWriter {level = Deflate.Default, buildGzi = true} splitSink
      val stepSize = 10000
      val nSteps = 150000 div stepSize
      val sampledVos = List.tabulate (nSteps, fn i =>
        let
          val off = i * stepSize
          val vo = BioBgzf.writerVoffset sw
          val sl = Word8VectorSlice.slice (rawBig, off, SOME stepSize)
          val () = BioBgzf.writeSlice (sw, sl)
        in
          (off, vo)
        end)
      val _ = BioBgzf.finishWriter sw
      val splitBytes = getSplitBytes ()
      val sr = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromBytes splitBytes)
      val splitSeekOk = List.all (fn (off, vo) =>
        let
          val () = BioBgzf.seekVoffset (sr, vo)
          val got = BioBgzf.readBytes (sr, 64)
          val exp = Word8VectorSlice.vector (Word8VectorSlice.slice (rawBig, off, SOME 64))
        in
          got = exp
        end) sampledVos
      val () = BioBgzf.closeReader sr

      (* Corrupt a byte in bgzfBytes to trigger Checksum or Codec error *)
      val corrupted = Word8Vector.tabulate (Word8Vector.length bgzfBytes, fn i =>
        if i = Word8Vector.length bgzfBytes - 35 then Word8.xorb (Word8Vector.sub (bgzfBytes, i), 0wxFF)
        else Word8Vector.sub (bgzfBytes, i))

      (* Regression: leading empty BGZF block + concatenated multi-member BGZF + buildGzi *)
      val concatBgzf = Word8Vector.concat [BioBgzf.eofMarker, bgzfBytes]
      val concatDecomp = BioBgzf.decompress BioLimits.defaultLimits concatBgzf
      val concatGzi = BioBgzf.buildGzi BioLimits.defaultLimits (ByteSource.fromBytes concatBgzf)
      val concatVo0 = BioBgzf.uncompressedToVoffset (concatGzi, IntInf.fromInt 0)
      val concatR = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromBytes concatBgzf)
      val () = BioBgzf.seekVoffset (concatR, concatVo0)
      val concatLine1 = BioBgzf.readLine concatR
      val () = BioBgzf.closeReader concatR

      (* Regression: BGZF block with >64 bytes of FEXTRA before BC subfield *)
      val bigExtraBgzf =
        let
          val payload = Byte.stringToBytes "hello-extra\n"
          val deflated = Deflate.compress Deflate.Default payload
          val padSubLen = 60
          val xlen = 4 + padSubLen + 6
          val totalLen = 12 + xlen + Word8Vector.length deflated + 8
          val bsize = totalLen - 1
          val crc = Crc32.compute payload
          val isize = Word32.fromInt (Word8Vector.length payload)
          val buf = ByteBuf.new totalLen
          fun pushZeros 0 = ()
            | pushZeros k = (ByteBuf.pushByte (buf, 0w0); pushZeros (k - 1))
        in
          ByteBuf.pushByte (buf, 0wx1F); ByteBuf.pushByte (buf, 0wx8B);
          ByteBuf.pushByte (buf, 0wx08); ByteBuf.pushByte (buf, 0wx04);
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
          ByteBuf.pushByte (buf, 0wx00); ByteBuf.pushByte (buf, 0wxFF);
          ByteBuf.pushU16LE (buf, xlen);
          (* Padding subfield XX of length 60 *)
          ByteBuf.pushByte (buf, 0wx58); ByteBuf.pushByte (buf, 0wx58);
          ByteBuf.pushU16LE (buf, padSubLen);
          pushZeros padSubLen;
          (* BC subfield past byte 64 *)
          ByteBuf.pushByte (buf, 0wx42); ByteBuf.pushByte (buf, 0wx43);
          ByteBuf.pushU16LE (buf, 2); ByteBuf.pushU16LE (buf, bsize);
          ByteBuf.pushBytes (buf, deflated);
          ByteBuf.pushU32LE (buf, crc);
          ByteBuf.pushU32LE (buf, isize);
          Word8Vector.concat [ByteBuf.toVector buf, BioBgzf.eofMarker]
        end
      val bigExtraAr = BioBgzf.openAutoReader BioLimits.defaultLimits (ByteSource.fromBytes bigExtraBgzf)
      val bigExtraKind = BioBgzf.autoKind bigExtraAr
      val bigExtraLine = BioBgzf.autoReadLine bigExtraAr
      val () = BioBgzf.autoClose bigExtraAr

      (* Regression: malformed BGZF block with bsize+1 < 12+xlen+10 *)
      val badBsizeBgzf =
        let
          val buf = ByteBuf.new 40
        in
          ByteBuf.pushByte (buf, 0wx1F); ByteBuf.pushByte (buf, 0wx8B);
          ByteBuf.pushByte (buf, 0wx08); ByteBuf.pushByte (buf, 0wx04);
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
          ByteBuf.pushByte (buf, 0wx00); ByteBuf.pushByte (buf, 0wxFF);
          ByteBuf.pushU16LE (buf, 20); (* xlen = 20 -> min block size = 42 *)
          ByteBuf.pushByte (buf, 0wx42); ByteBuf.pushByte (buf, 0wx43);
          ByteBuf.pushU16LE (buf, 2); ByteBuf.pushU16LE (buf, 27); (* blockSize = 28 < 42 *)
          ByteBuf.pushByte (buf, 0wx58); ByteBuf.pushByte (buf, 0wx58);
          ByteBuf.pushU16LE (buf, 10);
          ByteBuf.pushBytes (buf, Word8Vector.tabulate (10, fn _ => 0w0));
          ByteBuf.pushByte (buf, 0wx03); ByteBuf.pushByte (buf, 0w0);
          ByteBuf.pushU32LE (buf, 0w0 : Word32.word); ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
          ByteBuf.toVector buf
        end

      (* Regression: BGZF block with ISIZE > 65536 *)
      val badIsizeBgzf =
        Word8Vector.tabulate (Word8Vector.length BioBgzf.eofMarker, fn i =>
          if i = 26 then 0wx02 else Word8Vector.sub (BioBgzf.eofMarker, i))
    in
      check ("BioBgzf eofMarker is 28 bytes and sniffKind classifies Bgzf/Gzip/Plain",
             Word8Vector.length BioBgzf.eofMarker = 28
             andalso BioBgzf.maxBlockPayload = 65536
             andalso BioBgzf.sniffKind bgzfBytes = BioBgzf.Bgzf
             andalso BioBgzf.sniffKind gzBytes = BioBgzf.Gzip
             andalso BioBgzf.sniffKind txtBytes = BioBgzf.Plain);
      check ("BioBgzf multi-block incompressible >64KB roundtrip",
             roundBig = rawBig
             andalso Vector.length (#entries (BioBgzf.buildGzi BioLimits.defaultLimits (ByteSource.fromBytes bgzfBig))) = 2);
      check ("BioBgzf voffset packing & compare",
             BioBgzf.voffsetCoffset vo1 > BioBgzf.voffsetCoffset vo0
             andalso BioBgzf.voffsetUoffset (BioBgzf.makeVoffset {coffset = IntInf.fromInt 123, uoffset = 456}) = 456
             andalso BioBgzf.compareVoffset (vo0, vo1) = LESS
             andalso BioBgzf.voffsetFromWord64 (BioBgzf.voffsetToWord64 vo1) = vo1);
      check ("BioBgzf streaming reader, seekVoffset, GZI roundtrip",
             hasEof
             andalso l1 = SOME "line-one"
             andalso l2 = SOME "line-two"
             andalso l3 = SOME "line-three"
             andalso lEof = NONE
             andalso curVo = vo1
             andalso l2Again = SOME "line-two"
             andalso Byte.bytesToString exactHead = "line-one"
             andalso Vector.length (#entries gziDec) = Vector.length (#entries gzi)
             andalso Vector.length (#entries gziBuilt) = Vector.length (#entries gzi)
             andalso voAt9 = vo1);
      check ("BioBgzf openAutoReader handles Plain, Gzip, Bgzf",
             resPlain = (BioBgzf.Plain, SOME "alpha", SOME "beta", "gamma\n")
             andalso resGzip = (BioBgzf.Gzip, SOME "alpha", SOME "beta", "gamma\n")
             andalso resBgzf = (BioBgzf.Bgzf, SOME "alpha", SOME "beta", "gamma\n"));
      check ("BioBgzf writerVoffset + seekVoffset across >32KB incompressible split blocks",
             splitSeekOk);
      check ("BioBgzf leading empty block GZI & >64-byte FEXTRA sniffing",
             Byte.bytesToString concatDecomp = "line-one\nline-two\r\nline-three\n"
             andalso concatLine1 = SOME "line-one"
             andalso bigExtraKind = BioBgzf.Bgzf
             andalso bigExtraLine = SOME "hello-extra");
      Expect.raises ("BioBgzf.seekVoffset rejects uoff == blockUncompLen on non-empty block",
        isBioErrorKind BioError.Coordinate,
        fn () =>
          let
            val r2 = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromBytes bgzfBytes)
            val badVo = BioBgzf.makeVoffset {coffset = IntInf.fromInt 0, uoffset = 9}
          in
            (BioBgzf.seekVoffset (r2, badVo); BioBgzf.closeReader r2)
            handle exn => (BioBgzf.closeReader r2 handle _ => (); raise exn)
          end);
      Expect.raises ("BioBgzf.buildGzi rejects bsize+1 < 12+xlen+10",
        isBioErrorKind BioError.Codec,
        fn () => BioBgzf.buildGzi BioLimits.defaultLimits (ByteSource.fromBytes badBsizeBgzf));
      Expect.raises ("BioBgzf.decompress rejects ISIZE > 65536",
        isBioErrorKind BioError.Codec,
        fn () => BioBgzf.decompress BioLimits.defaultLimits badIsizeBgzf);
      Expect.raises ("BioBgzf.decompress enforces maxBgzfDecompressedBytes",
        isBioErrorKind BioError.LimitExceeded,
        fn () => BioBgzf.decompress tightLim bgzfBig);
      Expect.raises ("BioBgzf.decompress detects corrupted block",
        isBioError,
        fn () => BioBgzf.decompress BioLimits.defaultLimits corrupted)
    end

  (* ---- 2. BioIndex ---- *)
  fun testBioIndex () =
    let
      val sp = BioCoord.fromZeroHalfOpen {start = i64 "10000", stop = i64 "25000"}
      val b = BioIndex.reg2bin {minShift = 14, depth = 5} sp
      val bs = BioIndex.reg2bins {minShift = 14, depth = 5} sp

      (* CSI > 512 Mbp coordinate *)
      val bigSp = BioCoord.fromZeroHalfOpen {start = i64 "3000000000", stop = i64 "3000050000"}
      val bigBin = BioIndex.reg2bin {minShift = 14, depth = 7} bigSp
      val bigBins = BioIndex.reg2bins {minShift = 14, depth = 7} bigSp

      (* mergeChunks *)
      val c1 = {start = BioBgzf.makeVoffset {coffset = IntInf.fromInt 100, uoffset = 0},
                stop = BioBgzf.makeVoffset {coffset = IntInf.fromInt 200, uoffset = 10}}
      val c2 = {start = BioBgzf.makeVoffset {coffset = IntInf.fromInt 200, uoffset = 10},
                stop = BioBgzf.makeVoffset {coffset = IntInf.fromInt 300, uoffset = 0}}
      val c3 = {start = BioBgzf.makeVoffset {coffset = IntInf.fromInt 500, uoffset = 0},
                stop = BioBgzf.makeVoffset {coffset = IntInf.fromInt 600, uoffset = 5}}
      val merged = BioIndex.mergeChunks [c3, c2, c1]

      (* .fai *)
      val faiText = "chr1\t1000\t6\t60\t61\nchr2\t500\t1030\t60\t61\n"
      val fai = BioIndex.parseFai faiText
      val faiStr = BioIndex.formatFai fai
      val fai2 = BioIndex.parseFai faiStr

      (* .bai roundtrip & query *)
      val bin1 : BioIndex.bin = {binId = b, loffset = NONE, chunks = Vector.fromList [c1]}
      val meta1 : BioIndex.ref_meta = {
        unmappedBegin = BioBgzf.makeVoffset {coffset = IntInf.fromInt 700, uoffset = 0},
        unmappedEnd = BioBgzf.makeVoffset {coffset = IntInf.fromInt 800, uoffset = 0},
        mappedCount = 0w42,
        unmappedCount = 0w3
      }
      val ref1 : BioIndex.ref_index = {
        bins = Vector.fromList [bin1],
        linearOffsets = Vector.fromList [BioBgzf.makeVoffset {coffset = IntInf.fromInt 100, uoffset = 0}],
        meta = SOME meta1
      }
      val bai : BioIndex.bai = {refs = Vector.fromList [ref1], noCoordUnmapped = SOME 0w5}
      val baiDec = BioIndex.decodeBai BioLimits.defaultLimits (BioIndex.encodeBai bai)
      val baiHits = BioIndex.queryBai (baiDec, 0, sp)

      (* .csi roundtrip & query *)
      val csiBin : BioIndex.bin = {
        binId = bigBin,
        loffset = SOME (BioBgzf.makeVoffset {coffset = IntInf.fromInt 100, uoffset = 0}),
        chunks = Vector.fromList [c1]
      }
      val csiRef : BioIndex.ref_index = {
        bins = Vector.fromList [csiBin],
        linearOffsets = Vector.fromList [],
        meta = SOME meta1
      }
      val csi : BioIndex.csi = {
        minShift = 14, depth = 7, aux = Byte.stringToBytes "meta",
        refs = Vector.fromList [csiRef], noCoordUnmapped = SOME 0w2
      }
      val csiDec = BioIndex.decodeCsi BioLimits.defaultLimits (BioIndex.encodeCsi csi)
      val csiHits = BioIndex.queryCsi (csiDec, 0, bigSp)

      (* .tbi roundtrip & query *)
      val tbi : BioIndex.tbi = {
        format = BioIndex.TbiVcf,
        zeroBasedHalfOpen = false,
        seqCol = 1, begCol = 2, endCol = 2,
        metaChar = #"#", skipLines = 0,
        names = Vector.fromList ["chr1"],
        refs = Vector.fromList [ref1],
        noCoordUnmapped = NONE
      }
      val tbiDec = BioIndex.decodeTbi BioLimits.defaultLimits (BioIndex.encodeTbi tbi)
      val tbiHits = BioIndex.queryTbi (tbiDec, "chr1", sp)

      (* .crai roundtrip & query *)
      val craiEntry : BioIndex.crai_entry = {
        refId = 0,
        alignStart = i64 "10001",
        alignSpan = i64 "5000",
        containerOffset = IntInf.fromInt 1024,
        sliceOffset = IntInf.fromInt 128,
        sliceLength = IntInf.fromInt 4096
      }
      val crai : BioIndex.crai = {entries = Vector.fromList [craiEntry]}
      val craiDec = BioIndex.decodeCrai BioLimits.defaultLimits (BioIndex.encodeCrai crai)
      val craiHits = BioIndex.queryCrai (craiDec, 0, sp)

      (* Regression: depth=10 CSI query over 1Gbp span runs in O(depth * log B) without OOM *)
      val deepCsiSpan = BioCoord.fromZeroHalfOpen {start = i64 "100", stop = i64 "200"}
      val deepBinId = BioIndex.reg2bin {minShift = 0, depth = 10} deepCsiSpan
      val deepCsi : BioIndex.csi = {
        minShift = 0, depth = 10, aux = Word8Vector.fromList [],
        refs = Vector.fromList [{
          bins = Vector.fromList [{binId = deepBinId, loffset = SOME (#start c1), chunks = Vector.fromList [c1]}],
          linearOffsets = Vector.fromList [],
          meta = NONE
        }],
        noCoordUnmapped = NONE
      }
      val wideQuerySpan = BioCoord.fromZeroHalfOpen {start = i64 "0", stop = i64 "1000000000"}
      val deepCsiHits = BioIndex.queryCsi (deepCsi, 0, wideQuerySpan)

      (* Regression: empty contig .fai is valid; non-empty with lineBases=0 is rejected *)
      val emptyFai = BioIndex.parseFai "empty\t0\t7\t0\t0\n"

      (* Regression: CRAI query with huge alignStart+alignSpan does not overflow Int64 *)
      val hugeCrai : BioIndex.crai = {
        entries = Vector.fromList [{
          refId = 0,
          alignStart = i64 "9223372036854775800",
          alignSpan = i64 "1000",
          containerOffset = IntInf.fromInt 0,
          sliceOffset = IntInf.fromInt 0,
          sliceLength = IntInf.fromInt 10
        }]
      }
      val hugeCraiHits = BioIndex.queryCrai (hugeCrai, 0, sp)

      (* Regression: inverted chunk in BAI rejected *)
      val invBai : BioIndex.bai = {
        refs = Vector.fromList [{
          bins = Vector.fromList [{
            binId = b,
            loffset = NONE,
            chunks = Vector.fromList [{start = #stop c1, stop = #start c1}]
          }],
          linearOffsets = Vector.fromList [],
          meta = NONE
        }],
        noCoordUnmapped = NONE
      }
      val invBaiBytes = BioIndex.encodeBai invBai
    in
      check ("BioIndex reg2bin is contained in reg2bins for BAI and >3Gbp CSI",
             List.exists (fn x => x = b) bs
             andalso List.exists (fn x => x = bigBin) bigBins);
      check ("BioIndex mergeChunks merges adjacent and orders chunks",
             List.length merged = 2
             andalso #start (hd merged) = #start c1
             andalso #stop (hd merged) = #stop c2);
      check ("BioIndex .fai parse/format/find",
             Vector.length (#entries fai2) = 2
             andalso Vector.length (#entries emptyFai) = 1
             andalso (case BioIndex.findFai (fai2, "chr2") of
                        SOME e => #length e = i64 "500"
                      | NONE => false));
      check ("BioIndex .bai/.csi/.tbi/.crai encode/decode/query roundtrip",
             List.length baiHits = 1
             andalso #noCoordUnmapped baiDec = SOME 0w5
             andalso List.length csiHits = 1
             andalso #depth csiDec = 7
             andalso List.length tbiHits = 1
             andalso List.length craiHits = 1
             andalso #containerOffset (hd craiHits) = IntInf.fromInt 1024
             andalso List.length deepCsiHits = 1
             andalso List.null hugeCraiHits);
      Expect.raises ("BioIndex.reg2bin rejects coordinate >= 2^(minShift + 3*depth)",
        isBioErrorKind BioError.Coordinate,
        fn () => BioIndex.reg2bin {minShift = 14, depth = 5}
                   (BioCoord.fromZeroHalfOpen {start = i64 "536870912", stop = i64 "536870920"}));
      Expect.raises ("BioIndex.parseFai rejects lineBases=0 for non-empty contig",
        isBioErrorKind BioError.Index,
        fn () => BioIndex.parseFai "chr1\t100\t6\t0\t0\n");
      Expect.raises ("BioIndex.decodeBai rejects inverted chunk start > stop",
        isBioErrorKind BioError.Index,
        fn () => BioIndex.decodeBai BioLimits.defaultLimits invBaiBytes)
    end

  (* ---- 3. BioFasta ---- *)
  fun testBioFasta () =
    let
      val faText =
        ">chr1 first contig\n" ^
        "ACGTACGTAC\n" ^
        "TTGGCCAATT\n" ^
        ">chr2\n" ^
        "GGGGAAAACC\n" ^
        "CC\n"
      val recs = BioFasta.parse BioFasta.defaultReadConfig faText
      val formatted = BioFasta.format {lineWidth = SOME 10} recs

      (* Streaming write -> BGZF -> read + buildIndex + fetch *)
      val (bgSink, getBgBytes) = ByteSink.toBytes ()
      val bw = BioBgzf.openWriter {level = Deflate.Default, buildGzi = false} bgSink
      val (faSink, getFaBytes) = ByteSink.toBytes ()
      val fw = BioFasta.openWriter {lineWidth = SOME 10} faSink
      val () = List.app (fn r => BioFasta.writeRecord (fw, r)) recs
      val () = BioFasta.closeWriter fw
      val plainFaBytes = getFaBytes ()
      val () = BioBgzf.writeBytes (bw, plainFaBytes)
      val _ = BioBgzf.finishWriter bw
      val bgFaBytes = getBgBytes ()

      val idxPlain = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes plainFaBytes)
      val idxBg = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes bgFaBytes)

      val hPlain = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes plainFaBytes,
        fai = #fai idxPlain,
        gzi = #gzi idxPlain
      }
      val hBg = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes bgFaBytes,
        fai = #fai idxBg,
        gzi = #gzi idxBg
      }
      val qRegPlus = BioCoord.makeRegion {
        chrom = "chr1",
        span = BioCoord.fromZeroHalfOpen {start = i64 "8", stop = i64 "14"},
        strand = BioCoord.Plus
      }
      val qRegMinus = BioCoord.makeRegion {
        chrom = "chr1",
        span = BioCoord.fromZeroHalfOpen {start = i64 "8", stop = i64 "14"},
        strand = BioCoord.Minus
      }
      val sPlusPlain = BioFasta.fetch (hPlain, qRegPlus)
      val sPlusBg = BioFasta.fetch (hBg, qRegPlus)
      val sMinusBg = BioFasta.fetch (hBg, qRegMinus)
      val () = BioFasta.closeIndexed hPlain
      val () = BioFasta.closeIndexed hBg

      (* Stream reader over BGZF *)
      val sr = BioFasta.openReader BioFasta.defaultReadConfig (ByteSource.fromBytes bgFaBytes)
      val sr1 = BioFasta.nextRecord sr
      val sr2 = BioFasta.nextRecord sr
      val sr3 = BioFasta.nextRecord sr
      val () = BioFasta.closeReader sr

      (* Known MD5 of "ACGT" (echo -n ACGT | md5sum = f1f8f4bf413b16ad135722aa4591043e) *)
      val md5Acgt = BioFasta.seqMd5 (BioSeq.fromString BioSeq.Dna "ACGT")
      val gzFaBytes = Gzip.compress Deflate.Default plainFaBytes

      (* Regression: CRLF multi-line FASTA buildIndex + cross-line fetch *)
      val crlfFaBytes = Byte.stringToBytes ">c1\r\nACGT\r\nTTGG\r\nCC\r\n"
      val crlfIdx = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes crlfFaBytes)
      val crlfH = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes crlfFaBytes,
        fai = #fai crlfIdx,
        gzi = #gzi crlfIdx
      }
      val crlfSlice = BioFasta.fetch (crlfH, BioCoord.makeRegion {
        chrom = "c1",
        span = BioCoord.fromZeroHalfOpen {start = i64 "2", stop = i64 "9"},
        strand = BioCoord.Plus
      })
      val () = BioFasta.closeIndexed crlfH
    in
      check ("BioFasta parse/format & streaming BGZF reader",
             List.length recs = 2
             andalso #id (hd recs) = "chr1"
             andalso #description (hd recs) = SOME "first contig"
             andalso BioSeq.toString (#seq (hd recs)) = "ACGTACGTACTTGGCCAATT"
             andalso List.length (BioFasta.parse BioFasta.defaultReadConfig formatted) = 2
             andalso (case sr1 of SOME r => #id r = "chr1" | NONE => false)
             andalso (case sr2 of SOME r => BioSeq.toString (#seq r) = "GGGGAAAACCCC" | NONE => false)
             andalso not (Option.isSome sr3));
      check ("BioFasta indexed fetch on plain, CRLF & BGZF + minus-strand RC",
             BioSeq.toString sPlusPlain = "ACTTGG"
             andalso BioSeq.toString sPlusBg = "ACTTGG"
             andalso BioSeq.toString sMinusBg = "CCAAGT"
             andalso BioSeq.toString crlfSlice = "GTTTGGC"
             andalso Option.isSome (#gzi idxBg)
             andalso not (Option.isSome (#gzi idxPlain)));
      check ("BioFasta seqMd5 matches Refget MD5 for ACGT",
             md5Acgt = "f1f8f4bf413b16ad135722aa4591043e");
      Expect.raises ("BioFasta.openIndexed rejects non-BGZF GZIP",
        isBioError,
        fn () => BioFasta.openIndexed BioFasta.defaultReadConfig {
          source = ByteSource.fromBytes gzFaBytes,
          fai = #fai idxPlain,
          gzi = NONE
        });
      Expect.raises ("BioFasta.writeRecord rejects whitespace in id",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioFasta.format BioFasta.defaultWriteConfig [{
          id = "bad id", description = NONE, seq = BioSeq.fromString BioSeq.Dna "ACGT"
        }]);
      Expect.raises ("BioFasta.fetch rejects adversarial .fai lineBytes - lineBases > 2",
        isBioErrorKind BioError.Index,
        fn () =>
          let
            val badFai : BioIndex.fai = {
              entries = Vector.fromList [{
                name = "chr1", length = i64 "20", offset = IntInf.fromInt 6,
                lineBases = 1, lineBytes = 1000000
              }]
            }
            val h = BioFasta.openIndexed BioFasta.defaultReadConfig {
              source = ByteSource.fromBytes plainFaBytes,
              fai = badFai,
              gzi = NONE
            }
            val q = BioCoord.makeRegion {
              chrom = "chr1",
              span = BioCoord.fromZeroHalfOpen {start = i64 "0", stop = i64 "5"},
              strand = BioCoord.Plus
            }
          in
            (BioFasta.fetch (h, q))
            handle exn => (BioFasta.closeIndexed h handle _ => (); raise exn)
          end);
      Expect.raises ("BioFasta.fetch rejects out-of-bounds span",
        isBioErrorKind BioError.Coordinate,
        fn () =>
          let
            val h = BioFasta.openIndexed BioFasta.defaultReadConfig {
              source = ByteSource.fromBytes plainFaBytes,
              fai = #fai idxPlain,
              gzi = NONE
            }
            val bad = BioCoord.makeRegion {
              chrom = "chr2",
              span = BioCoord.fromZeroHalfOpen {start = i64 "0", stop = i64 "999"},
              strand = BioCoord.Plus
            }
            val res = BioFasta.fetch (h, bad)
            val () = BioFasta.closeIndexed h
          in
            res
          end)
    end

  (* ---- 4. BioFastq ---- *)
  fun testBioFastq () =
    let
      val fqText =
        "@read1 desc1\n" ^
        "ACGTACGT\n" ^
        "+\n" ^
        "IIIIIIII\n" ^
        "@read2\n" ^
        "TTTTCCCCAT\n" ^
        "+read2\n" ^
        "IIIIIIII!!\n"
      val recs = BioFastq.parse BioFastq.defaultReadConfig fqText
      val fqBytes = Byte.stringToBytes fqText
      val gzFq = Gzip.compress Deflate.Default fqBytes
      val bgFq = BioBgzf.compress Deflate.Default fqBytes

      fun readAll (bs : Word8Vector.vector) =
        let
          val r = BioFastq.openReader BioFastq.defaultReadConfig (ByteSource.fromBytes bs)
          fun loop acc =
            case BioFastq.nextRecord r of
              NONE => (BioFastq.closeReader r; List.rev acc)
            | SOME rec1 => loop (rec1 :: acc)
        in
          loop []
        end

      val rPlain = readAll fqBytes
      val rGz = readAll gzFq
      val rBg = readAll bgFq

      (* Encoding detection *)
      val det33 = BioFastq.detectQualEncoding ["!#I", "HHH"]
      val det64 = BioFastq.detectQualEncoding ["hhh", "BBB"]
      val detSox = BioFastq.detectQualEncoding [";<=", "hhh"]

      (* Paired-end reader *)
      val r1Txt = "@pairA/1\nACGT\n+\nIIII\n@pairB/1\nTTTT\n+\nIIII\n"
      val r2Txt = "@pairA/2\nTGCA\n+\nIIII\n@pairB/2\nAAAA\n+\nIIII\n"
      val pr = BioFastq.openPairedReader BioFastq.defaultReadConfig
        (ByteSource.fromBytes (Byte.stringToBytes r1Txt),
         ByteSource.fromBytes (Byte.stringToBytes r2Txt))
      val p1 = BioFastq.nextPair pr
      val p2 = BioFastq.nextPair pr
      val p3 = BioFastq.nextPair pr
      val () = BioFastq.closePairedReader pr

      val r2Bad = "@pairA/2\nTGCA\n+\nIIII\n@other/2\nAAAA\n+\nIIII\n"
      val prBad = BioFastq.openPairedReader BioFastq.defaultReadConfig
        (ByteSource.fromBytes (Byte.stringToBytes r1Txt),
         ByteSource.fromBytes (Byte.stringToBytes r2Bad))
      val _ = BioFastq.nextPair prBad

      (* Trimming & summarizeReader *)
      val trimmed = BioFastq.trimQuality {cutoff = 20, minLength = 4} (List.nth (recs, 1))
      val dropped = BioFastq.trimQuality {cutoff = 20, minLength = 9} (List.nth (recs, 1))
      val sr = BioFastq.openReader BioFastq.defaultReadConfig (ByteSource.fromBytes bgFq)
      val qc = BioFastq.summarizeReader sr
      val () = BioFastq.closeReader sr

      (* Writer roundtrip *)
      val (wSink, getWBytes) = ByteSink.toBytes ()
      val fw = BioFastq.openWriter BioSeq.Phred33 wSink
      val () = List.app (fn x => BioFastq.writeRecord (fw, x)) recs
      val () = BioFastq.closeWriter fw
      val wRecs = BioFastq.parse BioFastq.defaultReadConfig (Byte.bytesToString (getWBytes ()))

      (* Regression: quality lines starting with '@' and '+' in 4-line Strict and wrapped Lenient FASTQ *)
      val atPlusFq =
        "@q1\nACGT\n+\n@+II\n" ^
        "@q2\nTGCA\n+\n+@II\n"
      val atPlusRecs = BioFastq.parse BioFastq.defaultReadConfig atPlusFq
      val wrappedFq =
        "@wrap1\nACGT\nTGCA\n+\n@III\n+III\n" ^
        "@wrap2\nAAAA\n+\n@+II\n"
      val lenientFqCfg : BioFastq.read_config = {
        alphabet = BioSeq.Dna,
        qualEncoding = BioSeq.Phred33,
        mode = BioError.Lenient,
        limits = BioLimits.defaultLimits
      }
      val wrappedRecs = BioFastq.parse lenientFqCfg wrappedFq
    in
      check ("BioFastq parse/format/stream over Plain, GZIP, and BGZF",
             List.length recs = 2
             andalso List.length rPlain = 2
             andalso List.length rGz = 2
             andalso List.length rBg = 2
             andalso List.length wRecs = 2
             andalso #id (hd rBg) = "read1");
      check ("BioFastq handles quality lines starting with @ or + in Strict 4-line and Lenient wrapped modes",
             List.length atPlusRecs = 2
             andalso BioSeq.qualToString BioSeq.Phred33 (#qual (hd atPlusRecs)) = "@+II"
             andalso List.length wrappedRecs = 2
             andalso BioSeq.toString (#seq (hd wrappedRecs)) = "ACGTTGCA"
             andalso BioSeq.qualToString BioSeq.Phred33 (#qual (hd wrappedRecs)) = "@III+III"
             andalso #id (List.nth (wrappedRecs, 1)) = "wrap2");
      check ("BioFastq detectQualEncoding",
             det33 = SOME BioSeq.Phred33
             andalso det64 = SOME BioSeq.Phred64
             andalso detSox = SOME BioSeq.Solexa64);
      check ("BioFastq openPairedReader matches /1 and /2 pairs",
             (case (p1, p2, p3) of
                (SOME (a1, a2), SOME (b1, b2), NONE) =>
                  #id a1 = "pairA/1" andalso #id a2 = "pairA/2"
                  andalso #id b1 = "pairB/1" andalso #id b2 = "pairB/2"
              | _ => false));
      check ("BioFastq trimQuality & summarizeReader",
             (case trimmed of SOME t => BioSeq.toString (#seq t) = "TTTTCCCC" | NONE => false)
             andalso not (Option.isSome dropped)
             andalso #readCount qc = IntInf.fromInt 2
             andalso #totalBases qc = IntInf.fromInt 18
             andalso #minLength qc = 8
             andalso #maxLength qc = 10
             andalso approx (#q30Fraction qc, 16.0 / 18.0)
             andalso Vector.length (#perCycle qc) = 10);
      Expect.raises ("BioFastq rejects seqLen <> qualLen",
        isBioErrorKind BioError.Format,
        fn () => BioFastq.parse BioFastq.defaultReadConfig "@r1\nACGT\n+\nIII\n");
      Expect.raises ("BioFastq rejects truncated 3-line record",
        isBioErrorKind BioError.Format,
        fn () => BioFastq.parse BioFastq.defaultReadConfig "@r1\nACGT\n+\n");
      Expect.raises ("BioFastq rejects out-of-range Phred33 byte < 33",
        isBioErrorKind BioError.Alphabet,
        fn () => BioFastq.parse BioFastq.defaultReadConfig "@r1\nACGT\n+\nIII \n");
      Expect.raises ("BioFastq.writeRecord rejects whitespace in id",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioFastq.format BioSeq.Phred33 [{
          id = "bad id", description = NONE,
          seq = BioSeq.fromString BioSeq.Dna "ACGT",
          qual = BioSeq.qualFromString BioSeq.Phred33 "IIII"
        }]);
      Expect.raises ("BioFastq paired reader rejects mismatched IDs",
        isBioErrorKind BioError.Format,
        fn () => BioFastq.nextPair prBad)
    end

  val tests =
    Test.describe "bio/bgzf_fastx"
      [Test.it "BioBgzf" testBioBgzf,
       Test.it "BioIndex" testBioIndex,
       Test.it "BioFasta" testBioFasta,
       Test.it "BioFastq" testBioFastq]
end

structure BioBgzfFastxMain = Main (struct val name = "bio/bgzf_fastx" val tests = BioBgzfFastxTests.tests end)
val () = BioBgzfFastxMain.main ()
