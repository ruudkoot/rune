(* M16b 16 MiB fixed-heap adversarial bomb-resistance & O(1)-memory streaming proof
   for `lib/astro` (docs/plans/lib/astro.md, lib/astro/@bomb-bound). *)
structure AstroBombBound =
struct
  val limStrict : AstroError.limits = AstroError.strictLimits

  fun withLimits (override : {
    maxFileBytes : IntInf.int option,
    maxHeaderCards : int option,
    maxHdus : int option,
    maxAxes : int option,
    maxElements : IntInf.int option,
    maxHeapBytes : IntInf.int option,
    maxTileBytes : int option,
    maxTableRows : int option,
    maxTableCols : int option,
    maxSpkSegments : int option,
    maxMocRanges : int option,
    maxSources : int option,
    maxXmlDepth : int option
  }) : AstroError.limits = {
    maxFileBytes = getOpt (#maxFileBytes override, #maxFileBytes limStrict),
    maxHeaderCards = getOpt (#maxHeaderCards override, #maxHeaderCards limStrict),
    maxHdus = getOpt (#maxHdus override, #maxHdus limStrict),
    maxAxes = getOpt (#maxAxes override, #maxAxes limStrict),
    maxElements = getOpt (#maxElements override, #maxElements limStrict),
    maxHeapBytes = getOpt (#maxHeapBytes override, #maxHeapBytes limStrict),
    maxTileBytes = getOpt (#maxTileBytes override, #maxTileBytes limStrict),
    maxTableRows = getOpt (#maxTableRows override, #maxTableRows limStrict),
    maxTableCols = getOpt (#maxTableCols override, #maxTableCols limStrict),
    maxSpkSegments = getOpt (#maxSpkSegments override, #maxSpkSegments limStrict),
    maxMocRanges = getOpt (#maxMocRanges override, #maxMocRanges limStrict),
    maxSources = getOpt (#maxSources override, #maxSources limStrict),
    maxXmlDepth = getOpt (#maxXmlDepth override, #maxXmlDepth limStrict)
  }

  fun readOpts (lim : AstroError.limits) : Fits.read_options = {
    limits = lim,
    strict = false,
    verifyChecksums = false,
    autoGunzip = true,
    decompressTiles = true
  }

  fun expectAstro (label : string, pred : AstroError.code -> bool, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn AstroError.AstroError {code, ...} => pred code | _ => false
    }

  fun isLimit (c : AstroError.code) =
    case c of AstroError.LimitExceeded => true | _ => false

  fun isFormat (c : AstroError.code) =
    case c of AstroError.FormatError => true | _ => false

  fun isFormatOrLimit (c : AstroError.code) =
    case c of AstroError.FormatError => true | AstroError.LimitExceeded => true | _ => false

  fun isVlaReject (c : AstroError.code) =
    case c of
      AstroError.FormatError => true
    | AstroError.LimitExceeded => true
    | AstroError.OutOfRange => true
    | _ => false

  fun sampleLiveBytes () : int =
    (Runtime.collect (); #live (Runtime.stats ()))

  fun fmtMiB (b : int) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) (Real.fromInt b / 1048576.0)

  fun withTmpFile (suffix : string) (f : string -> 'a) : 'a =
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

  (* ---- FITS Raw Card / Block Builders ---- *)

  fun padCard (s : string) : string =
    let
      val n = String.size s
    in
      if n >= 80 then String.substring (s, 0, 80)
      else s ^ CharVector.tabulate (80 - n, fn _ => #" ")
    end

  fun pushFitsHeaderBlock (buf : ByteBuf.t, cards : string list) : unit =
    let
      val startLen = ByteBuf.length buf
      val () = List.app (fn c => ByteBuf.pushString (buf, padCard c)) cards
      val used = ByteBuf.length buf - startLen
      val rem = used mod 2880
      val pad = if used = 0 then 2880 else if rem = 0 then 0 else 2880 - rem
      val sp = CharVector.tabulate (pad, fn _ => #" ")
    in
      if pad > 0 then ByteBuf.pushString (buf, sp) else ()
    end

  fun makeFitsFromCards (cards : string list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 2880
    in
      pushFitsHeaderBlock (buf, cards);
      ByteBuf.toVector buf
    end

  fun padBufTo2880Zeros (buf : ByteBuf.t, dataLen : int) : unit =
    let
      val rem = dataLen mod 2880
    in
      if dataLen > 0 andalso rem <> 0 then
        ByteBuf.pushZeros (buf, 2880 - rem)
      else ()
    end

  (* ---- Bomb 1: FITS NAXIS Overflow Bomb ---- *)

  fun testBomb1FitsNaxisOverflow () : bool =
    let
      val naxis3Bomb = makeFitsFromCards [
        "SIMPLE  =                    T /",
        "BITPIX  =                  -32 /",
        "NAXIS   =                    3 /",
        "NAXIS1  =              1000000 /",
        "NAXIS2  =              1000000 /",
        "NAXIS3  =                 1000 /",
        "END"
      ]
      val naxisRankBomb = makeFitsFromCards [
        "SIMPLE  =                    T /",
        "BITPIX  =                    8 /",
        "NAXIS   =                   20 /",
        "END"
      ]
      val r1 = expectAstro ("fits-naxis3-overflow-array", isLimit, fn () =>
        FitsArray.fromBigEndianBytes limStrict {
          bitpix = FitsArray.F32,
          shape = [1000000, 1000000, 1000],
          scaling = FitsArray.unitScaling,
          bytes = naxis3Bomb
        })
      val r2 = expectAstro ("fits-naxis3-2880-bytes", isFormatOrLimit, fn () =>
        Fits.readBytes (readOpts limStrict) naxis3Bomb)
      val r3 = expectAstro ("fits-naxis-rank-20", isLimit, fn () =>
        Fits.readBytes (readOpts limStrict) naxisRankBomb)
    in
      Runtime.collect ();
      r1 andalso r2 andalso r3
    end

  (* ---- Bomb 2: FITS PCOUNT / VLA Heap Bomb ---- *)

  fun testBomb2FitsVlaHeapBomb () : bool =
    let
      fun buildBinTableVla (pcount : int, qCount : IntInf.int, qOff : IntInf.int) : Word8Vector.vector =
        let
          val buf = ByteBuf.new 5760
          val () = pushFitsHeaderBlock (buf, [
            "SIMPLE  =                    T /",
            "BITPIX  =                    8 /",
            "NAXIS   =                    0 /",
            "EXTEND  =                    T /",
            "END"
          ])
          val () = pushFitsHeaderBlock (buf, [
            "XTENSION= 'BINTABLE'           /",
            "BITPIX  =                    8 /",
            "NAXIS   =                    2 /",
            "NAXIS1  =                   16 /",
            "NAXIS2  =                    1 /",
            "PCOUNT  = " ^ Int.toString pcount ^ " /",
            "GCOUNT  =                    1 /",
            "TFIELDS =                    1 /",
            "TFORM1  = '1QJ     '           /",
            "END"
          ])
          val () = ByteBuf.pushU64BE (buf, qCount)
          val () = ByteBuf.pushU64BE (buf, qOff)
          val () = ByteBuf.pushZeros (buf, pcount)
          val () = padBufTo2880Zeros (buf, 16 + pcount)
        in
          ByteBuf.toVector buf
        end

      val vlaLenBomb = buildBinTableVla (16, IntInf.fromInt 2147483647, IntInf.fromInt 0)
      val vlaOffBomb = buildBinTableVla (16, IntInf.fromInt 4, IntInf.fromInt 64)
      val vlaSmallCap = buildBinTableVla (64, IntInf.fromInt 1, IntInf.fromInt 0)
      val tightHeapLim = withLimits {
        maxFileBytes = NONE, maxHeaderCards = NONE, maxHdus = NONE, maxAxes = NONE,
        maxElements = NONE, maxHeapBytes = SOME (IntInf.fromInt 16), maxTileBytes = NONE,
        maxTableRows = NONE, maxTableCols = NONE, maxSpkSegments = NONE,
        maxMocRanges = NONE, maxSources = NONE, maxXmlDepth = NONE
      }

      val r1 = expectAstro ("fits-vla-1qj-0x7fffffff", isVlaReject, fn () =>
        Fits.readBytes (readOpts limStrict) vlaLenBomb)
      val r2 = expectAstro ("fits-vla-1qj-offset-past-pcount", isVlaReject, fn () =>
        Fits.readBytes (readOpts limStrict) vlaOffBomb)
      val r3 = expectAstro ("fits-pcount-exceeds-maxHeapBytes", isLimit, fn () =>
        Fits.readBytes (readOpts tightHeapLim) vlaSmallCap)
    in
      Runtime.collect ();
      r1 andalso r2 andalso r3
    end

  (* ---- Bomb 3: FITS Unterminated Header & CONTINUE Flood ---- *)

  fun testBomb3FitsHeaderFlood () : bool =
    let
      val unterminated = makeFitsFromCards [
        "SIMPLE  =                    T /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    0 /"
      ]
      val r1 = expectAstro ("fits-unterminated-header", isFormat, fn () =>
        Fits.readBytes (readOpts limStrict) unterminated)

      val tightCards = withLimits {
        maxFileBytes = NONE, maxHeaderCards = SOME 128, maxHdus = NONE, maxAxes = NONE,
        maxElements = NONE, maxHeapBytes = NONE, maxTileBytes = NONE,
        maxTableRows = NONE, maxTableCols = NONE, maxSpkSegments = NONE,
        maxMocRanges = NONE, maxSources = NONE, maxXmlDepth = NONE
      }
      val contBuf = ByteBuf.new 14400
      val contCard = padCard "CONTINUE  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&'"
      val () = ByteBuf.pushString (contBuf, padCard "SIMPLE  =                    T /")
      val () = ByteBuf.pushString (contBuf, padCard "BITPIX  =                    8 /")
      val () = ByteBuf.pushString (contBuf, padCard "NAXIS   =                    0 /")
      val () = ByteBuf.pushString (contBuf, padCard "LONGSTR = 'HEAD&'")
      fun pushConts 0 = ()
        | pushConts k = (ByteBuf.pushString (contBuf, contCard); pushConts (k - 1))
      val () = pushConts 140
      val rem = ByteBuf.length contBuf mod 2880
      val () =
        if rem <> 0 then ByteBuf.pushString (contBuf, CharVector.tabulate (2880 - rem, fn _ => #" "))
        else ()
      val contFlood = ByteBuf.toVector contBuf
      val r2 = expectAstro ("fits-continue-flood-maxHeaderCards", isLimit, fn () =>
        Fits.readBytes (readOpts tightCards) contFlood)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 4: FITS ZIMAGE Tile-Compression & Tile Gzip Bomb ---- *)

  fun testBomb4FitsZimageBomb () : bool =
    let
      (* 4a. ZTILE1 * ZTILE2 * 4 = 2048 * 1500 * 4 = 12 MiB > strictLimits.maxTileBytes (8 MiB) *)
      val bufTile = ByteBuf.new 5760
      val () = pushFitsHeaderBlock (bufTile, [
        "SIMPLE  =                    T /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    0 /",
        "EXTEND  =                    T /",
        "END"
      ])
      val () = pushFitsHeaderBlock (bufTile, [
        "XTENSION= 'BINTABLE'           /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    2 /",
        "NAXIS1  =                    8 /",
        "NAXIS2  =                    1 /",
        "PCOUNT  =                    4 /",
        "GCOUNT  =                    1 /",
        "TFIELDS =                    1 /",
        "TFORM1  = '1PB(4)  '           /",
        "TTYPE1  = 'COMPRESSED_DATA'    /",
        "ZIMAGE  =                    T /",
        "ZCMPTYPE= 'GZIP_1  '           /",
        "ZBITPIX =                   32 /",
        "ZNAXIS  =                    2 /",
        "ZNAXIS1 =                 2048 /",
        "ZNAXIS2 =                 1500 /",
        "ZTILE1  =                 2048 /",
        "ZTILE2  =                 1500 /",
        "END"
      ])
      val () = ByteBuf.pushU32BE (bufTile, 0w4)
      val () = ByteBuf.pushU32BE (bufTile, 0w0)
      val () = ByteBuf.pushZeros (bufTile, 4)
      val () = padBufTo2880Zeros (bufTile, 12)
      val ztileBomb = ByteBuf.toVector bufTile
      val r1 = expectAstro ("fits-zimage-tile-cap", isLimit, fn () =>
        Fits.readBytes (readOpts limStrict) ztileBomb)

      (* 4b. GZIP_1 tile expanding past maxTileBytes *)
      val zeros64k = Word8Vector.tabulate (65536, fn _ => 0w0)
      val def = Gzip.newDeflater Deflate.Fast
      val c1 = Gzip.deflateChunk (def, Word8VectorSlice.full zeros64k)
      val c2 = Gzip.deflateChunk (def, Word8VectorSlice.full zeros64k)
      val c3 = Gzip.finishDeflate def
      val gzTilePayload = Word8Vector.concat [c1, c2, c3]
      val gzLen = Word8Vector.length gzTilePayload

      val bufGz = ByteBuf.new 8192
      val () = pushFitsHeaderBlock (bufGz, [
        "SIMPLE  =                    T /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    0 /",
        "EXTEND  =                    T /",
        "END"
      ])
      val () = pushFitsHeaderBlock (bufGz, [
        "XTENSION= 'BINTABLE'           /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    2 /",
        "NAXIS1  =                    8 /",
        "NAXIS2  =                    1 /",
        "PCOUNT  = " ^ Int.toString gzLen ^ " /",
        "GCOUNT  =                    1 /",
        "TFIELDS =                    1 /",
        "TFORM1  = '1PB     '           /",
        "TTYPE1  = 'COMPRESSED_DATA'    /",
        "ZIMAGE  =                    T /",
        "ZCMPTYPE= 'GZIP_1  '           /",
        "ZBITPIX =                    8 /",
        "ZNAXIS  =                    2 /",
        "ZNAXIS1 =                  100 /",
        "ZNAXIS2 =                  100 /",
        "ZTILE1  =                  100 /",
        "ZTILE2  =                  100 /",
        "END"
      ])
      val () = ByteBuf.pushU32BE (bufGz, Word32.fromInt gzLen)
      val () = ByteBuf.pushU32BE (bufGz, 0w0)
      val () = ByteBuf.pushBytes (bufGz, gzTilePayload)
      val () = padBufTo2880Zeros (bufGz, 8 + gzLen)
      val gzTileBomb = ByteBuf.toVector bufGz
      val tightTileLim = withLimits {
        maxFileBytes = NONE, maxHeaderCards = NONE, maxHdus = NONE, maxAxes = NONE,
        maxElements = NONE, maxHeapBytes = NONE, maxTileBytes = SOME 32768,
        maxTableRows = NONE, maxTableCols = NONE, maxSpkSegments = NONE,
        maxMocRanges = NONE, maxSources = NONE, maxXmlDepth = NONE
      }
      val r2 = expectAstro ("fits-zimage-gzip-expansion-bomb", isFormatOrLimit, fn () =>
        Fits.readBytes (readOpts tightTileLim) gzTileBomb)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 5: FITS .fits.gz Zip-Bomb ---- *)

  fun testBomb5FitsGzZipBomb () : bool =
    let
      (* Compress 6 MiB of zeros in O(1) memory -> ~6 KiB gzip stream > 4 MiB maxFileBytes cap *)
      val chunk64k = Word8Vector.tabulate (65536, fn _ => 0w0)
      val def = Gzip.newDeflater Deflate.Fast
      val outBuf = ByteBuf.new 16384
      fun pump 0 = ()
        | pump k =
            let
              val c = Gzip.deflateChunk (def, Word8VectorSlice.full chunk64k)
            in
              ByteBuf.pushBytes (outBuf, c);
              pump (k - 1)
            end
      val () = pump 96
      val () = ByteBuf.pushBytes (outBuf, Gzip.finishDeflate def)
      val gzBomb = ByteBuf.toVector outBuf
      val tightGzLim = withLimits {
        maxFileBytes = SOME (IntInf.fromInt (4 * 1024 * 1024)),
        maxHeaderCards = NONE, maxHdus = NONE, maxAxes = NONE,
        maxElements = NONE, maxHeapBytes = NONE, maxTileBytes = NONE,
        maxTableRows = NONE, maxTableCols = NONE, maxSpkSegments = NONE,
        maxMocRanges = NONE, maxSources = NONE, maxXmlDepth = NONE
      }
      val r = expectAstro ("fits-gz-zip-bomb", isLimit, fn () =>
        Fits.readBytes (readOpts tightGzLim) gzBomb)
    in
      Runtime.collect ();
      r
    end

  (* ---- Bomb 6: NAIF SPK/DAF Directory Cycle & Segment Flood ---- *)

  fun setDafHeader (arr : Word8Array.array, fward : int) : unit =
    let
      val id = "DAF/SPK "
      val fmt = "LTL-IEEE"
      fun cpStr (s, off) =
        CharVectorSlice.appi (fn (i, ch) =>
          Word8Array.update (arr, off + i, Word8.fromInt (Char.ord ch)))
          (CharVectorSlice.full s)
    in
      cpStr (id, 0);
      Binary.setI32LE (arr, 8, Int32.fromInt 2);
      Binary.setI32LE (arr, 12, Int32.fromInt 6);
      Binary.setI32LE (arr, 76, Int32.fromInt fward);
      Binary.setI32LE (arr, 80, Int32.fromInt fward);
      cpStr (fmt, 88)
    end

  fun testBomb6SpkCycleAndFlood () : bool =
    let
      (* 6a. Self-loop FWD = 2 -> record 2 next = 2.0 *)
      val selfArr = Word8Array.array (3072, 0w0)
      val () = setDafHeader (selfArr, 2)
      val () = BinaryFloat.setF64LE (selfArr, 1024, 2.0)
      val () = BinaryFloat.setF64LE (selfArr, 1024 + 16, 0.0)
      val selfVec = Word8Array.vector selfArr
      val rSelf = expectAstro ("spk-daf-self-cycle", isFormat, fn () =>
        AstroEphem.openSpk limStrict (ByteSource.fromBytes selfVec))

      (* 6b. 2-node cycle: 2 -> 4 -> 2 *)
      val cyc2Arr = Word8Array.array (5120, 0w0)
      val () = setDafHeader (cyc2Arr, 2)
      val () = BinaryFloat.setF64LE (cyc2Arr, 1024, 4.0)
      val () = BinaryFloat.setF64LE (cyc2Arr, 1024 + 16, 0.0)
      val () = BinaryFloat.setF64LE (cyc2Arr, 3072, 2.0)
      val () = BinaryFloat.setF64LE (cyc2Arr, 3072 + 16, 0.0)
      val cyc2Vec = Word8Array.vector cyc2Arr
      val rCyc2 = expectAstro ("spk-daf-2node-cycle", isFormat, fn () =>
        AstroEphem.openSpk limStrict (ByteSource.fromBytes cyc2Vec))

      (* 6c. Segment flood: 42 summary records * 25 segs = 1050 > strictLimits.maxSpkSegments (1024) *)
      val nSummaryRecs = 42
      val totalRecs = 1 + 2 * nSummaryRecs
      val floodBuf = ByteBuf.new (totalRecs * 1024)
      val hdrRec = Word8Array.array (1024, 0w0)
      val () = setDafHeader (hdrRec, 2)
      val () = ByteBuf.pushBytes (floodBuf, Word8Array.vector hdrRec)
      val nameRecZero = Word8Vector.tabulate (1024, fn _ => 0w0)
      fun writeSumPair idx =
        if idx >= nSummaryRecs then ()
        else
          let
            val recNo = 2 + 2 * idx
            val nextRecNo = if idx + 1 >= nSummaryRecs then 0.0 else Real.fromInt (recNo + 2)
            val sArr = Word8Array.array (1024, 0w0)
            val () = BinaryFloat.setF64LE (sArr, 0, nextRecNo)
            val () = BinaryFloat.setF64LE (sArr, 16, 25.0)
            fun fillSeg k =
              if k >= 25 then ()
              else
                let
                  val off = 24 + k * 40
                in
                  BinaryFloat.setF64LE (sArr, off, 0.0);
                  BinaryFloat.setF64LE (sArr, off + 8, 100.0);
                  Binary.setI32LE (sArr, off + 16, Int32.fromInt 499);
                  Binary.setI32LE (sArr, off + 20, Int32.fromInt 0);
                  Binary.setI32LE (sArr, off + 24, Int32.fromInt 1);
                  Binary.setI32LE (sArr, off + 28, Int32.fromInt 2);
                  Binary.setI32LE (sArr, off + 32, Int32.fromInt 1);
                  Binary.setI32LE (sArr, off + 36, Int32.fromInt 10);
                  fillSeg (k + 1)
                end
          in
            fillSeg 0;
            ByteBuf.pushBytes (floodBuf, Word8Array.vector sArr);
            ByteBuf.pushBytes (floodBuf, nameRecZero);
            writeSumPair (idx + 1)
          end
      val () = writeSumPair 0
      val floodVec = ByteBuf.toVector floodBuf
      val rFlood = expectAstro ("spk-segment-flood", isLimit, fn () =>
        AstroEphem.openSpk limStrict (ByteSource.fromBytes floodVec))
    in
      Runtime.collect ();
      rSelf andalso rCyc2 andalso rFlood
    end

  (* ---- Bomb 7: Binary JPL DE Oversized / Corrupt Record Bomb ---- *)

  fun testBomb7JplDeBomb () : bool =
    let
      fun makeJplDeHeader (ncf0 : int, nsub0 : int) : Word8Vector.vector =
        let
          val arr = Word8Array.array (4096, 0w0)
        in
          BinaryFloat.setF64LE (arr, 2652, 2451544.5);
          BinaryFloat.setF64LE (arr, 2660, 2451576.5);
          BinaryFloat.setF64LE (arr, 2668, 32.0);
          Binary.setI32LE (arr, 2676, Int32.fromInt 10);
          BinaryFloat.setF64LE (arr, 2680, 149597870.7);
          BinaryFloat.setF64LE (arr, 2688, 81.30056);
          Binary.setI32LE (arr, 2696, Int32.fromInt 3);
          Binary.setI32LE (arr, 2700, Int32.fromInt ncf0);
          Binary.setI32LE (arr, 2704, Int32.fromInt nsub0);
          Binary.setI32LE (arr, 2840, Int32.fromInt 440);
          Word8Array.vector arr
        end

      val deNcfBomb = makeJplDeHeader (300, 1)
      val deRecBomb = makeJplDeHeader (256, 200)
      val deCorrupt = Word8Vector.tabulate (3000, fn _ => 0w0)

      val r1 = expectAstro ("jplde-ncf-oversize", isLimit, fn () =>
        AstroEphem.openJplDe limStrict (ByteSource.fromBytes deNcfBomb))
      val r2 = expectAstro ("jplde-record-oversize", isLimit, fn () =>
        AstroEphem.openJplDe limStrict (ByteSource.fromBytes deRecBomb))
      val r3 = expectAstro ("jplde-corrupt-header", isFormat, fn () =>
        AstroEphem.openJplDe limStrict (ByteSource.fromBytes deCorrupt))
    in
      Runtime.collect ();
      r1 andalso r2 andalso r3
    end

  (* ---- Bomb 8: VOTable XML Nesting Bomb & BINARY2 Length-Mismatch Bomb ---- *)

  fun testBomb8VotableBombs () : bool =
    let
      val deepXml =
        "<VOTABLE version=\"1.4\"><RESOURCE>"
        ^ BombHarness.repeatStr ("<GROUP>", 100)
        ^ BombHarness.repeatStr ("</GROUP>", 100)
        ^ "</RESOURCE></VOTABLE>"
      val rDepth = expectAstro ("votable-xml-nesting-bomb", isLimit, fn () =>
        AstroVo.parseVotableString limStrict deepXml)

      (* BINARY2 with null mask byte 0x00 + huge VLA length 0x7FFFFFFF *)
      val b2Arr = Word8Array.array (5, 0w0)
      val () = Binary.setI32BE (b2Arr, 1, Int32.fromInt 2147483647)
      val b2B64 = Base64.encode (Word8Array.vector b2Arr)
      val b2LenXml =
        "<VOTABLE version=\"1.4\"><RESOURCE><TABLE>"
        ^ "<FIELD name=\"arr\" datatype=\"int\" arraysize=\"*\"/>"
        ^ "<DATA><BINARY2><STREAM encoding=\"base64\">" ^ b2B64 ^ "</STREAM></BINARY2></DATA>"
        ^ "</TABLE></RESOURCE></VOTABLE>"
      val rB2Len = expectAstro ("votable-binary2-vla-len-bomb", isFormatOrLimit, fn () =>
        AstroVo.parseVotableString limStrict b2LenXml)

      (* BINARY2 with truncated fixed int row (null mask + only 2 bytes instead of 4) *)
      val b2TruncB64 = Base64.encode (Word8Vector.fromList [0w0, 0w1, 0w2])
      val b2TruncXml =
        "<VOTABLE version=\"1.4\"><RESOURCE><TABLE>"
        ^ "<FIELD name=\"x\" datatype=\"int\"/>"
        ^ "<DATA><BINARY2><STREAM encoding=\"base64\">" ^ b2TruncB64 ^ "</STREAM></BINARY2></DATA>"
        ^ "</TABLE></RESOURCE></VOTABLE>"
      val rB2Trunc = expectAstro ("votable-binary2-truncated-bomb", isFormat, fn () =>
        AstroVo.parseVotableString limStrict b2TruncXml)
    in
      Runtime.collect ();
      rDepth andalso rB2Len andalso rB2Trunc
    end

  (* ---- Bomb 9: IVOA MOC Huge-Range & Range-Flood Bomb ---- *)

  fun testBomb9MocBombs () : bool =
    let
      val rSpan = expectAstro ("moc-huge-range-bomb", isLimit, fn () =>
        AstroMoc.smocFromAscii limStrict "29/0-3458764513820540927")

      val tightMoc = withLimits {
        maxFileBytes = NONE, maxHeaderCards = NONE, maxHdus = NONE, maxAxes = NONE,
        maxElements = NONE, maxHeapBytes = NONE, maxTileBytes = NONE,
        maxTableRows = NONE, maxTableCols = NONE, maxSpkSegments = NONE,
        maxMocRanges = SOME 512, maxSources = NONE, maxXmlDepth = NONE
      }
      val floodAscii = "29/0" ^ BombHarness.repeatStr (" 2", 600)
      val rFlood = expectAstro ("moc-range-flood-bomb", isLimit, fn () =>
        AstroMoc.smocFromAscii tightMoc floodAscii)
    in
      Runtime.collect ();
      rSpan andalso rFlood
    end

  (* ---- Bomb 10: FITS HDU Flood (> maxHdus) ---- *)

  fun testBomb10FitsHduFlood () : bool =
    withTmpFile "_hdu_flood.fits" (fn path =>
      let
        val buf = ByteBuf.new 2880
        val () = pushFitsHeaderBlock (buf, [
          "SIMPLE  =                    T /",
          "BITPIX  =                    8 /",
          "NAXIS   =                    0 /",
          "EXTEND  =                    T /",
          "END"
        ])
        val primBlk = ByteBuf.toVector buf
        val extBuf = ByteBuf.new 2880
        val () = pushFitsHeaderBlock (extBuf, [
          "XTENSION= 'IMAGE   '           /",
          "BITPIX  =                    8 /",
          "NAXIS   =                    0 /",
          "PCOUNT  =                    0 /",
          "GCOUNT  =                    1 /",
          "END"
        ])
        val extBlk = ByteBuf.toVector extBuf
        val sink = ByteSink.toFile path
        val () = (
          ByteSink.writeBytes (sink, primBlk);
          let
            fun wr 0 = ()
              | wr k = (ByteSink.writeBytes (sink, extBlk); wr (k - 1))
          in
            wr 260
          end;
          ByteSink.close sink
        ) handle ex => ((ByteSink.close sink handle _ => ()); raise ex)
      in
        expectAstro ("fits-hdu-flood-261-hdus", isLimit, fn () =>
          Fits.readFile (readOpts limStrict) path)
      end)

  (* ---- Bomb 11: Upstream astrometry.net KDTREE_DATA Dimensions Bomb ---- *)

  fun testBomb11AstrometryNetKdBomb () : bool =
    let
      val buf1 = ByteBuf.new 8640
      val () = pushFitsHeaderBlock (buf1, [
        "SIMPLE  =                    T /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    0 /",
        "EXTEND  =                    T /",
        "END"
      ])
      val () = pushFitsHeaderBlock (buf1, [
        "XTENSION= 'BINTABLE'           /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    2 /",
        "NAXIS1  =                    4 /",
        "NAXIS2  =                    1 /",
        "PCOUNT  =                    0 /",
        "GCOUNT  =                    1 /",
        "TFIELDS =                    1 /",
        "TFORM1  = '1J      '           /",
        "EXTNAME = 'KDTREE_DATA'        /",
        "KDT_NDIM=                    3 /",
        "KDT_NDAT=              1000000 /",
        "END"
      ])
      val () = ByteBuf.pushZeros (buf1, 2880)
      val kdNdatBomb = ByteBuf.toVector buf1

      val buf2 = ByteBuf.new 8640
      val () = pushFitsHeaderBlock (buf2, [
        "SIMPLE  =                    T /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    0 /",
        "EXTEND  =                    T /",
        "END"
      ])
      val () = pushFitsHeaderBlock (buf2, [
        "XTENSION= 'BINTABLE'           /",
        "BITPIX  =                    8 /",
        "NAXIS   =                    2 /",
        "NAXIS1  =                    4 /",
        "NAXIS2  =                    1 /",
        "PCOUNT  =                    0 /",
        "GCOUNT  =                    1 /",
        "TFIELDS =                    1 /",
        "TFORM1  = '1J      '           /",
        "EXTNAME = 'KDTREE_DATA'        /",
        "KDT_NDIM=                  999 /",
        "KDT_NDAT=                    1 /",
        "END"
      ])
      val () = ByteBuf.pushZeros (buf2, 2880)
      val kdNdimBomb = ByteBuf.toVector buf2

      val r1 = expectAstro ("astrometry-kdtree-ndat-bomb", isLimit, fn () =>
        AstroSolve.readAstrometryNetIndex limStrict (ByteSource.fromBytes kdNdatBomb))
      val r2 = expectAstro ("astrometry-kdtree-ndim-bomb", isLimit, fn () =>
        AstroSolve.readAstrometryNetIndex limStrict (ByteSource.fromBytes kdNdimBomb))
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 12: FitsStream ZIMAGE Huge ZNAXIS1 Pre-Allocation Bomb ---- *)

  fun testBomb12FitsStreamZimageHugeZnaxis1 () : bool =
    let
      fun buildZimageStreamBomb (znaxis1 : IntInf.int, ztile1 : int, naxis2 : int) : Word8Vector.vector =
        let
          val payloadBytes = 8 * naxis2
          val buf = ByteBuf.new (5760 + payloadBytes + 2880)
        in
          pushFitsHeaderBlock (buf, [
            "SIMPLE  =                    T /",
            "BITPIX  =                    8 /",
            "NAXIS   =                    0 /",
            "EXTEND  =                    T /",
            "END"
          ]);
          pushFitsHeaderBlock (buf, [
            "XTENSION= 'BINTABLE'           /",
            "BITPIX  =                    8 /",
            "NAXIS   =                    2 /",
            "NAXIS1  =                    8 /",
            "NAXIS2  = " ^ Int.toString naxis2 ^ " /",
            "PCOUNT  =                    0 /",
            "GCOUNT  =                    1 /",
            "TFIELDS =                    1 /",
            "TFORM1  = '1PB     '           /",
            "TTYPE1  = 'COMPRESSED_DATA'    /",
            "ZIMAGE  =                    T /",
            "ZCMPTYPE= 'RICE_1  '           /",
            "ZBITPIX =                   32 /",
            "ZNAXIS  =                    2 /",
            "ZNAXIS1 = " ^ IntInf.toString znaxis1 ^ " /",
            "ZNAXIS2 =                    1 /",
            "ZTILE1  = " ^ Int.toString ztile1 ^ " /",
            "ZTILE2  =                    1 /",
            "END"
          ]);
          ByteBuf.pushZeros (buf, payloadBytes);
          padBufTo2880Zeros (buf, payloadBytes);
          ByteBuf.toVector buf
        end

      val defOpts : Fits.read_options = {
        limits = AstroError.defaultLimits,
        strict = false,
        verifyChecksums = false,
        autoGunzip = false,
        decompressTiles = true
      }

      (* Case A: ZNAXIS1 = 2000000000, ZNAXIS2 = 1, ZTILE1 = 1000, RICE_1 *)
      val zHuge1 = buildZimageStreamBomb (IntInf.fromInt 2000000000, 1000, 1)
      val r1 = expectAstro ("fits-stream-zimage-2e9-znaxis1", isFormatOrLimit, fn () =>
        let
          val rd = FitsStream.openReader defOpts (ByteSource.fromBytes zHuge1)
        in
          (FitsStream.streamImageRows {reader = rd, hduIndex = 1, chunkRows = 1} (fn _ => ());
           FitsStream.closeReader rd)
          handle ex => (FitsStream.closeReader rd; raise ex)
        end)

      (* Case B: Matching NAXIS2 = 1000 with ZNAXIS1 = 100000000, ZTILE1 = 100000 (tile fits maxTileBytes) *)
      val zHuge2 = buildZimageStreamBomb (IntInf.fromInt 100000000, 100000, 1000)
      val r2 = expectAstro ("fits-stream-zimage-1e8-matching-tiles", isFormatOrLimit, fn () =>
        let
          val rd = FitsStream.openReader defOpts (ByteSource.fromBytes zHuge2)
        in
          (FitsStream.streamImageRows {reader = rd, hduIndex = 1, chunkRows = 1} (fn _ => ());
           FitsStream.closeReader rd)
          handle ex => (FitsStream.closeReader rd; raise ex)
        end)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Streaming Proof 1: 2048 x 512 (1,048,576 pixels, F32) IMAGE ---- *)

  fun sum1c (a : Word32.word, b : Word32.word) : Word32.word =
    let val s = Word32.+ (a, b) in if Word32.< (s, a) then Word32.+ (s, 0w1) else s end

  fun addDatasumBe (init : Word32.word, v : Word8Vector.vector) : Word32.word =
    let
      val n = Word8Vector.length v
      fun lp (i, acc) =
        if i + 4 > n then acc
        else lp (i + 4, sum1c (acc, Binary.getU32BE (v, i)))
    in
      lp (0, init)
    end

  fun testStream1Image1MPixels () : bool =
    withTmpFile "_stream_img.fits" (fn path =>
      let
        val width = 2048
        val height = 512
        val chunkRows = 16
        fun pixFormula (x : int, y : int) : int = ((y * 37 + x * 13) mod 251) + 1

        val expectedDatasum : Word32.word ref = ref 0w0
        val expectedPixSum : IntInf.int ref = ref 0

        val wOpts : Fits.write_options = {writeChecksums = true, gzipOutput = false}
        val sink = ByteSink.toFile path
        val wr = FitsStream.openWriter wOpts sink
        val ims = FitsStream.beginImage {
          writer = wr,
          isPrimary = true,
          extname = NONE,
          header = Fits.emptyHeader,
          bitpix = FitsArray.F32,
          shape = [width, height],
          scaling = FitsArray.unitScaling
        }

        fun writeChunks y0 =
          if y0 >= height then ()
          else
            let
              val rowsHere = Int.min (chunkRows, height - y0)
              val arr = FitsArray.fromReals2d {width = width, height = rowsHere, bitpix = FitsArray.F32}
                (fn (x, dy) =>
                  let val v = pixFormula (x, y0 + dy)
                  in expectedPixSum := !expectedPixSum + IntInf.fromInt v; Real.fromInt v end)
              val be = FitsArray.toBigEndianBytes arr
            in
              expectedDatasum := addDatasumBe (!expectedDatasum, be);
              FitsStream.writeImageChunk (ims, arr);
              writeChunks (y0 + rowsHere)
            end

        val () = (
          writeChunks 0;
          FitsStream.finishImage ims;
          FitsStream.closeWriter wr
        ) handle ex => ((FitsStream.closeWriter wr handle _ => ()); raise ex)

        val rOpts : Fits.read_options = {
          limits = AstroError.defaultLimits,
          strict = false,
          verifyChecksums = true,
          autoGunzip = false,
          decompressTiles = true
        }
        val src = ByteSource.fromFile path
        val rd = FitsStream.openReader rOpts src
        val sumPixRead : IntInf.int ref = ref 0
        val countPixRead : IntInf.int ref = ref 0
        val hdrDatasumOk =
          let
            val summ = FitsStream.hduSummary (rd, 0)
          in
            case Fits.getString (#header summ, "DATASUM") of
              SOME dsStr =>
                let
                  val trimmed = Ascii.trim dsStr
                  val expStr = Word32.fmt StringCvt.DEC (!expectedDatasum)
                in
                  trimmed = expStr
                end
            | NONE => false
          end

        val () = (
          FitsStream.streamImageRows {reader = rd, hduIndex = 0, chunkRows = chunkRows} (fn (startRow, chunk) =>
            let
              val shp = FitsArray.shape chunk
            in
              case shp of
                [cw, ch] =>
                  if cw <> width then ()
                  else
                    let
                      fun loopY dy =
                        if dy >= ch then ()
                        else
                          let
                            fun loopX x =
                              if x >= cw then ()
                              else
                                let
                                  val r = FitsArray.getPhysical2d (chunk, x, dy)
                                  val iv = Real.round r
                                in
                                  if iv = pixFormula (x, startRow + dy) then
                                    (sumPixRead := !sumPixRead + IntInf.fromInt iv;
                                     countPixRead := !countPixRead + 1)
                                  else ();
                                  loopX (x + 1)
                                end
                          in
                            loopX 0;
                            loopY (dy + 1)
                          end
                    in
                      loopY 0
                    end
              | _ => ()
            end);
          FitsStream.closeReader rd
        ) handle ex => ((FitsStream.closeReader rd handle _ => ()); raise ex)
      in
        Runtime.collect ();
        hdrDatasumOk
        andalso !countPixRead = IntInf.fromInt (width * height)
        andalso !sumPixRead = !expectedPixSum
      end)

  (* ---- Streaming Proof 2: 250,000-row multi-column FITS BINTABLE ---- *)

  fun testStream2BinTable250kRows () : bool =
    withTmpFile "_stream_cat.fits" (fn path =>
      let
        val totalRows = 250000
        val chunkRows = 2500
        val schema : FitsTable.column_spec list = [
          {name = "ID", colType = FitsTable.ColInt32, repeat = FitsTable.Fixed 1,
           tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
          {name = "RA", colType = FitsTable.ColFloat64, repeat = FitsTable.Fixed 1,
           tdim = NONE, unit = SOME "deg", tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
          {name = "MAG", colType = FitsTable.ColFloat32, repeat = FitsTable.Fixed 1,
           tdim = NONE, unit = SOME "mag", tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE}
        ]
        val spId = List.nth (schema, 0)
        val spRa = List.nth (schema, 1)
        val spMag = List.nth (schema, 2)

        val expIdSum : IntInf.int ref = ref 0
        val expRaSum : IntInf.int ref = ref 0
        val expMagSum : IntInf.int ref = ref 0

        val wOpts : Fits.write_options = {writeChecksums = true, gzipOutput = false}
        val sink = ByteSink.toFile path
        val wr = FitsStream.openWriter wOpts sink
        val () = FitsStream.writePrimaryEmpty (wr, Fits.emptyHeader)
        val ts = FitsStream.beginBinTable {
          writer = wr,
          extname = SOME "CATALOG",
          header = Fits.emptyHeader,
          schema = schema,
          expectedRows = NONE
        }

        fun writeChunks r0 =
          if r0 >= totalRows then ()
          else
            let
              val nHere = Int.min (chunkRows, totalRows - r0)
              val idCells = Vector.tabulate (nHere, fn i =>
                let val v = r0 + i + 1
                in expIdSum := !expIdSum + IntInf.fromInt v; FitsTable.Int32Cell (Vector.fromList [Int32.fromInt v]) end)
              val raCells = Vector.tabulate (nHere, fn i =>
                let val v = ((r0 + i) mod 360) + 1
                in expRaSum := !expRaSum + IntInf.fromInt v; FitsTable.Float64Cell (Vector.fromList [Real.fromInt v]) end)
              val magCells = Vector.tabulate (nHere, fn i =>
                let val v = ((r0 + i) mod 25) + 1
                in expMagSum := !expMagSum + IntInf.fromInt v; FitsTable.Float32Cell (Vector.fromList [Real.fromInt v]) end)
              val chunkTbl = FitsTable.fromColumns [
                {spec = spId, cells = idCells},
                {spec = spRa, cells = raCells},
                {spec = spMag, cells = magCells}
              ]
            in
              FitsStream.writeTableChunk (ts, chunkTbl);
              writeChunks (r0 + nHere)
            end

        val () = (
          writeChunks 0;
          FitsStream.finishBinTable ts;
          FitsStream.closeWriter wr
        ) handle ex => ((FitsStream.closeWriter wr handle _ => ()); raise ex)

        val rOpts : Fits.read_options = {
          limits = AstroError.defaultLimits,
          strict = false,
          verifyChecksums = true,
          autoGunzip = false,
          decompressTiles = true
        }
        val src = ByteSource.fromFile path
        val rd = FitsStream.openReader rOpts src
        val readRows : int ref = ref 0
        val readIdSum : IntInf.int ref = ref 0
        val readRaSum : IntInf.int ref = ref 0
        val readMagSum : IntInf.int ref = ref 0

        val () = (
          FitsStream.streamTableRows {reader = rd, hduIndex = 1, chunkRows = chunkRows} (fn (_, tbl) =>
            let
              val nr = FitsTable.nrows tbl
              val ids = FitsTable.getInt64s (tbl, "ID")
              val ras = FitsTable.getReals (tbl, "RA")
              val mags = FitsTable.getReals (tbl, "MAG")
              fun acc i =
                if i >= nr then ()
                else
                  (case Vector.sub (ids, i) of
                     SOME id64 => readIdSum := !readIdSum + Int64.toLarge id64
                   | NONE => ();
                   case Vector.sub (ras, i) of
                     SOME r => readRaSum := !readRaSum + IntInf.fromInt (Real.round r)
                   | NONE => ();
                   case Vector.sub (mags, i) of
                     SOME m => readMagSum := !readMagSum + IntInf.fromInt (Real.round m)
                   | NONE => ();
                   acc (i + 1))
            in
              readRows := !readRows + nr;
              acc 0
            end);
          FitsStream.closeReader rd
        ) handle ex => ((FitsStream.closeReader rd handle _ => ()); raise ex)
      in
        Runtime.collect ();
        !readRows = totalRows
        andalso !readIdSum = !expIdSum
        andalso !readRaSum = !expRaSum
        andalso !readMagSum = !expMagSum
      end)

  (* ---- Streaming Proof 3: Multi-Segment Synthetic SPK/DAF via ByteSource ---- *)

  fun testStream3MultiSegmentSpk () : bool =
    withTmpFile "_synth_spk.bsp" (fn path =>
      let
        (* Build a 10-segment synthetic SPK Type 2 file (~2.6 MiB on disk) in O(1) RAM:
           seg 0: MarsBarycenter (4) rel SSB (0), x = 2.0e8 + 10.0 * t km
           seg 1: Mars (499) rel MarsBarycenter (4), y = 3000.0 + 1.5 * t km
           segs 2..9: additional bodies/windows verifying multi-segment indexing *)
        val nSegs = 10
        val nIntervals = 4096
        val rsize = 8 (* mid, radius, cx0, cx1, cy0, cy1, cz0, cz1 *)
        val segDoubles = nIntervals * rsize + 4
        val dataStartAddr = 385 (* after rec 1 (file), rec 2 (summary), rec 3 (names) *)
        val intLen = 86400.0
        val initEt = ~1000.0 * intLen

        val sink = ByteSink.toFile path
        val () = (
          (* Record 1: DAF file record *)
          let
            val hdr = Word8Array.array (1024, 0w0)
          in
            setDafHeader (hdr, 2);
            ByteSink.writeBytes (sink, Word8Array.vector hdr)
          end;
          (* Record 2: Summary record *)
          let
            val sumArr = Word8Array.array (1024, 0w0)
            val () = BinaryFloat.setF64LE (sumArr, 0, 0.0)
            val () = BinaryFloat.setF64LE (sumArr, 8, 0.0)
            val () = BinaryFloat.setF64LE (sumArr, 16, Real.fromInt nSegs)
            fun wrSeg s =
              if s >= nSegs then ()
              else
                let
                  val off = 24 + s * 40
                  val bAddr = dataStartAddr + s * segDoubles
                  val eAddr = bAddr + segDoubles - 1
                  val (tgt, ctr) =
                    if s = 0 then (4, 0)
                    else if s = 1 then (499, 4)
                    else (1000 + s, 0)
                in
                  BinaryFloat.setF64LE (sumArr, off, initEt);
                  BinaryFloat.setF64LE (sumArr, off + 8, initEt + Real.fromInt nIntervals * intLen);
                  Binary.setI32LE (sumArr, off + 16, Int32.fromInt tgt);
                  Binary.setI32LE (sumArr, off + 20, Int32.fromInt ctr);
                  Binary.setI32LE (sumArr, off + 24, Int32.fromInt 1);
                  Binary.setI32LE (sumArr, off + 28, Int32.fromInt 2);
                  Binary.setI32LE (sumArr, off + 32, Int32.fromInt bAddr);
                  Binary.setI32LE (sumArr, off + 36, Int32.fromInt eAddr);
                  wrSeg (s + 1)
                end
          in
            wrSeg 0;
            ByteSink.writeBytes (sink, Word8Array.vector sumArr)
          end;
          (* Record 3: Name record *)
          ByteSink.writeBytes (sink, Word8Vector.tabulate (1024, fn _ => 0w32));
          (* Segment payloads streamed interval-by-interval in O(1) RAM *)
          let
            val recArr = Word8Array.array (rsize * 8, 0w0)
            val tailArr = Word8Array.array (4 * 8, 0w0)
            fun writeSeg s =
              if s >= nSegs then ()
              else
                let
                  val halfInt = 0.5 * intLen
                  fun writeInt i =
                    if i >= nIntervals then ()
                    else
                      let
                        val mid = initEt + (Real.fromInt i + 0.5) * intLen
                        val (cx0, cx1, cy0, cy1) =
                          if s = 0 then (2.0e8 + 10.0 * mid, 10.0 * halfInt, 0.0, 0.0)
                          else if s = 1 then (0.0, 0.0, 3000.0 + 1.5 * mid, 1.5 * halfInt)
                          else (1.0e7 * Real.fromInt s, 0.0, 0.0, 0.0)
                      in
                        BinaryFloat.setF64LE (recArr, 0, mid);
                        BinaryFloat.setF64LE (recArr, 8, halfInt);
                        BinaryFloat.setF64LE (recArr, 16, cx0);
                        BinaryFloat.setF64LE (recArr, 24, cx1);
                        BinaryFloat.setF64LE (recArr, 32, cy0);
                        BinaryFloat.setF64LE (recArr, 40, cy1);
                        BinaryFloat.setF64LE (recArr, 48, 0.0);
                        BinaryFloat.setF64LE (recArr, 56, 0.0);
                        ByteSink.writeBytes (sink, Word8Array.vector recArr);
                        writeInt (i + 1)
                      end
                in
                  writeInt 0;
                  BinaryFloat.setF64LE (tailArr, 0, initEt);
                  BinaryFloat.setF64LE (tailArr, 8, intLen);
                  BinaryFloat.setF64LE (tailArr, 16, Real.fromInt rsize);
                  BinaryFloat.setF64LE (tailArr, 24, Real.fromInt nIntervals);
                  ByteSink.writeBytes (sink, Word8Array.vector tailArr);
                  writeSeg (s + 1)
                end
          in
            writeSeg 0
          end;
          ByteSink.close sink
        ) handle ex => ((ByteSink.close sink handle _ => ()); raise ex)

        val k = AstroEphem.openSpk limStrict (ByteSource.fromFile path)
        val ok =
          let
            val segs = AstroEphem.spkSegments k
            val tQuery = AstroTime.addSeconds (AstroTime.j2000TDB, 12345.0)
            val {state, ...} = AstroEphem.stateRelative (AstroEphem.SpkStack [k]) {
              target = AstroEphem.Mars,
              observer = AstroEphem.SolarSystemBarycenter,
              time = tQuery,
              mode = AstroEphem.Geometric
            }
            val p = #posKm state
            val v = #velKmS state
            val expX = 2.0e8 + 10.0 * 12345.0
            val expY = 3000.0 + 1.5 * 12345.0
            val posOk =
              Real.abs (#x p - expX) < 1.0e~4
              andalso Real.abs (#y p - expY) < 1.0e~6
              andalso Real.abs (#z p) < 1.0e~6
            val velOk =
              Real.abs (#x v - 10.0) < 1.0e~9
              andalso Real.abs (#y v - 1.5) < 1.0e~9
              andalso Real.abs (#z v) < 1.0e~9
          in
            List.length segs = nSegs andalso posOk andalso velOk
          end
          handle ex => (AstroEphem.closeSpk k; raise ex)
        val () = AstroEphem.closeSpk k
      in
        Runtime.collect ();
        ok
      end)

  fun run () : unit =
    let
      val liveStart = sampleLiveBytes ()
      val () = BombHarness.runSuite {
        suite = "astro-bomb-bound",
        checks = [
          ("fits-naxis-overflow", testBomb1FitsNaxisOverflow),
          ("fits-vla-pcount-bomb", testBomb2FitsVlaHeapBomb),
          ("fits-header-continue-flood", testBomb3FitsHeaderFlood),
          ("fits-zimage-tile-bomb", testBomb4FitsZimageBomb),
          ("fits-gz-zip-bomb", testBomb5FitsGzZipBomb),
          ("spk-daf-cycle-and-flood", testBomb6SpkCycleAndFlood),
          ("jpl-de-record-bomb", testBomb7JplDeBomb),
          ("votable-xml-and-binary2-bomb", testBomb8VotableBombs),
          ("moc-huge-range-and-flood", testBomb9MocBombs),
          ("fits-hdu-flood", testBomb10FitsHduFlood),
          ("astrometry-net-kdtree-bomb", testBomb11AstrometryNetKdBomb),
          ("fits-stream-zimage-huge-znaxis1", testBomb12FitsStreamZimageHugeZnaxis1),
          ("stream-image-1m-pixels", testStream1Image1MPixels),
          ("stream-bintable-250k-rows", testStream2BinTable250kRows),
          ("stream-spk-multi-segment", testStream3MultiSegmentSpk)
        ]
      }
      val liveEnd = sampleLiveBytes ()
    in
      print ("INFO astro-bomb-bound: liveStart=" ^ fmtMiB liveStart ^ " MiB liveEnd=" ^ fmtMiB liveEnd ^ " MiB\n")
    end
end

val () = AstroBombBound.run ()
